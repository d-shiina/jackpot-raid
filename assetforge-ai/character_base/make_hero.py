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

from charbase import body, dress, fill, garment, head, split, thin
from charbase.glb import Glb
from charbase.meshkit import WHORL, Part, mix, near, relief, smooth, streaks, strands, true_normals, unit, weld

I = split.PARTS.index
WANT = dict(hair=40000, scarf=16000, top=18000, belt=8000, arms=11000, legs=11000, boots=15000, pack=18000, ear=5000)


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


def spot(p, tex, rm, col, target):
    """模様のない、ねらいの色の所の UV を 1 か所選ぶ"""
    k = np.argsort(np.linalg.norm(col - target, axis=1))[:3000:10]
    at = p.a['TEXCOORD_0'][p.F[k]].mean(1)
    n = len(tex)
    o = np.arange(-8, 9, 2)
    q = np.clip((at * n).astype(int), 8, n - 9)
    v = tex[q[:, 1, None, None] + o[:, None], q[:, 0, None, None] + o] / 255.
    m = rm[q[:, 1, None, None] + o[:, None], q[:, 0, None, None] + o] / 255.
    return at[np.argmin(abs(v - target).max((1, 2, 3)) + m[..., 2].max((1, 2)) + np.maximum(.8 - m[..., 1].min((1, 2)), 0))]


def tiny(P, uv):
    """1 か所の色を使う面の UV。向きが決まるよう、ごく小さく広げる"""
    q = np.stack([np.arctan2(P[:, 0], P[:, 2]) * .1, P[:, 1]], 1)
    return uv + (q - q.mean(0)) * .003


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


def grid(P, n, m):
    i = np.arange(n * m).reshape(n, m)
    q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    F = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
    f = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    return P, unit(np.stack([np.bincount(F.ravel(), np.repeat(f[:, k], 3), len(P)) for k in range(3)], 1)), F


def join(*ps):
    out, at = [], 0
    for P, N, U, F in ps:
        out.append((P, N, U, F + at))
        at += len(P)
    return tuple(np.concatenate(x) for x in zip(*out))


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
    V, N, U, T = head.mesh(R)
    # 耳の所の顔の面は、耳のくぼみより奥へ引っこめる
    V = V - unit(V - head.CENTER) * (.010 * (1 - smooth(.88, 1.06, head.ear_zone(V))))[:, None]
    bare = c[(lab == I('head')) & ((h < .004) | ((abs(c[:, 0]) > .066) & (c[:, 2] > .005) & (c[:, 1] < .835)))]
    deep = smooth(.004, .022, cKDTree(bare).query(V)[0]) * smooth(.760, .785, V[:, 1])
    out['face'] = (dict(POSITION=V, NORMAL=N, TEXCOORD_0=U, COLOR_0=np.c_[np.full(len(V), .5), deep, np.zeros(len(V)), np.ones(len(V))]), T)
    V, N, U, T = head.tape(R)
    out['plaster'] = dict(POSITION=V, NORMAL=N, TEXCOORD_0=U, COLOR_0=np.tile([.5, 0, 0, 1.], (len(V), 1))), T

    # 髪: 肌から離れた所を高さで、肌にはりついた所を元の色で切り出す。ふちは肌の面の下へ少しもぐらせ、交わる線を生えぎわにする
    r, q = head.sample(R, Q)
    hv, dv = q - r, unit(Q - head.CENTER)
    zone, zq = head.ear_zone(c), head.ear_zone(Q)
    skin_ = (lab == I('head')) | (lab == I('hair'))
    hair_ = lab == I('hair')
    s = soften(hair_, F, len(Q), 14) - .5
    flush = s - smooth(1.08, 1.3, zq)          # 色で決めるのは耳のすぐまわりだけ。ほかは色の境目が荒れているので高さで決める
    far = cKDTree(c[hair_][::2]).query(c, distance_upper_bound=.030, workers=-1)[0]
    reach = soften((far < .022) & skin_ & ~brow, F, len(Q), 2) > .5
    high = np.where(reach & (zq > 1.0), np.clip((hv - .0002) / .004, -.5, .5), -.5)
    front = Q[:, 2] > -.02
    m = grow(hair_, F, len(Q), 5) & skin_
    g = np.where(front, np.maximum(high, flush), soften(m, F, len(Q), 2) - .5)
    edge = cKDTree(c[lab == I('head')][::5]).query(Q)[0] < .012
    sink = (.0022 * (1 - smooth(.0004, .0045, hv)) + np.maximum(-hv, 0)) * (hv < .0045) * edge
    tall = np.maximum(hv - .0050 * (1 - smooth(.002, .010, hv)), np.minimum(.0080 * smooth(-.1, .3, flush) - .0045, .0014))
    S = Q + dv * np.where(front, (tall - hv) * smooth(1.0, 1.3, zq), -sink)[:, None]
    m = (far < .024) & skin_ & ~brow
    a = clip(S, Nn, F[m], g)
    a = a[0], a[1], a[2][largest(np.ones(len(a[2]), bool), a[2], len(a[0]), 2000)]
    a = thin.reduce(a[0], a[2], np.zeros((len(a[2]), 3, 2)), a[1], WANT['hair'])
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
    a = thin.reduce(a[0], a[2], np.zeros((len(a[2]), 3, 2)), a[1], WANT['ear'])
    k = smooth(.80, 1.0, head.ear_zone(a[0]))
    out['ear'] = dict(POSITION=a[0], NORMAL=a[1], COLOR_0=np.c_[relief(a[0], a[1], .006) * (1 - k) + .5 * k, np.zeros((len(a[0]), 2)), np.ones(len(a[0]))]), a[3]

    if only == 'head':      # 頭だけ作り直す
        old = pickle.load(open(work + '/dressed.pkl', 'rb'))
        pickle.dump({**old, **out}, open(work + '/dressed.pkl', 'wb'))
        return print('頭', round(time.time() - t0, 1))

    # 素体
    m = (lab == I('skin')) & (c[:, 0] > .19) & (c[:, 1] < .462)
    V, T, N = body.light(*body.surface((X[m], fn[m])))
    out['body'] = dict(POSITION=V, NORMAL=N), T
    print('素体', round(time.time() - t0, 1))

    # 肌より内側に入った布は、肌のすぐ外へ出す
    dist, k = cKDTree(V).query(Q)
    under = ((Q - V[k]) * N[k]).sum(1)
    Q2 = Q + N[k] * (np.maximum(.003 - under, 0) * (dist < .015))[:, None]
    for i, k in enumerate(split.PARTS[1:], 1):
        lab[(lab == i) & ~largest(lab == i, F, len(Q), 400)] = -1

    # 布の、隠れていた面
    col = f.c
    white, green, red, leather = np.array([.80, .75, .64]), np.array([.13, .22, .15]), np.array([.62, .20, .16]), np.array([.36, .30, .16])
    y, x, z = V[:, 1], abs(V[:, 0]), V[:, 2]
    hand = x > .16
    def wear(k):
        m = lab == I(k)
        g = Hv[:, I(k)] - np.delete(Hv, I(k), 1).max(1) + .04
        if k == 'belt':
            g = np.minimum(g, np.where((Q2[:, 2] < 0) | (abs(Q2[:, 0]) > .085), .549, .563) - Q2[:, 1])       # 荷物のひもの切れはしは入れない
        if k == 'scarf':
            # 背中側は作り直す。肩の上の端は、作り直した巻きの下からはみ出さないように切る
            tail = np.where(abs(Q2[:, 0]) > .075, Q2[:, 1] - np.interp(Q2[:, 2], [-.004, .012, .040], [.694, .688, .640]), 9)
            g = np.minimum(np.minimum(g, Q2[:, 2] + .004), tail)
        touch = grow(m, F, len(Q), 2) & (lab != I('hair')) & (lab != I('head'))
        a = clip(Q2, Nn, F[touch], g)
        a = a[0], a[1], a[2][largest(np.ones(len(a[2]), bool), a[2], len(a[0]), 400)]
        return thin.reduce(a[0], a[2], np.zeros((len(a[2]), 3, 2)), a[1], WANT[k])
    cloth = {k: [wear(k)] for k in ('scarf', 'belt', 'arms', 'legs', 'boots', 'pack')}

    made, dye = {}, []

    def add(k, P_, N_, F_, colours):
        near_c = c[lab == I(k)]
        which = col[lab == I(k)][cKDTree(near_c).query(P_)[1]]
        pick = np.argmin([np.linalg.norm(which - np.asarray(t), axis=1) for t in colours], 0)
        us = np.array([spot(p, tex, rm, col, t) for t in colours])
        one = np.sort(pick[F_], 1)[:, 1]                 # 面ごとに 1 色
        i, inv = np.unique(F_ + one[:, None] * len(P_), return_inverse=True)
        cloth[k].append((P_[i % len(P_)], N_[i % len(P_)], tiny(P_[i % len(P_)], us[i // len(P_)]), inv.reshape(-1, 3)))
        made[k] = made.get(k, 0) + len(i)
    # 上着は、体に沿った面で作り直す
    m = lab == I('top')
    hems = dress.Hems(c[m], fn[m])
    cloth['top'] = []
    for P_, N_, F_, name in garment.top((V, T, N), (Q, F[m]), c[m], fn[m], col[m], c[lab == I('belt')][::3], hems.low, c[(lab == I('scarf')) & (c[:, 2] > .05) & (fn[:, 2] > .2)]):
        if name == 'scarf':
            add('scarf', P_, N_, F_, (red,))
            continue
        cloth['top'].append((P_, N_, np.zeros((len(P_), 2)), F_))
        dye.append(np.full(len(P_), -1 if name is None else 100 + dress.S('green') if name == 'cape' else dress.S(name)))
    # ズボンの腰
    region = (y > .315) & (y < .478) & ~hand
    hh, kn = fill.shell(V, T, N, region, (Q, F[lab == I('legs')]), .010)
    add('legs', *fill.patch(V, T, N, hh, kn, region, top=.468), (green,))
    # 荷物の、背中に当たる側と、巻いた布の内側
    s = np.linspace(-1, 1, 15)
    A, B = np.meshgrid(s, s)
    b = np.maximum(abs(A), abs(B))
    bag = np.stack([A * .097, .585 + B * .062, -.074 - .016 * smooth(.75, 1., b)], -1).reshape(-1, 3)
    add('pack', *grid(bag, 15, 15), (leather,))
    A, B = np.meshgrid(np.linspace(-.135, .135, 12), np.linspace(-1.9, 1.9, 25))
    roll = np.stack([A, .689 + .0465 * np.sin(B), -.081 + .0465 * np.cos(B)], -1).reshape(-1, 3)
    add('pack', *grid(roll, 25, 12), (leather, white))
    for k, v in cloth.items():
        a = join(*v)
        if k != 'top':
            a = a[0], unit(mix(*near(a[0], a[1], .0040 if k == 'scarf' else .0015), a[1])), a[2], a[3]
        new_ = np.arange(len(a[0])) >= len(a[0]) - made.get(k, 0)
        if k == 'top':
            new_ = np.concatenate(dye) == dress.S('gold')          # 留め具は作り直したので、元の凹凸を写さない
        out[k] = dict(POSITION=a[0], NORMAL=a[1], TEXCOORD_0=a[2], MADE=new_, DYE=np.concatenate(dye) if k == 'top' else np.full(len(a[0]), -1)), a[3]
    for k, (a, T) in out.items():
        print(k, len(T), len(a['POSITION']))
    np.save(work + '/R.npy', R)
    np.savez(work + '/raw.npz', c=c, n=fn, col=col, lab=lab, F=F, Q=Q, metal=rm[tuple(np.clip((uv[p.F].mean(1) * len(rm)).astype(int), 0, len(rm) - 1).T[::-1])][:, 2] / 255.)
    pickle.dump(out, open(work + '/parts.pkl', 'wb'))
    print(round(time.time() - t0, 1))


if __name__ == '__main__':
    main(*sys.argv[1:])
