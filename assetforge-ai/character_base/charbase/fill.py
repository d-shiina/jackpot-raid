"""荷物やマフラーに隠れていて元のモデルに無い布の面を、まわりの布からなめらかに張って足す。

縦の軸からの距離を (向き, 高さ) の表にして、分かっている所はそのまま、無い所は曲がりが小さくなるように決める。
"""
import numpy as np
import scipy.sparse as sp
from scipy import ndimage
from scipy.sparse.linalg import spsolve


class Wrap:
    def __init__(self, z0, y0, y1, na=240, step=.0025):
        self.z0, self.y0, self.y1, self.na = z0, y0, y1, na
        self.ny = int(round((y1 - y0) / step)) + 1
        self.az = np.arange(na) / na * 2 * np.pi - np.pi
        self.y = np.linspace(y0, y1, self.ny)

    def cell(self, P):
        i = np.round((np.arctan2(P[:, 0], P[:, 2] - self.z0) + np.pi) / (2 * np.pi) * self.na).astype(int) % self.na
        j = np.round((P[:, 1] - self.y0) / (self.y1 - self.y0) * (self.ny - 1)).astype(int)
        return i, j, np.hypot(P[:, 0], P[:, 2] - self.z0)

    def solve(self, P, stiff=.02, floor=None, floor_pull=.002):
        """P: 布の外側の面の点。floor: 分からない所が寄っていく (向き, 高さ) の表。known も返す"""
        i, j, r = self.cell(P)
        ok = (j >= 0) & (j < self.ny)
        top = np.full((self.ny, self.na), -1.)
        np.maximum.at(top, (j[ok], i[ok]), r[ok])
        known = top > 0
        n = self.na * self.ny
        I = np.arange(n).reshape(self.ny, self.na)
        D = []
        for a, b, c in ((np.roll(I, 1, 1), I, np.roll(I, -1, 1)), (I[:-2], I[1:-1], I[2:])):
            m = a.size
            D.append(sp.coo_matrix((np.r_[np.ones(m), -2 * np.ones(m), np.ones(m)], (np.tile(np.arange(m), 3), np.r_[a.ravel(), b.ravel(), c.ravel()])), (m, n)))
        D = sp.vstack(D).tocsr()
        w = known.ravel() * 1.
        v = np.where(known, top, 0).ravel() * w
        if floor is not None:
            w = w + floor_pull * ~known.ravel()
            v = v + floor_pull * (~known * floor).ravel()
        r = spsolve((sp.diags(w + 1e-9) + stiff * (D.T @ D)).tocsc(), v).reshape(self.ny, self.na)
        return r, known

    def points(self, r):
        A, Y = np.meshgrid(self.az, self.y)
        return np.stack([np.sin(A) * r, Y, np.cos(A) * r + self.z0], -1)

    def patch(self, r, known, want, overlap=3, tuck=.0012):
        """want の所で布が無い部分だけの面。縁は元の布の下へ少しもぐらせて、すき間を見せない"""
        hole = want & ~known
        hole = ndimage.binary_opening(np.pad(hole, ((0, 0), (4, 4)), 'wrap'), np.ones((2, 2)))[:, 4:-4]
        pad = np.pad(hole, ((0, 0), (8, 8)), 'wrap')
        use = ndimage.binary_dilation(pad, iterations=overlap)[:, 8:-8]
        inside = np.minimum(ndimage.distance_transform_edt(pad)[:, 8:-8], 3) / 3
        P = self.points(r - tuck * (1 - inside))
        q = self.points(r)
        gx = np.roll(q, -1, 1) - np.roll(q, 1, 1)
        gy = np.gradient(q, axis=0)
        N = np.cross(gx, gy)
        N /= np.maximum(np.linalg.norm(N, axis=-1), 1e-12)[..., None]
        I = np.arange(r.size).reshape(r.shape)
        J = np.roll(I, -1, 1)
        q = np.stack([I[:-1], J[:-1], J[1:], I[1:]], -1).reshape(-1, 4)
        q = q[use.ravel()[q].all(1)]
        F = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
        k, inv = np.unique(F, return_inverse=True)
        return P.reshape(-1, 3)[k], N.reshape(-1, 3)[k], inv.reshape(-1, 3)


def ring_fill(known):
    """まわりを布に囲まれた穴"""
    p = np.pad(known, ((0, 0), (known.shape[1] // 2,) * 2), 'wrap')
    k = known.shape[1] // 2
    return ndimage.binary_fill_holes(ndimage.binary_closing(p, iterations=2) | p)[:, k:-k]


def shell(V, F, N, region, cloth, floor=.012, stiff=.3, pull=.004, reach=.075):
    """体の面を、着ている布の高さまでふくらませた面。cloth: 布の (点, 面)。
    返り値は 高さ（体の点ごと）と、布がそこにあったか"""
    import bpy  # noqa: F401  mathutils を使えるようにする
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    P, T = cloth
    used, inv = np.unique(T, return_inverse=True)
    tree = BVHTree.FromPolygons(P[used].tolist(), inv.reshape(-1, 3).tolist())
    h = np.full(len(V), np.nan)
    for i in np.nonzero(region)[0]:
        o, d = Vector(V[i]), Vector(N[i])
        at = -.004
        for _ in range(6):
            hit, n, _, dist = tree.ray_cast(o + d * at, d, reach - at)
            if hit is None:
                break
            at += dist + 1e-4
            if n.dot(d) > .25:
                h[i] = at
                break
    known = np.isfinite(h)
    e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0)
    e = e[region[e].all(1)]
    n = len(V)
    A = sp.coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (n, n)).tocsr()
    L = sp.diags(np.asarray(A.sum(1)).ravel()) - A
    w = known * 1. + pull * (region & ~known) + 1e-6
    v = np.where(known, h, floor)
    return spsolve((sp.diags(w) + stiff * L).tocsc(), w * v), known


def patch(V, F, N, h, known, region, overlap=2, tuck=.0015, top=9.):
    """布が無い所だけを、縁を少し沈めて切り出す"""
    hole = region & ~known
    # 点々と抜けただけの穴は数えない
    for _ in range(2):
        few = np.bincount(F.ravel(), np.repeat(hole[F].sum(1) - 1, 3) * hole[F].ravel(), len(V)) / np.maximum(np.bincount(F.ravel(), minlength=len(V)), 1)
        hole &= few > .8
    near = hole.copy()
    ring = np.where(hole, 0, 99)
    for k in range(1, overlap + 1):
        near[F[near[F].any(1)].ravel()] = True
        ring = np.where(near & (ring == 99), k, ring)
    near &= region
    drop = tuck * np.minimum(ring, 2)
    f = F[near[F].all(1)]
    k, inv = np.unique(f, return_inverse=True)
    P = V[k] + N[k] * (h - drop)[k, None]
    P[:, 1] = np.minimum(P[:, 1], top)
    return P, N[k], inv.reshape(-1, 3)
