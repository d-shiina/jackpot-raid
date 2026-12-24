"""正解の形がなくても測れる評価。候補の選択と、改善の採否に使う。"""
import numpy as np

from .arrays import bilinear, masked_blur
from . import detail


def agreement(views, depth):
    """正面・背面で見える点が側面の図でも見えるとき、2 枚の色が同じかどうか。形が正しいほど差が小さく、重なる面積が広い。"""
    from .analyze import PAD, RES
    F = {k: masked_blur(detail.lab(views.color[k]), views.mask[k], 2) for k in views.color}
    rows = []
    for k in ("front", "back"):
        zi, xi = np.nonzero(views.mask[k])
        zi, xi = zi[::7], xi[::7]
        x, z, y = (xi + .5) / RES + views.lo[0], (zi + .5) / RES - PAD, depth[k][zi, xi]
        for s in ("left", "right"):
            u, w = views.grid(s, y, z)
            vis = np.abs(bilinear(depth[s], u, w) - x) < .05
            if vis.sum() > 50:
                d = np.linalg.norm(F[k][zi, xi] - bilinear(F[s], u, w), axis=1)[vis]
                rows.append((d.mean(), vis.mean()))
    if not rows:
        return dict(color=1.0, overlap=0.0)
    t = np.array(rows)
    return dict(color=round(float((t[:, 0] * t[:, 1]).sum() / t[:, 1].sum()), 4), overlap=round(float(t[:, 1].mean()), 3))


def reproject(views, depth, hits):
    """できた形を 4 方向から見て、その点へ絵を貼ったときの色が、元の絵とどれだけ違うか。

    hits[図] = (行, 列, 位置, 法線)。二重の目や、隣の部位の絵のはみ出しは、ここで差になって出る。
    """
    from . import texture
    out = {}
    for k, (zi, hi, p, n) in hits.items():
        w, seen = texture.weights(views, depth, p, n)
        c = texture.sample(views, views.color, w, p)
        d = np.linalg.norm(detail.lab(np.clip(c, 0, 1)) - detail.lab(views.color[k][zi, hi]), axis=1)
        d = np.where(seen > .5, d, .5)
        out[k] = round(float(np.minimum(d, .5).mean()), 4)
    out["mean"] = round(float(np.mean(list(out.values()))), 4)
    return out
