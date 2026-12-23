"""上着を、体に沿ったきれいな面で作り直す。

元のモデルの上着は、袖・肩かけ・胴・帯がくっついたり途中で切れたりしていて、腕を上げると裂ける。
ここでは元の布を「体からの高さ」としてだけ読み、面は素体から（裾は向きと高さの格子から）新しく張る。
縁は式で決めた線で切り、折り返しの厚みを付ける。
"""
import numpy as np
import scipy.sparse as sp
from scipy import ndimage
from scipy.sparse.linalg import spsolve
from scipy.spatial import cKDTree

from . import fill, thin
from .meshkit import unit

SLEEVE = np.array([.092, .655, .012]), np.array([.222, .462, .020])     # 袖の軸（左）
TIP = np.array([.0860, .5240])                                            # 肩かけの前の先
FRONT = np.array([.0733, -.0565]) / np.hypot(.0733, .0565)                # 前の縁の向き


def cape_edge(P):
    """肩かけの縁までの距離（中が正）と、縁に沿った長さ（先のとがりが 0、前の縁は負、横は正）"""
    x, y, z = P.T
    q = P[:, :2] - TIP
    front = q @ np.array([-FRONT[1], FRONT[0]])
    front = np.where(z > .012, np.minimum(front, x + .010), 9)
    # 横から後ろへ: 高さを、後ろへ行くほど上げる
    way = np.clip(.100 - z, 0, .2)
    low = np.interp(way, [0, .03, .06, .09, .12, .16], [.524, .531, .552, .580, .600, .612]) + np.where(z < 0, np.clip(.100 - x, 0, .1) * .9, 0)
    side = (y - low) * .93
    return np.minimum(front, side), np.where(front < side, q @ FRONT, way), front < side


def clip(P, N, F, g):
    """g > 0 の側だけを残し、縁の線（点の番号の輪）も返す"""
    s = g[F] > 0
    n = s.sum(1)
    e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
    e = np.unique(np.sort(e[s[:, [0, 1, 2]].T.ravel() != s[:, [1, 2, 0]].T.ravel()], 1), axis=0)
    t = (g[e[:, 0]] / (g[e[:, 0]] - g[e[:, 1]]))[:, None]
    P2 = np.concatenate([P, P[e[:, 0]] * (1 - t) + P[e[:, 1]] * t])
    N2 = np.concatenate([N, unit(N[e[:, 0]] * (1 - t) + N[e[:, 1]] * t)])
    at = {tuple(k): i + len(P) for i, k in enumerate(e.tolist())}
    key = lambda i, j: np.array([at[(a, b) if a < b else (b, a)] for a, b in zip(i.tolist(), j.tolist())], int)
    out, rim = [F[n == 3]], []
    for want in (1, 2):
        f, q = F[n == want], s[n == want]
        if not len(f):
            continue
        k = np.argmax(q if want == 1 else ~q, 1)
        r = np.arange(len(f))
        a, b, c = f[r, k], f[r, (k + 1) % 3], f[r, (k + 2) % 3]
        ab, ac = key(a, b), key(a, c)
        out += [np.c_[a, ab, ac]] if want == 1 else [np.c_[ab, b, c], np.c_[ab, c, ac]]
        rim.append(np.c_[ab, ac] if want == 1 else np.c_[ac, ab])
    F2 = np.concatenate(out)
    k, inv = np.unique(F2, return_inverse=True)
    back = np.full(len(P2), -1)
    back[k] = np.arange(len(k))
    return P2[k], N2[k], inv.reshape(-1, 3), back[np.concatenate(rim)]


def hem(P, N, F, rim, inward, thick=.0035, tuck=.016):
    """縁を内側へ折り返して、布の厚みを見せる。inward: 縁の点から布の奥へ向かう向き（点ごと）"""
    k = np.unique(rim)
    back = np.full(len(P), -1)
    back[k] = np.arange(len(k))
    n, d = N[k], unit(inward[k])
    rows = [P[k] - n * thick * .15 - d * thick * .35, P[k] - n * thick * .85 - d * thick * .35, P[k] - n * thick + d * thick * .3, P[k] - n * thick * 1.1 + d * tuck]
    norm = [unit(n - d), unit(-n - d), unit(-n - .3 * d), -n]
    at, m = len(P), len(k)
    a, b = back[rim[:, 0]], back[rim[:, 1]]
    f = []
    lo = (rim[:, 0], rim[:, 1])
    for i in range(len(rows)):
        hi = at + i * m + a, at + i * m + b
        f += [np.c_[lo[1], lo[0], hi[0]], np.c_[lo[1], hi[0], hi[1]]]
        lo = hi
    return np.concatenate([P, *rows]), np.concatenate([N, *norm]), np.concatenate([F, *f])


def even(V, F, h, known, stiff, floor, pull):
    """分かっている高さはだいたい守り、無い所はなめらかにつなぐ"""
    e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0)
    n = len(V)
    A = sp.coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (n, n)).tocsr()
    L = sp.diags(np.asarray(A.sum(1)).ravel()) - A
    w = known * 1. + pull * ~known + 1e-6
    return spsolve((sp.diags(w) + stiff * L + stiff * 2 * (L @ L)).tocsc(), w * np.where(known, h, floor))


def normals(P, F):
    f = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    return unit(np.stack([np.bincount(F.ravel(), np.repeat(f[:, k], 3), len(P)) for k in range(3)], 1))


def sub(V, F, m):
    f = F[m[F].all(1)]
    k, inv = np.unique(f, return_inverse=True)
    return k, inv.reshape(-1, 3)


def along(P, side):
    """袖の軸に沿った長さ（肩 0 → ひじ）と、軸からの距離"""
    a, b = (x * [side, 1, 1] for x in SLEEVE)
    u = (b - a) / np.linalg.norm(b - a)
    q = P - a
    t = q @ u
    return t, np.linalg.norm(q - t[:, None] * u, axis=1), u


def bodice(body, raw, arm_end):
    """胴と両袖。body: (点, 面, 法線)。raw: 元の上着の (点, 面)。arm_end: 袖の長さ（左, 右）"""
    V, F, N = body
    x, y, z = V.T
    ts = {s: along(V, s) for s in (1, -1)}
    arm = {s: (ts[s][0] > -.01) & (ts[s][1] < .045) & (x * s > .075) & (y > .53) for s in (1, -1)}
    region = (y > .455) & (y < .705) & ((abs(x) < .115) | arm[1] | arm[-1]) & ~((abs(x) > .12) & ~arm[1] & ~arm[-1])
    for s in (1, -1):
        region &= ~(arm[s] & (ts[s][0] > max(arm_end) + .02))
    # ひじから先と手は入れない
    region &= abs(x) < .175
    k, f = sub(V, F, region)
    P, n = V[k], N[k]
    h, kn = fill.shell(P, f, n, np.ones(len(P), bool), raw, .009, stiff=.02, reach=.045)
    good = kn & (h < .034) & (h > .001)
    # 左の胴は肩かけに隠れているので、右を写す
    mirror = cKDTree(P * [-1, 1, 1]).query(P)
    left = (P[:, 0] > -.012) & ~arm[1][k] & (P[:, 1] < .67)
    h2 = np.where(left, h[mirror[1]], h)
    kn2 = np.where(left, good[mirror[1]], good)
    # わきの下は体に近く
    t = along(P, 1)[0]
    pit = np.hypot(abs(P[:, 0]) - .088, P[:, 1] - .610) < .022
    kn2 &= ~pit
    h3 = even(P, f, np.clip(h2, .003, .030), kn2, .6, .008, .05)
    for _ in range(3):
        # 腰は帯の下に収める
        lim = np.where(pit, .007, np.interp(P[:, 1], [.548, .575], [.0040, .034]))
        h3 = np.minimum(h3, lim)
        h3 = even(P, f, h3, np.ones(len(P), bool), .8, 0, 0)
    h3 = np.maximum(np.minimum(h3, np.interp(P[:, 1], [.548, .575], [.0040, .034])), .0035)
    Q = P + n * h3[:, None]
    # 肩かけの高さ（上着の面から）。袖の側では上着の中へ消える
    on = good & (P[:, 0] > .0) & ((t < .02) | (P[:, 0] < .078)) & (cape_edge(P + n * np.clip(h, 0, .03)[:, None])[0] > -.002)
    hc = even(P, f, np.clip(h, .004, .036), on, 1.5, 0, 1e-4)
    hc = np.maximum(hc - h3, .0035)
    ta = np.where(P[:, 0] > .078, t, -1)
    hc = hc * (1 - np.clip((ta + .005) / .035, 0, 1)) - .003 * np.clip((ta - .015) / .02, 0, 1)
    return Q, normals(Q, f), f, P, hc


def panel(c, foot, head, y1, low, centre, stiff, step=(1.5, .0028)):
    """裾の 1 枚。c: 元の点、foot・head: 下の縁と上での向きの範囲（度）、low(az): 下の縁の高さ"""
    az = np.degrees(np.arctan2(c[:, 0], c[:, 2] - centre))
    mid = sum(foot) / 2
    half = (foot[1] - foot[0]) / 2
    grow = (head[1] - head[0]) / 2 / half
    wide = lambda y: 1 + (grow - 1) * np.clip((y - .350) / .110, 0, 1)
    d = ((az - mid + 180) % 360 - 180) / wide(c[:, 1])
    m = (abs(d) < half + .5) & (c[:, 1] < y1 + .004)
    q, d = c[m], d[m]
    A = np.linspace(-half, half, int(round(2 * half / step[0])) + 1)
    nv = int(round((y1 - low(np.array([mid]))[0]) / step[1])) + 1
    v = np.linspace(0, 1, nv)
    bottom = low(A + mid)
    # 格子の目ごとの半径
    i = np.clip(np.round((d + half) / (2 * half) * (len(A) - 1)).astype(int), 0, len(A) - 1)
    b = np.interp(d, A, bottom)
    j = np.round((q[:, 1] - b) / (y1 - b) * (nv - 1)).astype(int)
    ok = (j >= 0) & (j < nv)
    r = np.hypot(q[:, 0], q[:, 2] - centre)
    G = np.full((nv, len(A)), -1.)
    np.maximum.at(G, (j[ok], i[ok]), r[ok])
    known = G > 0
    n = G.size
    I = np.arange(n).reshape(G.shape)
    D = []
    for a_, b_, c_ in ((I[:, :-2], I[:, 1:-1], I[:, 2:]), (I[:-2], I[1:-1], I[2:])):
        w = a_.size
        D.append(sp.coo_matrix((np.r_[np.ones(w), -2 * np.ones(w), np.ones(w)], (np.tile(np.arange(w), 3), np.r_[a_.ravel(), b_.ravel(), c_.ravel()])), (w, n)))
    D = sp.vstack(D).tocsr()
    w = known.ravel() * 1.
    # 帯の垂れに隠れて途切れた所は、内側の面を拾っている。まわりより引っこんだ点は使わない
    for k in range(4):
        R = spsolve((sp.diags(w + 1e-9) + (stiff if k == 3 else 20.) * (D.T @ D)).tocsc(), w * np.where(known, G, 0).ravel()).reshape(G.shape)
        if k < 3:
            bad = ndimage.binary_dilation(known & (G < R - (.004, .003, .0022)[k]), iterations=2)
            w = (known & ~bad).ravel() * 1.
            known = known & ~bad
    Y = bottom[None] + v[:, None] * (y1 - bottom[None])
    a = np.radians(A[None] * wide(Y) + mid)
    R = R - .008 * np.clip((Y - .502) / .012, 0, 1)            # 上は帯の下へ
    P = np.stack([np.sin(a) * R, Y, np.cos(a) * R + centre], -1)
    q = np.stack([I[:-1, :-1], I[:-1, 1:], I[1:, 1:], I[1:, :-1]], -1).reshape(-1, 4)
    F = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
    P = P.reshape(-1, 3)
    N = normals(P, F)
    # 左右と下の縁
    line = np.r_[I[::-1, 0], I[0, 1:], I[1:, -1]]
    rim = np.c_[line[1:], line[:-1]]
    t = np.stack([np.cos(a), 0 * a, -np.sin(a)], -1)
    side = np.zeros(G.shape + (3,))
    side[:, 0] += t[:, 0]
    side[:, -1] -= t[:, -1]
    side[0] += [0, 1, 0]
    inward = side.reshape(-1, 3)
    return P, N, F, rim, inward, known


def lighter(P, N, F, target):
    p, n, _, f = thin.reduce(P, F, np.zeros((len(F), 3, 2)), N, target)
    return p, n, f


def scarf_edge(P):
    """マフラーの背中の三角: 縁までの距離（中が正）"""
    tip, left, right = np.array([-.050, .580]), np.array([.104, .680]), np.array([-.108, .690])
    d = []
    for a, b in ((tip, left), (right, tip)):
        u = (b - a) / np.linalg.norm(b - a)
        d.append((P[:, :2] - a) @ np.array([-u[1], u[0]]))
    # とがりを少し丸める
    k = 120.
    return -np.log(np.exp(-k * d[0]) + np.exp(-k * d[1])) / k


def kerchief(P, N, F, lift):
    """上着の上にかかる、マフラーの背中側。首の近くは巻いた布の下まで持ち上げる"""
    up = np.clip((P[:, 1] - .655) / .040, 0, 1)
    h = lift + .0065 + .013 * up * up * (3 - 2 * up)
    # 肩の上で前へ来るにつれて上着の中へ沈め、元の巻きの下に消す
    s = np.clip((P[:, 2] + .040) / .040, 0, 1) * np.clip((abs(P[:, 0]) - .062) / .014, 0, 1)
    h = even(P, F, h, np.ones(len(P), bool), 1.5, 0, 0)
    s = s * s * (3 - 2 * s)
    h = h * (1 - s) + (lift - .0025) * s
    Q = P + N * h[:, None]
    e = scarf_edge(Q)
    Q, n, f, rim = clip(Q, normals(Q, F), F, np.minimum(np.clip(e, -1, .05), .012 - Q[:, 2]))
    e = scarf_edge(Q)
    rim = rim[(abs(e) < 2e-3)[rim].all(1)]
    d = np.stack([scarf_edge(Q + np.eye(3)[i] * 1e-3) - e for i in range(3)], 1)
    return hem(Q, n, f, rim, d, .0035, .010)


# マフラーの巻きの断面: (首の中心からの距離, 高さ)。真横と真後ろ
ROLL_SIDE = [(.040, .721), (.047, .735), (.055, .7435), (.065, .7465), (.075, .743), (.0800, .734), (.0785, .7250), (.092, .7165), (.1055, .707), (.1135, .697), (.1100, .688), (.098, .684)]
ROLL_BACK = [(.040, .721), (.047, .735), (.055, .7435), (.065, .7465), (.075, .743), (.0800, .734), (.0785, .7250), (.088, .7165), (.0955, .706), (.0965, .692), (.092, .679), (.080, .673)]


def roll(n=61, m=34):
    """首の後ろを通る、巻いた布。両端は元の巻きの中へ少し沈める"""
    from scipy.interpolate import make_interp_spline
    t = np.linspace(0, 1, len(ROLL_SIDE))
    u = np.linspace(0, 1, m)
    a, b = (make_interp_spline(t, np.array(q), 3)(u) for q in (ROLL_SIDE, ROLL_BACK))
    th = np.radians(np.linspace(-91, 91, n))[:, None]
    k = np.cos(th) ** 2
    q = a[None] * (1 - k)[..., None] + b[None] * k[..., None]
    r, y = q[..., 0], q[..., 1]
    sink = .0022 * np.clip((abs(th) - np.radians(66)) / np.radians(20), 0, 1)
    # 前の端は、下の縁を持ち上げて元の巻きの縁につなぐ
    y = y + .0095 * np.clip((abs(th) - np.radians(62)) / np.radians(27), 0, 1) ** 1.5 * np.clip((u[None] - .72) / .28, 0, 1)
    # ゆるいしわ
    r = r + .0012 * np.sin(5 * th + 9 * u[None]) * np.sin(np.pi * u[None]) - sink * np.where(u[None] > .3, 1, -1)
    P = np.stack([np.sin(th) * r, y - sink, .014 - .82 * np.cos(th) * r], -1).reshape(-1, 3)
    I = np.arange(n * m).reshape(n, m)
    f = np.stack([I[:-1, :-1], I[1:, :-1], I[1:, 1:], I[:-1, 1:]], -1).reshape(-1, 4)
    F = np.concatenate([f[:, [0, 1, 2]], f[:, [0, 2, 3]]])
    N = normals(P, F)
    if (N * (P - [0, .70, .014])).sum() < 0:
        F, N = F[:, ::-1], -N
    return P, N, F


def ends(c, n, side):
    """元の袖の長さ"""
    t, r, _ = along(c, side)
    m = (c[:, 0] * side > .09) & (t > .05) & (t < .115) & (r < .085)
    return float(np.percentile(t[m], 97))


# 胸の留め具の断面: (軸からの距離, 高さ)。元の面を、軸を合わせてから半径ごとに読んだ値
BROOCH_MID, BROOCH_AXIS = np.array([.0017, .6298, .1185]), unit(np.array([[0., .094, 1.]]))[0]
BROOCH_LINE = [(0, .0033), (.004, .0029), (.008, .0021), (.0115, .0008), (.0140, -.0002), (.0152, -.0015), (.0162, -.0025), (.0180, -.0020), (.0200, -.0024), (.0215, -.0035),
               (.0245, -.0046), (.0275, -.0060), (.0300, -.0076), (.0312, -.0074), (.0320, -.0050), (.0335, -.0045), (.0355, -.0053), (.0378, -.0072), (.0398, -.0098), (.0410, -.0130), (.0414, -.0180), (.0414, -.0420)]
STUDS = 8, .0265, .0030


def brooch(n=96):
    """丸い留め具を、断面を回して作る。びょうは半球を足す"""
    a = np.linspace(0, 2 * np.pi, n, endpoint=False)
    u = unit(np.cross([[0, 1, 0]], BROOCH_AXIS))[0]
    v = np.cross(BROOCH_AXIS, u)
    ring = np.cos(a)[:, None] * u + np.sin(a)[:, None] * v

    def lathe(line, mid):
        L = np.array(line)
        P = (mid + L[1:, 0, None, None] * ring[None] + L[1:, 1, None, None] * BROOCH_AXIS).reshape(-1, 3)
        P = np.concatenate([[mid + L[0, 1] * BROOCH_AXIS], P])
        I = 1 + np.arange(len(P) - 1).reshape(-1, n)
        J = np.roll(I, -1, 1)
        F = [np.c_[np.zeros(n, int), I[0], J[0]]]
        for i in range(len(I) - 1):
            F += [np.c_[I[i], I[i + 1], J[i + 1]], np.c_[I[i], J[i + 1], J[i]]]
        F = np.concatenate(F)
        return P, normals(P, F), F
    out = [lathe(BROOCH_LINE, BROOCH_MID)]
    k, r, h = STUDS
    for i in range(k):
        t = 2 * np.pi * (i + .5) / k
        e = np.radians([0, 25, 50, 75, 90])
        dome = [(np.sin(x) * h, np.cos(x) * h * .75) for x in e] + [(h, -.003)]
        P, N, F = lathe(dome, BROOCH_MID + r * (np.cos(t) * u + np.sin(t) * v) - .0056 * BROOCH_AXIS)
        keep = np.r_[0, 1 + (np.arange(len(dome) - 1)[:, None] * n + np.arange(0, n, 8)).ravel()]     # 小さいので粗く
        m = n // 8
        I = 1 + np.arange((len(dome) - 1) * m).reshape(-1, m)
        J = np.roll(I, -1, 1)
        f = [np.c_[np.zeros(m, int), I[0], J[0]]]
        for j in range(len(I) - 1):
            f += [np.c_[I[j], I[j + 1], J[j + 1]], np.c_[I[j], J[j + 1], J[j]]]
        out.append((P[keep], N[keep], np.concatenate(f)))
    at = np.cumsum([0] + [len(o[0]) for o in out])
    return np.concatenate([o[0] for o in out]), np.concatenate([o[1] for o in out]), np.concatenate([o[2] + i for o, i in zip(out, at)])


def plug(near, mid=(-.036, .651), r=.021):
    """マフラーの先の、結び目をはがした跡の穴をふさぐ布。near: まわりのマフラーの前の面の点"""
    a = np.linspace(0, 2 * np.pi, 33)[:-1]
    q = np.concatenate([[mid], *[np.array(mid) + k / 6 * r * np.stack([np.cos(a), np.sin(a)], 1) for k in range(1, 7)]])
    d, i = cKDTree(near[:, :2]).query(q, 24)
    w = np.exp(-(d / np.maximum(d[:, 8:9], .003)) ** 2) + 1e-9
    z = (near[i, 2] * w).sum(1) / w.sum(1) - .0012
    P = np.c_[q, z]
    m = len(a)
    I = 1 + np.arange(6 * m).reshape(6, m)
    J = np.roll(I, -1, 1)
    F = [np.c_[np.zeros(m, int), I[0], J[0]]]
    for j in range(5):
        F += [np.c_[I[j], I[j + 1], J[j + 1]], np.c_[I[j], J[j + 1], J[j]]]
    F = np.concatenate(F)
    # 縁は奥へ沈める
    P[1 + 5 * m:, 2] -= .006
    return P, normals(P, F), F


def lining(n=64, m=6):
    """首とマフラーの間をふさぐ、内側の布"""
    a = np.linspace(0, 2 * np.pi, n, endpoint=False)[:, None]
    u = np.linspace(0, 1, m)[None]
    front = .5 + .5 * np.cos(a)
    r = .034 + (.064 - .034) * u
    y = (.712 - .020 * front) - .008 * front * u
    P = np.stack([np.sin(a) * r, y, .014 + (.82 + .14 * front) * np.cos(a) * r], -1).reshape(-1, 3)
    I = np.arange(n * m).reshape(n, m)
    J = np.roll(I, -1, 0)
    F = np.concatenate([np.stack([I[:, :-1], J[:, 1:], J[:, :-1]], -1).reshape(-1, 3), np.stack([I[:, :-1], I[:, 1:], J[:, 1:]], -1).reshape(-1, 3)])
    N = normals(P, F)
    if N[:, 1].mean() < 0:
        F, N = F[:, ::-1], -N
    return P, N, F


def top(body, raw, c, n, col, belt, hem_low, red_front):
    """上着のすべて。raw: 元の上着の (点, 面)、c, n, col: その面ごとの中心・向き・色、belt: 帯の点、hem_low(度): 裾の下の縁、red_front: マフラーの前の面の点。
    返り値は [(点, 法線, 面, 染める素材の名前か None)]。cape は肩かけの緑、scarf はマフラーの面"""
    from .dress import BROOCH
    Q, F = raw
    hub = np.hypot(c[:, 0] - BROOCH[0], c[:, 1] - BROOCH[1])
    metal = (hub < BROOCH[2] + .008) & (c[:, 2] > .078)
    end = {s: ends(c, n, s) for s in (1, -1)}
    P, N, f, B, hc = bodice(body, (Q, F[~metal]), (end[1], end[-1]))
    out = []
    # 袖・えり・すそで切る
    P0, N0, f0 = P, N, f
    limb = (B[:, 0] > .078) & (along(P, 1)[0] > -.012)          # 左の袖
    c0 = cKDTree(P)
    for s in (1, -1):
        t, r, u = along(P, s)
        g = np.where((P[:, 0] * s > .10) & (r < .09), end[s] - t, 9)
        P, N, f, rim = clip(P, N, f, g)
        P, N, f = hem(P, N, f, rim, np.tile(-u, (len(P), 1)))
    P, N, f, _ = clip(P, N, f, np.where(abs(P[:, 0]) < .07, .690 - P[:, 1], 9))
    P, N, f, _ = clip(P, N, f, np.where(abs(P[:, 0]) < .115, P[:, 1] - .474, 9))
    # 肩かけの下は、動いたときにすき間から見えても目立たないよう、同じ緑
    m = (limb[c0.query(P)[1]] | ((cape_edge(P)[0] > .008) & (P[:, 0] > .03)))[f].sum(1) > 1
    out += [(P, N, f[m], 'green'), (P, N, f[~m], 'canvas')]
    # 肩かけ
    t = along(P0, 1)[0]
    P1 = P0 + N0 * hc[:, None]
    e, _, _ = cape_edge(P1)
    P1, N1, f1, rim = clip(P1, normals(P1, f0), f0, np.where(P1[:, 0] > -.02, np.minimum(np.minimum(e, np.where(B[:, 0] > .078, .045 - t, 9)), np.where(P1[:, 0] < .062, .690 - P1[:, 1], 9)), -1))
    e, _, front = cape_edge(P1)
    free = abs(e) < 1e-4
    rim = rim[free[rim].all(1)]
    # 縁の線の内向き = 縁までの距離が増える向き
    d = np.stack([(cape_edge(P1 + np.eye(3)[i] * 1e-3)[0] - e) for i in range(3)], 1)
    out.append((*hem(P1, N1, f1, rim, d, .003, .008), 'cape'))
    # マフラーの背中側
    e, _, _ = cape_edge(P0 + N0 * hc[:, None])
    lift = np.where(P0[:, 0] > -.02, np.maximum(hc, 0) * np.clip(e / .012 + 1, 0, 1), 0)
    out.append((*kerchief(P0, N0, f0, lift), 'scarf'))
    out.append((*roll(), 'scarf'))
    out.append((*lining(), 'scarf'))
    out.append((*plug(red_front), 'scarf'))
    # 裾 4 枚
    far = cKDTree(belt).query(c)[0] > .010
    o = np.stack([c[:, 0], 0 * c[:, 1], c[:, 2] - .025], 1)
    use = c[far & ((n * unit(o)).sum(1) > .15) & (c[:, 1] < .506)]
    for a, b, a1, b1, st in ((-66, 66, -79, 79, .05), (114, 246, 109, 251, .05), (84, 108, 80, 111, .02), (-108, -84, -111, -80, .02)):
        P, N, f, rim, d, _ = panel(use, (a, b), (a1, b1), .520, hem_low, .025, st)
        out.append((*lighter(*hem(P, N, f, rim, d, .003, .010), 4200 if b - a > 90 else 1500), 'canvas'))
    out.append((*brooch(), 'gold'))
    return out
