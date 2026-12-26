#!/usr/bin/env python3
"""リールに貼る絵柄を、受け取った絵（assets/symbols/*.png）から整える。元の絵は読むだけで、変えない。

  python3 tools/art/build_reel_symbols.py      # assets/symbols/reel/ へ書き出す。そのあと Godot で --import

- sword: 剣だけ線を太らせ、緑を少し明るくする（葉と光の線は元のまま）
- seven / rainbow_seven: オリジナルの図柄「運命の環」（紅の環・虹の環、D-125）。元の絵を使わずに描き、assets/symbols/ へ直接書き出す
- bar: 同じ作りの「紺の三角」（D-126）
  （以前の 7 と BAR の絵は assets/art/symbols/source/ に残してある）
ほかの絵柄は元の絵をそのまま使う。大きさと横幅は ReelFxConfig（symbol_scale / symbol_wide）で決める。
必要なもの: Pillow, numpy, scipy
"""
import colorsys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/symbols"
OUT = SRC / "reel"
N = 256
UP = 4          # 計算は 4 倍の大きさで行い、最後に縮める


def load(name):
    im = Image.open(SRC / f"{name}.png").convert("RGBA")
    a = np.asarray(im, np.float32) / 255.0
    # 透明なところの色は、いちばん近い絵の色で埋める（拡大や太らせで縁が濁らない）
    far, idx = nd.distance_transform_edt(nd.distance_transform_edt(a[..., 3] > 0.97) < 2.5, return_indices=True)
    rgb = a[..., :3][idx[0], idx[1]]
    big = lambda c: np.asarray(Image.fromarray(c).resize((N * UP, N * UP), Image.BICUBIC))
    return np.stack([big(rgb[..., k]) for k in range(3)], -1), big(a[..., 3])


def signed(mask):
    """縁からの距離（元の絵の画素数）。外が正、内が負。"""
    d = nd.distance_transform_edt(~mask) - nd.distance_transform_edt(mask)
    return nd.gaussian_filter(d, 0.9 * UP) / UP          # 元の絵の画素の段差をならす


def cover(dist, aa=0.6):
    return np.clip(0.5 - dist / (2 * aa), 0, 1)[..., None]


def over(rgb, alpha, color, k):
    a = k + alpha * (1 - k)
    return (color * k + rgb * alpha * (1 - k)) / np.maximum(a, 1e-4), a


def biggest(mask, gap):
    """すき間 gap をまたいでつながる、いちばん大きいかたまり。"""
    near = nd.distance_transform_edt(~mask) / UP < gap
    lab, _ = nd.label(near)
    size = np.bincount(lab.ravel())
    size[0] = 0
    return mask & (lab == size.argmax())


def save(name, rgb, alpha, scale=1.0, folder=OUT):
    a = np.clip(alpha, 0, 1)
    pre = np.concatenate([rgb * a, a], -1)
    if scale != 1.0:                       # 縁のぶん大きくなった絵を、コマからはみ出さない大きさへ戻す
        c = N * UP / 2 * (1 - 1 / scale)
        pre = np.stack([nd.affine_transform(pre[..., k], [1 / scale] * 2, [c, c], order=1) for k in range(4)], -1)
    small = np.stack([np.asarray(Image.fromarray(pre[..., k].astype(np.float32)).resize((N, N), Image.BOX)) for k in range(4)], -1)
    al = small[..., 3:]
    out = np.concatenate([small[..., :3] / np.maximum(al, 1e-4), al], -1)
    folder.mkdir(exist_ok=True)
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)).save(folder / f"{name}.png")


def sword():
    rgb, a = load("sword")
    green = (a > 0.5) & (rgb[..., 1] > rgb[..., 0] * 1.15)
    blade = biggest(green, 4.0)
    rest = a[..., None] * (1 - cover(signed(blade) - 2.0))
    solid = signed(nd.binary_closing(np.pad(blade, 60), iterations=6 * UP)[60:-60, 60:-60])
    groove = signed(blade)                       # 刃の中の細い溝は残す
    body = cover(solid - 4.0) * (1 - cover(0.4 - groove) * cover(solid + 1.0))
    # 葉と光の線は、太った剣のまわりだけすき間を空ける
    rest = rest * (1 - cover(solid - 7.0))
    paint = np.clip(rgb * np.array([0.72, 1.12, 1.02]), 0, 1)
    out, al = over(rgb, rest, paint, body)
    save("sword", out, al)


def poly(pts):
    im = Image.new("L", (N * UP, N * UP))
    ImageDraw.Draw(im).polygon([((1 + x) * N * UP / 2, (1 + y) * N * UP / 2) for x, y in pts], fill=255)
    return np.asarray(im) > 127


def facing(d):
    """縁の外向きが左上なら正（光を受ける）、右下なら負（陰）。"""
    gy, gx = np.gradient(nd.gaussian_filter(d, 2.0 * UP))
    return ((-gx * 0.45 - gy * 0.89) / np.maximum(np.hypot(gx, gy), 1e-6))[..., None]


def gold_rim(rgb, a, d, ink):
    """外まわりの金の縁。d は図柄全体の縁からの距離。"""
    rgb, a = over(rgb, a, ink, cover(d - 6.6))
    rgb, a = over(rgb, a, np.clip(np.array([0.80, 0.56, 0.16]) * (1.02 + 0.42 * facing(d)), 0, 1), cover(d - 5.0))
    return over(rgb, a, ink, cover(d - 0.4))


def gems(rgb, a, parts):
    """面取りした石の部品（縁からの距離, 色）を塗る。"""
    for x, color in parts:
        bevel = cover(-(x + 4.5), 1.2)
        rgb, a = over(rgb, a, np.clip(color * (1 + bevel * 0.30 * facing(x)), 0, 1), cover(x))
    return rgb, a


def fate_ring(rainbow):
    """運命の環: 六枚の刃が渦を巻く環と、中心の六角の核。紅は金の縁、虹は色だけ（白金の縁と虹の流れはシェーダーが足す）。"""
    at = lambda r, a: (r * np.sin(a), -r * np.cos(a))
    turn = np.pi / 3
    parts = []
    for k in range(6):
        a = k * turn
        blade = poly([at(0.93, a), at(0.80, a + turn * 0.80), at(0.33, a + turn * 1.25), at(0.33, a + turn * 0.25)])
        light = 0.74 + 0.48 * (0.5 + 0.5 * np.cos(a + 0.9))
        color = np.array(colorsys.hsv_to_rgb(k / 6, 0.78, min(1.0, 0.80 * light + 0.1))) if rainbow else np.array([0.80, 0.155, 0.13]) * light
        parts.append((signed(blade) + 2.1, color))
    core = signed(poly([at(0.17, k * turn) for k in range(6)])) + 2.1
    whole = np.min([d for d, _ in parts] + [core], 0) < 2.1
    if rainbow:                                   # 中のすき間も台座でふさぐ（シェーダーの白金の縁が、外まわりだけに付くように）
        whole |= poly([at(0.40, (k + 0.25) * turn) for k in range(6)])
    whole = nd.binary_closing(np.pad(whole, 80), iterations=5 * UP)[80:-80, 80:-80]
    d = signed(whole)
    rgb, a = np.zeros((N * UP, N * UP, 3)), np.zeros((N * UP, N * UP, 1))
    if rainbow:
        ink = np.array([0.03, 0.05, 0.12])
        rgb, a = over(rgb, a, ink, cover(d - 3.0))
    else:
        ink = np.array([0.20, 0.07, 0.05])
        rgb, a = gold_rim(rgb, a, d, ink)
        rgb, a = over(rgb, a, ink, cover(core - 4.5))
    parts.append((core, np.array([1.0, 0.92, 0.55] if rainbow else [1.0, 0.74, 0.24])))
    rgb, a = gems(rgb, a, parts)
    save("rainbow_seven" if rainbow else "seven", rgb, a, 0.93, SRC)


def cross(p, q, r, t):
    """直線 pq と直線 rt の交点。"""
    p, u, r, v = np.array(p), np.subtract(q, p), np.array(r), np.subtract(t, r)
    return tuple(p + u * ((r[0] - p[0]) * v[1] - (r[1] - p[1]) * v[0]) / (u[0] * v[1] - u[1] * v[0]))


def fate_triangle():
    """紺の三角: 三本の梁が噛み合う三角と、金の核。"""
    tri = lambda r: [(1.02 * r * np.sin(k * 2 * np.pi / 3), 0.24 - r * np.cos(k * 2 * np.pi / 3)) for k in range(3)]
    outer, inner = tri(1.02), tri(0.41)
    ends = [cross(inner[k - 1], inner[k], outer[k], outer[(k + 1) % 3]) for k in range(3)]
    navy = np.array([0.13, 0.21, 0.44])
    parts = [(signed(poly([ends[k], outer[(k + 1) % 3], ends[(k + 1) % 3], inner[k]])) + 2.1, navy * light)
        for k, light in enumerate([1.30, 0.85, 1.80])]
    parts.append((signed(poly(tri(0.25))) + 2.1, np.array([1.0, 0.74, 0.24])))
    whole = np.min([d for d, _ in parts], 0) < 2.1
    d = signed(nd.binary_closing(np.pad(whole, 80), iterations=5 * UP)[80:-80, 80:-80])
    rgb, a = np.zeros((N * UP, N * UP, 3)), np.zeros((N * UP, N * UP, 1))
    rgb, a = gold_rim(rgb, a, d, np.array([0.04, 0.05, 0.12]))
    rgb, a = gems(rgb, a, parts)
    save("bar", rgb, a, 0.98, SRC)


if __name__ == "__main__":
    sword()
    fate_ring(False)
    fate_ring(True)
    fate_triangle()
    print("書き出し:", SRC)
