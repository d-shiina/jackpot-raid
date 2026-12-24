"""Tripo の元データ（1 枚につながった面）から、着せ替えできる主人公の部品を作る。

  python make_hero.py 元.glb 作業フォルダ
作業フォルダに parts.pkl（部品ごとの 点・法線・UV・面・塗りの種）を書く。骨は rig_hero.py が付ける。
部品: face（顔と頭皮）, plaster（鼻の絆創膏）, ear, hair, body（素体）, scarf, top, belt, arms, legs, boots, pack
"""
import pickle
import sys
import time

import numpy as np
import scipy.sparse as sp
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

from charbase import body, dress, garment, head, heroware, split, thin
from charbase.glb import Glb
from charbase.meshkit import WHORL, Part, mix, near, relief, smooth, streaks, strands, true_normals, unit, weld

I = split.PARTS.index
WANT = dict(hair=40000, scarf=14000, top=30000, belt=9000, arms=13000, legs=12000, boots=20000, pack=22000, ear=5000)


def even(lab, F, n, rounds=8):
    """部位の境目のギザギザをならす"""
    f = np.repeat(np.arange(len(F)), 3)
    B = sp.coo_matrix((np.ones(F.size), (F.ravel(), f)), (n, len(F))).tocsr()
    A = sp.diags(1 / np.maximum(np.asarray(B.sum(1)).ravel(), 1)) @ B
    C = B.T.tocsr() / 3
    H = np.eye(len(split.PARTS), dtype=np.float32)[lab]
    for _ in range(rounds):
        H = C @ (A @ H)
    return H.argmax(1)


def soften(m, F, n, rounds):
    """面の印を、点ごとのなめらかな 0〜1 にする"""
    f = np.repeat(np.arange(len(F)), 3)
    B = sp.coo_matrix((np.ones(F.size), (F.ravel(), f)), (n, len(F))).tocsr()
    A = sp.diags(1 / np.maximum(np.asarray(B.sum(1)).ravel(), 1)) @ B
    v = A @ m.astype(float)
    for _ in range(rounds):
        v = A @ v[F].mean(1)
    return v


def grow(m, F, n, rounds):
    v = np.zeros(n, bool)
    for _ in range(rounds):
        v[F[m].ravel()] = True
        m = v[F].any(1)
    return m


def paint_hair(P, N, F):
    n = true_normals(P, F, weld(P))
    n = np.where(((n * N).sum(1) > .1)[:, None], n, N)
    M = unit(n * .7 + N * .3)
    M = unit(mix(*near(P, n, .0022), M))
    t = strands(P, M)
    up = smooth(.02, .15, np.linalg.norm(P - WHORL, axis=1))
    return dict(POSITION=P, NORMAL=M, TANGENT=np.c_[t, np.ones(len(t))],
                COLOR_0=np.c_[relief(P, n, .006), streaks(P, M, t), up, np.ones(len(P))])


def largest(pick, F, n, least):
    """離れ小島になった小さな面の集まりを外す"""
    f = np.nonzero(pick)[0]
    e = np.concatenate([F[f][:, [0, 1]], F[f][:, [1, 2]]])
    k = connected_components(sp.coo_matrix((np.ones(len(e)), e.T), (n, n)), directed=False)[1][F[f][:, 0]]
    out = np.zeros_like(pick)
    out[f] = np.bincount(k)[k] >= least
    return out


def clip(P, N, F, g):
    """g > 0 の側だけを残す。またがる三角形は g = 0 の線で切る"""
    s = g[F] > 0
    n = s.sum(1)
    out, newP, newN = [F[n == 3]], [P], [N]
    at = len(P)
    keys = []
    for want in (1, 2):
        f, q = F[n == want], s[n == want]
        k = np.argmax(q if want == 1 else ~q, 1)
        r = np.arange(len(f))
        a, b, c = f[r, k], f[r, (k + 1) % 3], f[r, (k + 2) % 3]

        def on(i, j):
            nonlocal at
            t = (g[i] / (g[i] - g[j]))[:, None]
            # 同じ辺の点は 1 つにまとめる
            lo, hi = np.minimum(i, j), np.maximum(i, j)
            keys.append(lo * len(P) + hi)
            newP.append(P[i] + (P[j] - P[i]) * t)
            newN.append(unit(N[i] + (N[j] - N[i]) * t))
            at += len(i)
            return np.arange(at - len(i), at)
        ab, ac = on(a, b), on(a, c)
        out += [np.c_[a, ab, ac]] if want == 1 else [np.c_[ab, b, c], np.c_[ab, c, ac]]
    P2, N2, F2 = np.concatenate(newP), np.concatenate(newN), np.concatenate(out)
    key = np.r_[np.arange(len(P)) - len(P) - 1, np.concatenate(keys)] if keys else np.arange(len(P))
    _, first, inv = np.unique(key, return_index=True, return_inverse=True)
    F2 = inv.ravel()[F2]
    F2 = F2[(np.diff(np.sort(F2, 1), axis=1) > 0).all(1)]
    return P2[first], N2[first], F2


def crown(Q, F, Nn, c, R, hairy, bare, brow, want):
    """髪と耳。hairy・bare は、髪と顔の肌の面の印"""
    out = {}
    # 髪: 肌から離れた所を高さで、肌にはりついた所を元の色で切り出す。ふちは肌の面の下へ少しもぐらせ、交わる線を生えぎわにする
    r, q = head.sample(R, Q)
    hv, dv = q - r, unit(Q - head.CENTER)
    zone, zq = head.ear_zone(c), head.ear_zone(Q)
    skin_ = bare | hairy
    hair_ = hairy
    s = soften(hair_, F, len(Q), 14) - .5
    flush = s - smooth(1.08, 1.3, zq)          # 色で決めるのは耳のすぐまわりだけ。ほかは色の境目が荒れているので高さで決める
    far = cKDTree(c[hair_][::2]).query(c, distance_upper_bound=.030, workers=-1)[0]
    reach = soften((far < .022) & skin_ & ~brow, F, len(Q), 2) > .5
    high = np.where(reach & (zq > 1.0), np.clip((hv - .0002) / .004, -.5, .5), -.5)
    front = Q[:, 2] > -.02
    m = grow(hair_, F, len(Q), 5) & skin_
    g = np.where(front, np.maximum(high, flush), soften(m, F, len(Q), 2) - .5)
    edge = cKDTree(c[bare][::5]).query(Q)[0] < .012
    sink = (.0022 * (1 - smooth(.0004, .0045, hv)) + np.maximum(-hv, 0)) * (hv < .0045) * edge
    tall = np.maximum(hv - .0050 * (1 - smooth(.002, .010, hv)), np.minimum(.0080 * smooth(-.1, .3, flush) - .0045, .0014))
    S = Q + dv * np.where(front, (tall - hv) * smooth(1.0, 1.3, zq), -sink)[:, None]
    m = (far < .024) & skin_ & ~brow
    a = clip(S, Nn, F[m], g)
    a = a[0], a[1], a[2][largest(np.ones(len(a[2]), bool), a[2], len(a[0]), 2000)]
    a = thin.reduce(a[0], a[2], np.zeros((len(a[2]), 3, 2)), a[1], want['hair'])
    out['hair'] = paint_hair(a[0], a[1], a[3]), a[3]
    # 耳: まわりの肌ごと取り、外へ行くほど顔の面の下へもぐらせる
    m = skin_ & (zone < 1.35)
    b = smooth(1.0, 1.2, zq)[:, None]
    n_ = smooth(.86, 1.06, zq)[:, None]
    e = 2e-3
    ax_ = [np.eye(3)[k] * e for k in range(3)]
    slope = np.stack([(head.sample(R, Q + d_)[1] - head.sample(R, Q + d_)[0]) - (head.sample(R, Q - d_)[1] - head.sample(R, Q - d_)[0]) for d_ in ax_], 1)
    q = Q * (1 - b) + (Q - dv * (hv + .0010)[:, None]) * b - dv * (.0007 * smooth(-.15, .0, s))[:, None]
    a = clip(q, unit(Nn * (1 - n_) + unit(slope) * n_), F[m], .06 - s)
    a = a[0], a[1], a[2][largest(np.ones(len(a[2]), bool), a[2], len(a[0]), 2000)]
    a = thin.reduce(a[0], a[2], np.zeros((len(a[2]), 3, 2)), a[1], want['ear'])
    k = smooth(.80, 1.0, head.ear_zone(a[0]))
    out['ear'] = dict(POSITION=a[0], NORMAL=a[1], COLOR_0=np.c_[relief(a[0], a[1], .006) * (1 - k) + .5 * k, np.zeros((len(a[0]), 2)), np.ones(len(a[0]))]), a[3]
    return out


def even_edge(P, F, rounds=14, most=.0035):
    """布の端のギザギザを、端の線に沿ってならす"""
    e = np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1)
    e, count = np.unique(e, axis=0, return_counts=True)
    e = e[count == 1]
    e = np.concatenate([e, e[:, ::-1]])
    k = np.bincount(e[:, 0], minlength=len(P))
    out = P.copy()
    m = k == 2
    for r in range(rounds):
        mean = np.stack([np.bincount(e[:, 0], out[e[:, 1], i], len(P)) for i in range(3)], 1) / np.maximum(k, 1)[:, None]
        out[m] += (mean[m] - out[m]) * (.55 if r % 2 == 0 else -.50)      # 縮まないように、行って戻る
    d = out - P
    size = np.linalg.norm(d, axis=1)[:, None]
    return P + d * np.minimum(1, most / np.maximum(size, 1e-9))


def ring(cloth, arm, side, t0, t1, dye, out=.0012, sides=56):
    """腕の布の端に重ねる、細い帯。元の布は端が欠けているので、これで切り口をそろえる。
    arm: 帯が埋もれてはいけない、手や腕の点"""
    a, F = cloth
    P = np.concatenate([a['POSITION'], arm])
    A, B = (np.array(x) * [side, 1, 1] for x in garment.SLEEVE)
    u = unit((B - A)[None])[0]
    q = P[(P[:, 0] * side > 0)]
    t = (q - A) @ u
    q = q[(t > t0 - .006) & (t < t1 + .006)]
    o = np.median(q, 0)
    e1 = unit(np.cross(u, [0, 0, 1.])[None])[0]
    e2 = np.cross(u, e1)
    d = q - o
    deg, r = np.arctan2(d @ e2, d @ e1), np.hypot(d @ e1, d @ e2)
    th = np.linspace(-np.pi, np.pi, sides, endpoint=False)
    R = np.array([np.percentile(r[abs((deg - x + np.pi) % (2 * np.pi) - np.pi) < .35], 88) if (abs((deg - x + np.pi) % (2 * np.pi) - np.pi) < .35).sum() > 4 else np.nan for x in th])
    ok = np.isfinite(R)
    R = np.interp(th, th[ok], R[ok], period=2 * np.pi)
    w = np.exp(-.5 * (((np.arange(sides) + sides // 2) % sides - sides // 2) / 2.5) ** 2)
    R = np.real(np.fft.ifft(np.fft.fft(R) * np.fft.fft(w / w.sum())))
    mid, half = (t0 + t1) / 2, (t1 - t0) / 2
    f = np.linspace(-1, 1, 9)
    # 断面: 両はしが内へ丸まる帯
    prof = [(-.94, -.0060), *((x, out - .0022 * abs(x) ** 6) for x in f), (.94, -.0060)]
    base = o - u * ((o - A) @ u - mid)
    V = np.concatenate([base + u * x * half + ((R + y)[:, None] * (np.cos(th)[:, None] * e1 + np.sin(th)[:, None] * e2)) for x, y in prof])
    i, j = np.meshgrid(np.arange(len(prof) - 1), np.arange(sides), indexing='ij')
    i, j = i.ravel(), j.ravel()
    k = lambda x, y: x * sides + y % sides
    G = np.concatenate([np.stack([k(i, j), k(i, j + 1), k(i + 1, j)], 1), np.stack([k(i, j + 1), k(i + 1, j + 1), k(i + 1, j)], 1)])
    fn = np.cross(V[G[:, 1]] - V[G[:, 0]], V[G[:, 2]] - V[G[:, 0]])
    if (fn * (V[G].mean(1) - base)).sum() < 0:
        G, fn = G[:, ::-1], -fn
    N = unit(np.stack([np.bincount(G.ravel(), np.repeat(fn[:, c], 3), len(V)) for c in range(3)], 1))
    return join(cloth, V, N, G, dye)


def join(cloth, V, N, G, dye):
    """作った面を布の部品に足す。dye: 素材の番号"""
    a, F = cloth
    m = len(V)
    new = dict(POSITION=V, NORMAL=N, TEXCOORD_0=np.zeros((m, 2)), MADE=np.ones(m, bool), DYE=np.full(m, dye))
    return {n: np.concatenate([a[n], new[n]]) for n in a}, np.concatenate([F, G + len(a['POSITION'])])


def raw_cloth(Q, F, Nn, lab, Hv, i, budget, least=300, rounds=6):
    """元の面のままの布。となりの部位と同じ線で切るので、着ている間はすき間が無い"""
    m = largest(lab == i, F, len(Q), least)
    g = Hv[:, i] - np.delete(Hv, i, 1).max(1) + .04
    a = clip(Q, Nn, F[grow(m, F, len(Q), rounds)], g)
    a = a[0], a[1], a[2][largest(np.ones(len(a[2]), bool), a[2], len(a[0]), least)]
    a = thin.reduce(a[0], a[2], np.zeros((len(a[2]), 3, 2)), a[1], budget)
    a = (even_edge(a[0], a[3]), *a[1:])
    n = unit(mix(*near(a[0], a[1], .0015), a[1]))
    return dict(POSITION=a[0], NORMAL=n, TEXCOORD_0=a[2], MADE=np.zeros(len(n), bool), DYE=np.full(len(n), -1)), a[3]


def share(lab, F, n, kinds, rounds=8):
    """点ごとの、部位の割合。面の上でならすので、切り口がギザギザにならない"""
    f = np.repeat(np.arange(len(F)), 3)
    B = sp.coo_matrix((np.ones(F.size, np.float32), (F.ravel(), f)), (n, len(F))).tocsr()
    A = sp.diags((1 / np.maximum(np.asarray(B.sum(1)).ravel(), 1)).astype(np.float32)) @ B
    v = A @ np.eye(kinds, dtype=np.float32)[lab]
    for _ in range(rounds):
        v = A @ v[F].mean(1)
    return v


def hands(Q, F, Nn, skin, budget=9000):
    """元のモデルの手を、面を整えるだけでそのまま使う。skin: 手の肌の面の印"""
    m = largest(skin, F, len(Q), 3000)
    g = soften(m, F, len(Q), 3) - .5
    a = clip(Q, Nn, F[grow(m, F, len(Q), 2)], g)
    a = a[0], a[1], a[2][largest(np.ones(len(a[2]), bool), a[2], len(a[0]), 2000)]
    a = thin.reduce(a[0], a[2], np.zeros((len(a[2]), 3, 2)), a[1], budget)
    return dict(POSITION=a[0], NORMAL=a[1], COLOR_0=np.c_[relief(a[0], a[1], .004), np.zeros((len(a[0]), 2)), np.ones(len(a[0]))]), a[3]


def lining(cloth, sides=48):
    """マフラーの内側の底。見下ろしたときに、首とのすき間から上着の切れはしが見えないようにふさぐ"""
    th = np.arange(sides) / sides * 2 * np.pi
    V = []
    for rx, rz, y in ((.029, .026, .7120), (.045, .043, .7035), (.066, .064, .7020), (.092, .090, .7060)):
        V.append(np.stack([rx * np.sin(th), y - .009 * np.clip(np.cos(th), 0, 1), .010 + rz * np.cos(th)], 1))
    V = np.concatenate(V)
    i, j = (x.ravel() for x in np.meshgrid(np.arange(3), np.arange(sides), indexing='ij'))
    k = lambda x, y: x * sides + y % sides
    G = np.concatenate([np.stack([k(i, j), k(i + 1, j), k(i + 1, j + 1)], 1), np.stack([k(i, j), k(i + 1, j + 1), k(i, j + 1)], 1)])
    fn = np.cross(V[G[:, 1]] - V[G[:, 0]], V[G[:, 2]] - V[G[:, 0]])
    if fn[:, 1].sum() < 0:
        G, fn = G[:, ::-1], -fn
    N = unit(np.stack([np.bincount(G.ravel(), np.repeat(fn[:, c], 3), len(V)) for c in range(3)], 1))
    return join(cloth, V, N, G, dress.S('red'))


def sock(cloth, skin, low=.150, high=.232, out=.0035):
    """すねの前には元の布が欠けた所があるので、素体の脚を少しふくらませた筒を、ズボンの下に重ねる"""
    b, G = skin
    y = b['POSITION'][G].mean(1)[:, 1]
    G = G[(y > low) & (y < high)]
    k, G = np.unique(G, return_inverse=True)
    return join(cloth, b['POSITION'][k] + b['NORMAL'][k] * out, b['NORMAL'][k], G.reshape(-1, 3), dress.S('brown'))


def main(src, work, only=None):
    t0 = time.time()
    g = Glb(src)
    p = Part(g, g.prims()[0])
    P = p.a['POSITION'].astype(float)
    w = weld(P)
    first = np.unique(w, return_index=True)[1]
    Q, F, uv = P[first], w[p.F], p.a['TEXCOORD_0'].astype(float)
    Nn = unit(np.stack([np.bincount(w, p.a['NORMAL'][:, k].astype(float), len(Q)) for k in range(3)], 1))
    img = next(i['name'] for i in g.doc['images'] if 'basecolor' in i['name'])
    tex = np.asarray(g.image(img))
    rm = np.asarray(g.image(img.replace('basecolor', 'rm')))
    f = split.Faces(P, p.F, w, uv, np.float32(tex) / 255)
    seed = split.boy(f)
    lab = f.tidy(f.grow(seed))
    X = Q[F]
    c = X.mean(1)
    fn = np.cross(X[:, 1] - X[:, 0], X[:, 2] - X[:, 0])
    area = np.linalg.norm(fn, axis=1)
    fn = unit(fn)

    # 頭
    d = unit(c - head.CENTER)
    ok = (lab == I('head')) & (seed == I('head')) & head.usable(c) & ((fn * d).sum(1) > .6)
    hairy = lab == I('hair')
    R = head.solve(head.peel(c[ok]), area[ok], c[hairy])
    r, q = head.sample(R, c)
    ok &= (abs(q - r) < .0012) | ((abs(c[:, 0]) < .03) & (c[:, 1] < .80) & (c[:, 1] > .765) & (abs(q - r) < .0030))
    R = head.solve(head.peel(c[ok]), area[ok], c[hairy])
    h = head.sample(R, c)
    h = h[1] - h[0]
    # 盛り上がったまゆと、あごの下の影は、髪ではない
    brow = head.brows(c) & (h < .0045)
    lab[(brow & hairy) | (hairy & (c[:, 1] < .752) & (c[:, 2] > 0) & (abs(c[:, 0]) < .06))] = I('head')
    lab = even(lab, F, len(Q))
    ax, side = abs(c[:, 0]), abs(c[:, 2] - .012) < .06
    lab[(lab == I('top')) & (ax > .10) & side & (c[:, 1] < .353)] = I('legs')
    az = np.degrees(np.arctan2(abs(c[:, 0]), c[:, 2] - .025))
    lab[(lab == I('top')) & (((az > 69) & (az < 80)) | ((az > 109) & (az < 113))) & (c[:, 1] < .40) & (split.hsv(f.c)[2] < .45)] = -1
    lab[(lab == I('legs')) & (ax > .090) & (c[:, 1] > .355)] = -1      # 上着の脇のすき間から見えた切れはし
    hue, sat, val = split.hsv(f.c)
    red_ = ((hue < 16) | (hue > 340)) & (sat > .4)
    lab[(lab == I('scarf')) & ~red_ & ((c[:, 2] < -.02) | (c[:, 1] > .685))] = -1
    lab[(lab == I('pack')) & red_ & (val > .15)] = -1
    # 耳のつけ根は、髪との境目をさらにならす
    more = even(np.where(lab < 0, I('skin'), lab), F, len(Q), 40)
    m = (ax > .07) & (c[:, 1] > .76) & np.isin(lab, [I('hair'), I('head')]) & np.isin(more, [I('hair'), I('head')])
    lab[m] = more[m]
    # 布の端のギザギザ: 境目の近くだけ、立体の近さでならす
    H = np.eye(len(split.PARTS) + 1, dtype=np.float32)[np.where(lab < 0, len(split.PARTS), lab)]
    soft = ~np.isin(lab, [I('hair'), I('head')])
    H[soft] = dress.tidy(H[soft], c[soft], fn[soft], .0024, 3)
    new = H.argmax(1)
    # 点ごとの「その部位らしさ」。布の端は、これが入れ替わる線で面を切る
    cnt = np.bincount(F.ravel(), minlength=len(Q))
    Hv = np.stack([np.bincount(F.ravel(), np.repeat(H[:, k], 3), len(Q)) for k in range(H.shape[1])], 1) / np.maximum(cnt, 1)[:, None]
    lab = np.where(soft & np.isin(new, [I('hair'), I('head')]), lab, np.where(new == len(split.PARTS), -1, new))
    print('切り分け', round(time.time() - t0, 1))
    out = {}
    R = head.borrow_jaw(R)
    R = head.round_jaw(R, .7205, .752, .094, head.ROUND_BOY)
    V, N, U, T = head.mesh(R)
    N, chin = head.chin_shade(V, N, .752)
    # 耳の所の顔の面は、耳のくぼみより奥へ引っこめる
    V = V - unit(V - head.CENTER) * (.010 * (1 - smooth(.88, 1.06, head.ear_zone(V))) * np.maximum(smooth(.767, .782, V[:, 1]), smooth(.010, -.006, V[:, 2])))[:, None]
    bare = c[(lab == I('head')) & ((h < .004) | ((abs(c[:, 0]) > .066) & (c[:, 2] > .005) & (c[:, 1] < .835)))]
    deep = smooth(.004, .022, cKDTree(bare).query(V)[0]) * smooth(.760, .785, V[:, 1])
    out['face'] = (dict(POSITION=V, NORMAL=N, TEXCOORD_0=U, COLOR_0=np.c_[.5 - .42 * chin[:, 0], deep, np.zeros(len(V)), chin[:, 1]]), T)
    V, N, U, T = head.tape(R)
    out['plaster'] = dict(POSITION=V, NORMAL=N, TEXCOORD_0=U, COLOR_0=np.tile([.5, 0, 0, 1.], (len(V), 1))), T

    out.update(crown(Q, F, Nn, c, R, lab == I('hair'), lab == I('head'), brow, WANT))
    a, T = out['ear']
    e = a['POSITION']
    # 耳たぶの下の端は頬の中へ沈める。前の下がりぎわを少し先に沈めて、角を丸くする
    e[:, 0] -= np.sign(e[:, 0]) * .012 * (1 - smooth(.760, .776, e[:, 1] - .30 * np.maximum(e[:, 2] - .030, 0)))
    e[:, 0] -= np.sign(e[:, 0]) * .006 * smooth(.034, .050, e[:, 2]) * (1 - smooth(.778, .796, e[:, 1]))
    out['ear'] = a, T[a['POSITION'][T].mean(1)[:, 1] > .762]      # 耳たぶの下に残った、元の頬の切れはし

    out['hands'] = hands(Q, F, Nn, (lab == I('skin')) & (ax > .19) & (c[:, 1] < .462))
    if only == 'head':      # 頭と手だけ作り直す
        old = pickle.load(open(work + '/dressed.pkl', 'rb'))
        pickle.dump({**old, **out}, open(work + '/dressed.pkl', 'wb'))
        return print('頭', round(time.time() - t0, 1))

    # 素体
    m = (lab == I('skin')) & (c[:, 0] > .19) & (c[:, 1] < .462)
    V, T, N = body.light(*body.surface((X[m], fn[m])))
    out['body'] = dict(POSITION=V, NORMAL=N), T
    print('素体', round(time.time() - t0, 1))
    # 服は元の面のまま使う。どこにも入らなかった切れはしは、いちばん近い部位へ
    lab = f.grow(lab)
    leaf = (hue > 85) & (hue < 185) & (sat > .2)
    lab[(lab == I('belt')) & leaf & (c[:, 0] > 0) & (c[:, 1] > .47)] = I('top')      # 帯にかかる肩かけの先
    lab[np.isin(lab, [I('skin'), I('head')]) & (c[:, 1] < .30)] = I('legs')
    lab = f.tidy(lab)
    Hv = share(lab, F, len(Q), len(split.PARTS))
    for k in heroware.CLOTH:
        out[k] = raw_cloth(Q, F, Nn, lab, Hv, I(k), WANT[k])
    out['legs'] = sock(out['legs'], out['body'])
    out['scarf'] = lining(out['scarf'])
    for side, low, high, dye in ((1, .139, .152, 'green'), (1, .202, .226, 'green'), (1, .221, .245, 'green'), (-1, .126, .138, 'brown'), (-1, .229, .243, 'brown')):
        out['arms'] = ring(out['arms'], out['hands'][0]['POSITION'], side, low, high, dress.S(dye))
    for k, (a, T) in out.items():
        print(k, len(T), len(a['POSITION']))
    np.save(work + '/R.npy', R)
    np.savez(work + '/raw.npz', c=c, n=fn, col=f.c, lab=lab, F=F, Q=Q, metal=rm[tuple(np.clip((uv[p.F].mean(1) * len(rm)).astype(int), 0, len(rm) - 1).T[::-1])][:, 2] / 255.)
    pickle.dump(out, open(work + '/parts.pkl', 'wb'))
    print(round(time.time() - t0, 1))


if __name__ == '__main__':
    main(*sys.argv[1:])
