"""少年の顔の画像（2048×1024）に、目・まゆ・口・頬の赤みを描く。

形は、承認済みの絵を顔の画像の座標へ写し、その上からなぞった点。画面の左の目だけを決め、右は折り返す。
"""
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.interpolate import CubicSpline, splev, splprep

MIRROR = 1007   # 折り返しの中心の x
FINE = 3
O = np.array([0, 0])

EYE = [(470, 520), (476, 553), (490, 582), (517, 611), (547, 637), (580, 656), (607, 664), (630, 668), (672, 670), (714, 666), (743, 648), (770, 625), (789, 593), (798, 553), (802, 520), (792, 490), (760, 462), (700, 436), (600, 426), (520, 440), (484, 474)]
LASH_TOP = [(406, 455), (443, 446), (470, 430), (500, 414), (533, 405), (590, 401), (657, 407), (707, 419), (750, 437), (790, 465), (815, 498), (828, 522)]
LASH_LOW = [(828, 522), (803, 497), (777, 477), (740, 458), (690, 444), (603, 436), (557, 441), (523, 448), (500, 460), (485, 480), (477, 507), (474, 537), (486, 579)]
LASH_OUT = [(486, 579), (466, 564), (447, 536), (434, 507), (427, 468), (406, 455)]
SPIKES = [[(450, 422), (478, 418), (512, 408), (505, 424), (466, 433)], [(806, 484), (824, 495), (796, 492)]]
IRIS = (671.5, 526, 109, 151)
PUPIL = (675, 541, 35, 46)
LIGHTS = [(615, 475, 27, 22, .88, 4), (738, 485, 23, 20, .88, 4), (602, 597, 10, 10, .62, 7), (747, 597, 10, 10, .62, 7)]
BROW_TOP = [(434, 274), (470, 264), (515, 259), (560, 262), (620, 280), (690, 307), (760, 336), (820, 364), (860, 387), (877, 407), (881, 425)]
BROW_LOW = [(881, 425), (845, 417), (800, 402), (740, 378), (680, 353), (620, 330), (560, 306), (505, 288), (465, 279), (434, 274)]
FOLDS = [([(552, 385), (605, 378), (660, 384), (720, 397), (780, 423), (832, 464)], 6, .50), ([(700, 398), (760, 422), (815, 462)], 5, .25)]
WHITE, INK, BROW = (.885, .875, .865), (.200, .150, .125), (.325, .235, .180)
# あごの線の持ち上げ: 高さ, 量
JAW = [.730, .738, .746, .756, .768], [.64, .75, .855, .945, 1.]      # 高さ, 横幅の割合
CHIN = [.720, .7375, .7427, .752, .759], [.0030, .0030, .0025, .0012, 0]
# 白目の陰（上端, 下端, 濃さ）、瞳の色（上 0〜下 1）、ふち、ひとみ、下の明るい溜まり
SHADE = (428, 500, .78)
TONES = [(.22, (.225, .155, .115)), (.42, (.36, .225, .125)), (.56, (.56, .36, .13)), (.70, (.76, .54, .19)), (.84, (.87, .68, .33)), (.95, (.82, .60, .25))]
RIM, PUPIL_INK, POOL = (.215, .145, .115), (.175, .13, .11), (96, 66, 28, (.90, .74, .43))
# 絆創膏: まん中の x、横の半分の長さ、当て布の半分の幅。上と下の縁は、まん中からの距離 → 高さ
TAPE_X, TAPE_HALF, PAD_HALF = 1016, 167, 64
TAPE_TOP = [(0, 634), (30, 636), (60, 645), (100, 663), (137, 682), (167, 698)]
TAPE_LOW = [(0, 736), (30, 743), (66, 760), (100, 776), (128, 783), (167, 786)]
TAPE_MOVE = 820, 595   # 絆創膏は縦横を入れかえ、これだけずらして描く


def tape_edges(t):
    """絆創膏の上と下の縁の y。t = -1〜1"""
    x = np.clip(abs(np.asarray(t, float)), 0, 1.3) * TAPE_HALF
    return tuple(CubicSpline(*np.array(e, float).T, bc_type=((1, 0.), 'not-a-knot'))(x) for e in (TAPE_TOP, TAPE_LOW))


def curve(points, n=80):
    p = np.array(points, float)
    t, _ = splprep(p.T, s=0, k=min(3, len(p) - 1))
    return np.stack(splev(np.linspace(0, 1, n), t), 1)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Paint:
    """透明な画像に色を重ねる。rgb は透明度を掛けた色、a は透明度"""

    def __init__(self, look, h=1024, w=2048):
        self.look = look
        self.h, self.w = h, w
        self.rgb, self.a = np.zeros((h, w, 3), np.float32), np.zeros((h, w), np.float32)
        self.y, self.x = np.mgrid[0:self.h, 0:self.w].astype(np.float32) + .5

    def area(self, points, flip, soft=.8):
        p = (np.asarray(points) + self.look.O).astype(float)
        if flip:
            p[:, 0] = 2 * self.look.MIRROR - p[:, 0]
        im = Image.new('L', (self.w * FINE, self.h * FINE))
        ImageDraw.Draw(im).polygon([tuple(q) for q in p * FINE], fill=255)
        a = np.asarray(im.resize((self.w, self.h), Image.BOX), np.float32) / 255
        return ndimage.gaussian_filter(a, soft)

    def oval(self, cx, cy, rx, ry, flip, soft=1.6, power=2.):
        """中から外へ 0→1 の距離と、その内側のマスク"""
        x = 2 * self.look.MIRROR - (cx + self.look.O[0]) if flip else cx + self.look.O[0]
        d = (abs((self.x - x) / rx) ** power + abs((self.y - cy - self.look.O[1]) / ry) ** power) ** (1 / power)
        return d, 1 - smooth(1 - soft / rx, 1 + soft / rx, d)

    def over(self, color, a):
        self.a = self.a * (1 - a) + a
        a = a[..., None]
        self.rgb = self.rgb * (1 - a) + np.asarray(color, np.float32) * a

    def eye(self, flip):
        opening = self.area(curve(self.look.EYE + self.look.EYE[:1], 160), flip)
        self.over((.80, .50, .38), np.clip(ndimage.gaussian_filter(opening, 7) * 1.1 - opening, 0, 1) * .40)
        # 白目。上まぶたの下は影になる
        t = smooth(self.look.SHADE[0], self.look.SHADE[1], self.y - self.look.O[1])[..., None]
        white = np.array(self.look.WHITE) * (self.look.SHADE[2] + (1 - self.look.SHADE[2]) * t) * (np.array([.97, .97, 1.]) + t * np.array([.03, .03, 0]))
        self.over(white, opening)
        cx, cy, rx, ry = self.look.IRIS
        d, a = self.oval(*self.look.IRIS, flip, power=2.12)
        v = np.clip((self.y - self.look.O[1] - (cy - ry)) / (2 * ry), 0, 1)
        stops, cols = np.array([k[0] for k in self.look.TONES]), np.array([k[1] for k in self.look.TONES])
        c = np.stack([np.interp(v, stops, cols[:, k]) for k in range(3)], -1)
        rim = smooth(.83, .93, d)[..., None]
        c = c * (1 - rim * .82) + np.array(self.look.RIM) * rim * .82
        self.over(c, a * opening)
        # 下のほうの明るい溜まり
        g, _ = self.oval(cx, cy + self.look.POOL[0], *self.look.POOL[1:3], flip)
        self.over(self.look.POOL[3], (1 - smooth(.2, 1.1, g)) * .6 * a * opening)
        _, a2 = self.oval(*self.look.PUPIL, flip, soft=3)
        self.over(self.look.PUPIL_INK, a2 * opening)
        for x, y, w, h, s, e in getattr(self.look, 'LIGHTS_RIGHT', self.look.LIGHTS) if flip else self.look.LIGHTS:
            _, k = self.oval(x, y, w, h, flip, soft=e)
            self.over((.97, .96, .95), k * s * opening)
        lash = self.area(np.concatenate([curve(self.look.LASH_TOP), curve(self.look.LASH_LOW), self.look.LASH_OUT]), flip)
        for q in self.look.SPIKES:
            lash = np.maximum(lash, self.area(q, flip))
        self.over(self.look.INK, lash)
        for pts, w, s in self.look.FOLDS:
            p = curve(pts)
            n = np.gradient(p, axis=0)
            n = np.stack([-n[:, 1], n[:, 0]], 1) / np.linalg.norm(n, axis=1)[:, None]
            k = np.sin(np.linspace(0, np.pi, len(p)))[:, None] * w / 2 + .3
            self.over((.52, .32, .23), self.area(np.concatenate([p + n * k, (p - n * k)[::-1]]), flip, 1.6) * s)
        b = self.area(np.concatenate([curve(self.look.BROW_TOP), curve(self.look.BROW_LOW)]), flip, 1.6)
        self.over(self.look.BROW, b)


def tape(p):
    """絆創膏の色・当て布・点。形は head.tape が盛り上げる。横の髪に隠れる画像の左上へ、縦にして描く"""
    x, y = p.y + TAPE_MOVE[0], p.x + TAPE_MOVE[1]
    whole = ((x < 1200) & (y < 800)).astype(np.float32)
    top, low = tape_edges((x - TAPE_X) / TAPE_HALF)
    p.over((.870, .690, .510), whole)
    pad = whole * (1 - smooth(PAD_HALF - 4, PAD_HALF + 4, abs(x - TAPE_X))) * (1 - smooth(-26, -12, y - low))
    p.over((.925, .790, .640), pad)
    gx, gy = (x - TAPE_X) / 13, (y - 683) / 13
    dots = np.exp(-(((gx % 1 - .5) * 13) ** 2 + ((gy % 1 - .5) * 13) ** 2) / 6)
    p.over((.82, .64, .48), dots * pad * .22)
    # 下の縁は肌へ巻き込んで暗くなる
    p.over((.74, .49, .32), smooth(-24, 0, y - low) * whole * .55)
    p.over((.80, .60, .42), smooth(TAPE_HALF - 16, TAPE_HALF, abs(x - TAPE_X)) * whole * .35)


def draw():
    """目・まゆ・口だけの層（h, w, 4 の 0〜1）。肌の色と赤みと陰はシェーダーが受け持つ"""
    p = Paint(sys.modules[__name__])
    for flip in (False, True):
        p.eye(flip)
    tape(p)
    # 絆創膏の下にできる影と、鼻先の小さな点
    t = np.linspace(-.90, .90, 120)
    c = np.stack([TAPE_X + t * TAPE_HALF, tape_edges(t)[1]], 1)
    p.over((.70, .44, .30), p.area(np.concatenate([c - [0, 12], (c + [0, 3])[::-1]]) - O, False, 4) * .55)
    p.over((.80, .55, .41), p.area(np.concatenate([c - [0, 20], (c + [0, 22])[::-1]]) - O, False, 13) * .25)
    p.over((.80, .55, .41), (1 - smooth(.0, 1., p.oval(1010, 818, 46, 34, False)[0])) * .35)
    p.over((.76, .48, .34), (1 - smooth(.0, 1., p.oval(1016, 803, 13, 17, False)[0])) * .65)
    # 口。両端がわずかに上がる線。端ほど濃い
    q = curve(np.array([(861, 922), (885, 929), (930, 936), (980, 938), (1050, 938), (1105, 936), (1150, 930), (1180, 922)], float))
    s = np.linspace(-1, 1, len(q))[:, None]
    k = (1.5 + 5.0 * (1 - s ** 4) ** .5) * [0, 1]
    line = np.concatenate([q + k, (q - k)[::-1]]) - O
    p.over((.80, .52, .39), np.clip(p.area(line + [0, 8], False, 9) * 1.6, 0, 1) * .30)
    p.over((.745, .455, .335), p.area(line, False, 2.2) * .95)
    p.over((.60, .34, .24), p.area(line, False, 1.5) * smooth(110, 158, abs(p.x - 1020)) * .7)
    return finish(p)


def finish(p):
    out = np.zeros((p.h, p.w, 4), np.float32) + [.80, .50, .38, 0]
    k = p.a > 1e-3
    out[k, :3] = p.rgb[k] / p.a[k, None]
    out[..., 3] = p.a
    return np.clip(out, 0, 1)
