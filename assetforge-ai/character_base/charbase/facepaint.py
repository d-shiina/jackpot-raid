"""少年の顔の画像（2048×1024）に、目・まゆ・口・頬の赤みを描く。

形は、承認済みの絵を顔の画像の座標へ写し、その上からなぞった点。画面の左の目だけを決め、右は折り返す。
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.interpolate import splev, splprep

MIRROR = 1004   # 折り返しの中心の x
FINE = 3
O = np.array([250, 150])

EYE = [(188, 425), (203, 368), (245, 322), (310, 297), (400, 288), (480, 306), (522, 345), (541, 395), (537, 442), (515, 495), (468, 533), (385, 549), (300, 543), (237, 507), (203, 465)]
LASH_TOP = [(84, 334), (150, 312), (205, 281), (290, 262), (380, 257), (460, 274), (520, 314), (563, 386)]
LASH_LOW = [(563, 386), (536, 362), (498, 330), (440, 306), (380, 298), (320, 301), (262, 320), (222, 352), (203, 395), (196, 440), (187, 466)]
LASH_OUT = [(187, 466), (158, 432), (136, 392), (120, 352), (84, 334)]
SPIKES = [[(140, 306), (212, 276), (236, 286), (190, 302)], [(108, 352), (150, 330), (150, 372)]]
IRIS = (403, 418, 114, 131)
PUPIL = (404, 410, 38, 53)
LIGHTS = [(345, 343, 27, 28, .95), (474, 348, 22, 26, .92), (318, 473, 11, 11, .55), (471, 470, 12, 11, .55)]
BROW_TOP = [(122, 131), (180, 112), (245, 105), (330, 123), (450, 164), (575, 211), (612, 238), (626, 272)]
BROW_LOW = [(626, 272), (570, 261), (500, 244), (420, 206), (335, 163), (260, 138), (190, 131), (122, 131)]
FOLDS = [([(285, 240), (345, 231), (410, 233), (480, 250), (540, 283), (577, 322)], 5, .55), ([(440, 262), (500, 280), (545, 312)], 4, .30)]
WHITE, INK, BROW = (.88, .865, .86), (.165, .125, .115), (.285, .205, .170)


def curve(points, n=80):
    p = np.array(points, float)
    t, _ = splprep(p.T, s=0, k=min(3, len(p) - 1))
    return np.stack(splev(np.linspace(0, 1, n), t), 1)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Paint:
    """透明な画像に色を重ねる。rgb は透明度を掛けた色、a は透明度"""

    def __init__(self, h=1024, w=2048):
        self.h, self.w = h, w
        self.rgb, self.a = np.zeros((h, w, 3), np.float32), np.zeros((h, w), np.float32)
        self.y, self.x = np.mgrid[0:self.h, 0:self.w].astype(np.float32) + .5

    def area(self, points, flip, soft=.8):
        p = (np.asarray(points) + O).astype(float)
        if flip:
            p[:, 0] = 2 * MIRROR - p[:, 0]
        im = Image.new('L', (self.w * FINE, self.h * FINE))
        ImageDraw.Draw(im).polygon([tuple(q) for q in p * FINE], fill=255)
        a = np.asarray(im.resize((self.w, self.h), Image.BOX), np.float32) / 255
        return ndimage.gaussian_filter(a, soft)

    def oval(self, cx, cy, rx, ry, flip, soft=1.6, power=2.):
        """中から外へ 0→1 の距離と、その内側のマスク"""
        x = 2 * MIRROR - (cx + O[0]) if flip else cx + O[0]
        d = (abs((self.x - x) / rx) ** power + abs((self.y - cy - O[1]) / ry) ** power) ** (1 / power)
        return d, 1 - smooth(1 - soft / rx, 1 + soft / rx, d)

    def over(self, color, a):
        self.a = self.a * (1 - a) + a
        a = a[..., None]
        self.rgb = self.rgb * (1 - a) + np.asarray(color, np.float32) * a

    def eye(self, flip):
        opening = self.area(curve(EYE + EYE[:1], 160), flip)
        self.over((.80, .50, .38), np.clip(ndimage.gaussian_filter(opening, 7) * 1.1 - opening, 0, 1) * .55)
        # 白目。上まぶたの下は影になる
        t = smooth(290, 390, self.y - O[1])[..., None]
        white = np.array(WHITE) * (.76 + .24 * t) * (np.array([.97, .97, 1.]) + t * np.array([.03, .03, 0]))
        self.over(white, opening)
        cx, cy, rx, ry = IRIS
        d, a = self.oval(*IRIS, flip, power=2.25)
        v = np.clip((self.y - O[1] - (cy - ry)) / (2 * ry), 0, 1)
        stops = np.array([.12, .36, .55, .74, .95])
        cols = np.array([(.22, .12, .085), (.37, .20, .09), (.63, .37, .11), (.84, .58, .16), (.93, .73, .30)])
        c = np.stack([np.interp(v, stops, cols[:, k]) for k in range(3)], -1)
        rim = smooth(.80, .97, d)[..., None]
        c = c * (1 - rim * .82) + np.array([.17, .10, .075]) * rim * .82
        self.over(c, a * opening)
        # 下のほうの明るい溜まり
        g, _ = self.oval(cx, cy + 82, 72, 30, flip)
        self.over((.97, .82, .43), (1 - smooth(.2, 1.1, g)) * .55 * a * opening)
        _, a2 = self.oval(*PUPIL, flip, soft=3)
        self.over((.15, .105, .085), a2 * opening)
        for x, y, w, h, s in LIGHTS:
            _, k = self.oval(x, y, w, h, flip, soft=3)
            self.over((.97, .96, .95), k * s * opening)
        lash = self.area(np.concatenate([curve(LASH_TOP), curve(LASH_LOW), LASH_OUT]), flip)
        for q in SPIKES:
            lash = np.maximum(lash, self.area(q, flip))
        self.over(INK, lash)
        for pts, w, s in FOLDS:
            p = curve(pts)
            n = np.gradient(p, axis=0)
            n = np.stack([-n[:, 1], n[:, 0]], 1) / np.linalg.norm(n, axis=1)[:, None]
            k = np.sin(np.linspace(0, np.pi, len(p)))[:, None] * w / 2 + .3
            self.over((.52, .32, .23), self.area(np.concatenate([p + n * k, (p - n * k)[::-1]]), flip, 1.6) * s)
        b = self.area(np.concatenate([curve(BROW_TOP), curve(BROW_LOW)]), flip, 1.6)
        self.over(BROW, b)


def draw(mouth_y=930):
    """目・まゆ・口だけの層（h, w, 4 の 0〜1）。肌の色と赤みと陰はシェーダーが受け持つ"""
    p = Paint()
    for flip in (False, True):
        p.eye(flip)
    # 口。両端がわずかに上がる細い線
    c = np.array([(-168, -14), (-120, -4), (-50, 3), (0, 4), (50, 3), (120, -4), (168, -14)], float) + [MIRROR, mouth_y] - O
    q = curve(c)
    k = (1.6 + 2.6 * np.sin(np.linspace(0, np.pi, len(q))) ** .5)[:, None] * [0, 1]
    line = np.concatenate([q + k, (q - k)[::-1]])
    p.over((.80, .50, .40), np.clip(p.area(line + [0, 9], False, 8) * 1.6, 0, 1) * .35)
    p.over((.62, .35, .27), p.area(line, False, 1.3) * .9)
    out = np.zeros((p.h, p.w, 4), np.float32) + [.80, .50, .38, 0]
    k = p.a > 1e-3
    out[k, :3] = p.rgb[k] / p.a[k, None]
    out[..., 3] = p.a
    return np.clip(out, 0, 1)
