"""正解の形と比べる採点。9 方向（4 面・斜め 4 方向・真上）から光線を飛ばし、輪郭・奥行き・面の向きを比べる。"""
import math

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

VIEWS = dict(front=(0, 0), left=(90, 0), back=(180, 0), right=(270, 0), d1=(45, 20), d2=(135, 20), d3=(225, 20), d4=(315, 20), top=(0, 89))


def cast(v, f, n=150):
    tree = BVHTree.FromPolygons(v.tolist(), f.tolist())
    out = {}
    s = (np.arange(n) + .5) / n * 2.5 - 1.25
    c = np.array([0, 0, 1.0])
    for name, (az, el) in VIEWS.items():
        a, e = math.radians(az), math.radians(el)
        d = np.array([math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)])
        r = np.array([math.cos(a), math.sin(a), 0])
        u = np.cross(d, r)
        depth, nor = np.full((n, n), np.nan, np.float32), np.zeros((n, n, 3), np.float32)
        di = Vector(-d)
        for i, b in enumerate(s):
            o = c + d * 4 + u * b
            for j, q in enumerate(s):
                loc, nn, _, t = tree.ray_cast(Vector(o + r * q), di)
                if loc is not None:
                    depth[i, j] = t
                    # 面の裏表がそろっていない正解データもあるので、手前に向ける
                    nor[i, j] = nn if nn.dot(di) < 0 else -nn
        out[name] = depth, nor
    return out


def compare(got, want):
    """axis: 図のある 4 方向、oblique: 図のない斜めと真上。奥行きの差は高さ 2 に対する %。"""
    rows = {}
    for k in VIEWS:
        (da, na), (db, nb) = got[k], want[k]
        a, b = np.isfinite(da), np.isfinite(db)
        both = a & b
        err = np.abs(da - db)[both] if both.any() else np.array([2.0])
        ang = np.degrees(np.arccos(np.clip((na * nb).sum(2)[both], -1, 1))) if both.any() else np.array([90.0])
        rows[k] = (float(both.sum() / max(1, (a | b).sum())), float(np.minimum(err, .5).mean() / 2 * 100), float(ang.mean()))
    def mean(keys):
        m = np.mean([rows[k] for k in keys], 0)
        return dict(iou=round(float(m[0]), 4), depth=round(float(m[1]), 2), normal=round(float(m[2]), 1))
    return dict(axis=mean(["front", "left", "back", "right"]), oblique=mean(["d1", "d2", "d3", "d4", "top"]),
                views={k: [round(x, 3) for x in r] for k, r in rows.items()})


def look(views, v, f, nor, every=4):
    """元の絵の画素から光線を飛ばし、できた形の見える点を返す。{図: (行, 列, 位置, 法線)}。nor は頂点の法線。"""
    from .analyze import PAD, RES
    tree = BVHTree.FromPolygons(v.tolist(), f.tolist())
    out = {}
    for k, (dx, dy) in dict(front=(0, 1), back=(0, -1), left=(-1, 0), right=(1, 0)).items():
        zi, hi = np.nonzero(views.mask[k][::every, ::every])
        zi, hi = zi * every, hi * every
        lo = views.lo[0] if dy else views.lo[1]
        h, z = (hi + .5) / RES + lo, (zi + .5) / RES - PAD
        rows = []
        for i in range(len(zi)):
            o = Vector((h[i], -4 * dy, z[i])) if dy else Vector((-4 * dx, h[i], z[i]))
            loc, _n, fi, _t = tree.ray_cast(o, Vector((dx, dy, 0)))
            if loc is not None:
                rows.append((i, *loc, *nor[f[fi]].mean(0)))
        a = np.array(rows, np.float32).reshape(-1, 7)
        i = a[:, 0].astype(int)
        n = a[:, 4:7] / np.maximum(np.linalg.norm(a[:, 4:7], axis=1, keepdims=True), 1e-9)
        out[k] = zi[i], hi[i], a[:, 1:4], n
    return out


def visible(views, tree, depth, every=2):
    """できた形を 4 方向から見た、実際の奥行き。形がない所は depth のまま。"""
    from .analyze import PAD, RES
    from .arrays import bilinear
    out = {}
    for k, (dx, dy) in dict(front=(0, 1), back=(0, -1), left=(-1, 0), right=(1, 0)).items():
        H, W = views.mask[k].shape
        lo = views.lo[0] if dy else views.lo[1]
        zi, hi = np.arange(0, H, every), np.arange(0, W, every)
        d = np.full((len(zi), len(hi)), np.nan, np.float32)
        way = Vector((dx, dy, 0))
        for i, z in enumerate(zi):
            for j, h in enumerate(hi):
                if views.mask[k][z, h]:
                    a, b = (h + .5) / RES + lo, (z + .5) / RES - PAD
                    p = tree.ray_cast(Vector((a, -4 * dy, b)) if dy else Vector((-4 * dx, a, b)), way)[0]
                    if p is not None:
                        d[i, j] = p[1] if dy else p[0]
        small = depth[k][::every, ::every]
        d = np.where(np.isfinite(d), d, small)
        v, u = np.meshgrid(np.arange(H) / every, np.arange(W) / every, indexing="ij")
        out[k] = bilinear(d, u, v).astype(np.float32)
    return out
