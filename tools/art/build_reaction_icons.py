#!/usr/bin/env python3
"""吹き出しの顔（古代の仮面）を描いて assets/art/reactions/ へ書き出す。

リールの絵柄に合わせ、1 色の判子のような色むらと、抜いた目・口、葉の飾りにする。
要 numpy pillow scipy。実行後に Godot の --import。
"""
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

OUT = Path(__file__).resolve().parents[2] / "assets/art/reactions"
SIZE = 256
BIG = SIZE * 4

RED, GOLD, AMBER, GREEN = (168, 44, 30), (192, 116, 14), (198, 88, 16), (58, 108, 44)
BLUE, TEAL, STONE, PURPLE = (42, 66, 138), (16, 108, 102), (92, 80, 66), (98, 66, 122)

# 小さく出しても表情が読めるよう、余白を詰めて大きくする倍率
ZOOM = {"smile": 1.10, "flat": 1.20, "aside": 1.20, "glance": 1.10, "gasp": 1.10, "sad": 1.12, "pain": 1.08, "fight": 1.03}


class Stamp:
    """中心が (0, 0)、端が ±1 の版。add で盛り、cut で抜く。"""

    def __init__(self):
        self.img = Image.new("L", (BIG, BIG), 0)
        self.d = ImageDraw.Draw(self.img)

    def _p(self, pts):
        return [((x + 1) * BIG / 2, (y + 1) * BIG / 2) for x, y in pts]

    def poly(self, pts, v=255):
        self.d.polygon(self._p(pts), fill=v)

    def oval(self, x, y, rx, ry, v=255):
        self.poly([(x + rx * math.cos(t / 40 * math.pi), y + ry * math.sin(t / 40 * math.pi)) for t in range(80)], v)

    def line(self, pts, w, v=0):
        """両端の丸い線。"""
        for a, b in zip(pts, pts[1:]):
            dx, dy = b[0] - a[0], b[1] - a[1]
            n = math.hypot(dx, dy) or 1
            ox, oy = -dy / n * w / 2, dx / n * w / 2
            self.poly([(a[0] + ox, a[1] + oy), (b[0] + ox, b[1] + oy), (b[0] - ox, b[1] - oy), (a[0] - ox, a[1] - oy)], v)
        for x, y in pts:
            self.oval(x, y, w / 2, w / 2, v)

    def arc(self, x, y, rx, ry, a, b, w, v=0):
        self.line([(x + rx * math.cos(math.radians(a + (b - a) * i / 24)), y + ry * math.sin(math.radians(a + (b - a) * i / 24))) for i in range(25)], w, v)

    def leaf(self, x, y, deg, length, wide, v=255):
        """(x, y) が付け根で、deg の向きへ伸びる葉。"""
        c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        side = [(t / 16, math.sin(math.pi * (t / 16) ** 0.8) * wide / 2) for t in range(17)]
        self.poly([(x + c * u * length - s * h, y + s * u * length + c * h) for u, h in side + [(u, -h) for u, h in reversed(side)]], v)

    def drop(self, x, y, r, v=255):
        self.oval(x, y, r, r, v)
        self.poly([(x - r * .92, y - r * .4), (x, y - r * 2.1), (x + r * .92, y - r * .4)], v)


def mask(s, w=.66, top=-.62, chin=.80, square=2.4):
    """仮面の輪郭。上は広く、あごへ細くなる。"""
    pts = []
    for i in range(120):
        a = i / 120 * 2 * math.pi
        c, n = math.cos(a), math.sin(a)
        r = (abs(c) ** square + abs(n) ** square) ** (-1 / square)
        y = n * r
        pts.append((c * r * w * (1 - .24 * max(y, 0) ** 1.5), y * (chin if y > 0 else -top)))
    s.poly(pts)


def rays(s, n, inner, outer, wide):
    """太陽の光。長短を交互に並べる。"""
    for i in range(n):
        a = -90 + 360 * i / n
        r = math.radians(a)
        s.leaf(math.cos(r) * inner, math.sin(r) * inner, a, (outer - inner) * (1 if i % 2 == 0 else .74), wide)


def leaves(s, angles, start=.70, length=.27, wide=.15):
    for a in angles:
        for d in (a, 180 - a):
            r = math.radians(d)
            s.leaf(math.cos(r) * start, math.sin(r) * start, d, length, wide)


def brow(s):
    """額の菱形。どの仮面にも付く、同じ文明のしるし。"""
    s.poly([(0, -.52), (.075, -.40), (0, -.28), (-.075, -.40)], 0)


def smile():
    s = Stamp()
    mask(s)
    leaves(s, (-62, -34, 40))
    brow(s)
    for k in (-1, 1):
        s.arc(.31 * k, -.02, .15, .15, 200, 340, .085)
    s.arc(0, .14, .30, .30, 25, 155, .095)
    return s, GREEN


def joy():
    s = Stamp()
    rays(s, 12, .74, 1.0, .24)
    s.oval(0, 0, .80, .80)
    for k in (-1, 1):
        s.line([(.55 * k, -.06), (.35 * k, -.30), (.15 * k, -.06)], .115)
    s.poly([(.47 * math.cos(t / 30 * math.pi), .14 + .44 * math.sin(t / 30 * math.pi)) for t in range(31)], 0)
    return s, GOLD


def star():
    s = Stamp()
    rays(s, 16, .74, 1.0, .22)
    s.oval(0, 0, .82, .82)
    for k in (-1, 1):
        pts = []
        for i in range(8):
            a, r = math.radians(i * 45 - 90), .34 if i % 2 == 0 else .135
            pts.append((.38 * k + math.cos(a) * r, -.16 + math.sin(a) * r))
        s.poly(pts, 0)
    s.poly([(.44 * math.cos(t / 30 * math.pi), .24 + .40 * math.sin(t / 30 * math.pi)) for t in range(31)], 0)
    return s, RED


def flat():
    s = Stamp()
    mask(s, .74, -.70, .80, 5)
    brow(s)
    for k in (-1, 1):   # 上の平らな半目
        s.poly([(.33 * k + .19 * math.cos(t / 20 * math.pi), -.08 + .19 * math.sin(t / 20 * math.pi)) for t in range(21)], 0)
        s.oval(.33 * k, -.05, .075, .085, 255)
    s.line([(-.24, .42), (.24, .42)], .09)
    return s, STONE


def sad():
    s = Stamp()
    mask(s)
    leaves(s, (28, 52), .68)
    brow(s)
    for k in (-1, 1):
        s.line([(.48 * k, -.10), (.17 * k, -.25)], .075)
        s.oval(.30 * k, .05, .10, .12, 0)
    s.arc(0, .60, .24, .20, 205, 335, .09)
    s.drop(.36, .40, .085, 0)
    return s, BLUE


def worry():
    s = Stamp()
    mask(s)
    leaves(s, (-24, 40), .69)
    s.line([(-.16, -.64), (-.06, -.46), (-.15, -.36), (-.04, -.24)], .05)   # 額のひび
    for k in (-1, 1):
        s.line([(.48 * k, -.10), (.19 * k, -.23)], .07)
        s.oval(.30 * k, .06, .11, .13, 0)
        s.oval(.30 * k, .08, .045, .055, 255)
    s.line([(-.30, .47), (-.15, .36), (0, .47), (.15, .36), (.30, .47)], .085)
    s.oval(.70, -.56, .22, .22, 0)
    s.poly([(.46, -.62), (.70, -1.0), (.94, -.62)], 0)
    s.drop(.70, -.56, .15)
    return s, TEAL


def pain():
    s = Stamp()
    mask(s)
    leaves(s, (-52, -20, 16), .74, .25, .13)
    s.line([(.12, -.64), (.02, -.48), (.12, -.38), (.02, -.24)], .055)
    for k in (-1, 1):
        s.line([(.47 * k, -.20), (.17 * k, -.02), (.47 * k, .14)], .09)
    s.line([(-.30, .50), (-.15, .37), (0, .50), (.15, .37), (.30, .50)], .09)
    return s, RED


def fight():
    s = Stamp()
    for a, n in ((-90, .40), (-116, .36), (-64, .36), (-142, .32), (-38, .32)):   # 炎の冠
        r = math.radians(a)
        s.leaf(math.cos(r) * .58, math.sin(r) * .52 + .04, a, n, .24)
    mask(s, .66, -.54, .82)
    for k in (-1, 1):   # つり上がった目
        s.poly([(.12 * k, .06), (.52 * k, -.22), (.50 * k, .06), (.30 * k, .14)], 0)
    s.poly([(0, -.36), (.065, -.25), (0, -.14), (-.065, -.25)], 0)
    s.arc(0, .28, .25, .18, 20, 160, .09)
    return s, AMBER


def aside():
    """目をそらして、口をすぼめる。言いたいことを飲みこんだ顔。"""
    s = Stamp()
    mask(s, .74, -.70, .80, 5)
    brow(s)
    for k in (-1, 1):
        s.poly([(.33 * k + .20 * math.cos(t / 20 * math.pi), -.08 + .20 * math.sin(t / 20 * math.pi)) for t in range(21)], 0)
        s.oval(.33 * k - .135, -.04, .085, .10, 255)
    s.line([(-.26, .44), (-.08, .36)], .09)
    return s, STONE


def glance():
    """片まゆを上げて、横目で気にする。"""
    s = Stamp()
    mask(s)
    leaves(s, (-34, 40), .69)
    s.line([(-.47, -.30), (-.18, -.26)], .075)
    s.arc(.31, -.28, .18, .16, 200, 340, .075)
    for k in (-1, 1):
        s.oval(.31 * k, -.02, .16, .13, 0)
        s.oval(.31 * k + .10, -.03, .075, .10, 255)
    s.line([(-.06, .40), (.20, .34)], .085)
    return s, TEAL


def gasp():
    """目を見開き、口を結んで息をのむ。"""
    s = Stamp()
    mask(s)
    leaves(s, (-60, -30, 40))
    brow(s)
    for k in (-1, 1):
        s.oval(.31 * k, .0, .20, .21, 0)
        s.oval(.31 * k, .0, .065, .075, 255)
    s.oval(0, .46, .085, .075, 0)
    return s, PURPLE


def shock():
    """目も口も丸く開ける。"""
    s = Stamp()
    mask(s, .68, -.66, .88)
    leaves(s, (-60, -38, -14), .74, .24)
    for k in (-1, 1):
        s.line([(.44 * k, -.40), (.20 * k, -.47)], .07)
        s.oval(.30 * k, -.12, .17, .18, 0)
        s.oval(.30 * k, -.12, .05, .055, 255)
    s.oval(0, .42, .19, .25, 0)
    return s, PURPLE


def save(name, stamp, color, seed):
    rng = np.random.default_rng(seed)

    def noise(sig):
        n = gaussian_filter(rng.standard_normal((SIZE, SIZE)), sig)
        return n / n.std()

    if name in ZOOM:
        cut = int(BIG * (1 - 1 / ZOOM[name]) / 2)
        stamp.img = stamp.img.crop((cut, cut, BIG - cut, BIG - cut))
    a = np.asarray(stamp.img.resize((SIZE, SIZE), Image.LANCZOS), np.float32) / 255
    edge = gaussian_filter(a, 1.6) + noise(2.2) * .035   # 版の縁のかすかな揺れ
    a = np.clip((edge - .5) * 3.2 + .5, 0, 1)
    tone = 1 + noise(9) * .045 + noise(1.6) * .035        # 刷りむら
    rgb = np.clip(np.array(color, np.float32) * tone[..., None], 0, 255)
    Image.fromarray(np.dstack([rgb, a * 255]).astype(np.uint8), "RGBA").save(OUT / f"{name}.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for i, f in enumerate((smile, joy, star, flat, sad, worry, pain, fight, aside, glance, gasp, shock)):
        save(f.__name__, *f(), i)
