"""主人公の目とまゆを、顔の画像（part_hair.py の FACE。2048×1024）へアニメ調に描く。

形は片目ぶんだけ決め、左右対称に置く（瞳のハイライトだけは、どちらも画面の左上に置く）。
座標: 瞳の中心が原点、x は目尻の向き、y は上。1 = 画像の縦 1 画素。横は、顔の丸みで縮むぶん STRETCH 倍して描く。
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

STRETCH = 1.2
FINE = 4   # 輪郭をなめらかにするための倍率
BOX = (300, 360)   # 描く範囲（中心からの横と縦）

FACES = {
    "explorer": {
        "at": (1004, 352, 548),   # 左右の目のまんなかの x、そこから瞳までの距離、瞳の y
        "lid": [(-120, -22), (-104, 34), (-55, 74), (5, 88), (70, 80), (122, 48), (150, 6)],
        "low": [(150, 6), (132, -52), (85, -96), (15, -114), (-55, -104), (-104, -66), (-120, -22)],
        "under": [(150, -34), (160, -4), (194, 44)], "over": [(194, 44), (134, 78), (72, 102), (5, 108), (-60, 92), (-110, 46), (-123, -26)],
        "spikes": [],
        "crease": [(-84, 122), (-10, 146), (76, 138), (140, 108)],
        "iris": (0, -10, 80, 108), "pupil": (0, 4, 33, 50),
        "top": (.20, .075, .03), "bottom": (.98, .70, .22), "glow": (1.0, .87, .48), "rim": (.13, .05, .03),
        "ink": (.10, .055, .045), "line": (.70, .42, .29),
        "brow": [(-190, 134), (-90, 180), (20, 236), (110, 268), (184, 276)], "brow_width": (28, 36, 33, 20, 4), "brow_color": (.15, .085, .055),
    },
    "mage": {
        "at": (1002, 392, 478),
        "lid": [(-132, -30), (-118, 34), (-70, 82), (0, 104), (70, 94), (126, 54), (152, 0)],
        "low": [(152, 0), (134, -58), (85, -100), (10, -118), (-60, -110), (-114, -76), (-132, -30)],
        "under": [(150, -40), (162, -8), (200, 34)], "over": [(200, 34), (146, 78), (78, 118), (0, 126), (-74, 102), (-126, 46), (-135, -34)],
        "spikes": [[(140, 70), (212, 76), (170, 30)], [(98, 100), (172, 116), (146, 66)]],
        "crease": [(-92, 136), (-10, 164), (76, 154), (140, 118)],
        "iris": (0, -8, 97, 114), "pupil": (0, 6, 36, 50),
        "top": (.02, .19, .27), "bottom": (.36, .90, .84), "glow": (.72, 1.0, .93), "rim": (.02, .10, .15),
        "ink": (.13, .075, .085), "line": (.70, .43, .40),
        "brow": [(-172, 196), (-90, 236), (10, 266), (90, 268), (140, 254)], "brow_width": (16, 23, 22, 14, 3), "brow_color": (.47, .43, .62),
    },
}


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def curve(points, n=24):
    """点を通るなめらかな線。"""
    p = np.array(points, float)
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    t = np.linspace(0, 1, n, endpoint=False)[:, None]
    out = [.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3) for a, b, c, d in zip(q, q[1:], q[2:], q[3:])]
    return np.vstack(out + [p[-1:]])


def ribbon(points, widths):
    """太さの変わる線。"""
    c = curve(points)
    w = np.interp(np.linspace(0, 1, len(c)), np.linspace(0, 1, len(widths)), widths)[:, None]
    d = np.gradient(c, axis=0)
    n = np.stack([-d[:, 1], d[:, 0]], 1) / np.linalg.norm(d, axis=1)[:, None]
    return np.vstack([c + n * w / 2, (c - n * w / 2)[::-1]])


class Tile:
    """片目ぶんの画像。side = 1 なら画面の右の目。"""

    def __init__(self, side):
        self.side = side
        self.w, self.h = int(BOX[0] * 2 * STRETCH), BOX[1] * 2
        x = (np.arange(self.w * 2) + .5) / 2 - self.w / 2
        y = self.h / 2 - (np.arange(self.h * 2) + .5) / 2
        self.x, self.y = np.meshgrid(x / STRETCH * side, y)   # 倍の細かさで塗ってから縮める
        self.rgb = np.zeros((self.h * 2, self.w * 2, 3))
        self.a = np.zeros((self.h * 2, self.w * 2))

    def shape(self, points, soft=0.0):
        p = np.asarray(points, float)
        px = np.stack([(p[:, 0] * STRETCH * self.side + self.w / 2) * FINE, (self.h / 2 - p[:, 1]) * FINE], 1)
        im = Image.new("L", (self.w * FINE, self.h * FINE), 0)
        ImageDraw.Draw(im).polygon([tuple(q) for q in px], fill=255)
        m = np.asarray(im.resize((self.w * 2, self.h * 2), Image.BOX), float) / 255
        return ndimage.gaussian_filter(m, soft * 2) if soft else m

    def oval(self, cx, cy, rx, ry, soft=1.2):
        r = np.hypot((self.x - cx) / rx, (self.y - cy) / ry)
        k = soft / min(rx, ry)
        return 1 - smooth(1 - k, 1 + k, r)

    def put(self, mask, color):
        m = mask[..., None]
        self.rgb = self.rgb * (1 - m) + np.asarray(color) * m
        self.a = np.maximum(self.a, mask)

    def done(self):
        def half(v):
            return v.reshape(self.h, 2, self.w, 2, -1).mean((1, 3))
        a = half(self.a)
        return half(self.rgb * self.a[..., None]) / np.maximum(a, 1e-6), a


def eye(c, side):
    t = Tile(side)
    lid = curve(c["lid"])
    hole = t.shape(np.vstack([lid, curve(c["low"])]))
    t.a, t.rgb = hole.copy(), np.ones_like(t.rgb) * (.985, .975, .97)
    # 瞳
    cx, cy, rx, ry = c["iris"]
    inside = t.oval(cx, cy, rx, ry) * hole
    v = ((t.y - cy) / ry + 1) / 2
    k = smooth(.12, .80, v)[..., None]
    t.rgb = t.rgb * (1 - inside[..., None]) + (np.array(c["bottom"]) * (1 - k) + np.array(c["top"]) * k) * inside[..., None]
    t.put(t.oval(cx, cy - ry * .56, rx * .62, ry * .30, 11) * inside * .75, c["glow"])
    t.put((1 - t.oval(cx, cy, rx * .90, ry * .925, 3)) * inside, c["rim"])
    t.put(t.oval(*c["pupil"], 2.5) * inside, c["rim"])
    # まぶたの影
    drop = t.shape(np.vstack([lid - (0, 20), lid[::-1] + (0, 60)]), 3) * hole
    t.rgb = t.rgb * (1 - drop[..., None] * (1 - np.array([.66, .62, .74])))
    # ハイライト（左右の目とも、画面の左上と右下）
    s = -side
    t.put(t.oval(cx + s * rx * .38, cy + ry * .42, rx * .25, ry * .22) * hole, (1, 1, 1))
    t.put(t.oval(cx - s * rx * .42, cy - ry * .38, rx * .12, ry * .10) * hole * .92, (1, 1, 1))
    # 線
    t.put(t.shape(ribbon(c["low"][:4], (12, 8, 5, 1))), c["ink"])
    t.put(t.shape(np.vstack([lid, c["low"][1:2], curve(c["under"]), curve(c["over"])])), c["ink"])
    for p in c["spikes"]:
        t.put(t.shape(p), c["ink"])
    t.put(t.shape(ribbon(c["crease"], (1, 5, 6, 2))), c["line"])
    t.put(t.shape(ribbon(c["brow"], c["brow_width"])), c["brow_color"])
    return t.done()


def draw(rgb, kind):
    """rgb: 上が 0 行目の顔の画像（0〜1）。目とまゆを描いて返す。"""
    c = FACES[kind]
    mid, away, y = c["at"]
    rgb = rgb.copy()
    for side in (-1, 1):
        tile, a = eye(c, side)
        h, w = a.shape[:2]
        x0, y0 = mid + side * away - w // 2, y - h // 2
        v0, u0 = max(0, -y0), max(0, -x0)
        part = rgb[max(y0, 0):y0 + h, max(x0, 0):x0 + w]
        v1, u1 = v0 + part.shape[0], u0 + part.shape[1]
        a, tile = a[v0:v1, u0:u1], tile[v0:v1, u0:u1]
        part[:] = part * (1 - a) + tile * a
    return rgb


if __name__ == "__main__":   # 見本: python3 tools/blender/draw_face.py <出力.png>
    import sys
    rows = [draw(np.ones((1024, 2048, 3)) * skin, k)[60:740, 200:1808] for k, skin in (("explorer", (.93, .70, .50)), ("mage", (.93, .82, .73)))]
    Image.fromarray((np.vstack(rows) * 255).astype(np.uint8)).save(sys.argv[1])
