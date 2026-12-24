"""軽くした面の各点を、元の細かい面に投影して、色・粗さ・細かい凹凸を写し取る。"""
import numba as nb
import numpy as np
from scipy.spatial import cKDTree


def tangents(P, N, uv, F):
    """点ごとの接線（xyz と、従法線の向き ±1）。画像の縦は下向き（glTF）"""
    a, b, c = (P[F[:, k]] for k in range(3))
    ua, ub, uc = (uv[F[:, k]] for k in range(3))
    e1, e2, d1, d2 = b - a, c - a, ub - ua, uc - ua
    r = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    s = np.sign(r)
    t = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) * s[:, None]
    area = np.linalg.norm(np.cross(e1, e2), axis=1)
    t *= (area / np.maximum(np.linalg.norm(t, axis=1), 1e-20))[:, None]
    T = np.stack([np.bincount(F.ravel(), np.repeat(t[:, k], 3), len(P)) for k in range(3)], 1)
    # 画像の向き: 縦が下向きなので、従法線 = cross(N, T) * w は、画像の上向き
    w = np.where(np.bincount(F.ravel(), np.repeat(-s * area, 3), len(P)) >= 0, 1., -1.)
    T -= (T * N).sum(1)[:, None] * N
    L = np.linalg.norm(T, axis=1)
    bad = L < 1e-12
    alt = np.cross(N, np.where(abs(N[:, 1:2]) < .9, [[0, 1., 0]], [[1., 0, 0]]))
    T = np.where(bad[:, None], alt, T)
    return np.c_[T / np.linalg.norm(T, axis=1)[:, None], w]


@nb.njit(parallel=True, cache=True)
def closest(P, N, V, F, FN, cand):
    """候補の三角形の中で、いちばん近く、同じ側を向いたもの。返り値は 面・重心座標・距離"""
    n = len(P)
    face = np.empty(n, np.int64)
    bary = np.empty((n, 2))
    dist = np.empty(n)
    for i in nb.prange(n):
        best = 1e9
        for f in cand[i]:
            dot = N[i, 0] * FN[f, 0] + N[i, 1] * FN[f, 1] + N[i, 2] * FN[f, 2]
            a, b, c = V[F[f, 0]], V[F[f, 1]], V[F[f, 2]]
            ab, ac, ap = b - a, c - a, P[i] - a
            d00, d01, d11 = (ab * ab).sum(), (ab * ac).sum(), (ac * ac).sum()
            d20, d21 = (ap * ab).sum(), (ap * ac).sum()
            den = d00 * d11 - d01 * d01
            if den < 1e-24:
                continue
            v = (d11 * d20 - d01 * d21) / den
            w = (d00 * d21 - d01 * d20) / den
            v, w = max(v, 0.), max(w, 0.)
            if v + w > 1:
                s = v + w
                v, w = v / s, w / s
            q = ap - ab * v - ac * w
            d = np.sqrt((q * q).sum())
            score = d + (.004 if dot < .2 else 0.)
            if score < best:
                best = score
                face[i], bary[i, 0], bary[i, 1], dist[i] = f, v, w, d
    return face, bary, dist


def bilinear(im, uv):
    h, w = im.shape[:2]
    x, y = np.clip(uv[:, 0] * w - .5, 0, w - 1.001), np.clip(uv[:, 1] * h - .5, 0, h - 1.001)
    i, j = x.astype(int), y.astype(int)
    a, b = (x - i)[:, None], (y - j)[:, None]
    g = lambda q, p: im[q, p].astype(np.float32)
    return (g(j, i) * (1 - a) + g(j, i + 1) * a) * (1 - b) + (g(j + 1, i) * (1 - a) + g(j + 1, i + 1) * a) * b


class Source:
    """元の細かい面。P, N, uv, F はつながる前（模様の継ぎ目で点が分かれたまま）の配列"""

    def __init__(self, P, N, uv, F, colour, rm, normal):
        self.P, self.N, self.uv, self.F = P, N, uv, F
        self.T = tangents(P, N, uv, F)
        x = P[F]
        self.c = x.mean(1)
        n = np.cross(x[:, 1] - x[:, 0], x[:, 2] - x[:, 0])
        self.fn = n / np.maximum(np.linalg.norm(n, axis=1), 1e-20)[:, None]
        self.colour, self.rm, self.normal, self.bank = colour, rm, normal, None
        self.tree = cKDTree(np.c_[self.c, self.fn * .003])

    def sample(self, P, N):
        """返り値: 色 0〜1、粗さと金属、細かい凹凸を足した法線、距離、写した元の面"""
        cand = self.tree.query(np.c_[P, N * .003], 6, workers=-1)[1]
        f, b, d = closest(P, N, self.P, self.F, self.fn, cand)
        w = np.c_[1 - b.sum(1), b]
        t = self.F[f]
        mix = lambda a: np.einsum('nk,nkc->nc', w, a[t])
        uv = mix(self.uv)
        n, tan = mix(self.N), mix(self.T[:, :3])
        n /= np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]
        tan -= (tan * n).sum(1)[:, None] * n
        tan /= np.maximum(np.linalg.norm(tan, axis=1), 1e-12)[:, None]
        bit = np.cross(n, tan) * self.T[t[:, 0], 3:]
        m = bilinear(self.normal, uv) / 127.5 - 1
        out = tan * m[:, :1] + bit * m[:, 1:2] + n * np.maximum(m[:, 2:], .05)
        out /= np.linalg.norm(out, axis=1)[:, None]
        self.seen = None if self.bank is None else bilinear(self.bank, uv) / 255      # 素材の割合の画像も同じ所から読む
        return bilinear(self.colour, uv) / 255, bilinear(self.rm, uv)[:, 1:3] / 255, out, d, f
