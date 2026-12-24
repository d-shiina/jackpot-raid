"""塗り直した絵のタッチを変える見本。 blender -b --factory-startup --python touch.py -- paint.png 出力.png <oil|cel|water>"""
import sys

import bpy
import numpy as np

src, out, kind = sys.argv[sys.argv.index("--") + 1:][:3]
im = bpy.data.images.load(src)
W, H = im.size
px = np.empty(W * H * 4, np.float32)
im.pixels.foreach_get(px)
a = px.reshape(H, W, 4)[:, :, :3].copy()
rng = np.random.default_rng(7)


def box(x, r):
    for ax in (0, 1):
        p = np.concatenate([np.take(x, range(-r - 1, 0), ax), x, np.take(x, range(r), ax)], ax).cumsum(ax, dtype=np.float64)
        n = x.shape[ax]
        x = ((np.take(p, range(2 * r + 1, 2 * r + 1 + n), ax) - np.take(p, range(n), ax)) / (2 * r + 1)).astype(np.float32)
    return x


def calm(x, r):
    h = max(1, r // 2)
    m, v = box(x, h), box((x * x).sum(2), h)
    v = v - (m * m).sum(2)
    ms, vs = [], []
    for dy in (-h, h):
        for dx in (-h, h):
            ms.append(np.roll(m, (dy, dx), (0, 1)))
            vs.append(np.roll(v, (dy, dx), (0, 1)))
    k = np.argmin(vs, 0)[None, ..., None]
    return np.take_along_axis(np.array(ms), np.repeat(k, 3, 3), 0)[0]


def noise(cell):
    g = rng.random((H // cell + 2, W // cell + 2), np.float32)
    y, x = np.arange(H) / cell, np.arange(W) / cell
    i, j = y.astype(int), x.astype(int)
    v, u = (y - i)[:, None], (x - j)[None]
    v, u = v * v * (3 - 2 * v), u * u * (3 - 2 * u)
    g0, g1 = g[i], g[i + 1]
    return ((g0[:, j] * (1 - u) + g0[:, j + 1] * u) * (1 - v) + (g1[:, j] * (1 - u) + g1[:, j + 1] * u) * v).astype(np.float32)


grey = np.array([.30, .59, .11], np.float32)
if kind == "oil":                       # 絵筆の跡を、大きい順に重ねる。線は明るさの変わり目に沿わせる
    lum = box(a @ grey, 6)
    gy, gx = np.gradient(lum)
    ang = np.arctan2(gy, gx) + np.pi / 2
    flat = np.hypot(gx, gy) < .0012
    ang[flat] = (noise(180) * 5)[flat]
    res = calm(calm(a, 18), 18)
    soft = calm(a, 8)
    for ln, wd, n, detail in ((46, 13, 16000, 0), (26, 7, 26000, .010), (14, 4, 30000, .022)):
        base = box(soft, max(1, wd // 3))
        err = np.abs(res - soft).max(2)
        yy, xx = np.mgrid[-ln:ln + 1, -ln:ln + 1].astype(np.float32)
        for y, x in zip(rng.integers(0, H, n), rng.integers(0, W, n)):
            if detail and err[y, x] < detail * 3:
                continue
            t = ang[y, x] + rng.normal(0, .18)
            u, v = xx * np.cos(t) + yy * np.sin(t), -xx * np.sin(t) + yy * np.cos(t)
            m = np.clip((1 - np.abs(u) / ln) * 6, 0, 1) * np.clip((1 - np.abs(v) / wd) * 2.2, 0, 1)
            y0, x0, y1, x1 = max(y - ln, 0), max(x - ln, 0), min(y + ln + 1, H), min(x + ln + 1, W)
            my, mx = slice(y0 - y + ln, y1 - y + ln), slice(x0 - x + ln, x1 - x + ln)
            q = m[my, mx] * (.85 + .15 * np.sin(v[my, mx] * 2.4 + y))
            near = np.exp(-(np.abs(soft[y0:y1, x0:x1] - base[y, x]).max(2) / .16) ** 2)     # 違う色の所へは、はみ出さない
            c = np.clip(base[y, x] * (1 + rng.normal(0, .085)) + rng.normal(0, .012, 3), 0, 1)
            res[y0:y1, x0:x1] += (c - res[y0:y1, x0:x1]) * (q * near)[..., None]
elif kind == "cel":                     # 色数をしぼって平らに
    res = calm(calm(a, 14), 14)
    s = res[rng.integers(0, H, 6000), rng.integers(0, W, 6000)]
    c = s[rng.choice(len(s), 22, replace=False)]
    for _ in range(14):
        k = ((s[:, None] - c[None]) ** 2).sum(2).argmin(1)
        c = np.array([s[k == i].mean(0) if (k == i).any() else c[i] for i in range(len(c))])
    q = np.empty((H, W), np.int32)
    for y in range(0, H, 128):
        q[y:y + 128] = ((res[y:y + 128, :, None] - c) ** 2).sum(3).argmin(2)
    g = (c @ grey)[:, None]
    c = np.clip(g + (c - g) * 1.28, 0, 1) * 1.05
    fine = np.clip((box(a @ grey, 1) / np.maximum(box(a @ grey, 9), .03)), 0, 1)
    res = c[q].astype(np.float32) * np.where(fine < .80, .55, 1)[..., None].astype(np.float32)
else:                                   # 水彩: 淡く、にじみと、ふちにたまる色
    res = box(calm(a, 12), 3)
    g = (res @ grey)[..., None]
    res = g + (res - g) * .92
    res = 1 - (1 - res) * .74
    wash = noise(150) * .6 + noise(46) * .4
    res = res ** (1 + (wash - .5) * .9)[..., None]
    rim = np.clip((box(np.abs(res - box(res, 7)).max(2), 2) - .025) * 6, 0, 1)
    res *= 1 - .30 * rim[..., None]
    res *= (1 + (rng.random((H, W), np.float32) - .5) * .07)[..., None]
px.reshape(H, W, 4)[:, :, :3] = np.clip(res, 0, 1)
o = bpy.data.images.new("o", W, H)
o.pixels.foreach_set(px)
o.filepath_raw, o.file_format = out, "PNG"
o.save()
print("タッチ", kind, out.split("/")[-2])
