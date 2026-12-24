"""1 枚の絵から見える面の起伏を求め、横の図の輪郭に合わせて実寸の奥行きへ直す。

起伏の求め方（provider）は差し替えられる。どれも「大きいほど手前」の相対的な値を返す。
inflate は学習モデルを使わない方法で、輪郭の内側をふくらませる。
"""
import numpy as np

from .arrays import blur, edt, masked_blur

# 図ごとの奥行きの軸。(軸, 手前が負の側か)
AXIS = dict(front=("y", True), back=("y", False), left=("x", False), right=("x", True))
SIDE = dict(front=("left", "right"), back=("left", "right"), left=("front", "back"), right=("front", "back"))


def inflate(color, mask):
    """ポアソン方程式で輪郭の内側をふくらませる（粗い格子から順に解く）。"""
    from .arrays import bilinear
    h, w = mask.shape
    sol = None
    for s in (16, 8, 4, 2):
        hh, ww = max(4, h // s), max(4, w // s)
        v, u = np.meshgrid((np.arange(hh) + .5) * h / hh - .5, (np.arange(ww) + .5) * w / ww - .5, indexing="ij")
        m = bilinear(mask.astype(np.float32), u, v) > .5
        if sol is None:
            x = np.zeros((hh, ww), np.float32)
        else:
            ph, pw = sol.shape
            x = bilinear(sol, (u + .5) * pw / w - .5, (v + .5) * ph / h - .5)
        x = np.pad(x * m, 1)
        for _ in range(160):
            x[1:-1, 1:-1] = (x[:-2, 1:-1] + x[2:, 1:-1] + x[1:-1, :-2] + x[1:-1, 2:] + (s / 100) ** 2) / 4 * m
        sol = x[1:-1, 1:-1]
    v, u = np.meshgrid(np.arange(h), np.arange(w), indexing="ij")
    x = bilinear(sol, (u + .5) * sol.shape[1] / w - .5, (v + .5) * sol.shape[0] / h - .5)
    return np.sqrt(np.maximum(x, 0)) * mask


def _smooth1(a, ok, sigma):
    w = blur(ok.astype(np.float32)[:, None], sigma, (0,))[:, 0]
    return blur(np.where(ok, a, 0).astype(np.float32)[:, None], sigma, (0,))[:, 0] / np.maximum(w, 1e-4)


def edges(views, name):
    """この図の手前側の縁。各高さで、横の図の輪郭が示す「一番手前の位置」。"""
    from .analyze import RES
    axis, neg = AXIS[name]
    lo = views.lo[1] if axis == "y" else views.lo[0]
    e = []
    for k in SIDE[name]:
        m = views.mask[k]
        ok = m.any(1)
        i = m.argmax(1) if neg else m.shape[1] - m[:, ::-1].argmax(1)
        e.append(np.where(ok, i / RES + lo, np.nan))
    with np.errstate(all="ignore"):
        return np.nanmean(np.stack(e), 0)


def calibrate(views, name, rel):
    """相対の起伏 rel を実寸の奥行き（世界座標）へ直す。

    各高さで一番手前の点は、必ずこの図から見える。だから、行ごとの rel の最大値と、横の図の
    輪郭の縁が対応する。まず全体の倍率とずれを決め、残りを高さ方向になめらかに直す。
    """
    m = views.mask[name]
    axis, neg = AXIS[name]
    size = views.size[1] if axis == "y" else views.size[0]
    e = edges(views, name)
    s = -1.0 if neg else 1.0
    e = e * s                                       # 大きいほど手前にそろえる
    r = np.where(m, rel, -np.inf)
    k = max(1, m.shape[1] // 200)
    top = np.sort(r, 1)[:, -k]                      # 飛び値をよける
    ok = np.isfinite(top) & np.isfinite(e)
    x, y = top[ok], e[ok]
    # 頑健な直線あてはめ。奥行き全体が箱の 0.25〜1.0 倍になる範囲で
    span = float(np.percentile(rel[m], 98) - np.percentile(rel[m], 2)) + 1e-6
    best = None
    for a in np.geomspace(.2, 1.1, 24) * size / span:
        b = np.median(y - a * x)
        cost = np.minimum(np.abs(y - a * x - b), .15 * size).mean()
        if best is None or cost < best[0]:
            best = (cost, a, b)
    cost, a, b = best
    d = a * rel + b
    c = np.zeros(len(top), np.float32)
    c[ok] = y - (a * x + b)
    c = _smooth1(c, ok, 4)
    return (d + c[:, None]) * s, dict(scale=round(float(a * span / size), 3), residual=round(float(cost / size), 4))
