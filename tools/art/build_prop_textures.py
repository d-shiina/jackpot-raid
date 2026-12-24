"""小物の質感の画像を作る（assets/art/props/）。使い方: python3 tools/art/build_prop_textures.py（要 numpy pillow scipy）

石の肌・葉の束・銀杏の葉 1 枚・炎のゆらぎ。どれも計算だけで描いた自作の素材。
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/art/props")
N = 1024


def noise(n, cells, rng, octaves=5, fall=.5):
    """つなぎ目の出ないなめらかなノイズ（0〜1）。"""
    out, amp = np.zeros((n, n)), 1.0
    for o in range(octaves):
        c = cells * 2 ** o
        if c > n // 2:
            break
        g = rng.random((c, c))
        x = np.arange(n) * c / n
        i = x.astype(int)
        f = x - i
        f = f * f * (3 - 2 * f)
        j = (i + 1) % c
        a = g[np.ix_(i, i)] * (1 - f)[None, :] + g[np.ix_(i, j)] * f[None, :]
        b = g[np.ix_(j, i)] * (1 - f)[None, :] + g[np.ix_(j, j)] * f[None, :]
        out += amp * (a * (1 - f)[:, None] + b * f[:, None])
        amp *= fall
    return (out - out.min()) / (out.max() - out.min())


def warp(img, dx, dy, k):
    y, x = np.mgrid[0:N, 0:N]
    return img[(y + (dy - .5) * k).astype(int) % N, (x + (dx - .5) * k).astype(int) % N]


def stone(rng):
    """石の肌: 筆で置いたような段のある濃淡、細いひび、小さな欠け。平均はほぼ 1 になる倍率（保存時は 0.75 倍）。"""
    a, b = noise(N, 4, rng), noise(N, 4, rng)
    big = warp(noise(N, 5, rng, 4), a, b, 160)
    mid = warp(noise(N, 14, rng, 4), b, a, 60)
    step = lambda v, n: np.floor(v * n) / (n - 1)
    paint = gaussian_filter(step(big, 5), 1.6, mode="wrap") * .6 + gaussian_filter(step(mid, 4), 1.1, mode="wrap") * .4
    fine = noise(N, 90, rng, 3)
    v = .82 + .30 * paint + .10 * (fine - .5)
    # ひび（ゆがめたノイズの等高線）
    c = warp(noise(N, 2, rng, 2), a, b, 90)
    crack = np.exp(-((c - .5) / .0035) ** 2) * gaussian_filter((noise(N, 3, rng, 2) > .55).astype(float), 5, mode="wrap")
    crack = gaussian_filter(crack, .8, mode="wrap")
    v *= 1 - .30 * np.clip(crack, 0, 1)
    v += .16 * np.clip(np.roll(crack, 2, 0) - crack, 0, 1)
    # 欠け
    pit = noise(N, 60, rng, 2)
    v *= 1 - .10 * gaussian_filter((pit > .84).astype(float), 1.0, mode="wrap")
    warm = gaussian_filter(step(noise(N, 3, rng, 3), 4), 6, mode="wrap") - .5
    rgb = np.stack([v * (1 + .05 * warm), v, v * (1 - .09 * warm)], -1)
    Image.fromarray((np.clip(rgb * .75, 0, 1) * 255).astype(np.uint8)).save(OUT + "/stone_detail.png")


def wood(rng):
    """木目: 縦に長い筋と節。同じく倍率（0.75 倍で保存）。"""
    y, x = np.mgrid[0:N, 0:N] / N
    w = noise(N, 3, rng, 3)
    lines = noise(N, 48, rng, 3)
    lines = np.repeat(lines[:1], N, 0)
    idx = (x * N + (w - .5) * 70).astype(int) % N
    g = lines[0][idx]
    g2 = np.sin((x + (w - .5) * .05) * math.tau * 14 + 3 * np.sin(y * math.tau)) * .5 + .5
    v = .84 + .22 * np.floor(g * 4) / 3 + .10 * (g2 > .8) - .16 * (g > .82)
    v = gaussian_filter(v, (3, .7), mode="wrap")
    Image.fromarray((np.clip(np.stack([v, v, v * .98], -1) * .75, 0, 1) * 255).astype(np.uint8)).save(OUT + "/wood_detail.png")


def fan(size, angle, col, rnd, notch=True):
    """銀杏の葉 1 枚（根元が中心、angle の向きへ開く）。輪郭の点を返す。"""
    pts = [(0, 0)]
    spread = math.radians(rnd.uniform(58, 74))
    n = 22
    for i in range(n + 1):
        t = -1 + 2 * i / n
        a = angle + t * spread
        r = size * (1 - .16 * abs(t) ** 3 + .035 * math.sin(i * 2.6 + rnd.random()))
        if notch:
            r *= 1 - .34 * math.exp(-(t / .07) ** 2)
        pts.append((math.cos(a) * r, math.sin(a) * r))
    return pts, spread


def draw_fan(d, cx, cy, size, angle, col, rnd, stem=True):
    pts, spread = fan(size, angle, col, rnd)
    q = [(cx + x, cy + y) for x, y in pts]
    dark = tuple(int(c * .66) for c in col)
    d.polygon([(x + size * .02, y + size * .05) for x, y in q], fill=(*tuple(int(c * .55) for c in col), 255))
    d.polygon(q, fill=(*col, 255))
    # 光の当たる半分と葉脈
    lite = tuple(min(255, int(c * 1.13 + 10)) for c in col)
    half = [q[0]] + q[2:12]
    d.polygon([(cx + (x - cx) * .93, cy + (y - cy) * .93) for x, y in half], fill=(*lite, 255))
    for k in range(-4, 5):
        a = angle + spread * k / 5
        d.line([(cx, cy), (cx + math.cos(a) * size * .82, cy + math.sin(a) * size * .82)], fill=(*tuple(int(c * .86) for c in col), 255), width=max(1, int(size * .018)))
    if stem:
        d.line([(cx, cy), (cx - math.cos(angle) * size * .55, cy - math.sin(angle) * size * .55)], fill=(*dark, 255), width=max(2, int(size * .05)))


def bleed(img):
    """透明な所へ葉の色を広げて、縁が黒ずまないようにする。"""
    a = np.asarray(img).astype(float)
    al = a[..., 3:] / 255
    rgb, w = a[..., :3] * al, al.copy()
    for s in (2, 6, 20):
        k = gaussian_filter(w[..., 0], s)[..., None]
        c = np.stack([gaussian_filter(rgb[..., i], s) for i in range(3)], -1) / np.maximum(k, 1e-4)
        rgb = np.where(w > .5, rgb, c)
        w = np.where(w > .5, w, (k > .02).astype(float))
    a[..., :3] = np.where(al > .98, a[..., :3], rgb)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def clump_gold():
    rnd = random.Random(4)
    S = 2048
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for layer, (n, rr, sh) in enumerate(((22, .44, .60), (24, .40, .82), (22, .34, 1.0))):
        for i in range(n):
            a = math.tau * i / n + rnd.uniform(-.2, .2)
            q = S * rr * math.sqrt(rnd.uniform(.0, 1.0))
            base = rnd.choice([(255, 206, 62), (252, 190, 44), (255, 222, 96), (240, 172, 38), (232, 206, 74)])
            col = tuple(int(c * sh * rnd.uniform(.93, 1.05)) for c in base)
            col = tuple(min(c, 255) for c in col)
            draw_fan(d, S / 2 + math.cos(a) * (q * .95 - S * .13), S / 2 + math.sin(a) * (q * .95 - S * .13), S * rnd.uniform(.12, .17), a + rnd.uniform(-.7, .7), col, rnd, True)
    bleed(im.resize((512, 512), Image.LANCZOS)).save(OUT + "/leaf_gold.png")


def leaf_shape(cx, cy, L, a, w):
    pts = []
    for s in (1, -1):
        rng_ = range(0, 11) if s == 1 else range(10, -1, -1)
        for i in rng_:
            t = i / 10
            y = math.sin(math.pi * t ** .8) * w * L * s
            pts.append((cx + math.cos(a) * t * L - math.sin(a) * y, cy + math.sin(a) * t * L + math.cos(a) * y))
    return pts


def clump_green():
    rnd = random.Random(9)
    S = 2048
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for n, rr, sh in ((26, .42, .60), (28, .38, .82), (26, .32, 1.0)):
        for i in range(n):
            a = math.tau * i / n + rnd.uniform(-.25, .25)
            q = S * rr * math.sqrt(rnd.uniform(.0, 1.0))
            col = rnd.choice([(118, 156, 58), (96, 142, 56), (142, 172, 66), (84, 128, 60), (166, 184, 78)])
            col = tuple(min(255, int(c * sh * rnd.uniform(.93, 1.06))) for c in col)
            q -= S * .15
            cx, cy, L, b = S / 2 + math.cos(a) * q, S / 2 + math.sin(a) * q, S * rnd.uniform(.16, .22), a + rnd.uniform(-.8, .8)
            d.polygon([(x + 6, y + 14) for x, y in leaf_shape(cx, cy, L, b, .30)], fill=(*tuple(int(c * .55) for c in col), 255))
            d.polygon(leaf_shape(cx, cy, L, b, .30), fill=(*col, 255))
            h = leaf_shape(cx, cy, L * .96, b, .28)
            d.polygon(h[:11], fill=(*tuple(min(255, int(c * 1.16 + 8)) for c in col), 255))
            d.line([(cx, cy), (cx + math.cos(b) * L * .92, cy + math.sin(b) * L * .92)], fill=(*tuple(int(c * .74) for c in col), 255), width=7)
    bleed(im.resize((512, 512), Image.LANCZOS)).save(OUT + "/leaf_green.png")


def leaf_one():
    rnd = random.Random(2)
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    draw_fan(ImageDraw.Draw(im), S * .5, S * .66, S * .52, -math.pi / 2, (255, 204, 60), rnd)
    bleed(im.resize((256, 256), Image.LANCZOS)).save(OUT + "/leaf_one.png")


def flame_noise(rng):
    a = noise(512, 5, rng, 4, .55)
    b = noise(512, 9, rng, 3, .5)
    Image.fromarray((np.stack([a, b, a * b], -1) * 255).astype(np.uint8)).save(OUT + "/flame_noise.png")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    r = np.random.default_rng(7)
    stone(r)
    wood(r)
    clump_gold()
    clump_green()
    leaf_one()
    flame_noise(r)
    print("saved ->", os.path.abspath(OUT))
