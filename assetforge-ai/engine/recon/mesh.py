"""体積（内側が正の場）から、なめらかな四角形メッシュを作る（Surface Nets）。"""
import numpy as np


def surface_nets(f, origin, step):
    """f>0 が内側。[x, y, z] の並び。(頂点, 四角形) を返す。面の向きは外向き。"""
    f = np.pad(f, 1, constant_values=min(-1e-3, float(f.min())))
    s = f > 0
    nx, ny, nz = f.shape
    c = (nx - 1, ny - 1, nz - 1)
    count = np.zeros(c, np.int8)
    for i in (0, 1):
        for j in (0, 1):
            for k in (0, 1):
                count += s[i:nx - 1 + i, j:ny - 1 + j, k:nz - 1 + k]
    cell = (count > 0) & (count < 8)
    idx = np.full(c, -1, np.int32)
    at = np.argwhere(cell)
    idx[cell] = np.arange(len(at))
    acc, num = np.zeros((len(at), 3), np.float32), np.zeros(len(at), np.float32)
    corner = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
    val = {q: f[at[:, 0] + q[0], at[:, 1] + q[1], at[:, 2] + q[2]] for q in corner}
    for a in corner:
        for ax in range(3):
            if a[ax]:
                continue
            b = list(a); b[ax] = 1; b = tuple(b)
            va, vb = val[a], val[b]
            hit = (va > 0) != (vb > 0)
            t = va[hit] / (va[hit] - vb[hit])
            p = np.tile(np.array(a, np.float32), (hit.sum(), 1))
            p[:, ax] = t
            acc[hit] += p; num[hit] += 1
    v = (at + acc / num[:, None] - 1) * step + np.asarray(origin)
    quads = []
    for ax in range(3):
        o = [d for d in range(3) if d != ax]
        lo, hi = [slice(1, -1)] * 3, [slice(1, -1)] * 3
        lo[ax], hi[ax] = slice(0, -1), slice(1, None)
        a, b = s[tuple(lo)], s[tuple(hi)]
        for out, cross in ((True, a & ~b), (False, ~a & b)):
            p = np.argwhere(cross)
            p[:, o[0]] += 1; p[:, o[1]] += 1
            q = []
            for du, dv in ((1, 1), (0, 1), (0, 0), (1, 0)):
                r = p.copy(); r[:, o[0]] -= du; r[:, o[1]] -= dv
                q.append(idx[r[:, 0], r[:, 1], r[:, 2]])
            q = np.stack(q, 1)
            # x・z 軸は u×v が +軸、y 軸は −軸
            if out == (ax == 1):
                q = q[:, ::-1]
            quads.append(q)
    return v.astype(np.float32), np.concatenate(quads).astype(np.int32)


def adjacency(n, quads):
    e = np.concatenate([quads[:, [i, (i + 1) % 4]] for i in range(4)])
    e = np.unique(np.sort(e, 1), axis=0)
    deg = np.bincount(e.ravel(), minlength=n).astype(np.float32)
    return e, np.maximum(deg, 1)


def smooth(v, e, deg, rounds, lam=.5, mu=-.53):
    """縮みにくい平滑化（Taubin）。v は (n, k)。mu=None なら普通の平均。"""
    n = len(v)
    v = v.astype(np.float32).copy()
    for i in range(rounds):
        for f in ((lam,) if mu is None else (lam, mu)):
            s = np.stack([np.bincount(e[:, 0], v[e[:, 1], k], n) + np.bincount(e[:, 1], v[e[:, 0], k], n) for k in range(v.shape[1])], 1)
            v += f * (s / deg[:, None] - v)
    return v


def normals(v, quads):
    d1, d2 = v[quads[:, 2]] - v[quads[:, 0]], v[quads[:, 3]] - v[quads[:, 1]]
    fn = np.cross(d1, d2)
    n = np.stack([sum(np.bincount(quads[:, i], fn[:, k], len(v)) for i in range(4)) for k in range(3)], 1)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
