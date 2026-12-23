"""面と点を扱う小さな道具と、髪の流れ・溝・毛筋の計算。"""
import copy

import numpy as np
import scipy.sparse as sp
from scipy.spatial import cKDTree

WHORL = np.array([.028, .965, .0])


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=1), 1e-12)[:, None]


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def weld(P):
    return np.unique(np.round(P, 6), axis=0, return_inverse=True)[1].ravel()


def true_normals(P, F, w):
    f = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    n = np.stack([np.bincount(w[F].ravel(), np.repeat(f[:, a], 3), w.max() + 1) for a in range(3)], 1)
    return unit(n)[w]


def near(P, n, r):
    """半径 r の中の、同じ側を向いた点どうしの組"""
    t = cKDTree(P)
    d = t.sparse_distance_matrix(t, r * 2, output_type='coo_matrix')
    d = sp.coo_matrix((np.r_[d.data, np.zeros(len(P))], (np.r_[d.row, np.arange(len(P))], np.r_[d.col, np.arange(len(P))])), d.shape)
    ok = (n[d.row] * n[d.col]).sum(1) > 0
    return d.row[ok], d.col[ok], np.exp(-(d.data[ok] / r) ** 2)


def mix(i, j, w, x):
    s = np.bincount(i, w, len(x))
    return np.stack([np.bincount(i, w * x[j, k], len(x)) for k in range(x.shape[1])], 1) / s[:, None]


def relief(P, n, r):
    """まわりの平均の位置からの出っ張り。溝 0・平ら .5・峰 1"""
    i, j, w = near(P, n, r)
    h = ((P - mix(i, j, w, P)) * n).sum(1)
    return np.clip(.5 + h / (r * .40), 0, 1)


def strands(P, n):
    """毛の流れ: まわりで法線がいちばん変わらない向き。つむじから外へ向ける"""
    i, j, w = near(P, n, .007)
    d = n[j] - n[i]
    C = np.zeros((len(P), 3, 3))
    for a in range(3):
        for b in range(3):
            C[:, a, b] = np.bincount(i, w * d[:, a] * d[:, b], len(P))
    C += n[:, :, None] * n[:, None] * (np.trace(C, axis1=1, axis2=2)[:, None, None] + 1e-6) * 10
    t = np.linalg.eigh(C)[1][:, :, 0]
    out = P - WHORL + [0, -.03, 0]
    out = unit(out - (out * n).sum(1)[:, None] * n)
    t *= np.where((t * out).sum(1) < 0, -1, 1)[:, None]
    t = unit(t + out * .35)
    for _ in range(3):
        t = mix(i, j, w, t)
        t = unit(t - (t * n).sum(1)[:, None] * n)
    return t


def streaks(P, n, t):
    """流れに沿って長くのびた、細い濃淡"""
    x = np.random.default_rng(4).normal(size=(len(P), 1))
    i, j, _ = near(P, n, .007)
    d = P[j] - P[i]
    along = (d * t[i]).sum(1)
    across = (d ** 2).sum(1) - along ** 2
    w = np.exp(-(along / .012) ** 2 - np.maximum(across, 0) / .0014 ** 2)
    for _ in range(4):
        x = mix(i, j, w, x)
    x = x[:, 0] - mix(*near(P, n, .010), x)[:, 0]
    return np.clip(.5 + x / x.std() * .18, 0, 1)


class Part:
    def __init__(self, g, prim):
        self.a = {k: g.get(v) for k, v in prim['attributes'].items()}
        self.F = g.get(prim['indices']).astype(int).reshape(-1, 3)

    def take(self, faces):
        q = copy.copy(self)
        used, inv = np.unique(self.F[faces], return_inverse=True)
        q.a, q.F = {k: v[used] for k, v in self.a.items()}, inv.reshape(-1, 3)
        return q

    def join(self, o):
        q = copy.copy(self)
        q.F = np.concatenate([self.F, o.F + len(self.a['POSITION'])])
        q.a = {k: np.concatenate([self.a[k], o.a[k]]) for k in self.a}
        return q

    def write(self, g, material):
        kinds = {1: 'SCALAR', 2: 'VEC2', 3: 'VEC3', 4: 'VEC4'}
        at = {}
        for k, v in self.a.items():
            v = v if v.dtype == np.uint8 else v.astype(np.float32)
            at[k] = g.add(v, kinds[v.shape[1]])
        kind = np.uint16 if len(self.a['POSITION']) < 65536 else np.uint32
        return dict(attributes=at, indices=g.add(self.F.ravel().astype(kind), 'SCALAR', 34963), material=material)
