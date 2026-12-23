"""リール帯のテクスチャ。符号付き距離場で描くので、解像度を変えても輪郭がぼけない。"""
import os
from math import cos, pi, sin

import bpy
import numpy as np

from . import poly as P

W = 512


def sdf(poly, X, Y):
    d = np.full(X.shape, 1e9)
    inside = np.zeros(X.shape, bool)
    for (ax, ay), (bx, by) in zip(poly, poly[1:] + poly[:1]):
        ex, ey = bx - ax, by - ay
        wx, wy = X - ax, Y - ay
        t = np.clip((wx * ex + wy * ey) / (ex * ex + ey * ey + 1e-12), 0, 1)
        d = np.minimum(d, (wx - ex * t) ** 2 + (wy - ey * t) ** 2)
        cond = (ay > Y) != (by > Y)
        with np.errstate(divide="ignore", invalid="ignore"):
            inside ^= cond & (X < (bx - ax) * (Y - ay) / (by - ay) + ax)
    d = np.sqrt(d)
    return np.where(inside, -d, d)


def _union(*s):
    return np.minimum.reduce(s)


def shapes(X, Y):
    """名前 → (距離, 上の色, 下の色)。座標は縦 -1〜1。"""
    c = lambda r, x=0, y=0: np.hypot(X - x, Y - y) - r
    poly = lambda pts: sdf(pts, X, Y)
    out = {}
    seven = poly([(-.62, .78), (.66, .78), (.66, .44), (.10, -.80), (-.36, -.80), (.14, .34), (-.30, .34), (-.36, .20), (-.62, .20)])
    out["seven"] = (seven, (1.0, .16, .10), (.55, .0, .03))
    glass = _union(poly([(-.58, .80), (.58, .80), (.58, .60), (.10, .0), (.58, -.60), (.58, -.80), (-.58, -.80), (-.58, -.60), (-.10, 0), (-.58, .60)]))
    out["hourglass"] = (glass, (.25, .80, 1.0), (.02, .22, .62))
    cog = np.maximum(poly(P.gear(10, .84, .20, .55, .72)), -c(.30))
    out["gear"] = (cog, (1.0, .74, .22), (.66, .30, .02))
    moon = np.maximum(c(.80), -c(.68, .38, .16))
    out["moon"] = (moon, (.80, .66, 1.0), (.32, .12, .66))
    out["gem"] = (poly([(-.50, .66), (.50, .66), (.86, .22), (0, -.82), (-.86, .22)]), (.30, 1.0, .62), (.0, .42, .26))
    star = [((.86 if i % 2 == 0 else .36) * sin(pi * i / 5), (.86 if i % 2 == 0 else .36) * cos(pi * i / 5) - .06) for i in range(10)]
    out["star"] = (poly(star[::-1]), (1.0, .95, .45), (.92, .52, .05))
    key = np.maximum(_union(c(.40, 0, .42), poly(P.rect(.20, 1.1, 0, -.28)), poly(P.rect(.40, .17, .24, -.70)), poly(P.rect(.30, .15, .18, -.40))), -c(.19, 0, .42))
    out["key"] = (key, (.93, .95, 1.0), (.38, .42, .54))
    return out


ORDER = ["seven", "gear", "key", "gem", "moon", "star", "hourglass", "gear", "gem", "key", "seven", "moon", "star", "gear", "hourglass", "gem", "key"]


def strip(koma, height, shift, path):
    """1 本ぶんの帯（縦に koma 個）を書き出し、画像を返す。"""
    ch = height // koma
    ys = (np.arange(ch) + .5) / ch * 2 - 1
    xs = ((np.arange(W) + .5) / W * 2 - 1) * 1.68
    X, Y = np.meshgrid(xs * 1.0, ys * 1.0)
    aa = 2.4 / ch
    cover = lambda d: np.clip(.5 - d / aa, 0, 1)[..., None]
    base_y = np.linspace(-1, 1, ch)[:, None, None]
    paper = np.ones((ch, W, 3)) * np.array([.80, .75, .64]) * (1 - .10 * base_y ** 2)
    edge = np.clip((np.abs(X) - 1.48) / .16, 0, 1)[..., None]
    paper = paper * (1 - edge * .55)
    cells = {}
    for name, (d, top, bottom) in shapes(X, Y).items():
        img = paper.copy()
        t = np.clip((Y + .8) / 1.6, 0, 1)[..., None]
        shadow = np.clip(1 - np.roll(np.roll(d, -int(ch * .03), 0), int(ch * .02), 1) / .16, 0, 1)[..., None] * .35
        img = img * (1 - shadow)
        img = img * (1 - cover(d - .085)) + np.array([.055, .03, .04]) * cover(d - .085)
        rim = np.array([.98, .80, .42]) * (.62 + .38 * t)
        img = img * (1 - cover(d - .045)) + rim * cover(d - .045)
        fill = np.array(bottom) * (1 - t) + np.array(top) * t
        shine = np.clip(1 - np.abs(d + .10) / .035, 0, 1)[..., None] * np.clip(Y + .15, 0, 1)[..., None]
        fill = np.clip(fill + shine * .5, 0, 1)
        img = img * (1 - cover(d)) + fill * cover(d)
        cells[name] = np.clip(img, 0, 1)
    full = np.concatenate([cells[ORDER[(i + shift) % len(ORDER)]] for i in range(koma)], 0)
    img = bpy.data.images.new(os.path.basename(path), W, full.shape[0])
    img.pixels.foreach_set(np.dstack([full, np.ones(full.shape[:2])]).astype(np.float32).ravel())
    img.filepath_raw, img.file_format = path, "PNG"
    img.save()
    return img
