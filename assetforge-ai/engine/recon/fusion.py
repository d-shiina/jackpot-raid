"""4 方向の奥行きを、信頼度を付けて 1 つの体積にまとめる。

volume.carve（いちばん深く削る図に合わせる）は、1 枚の図の間違いがそのまま欠けになる。ここでは、画素ごとの信頼度と、
面までの本当の距離（光線に沿った差 × 面の傾き）を使って、図どうしの食い違いを場所ごとに裁く。
輪郭（Visual Hull）は、どの方式でも外側の限界として守る。
"""
import numpy as np

from . import volume
from .arrays import bilinear, blur, edt, masked_blur
from .relief import AXIS

METHODS = ("carve", "tsdf", "huber", "veto")


def confidence(views, depth, others=(), spread=.06):
    """図ごとの (信頼度 0..1, 面の傾きの余弦)。

    others は、別の推定方式の奥行き。方式どうしの差が大きい所は、信頼度を下げる。
    """
    from .analyze import RES
    out = {}
    for k, d in depth.items():
        m = views.mask[k]
        s = masked_blur(d, m, 2.5)
        gz, gh = np.gradient(s)
        cos = 1 / np.sqrt(1 + (gz * RES) ** 2 + (gh * RES) ** 2)
        w = np.clip(cos, 0, 1) ** 2                                     # 斜めの面ほどあいまい
        w = w * (.25 + .75 * np.clip(edt(m) / 8, 0, 1))                 # 輪郭のきわは、地の色がにじむ
        jump = np.abs(d - s)                                            # 手前と奥の境目（遮蔽）
        w = w * (1 - .7 * np.clip(jump / .02, 0, 1))
        for o in others:
            w = w * (.3 + .7 * np.exp(-(masked_blur(np.abs(o[k] - d), m, 3) / spread) ** 2))
        out[k] = np.where(m, w, 0).astype(np.float32), np.where(m, cos, 0).astype(np.float32)
    return out


def layers(views, depth, ax, conf):
    """図ごとの (面からの距離: 内側が正, 信頼度) を、体積の形に広げられる [図の横, 奥行き, z] で順に返す。"""
    for k, d in depth.items():
        front = k in ("front", "back")
        h = ax[0] if front else ax[1]
        z, hh = np.meshgrid(ax[2], h, indexing="ij")
        at = views.grid(k, hh, z)
        s = bilinear(d, *at).T.astype(np.float32)
        w, c = (bilinear(q, *at).T.astype(np.float32) for q in conf[k])
        up = (lambda a: a[:, None, :]) if front else (lambda a: a[None, :, :])
        g = (ax[1][None, :, None] if front else ax[0][:, None, None]) - up(s)
        g = g if AXIS[k][1] else -g
        yield k, g.astype(np.float32), up(w), up(np.maximum(c, .15))


def fuse(sf, ss, views, depth, ax, method="veto", others=(), skin=.03, band=.06, delta=.012, sharp=.12, ease=.003, core=None, conf=None):
    """輪郭の中で、4 枚の奥行きを 1 つの場にまとめる。method は METHODS のどれか。"""
    if method == "carve":
        return volume.carve(sf, ss, views, depth, ax, core, ease)
    limit = volume.hull(sf, ss) + ease
    conf = conf or confidence(views, depth, others)
    rows = [(k, g, w, c) for k, g, w, c in layers(views, depth, ax, conf)]
    if core is not None:        # 部品を抜いた体では、横の図に丸い芯より深くは削らせない
        rows = [(k, g if k in ("front", "back") else np.maximum(g, core), w, c) for k, g, w, c in rows]
    if method in ("tsdf", "huber"):
        def average(f=None):
            num, den = np.zeros(limit.shape, np.float32), np.full(limit.shape, 1e-4, np.float32)
            for _, g, w, c in rows:
                t = np.clip(g * c, -band, band)
                q = w * np.where(t > skin, np.exp(-np.maximum(t - skin, 0) / (.4 * skin)), 1)   # 面のずっと奥は、この図からは何も言えない
                if f is not None:
                    q = q * np.minimum(1, delta / np.maximum(np.abs(t - f), 1e-6))
                num += q * t; den += q
            return np.where(den > 2e-3, num / den, band)
        f = average()
        for _ in range(3 if method == "huber" else 0):
            f = average(f)
        return volume.regrow(np.minimum(f, limit).astype(np.float32), sf, ss, ax)
    # veto: ほかの図がもっと確かに「ここに面がある」と言う所では、削る権利を取り上げる
    claim = [w * np.exp(-(np.maximum(np.abs(g * c) - .3 * skin, 0) / (.6 * skin)) ** 2) for _, g, w, c in rows]
    f = limit
    for i, (_, g, w, c) in enumerate(rows):
        s = np.max([np.broadcast_to(claim[j], limit.shape) for j in range(len(rows)) if j != i], 0)
        right = 1 / (1 + np.exp(np.clip((s - w) / sharp * 4, -30, 30)))       # 1 = 削ってよい
        f = np.minimum(f, np.where(g < 0, g * right + (1 - right) * .004, g))
    return volume.regrow(f.astype(np.float32), sf, ss, ax)
