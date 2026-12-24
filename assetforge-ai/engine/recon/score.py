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
