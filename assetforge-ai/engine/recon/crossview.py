"""向き合わない 2 枚（正面と側面など）の対応から、断面の形を求める。

同じ高さの行を、中心→縁→中心とたどると、正面の絵の行・側面の絵の行・背面の絵の行は、断面の同じ曲線を
別の向きから見たものになる。色の並びが一番よく合う対応（動的計画法）が、そのまま断面の曲線になる。
同じ目や模様が正面と側面の両方に写っているとき、1 か所にまとまる。
"""
import numpy as np

from .arrays import bilinear, blur, masked_blur
from . import detail


def _path(cost, gap, prior, mu):
    """cost[z, i, j]: i は中心→縁、j は手前→奥。各行の最小コストと、経路をたどるための記録を返す。"""
    nz, n, m = cost.shape
    D = np.full((nz, n, m), np.inf, np.float32)
    T = np.zeros((nz, n, m), np.int8)
    c = cost + mu * prior
    D[:, 0, 0] = c[:, 0, 0]
    for i in range(n):
        for j in range(m):
            if i == j == 0:
                continue
            best = np.full(nz, np.inf, np.float32); t = np.zeros(nz, np.int8)
            if i and j:
                best = D[:, i - 1, j - 1] + 1.4 * c[:, i, j]
            if i:
                b = D[:, i - 1, j] + gap + .5 * c[:, i, j] * .3 + .5 * mu * prior[:, i, j]
                k = b < best; best = np.where(k, b, best); t[k] = 1
            if j:
                b = D[:, i, j - 1] + gap + .5 * c[:, i, j] * .3 + .5 * mu * prior[:, i, j]
                k = b < best; best = np.where(k, b, best); t[k] = 2
            D[:, i, j] = best; T[:, i, j] = t
    return D, T


def _trace(T, end):
    """縁 (n-1, end) から中心へたどり、i ごとの平均の j を返す。"""
    nz, n, _ = T.shape
    acc, num = np.zeros((nz, n), np.float32), np.zeros((nz, n), np.float32)
    i, j, z = np.full(nz, n - 1), end.copy(), np.arange(nz)
    for _ in range(T.shape[1] + T.shape[2]):
        acc[z, i] += j; num[z, i] += 1
        t = T[z, i, j]
        stop = (i == 0) & (j == 0)
        i = np.where(stop, i, i - (t != 2)); j = np.where(stop, j, j - (t != 1))
        i, j = np.maximum(i, 0), np.maximum(j, 0)
        if stop.all():
            break
    return acc / np.maximum(num, 1)


def sections(views, gap=.16, mu=.5, n=48, nz=220):
    """断面の曲線から、正面と背面の奥行き（世界座標の y）を求める。[z, x] の図を 2 枚返す。"""
    from .analyze import PAD, RES
    W, Dp, H = views.size
    zs = (np.arange(nz) + .5) / nz * H
    feat = {}
    for k in views.color:
        f = detail.lab(views.color[k]) * np.array([.6, 1.6, 1.6], np.float32)
        feat[k] = masked_blur(f, views.mask[k], 1.5)

    def extent(a, b, lo):
        m = views.mask[a] | views.mask[b]
        rows = np.clip(((zs + PAD) * RES - .5).astype(int), 0, m.shape[0] - 1)
        q = m[rows]
        l, r = q.argmax(1).astype(np.float32), (q.shape[1] - q[:, ::-1].argmax(1)).astype(np.float32)
        ok = q.any(1)
        for e in (l, r):
            e[~ok] = np.nan
            e[:] = np.interp(np.arange(nz), np.flatnonzero(ok), e[ok])
        f = lambda e: blur(e[:, None], 1.5, (0,))[:, 0] / RES + lo
        return f(l), f(r)

    x0, x1 = extent("front", "back", views.lo[0])
    y0, y1 = extent("left", "right", views.lo[1])
    xc = blur(((x0 + x1) / 2)[:, None], 10, (0,))[:, 0]
    s = (np.arange(n) + .5) / n
    out = {}
    curves = {}
    for side, xe in (("left", x1), ("right", x0)):
        xs = xc[:, None] + (xe - xc)[:, None] * s[None]             # [z, i]
        m = 2 * n
        t = (np.arange(m) + .5) / m
        ys = y0[:, None] + (y1 - y0)[:, None] * t[None]             # [z, j] 手前→奥
        zz = lambda q: np.repeat(zs[:, None], q.shape[1], 1)
        S = bilinear(feat[side], *views.grid(side, ys, zz(ys)))
        costs = []
        for k in ("front", "back"):
            F = bilinear(feat[k], *views.grid(k, xs, zz(xs)))
            c = np.sqrt(((F[:, :, None] - S[:, None]) ** 2).sum(3))
            c = np.minimum(c, .45)
            costs.append(blur(blur(c, 2.5, (0,)), .8, (1, 2)))
        # 丸い断面からの離れ具合（弱い前提）。中心の手前 y0 から、縁で真ん中へ
        def prior(tt):
            e = np.sqrt(np.clip(1 - s ** 2.4, 0, 1)) ** 1.0
            want = .5 * (1 - e)
            return np.broadcast_to(((tt[None] - want[:, None]) * 2) ** 2, (n, len(tt)))[None].repeat(nz, 0).astype(np.float32)
        A, TA = _path(costs[0], gap, prior(t), mu)
        B, TB = _path(costs[1][:, :, ::-1], gap, prior(t), mu)
        tot = A[:, -1, :] + B[:, -1, ::-1]
        tot = blur(tot, 4, (0,))
        end = tot[:, m // 8:-m // 8].argmin(1) + m // 8
        end = np.rint(blur(end[:, None].astype(np.float32), 3, (0,))[:, 0]).astype(int)
        jf = _trace(TA, end)
        jb = m - 1 - _trace(TB, m - 1 - end)
        y = lambda j: y0[:, None] + (y1 - y0)[:, None] * (j + .5) / m
        curves[side] = xs, y(jf), y(jb)
    for w, k in ((1, "front"), (2, "back")):
        shape = views.mask[k].shape
        X = (np.arange(shape[1]) + .5) / RES + views.lo[0]
        g = np.empty((nz, shape[1]), np.float32)
        for r in range(nz):
            a, b = curves["right"], curves["left"]
            g[r] = np.interp(X, np.concatenate([a[0][r][::-1], b[0][r]]), np.concatenate([a[w][r][::-1], b[w][r]]))
        g = blur(g, 1.5)
        Z = (np.arange(shape[0]) + .5) / RES - PAD
        zi = Z / H * nz - .5
        out[k] = bilinear(g, np.repeat(np.arange(shape[1])[None].astype(np.float32), shape[0], 0), np.repeat(zi[:, None], shape[1], 1))
    return out
