#!/usr/bin/env python3
"""リールに貼る絵柄を、受け取った絵（assets/symbols/*.png）から整える。元の絵は読むだけで、変えない。

  python3 tools/art/build_reel_symbols.py      # assets/symbols/reel/ へ書き出す。そのあと Godot で --import

- sword: 剣だけ線を太らせ、緑を少し明るくする（葉と光の線は元のまま）
- seven: 7 の字に古い金の縁・濃い締め線・厚み（面取り）、月桂樹を金にする
ほかの絵柄は元の絵をそのまま使う。大きさと横幅は ReelFxConfig（symbol_scale / symbol_wide）で決める。
必要なもの: Pillow, numpy, scipy
"""
from pathlib import Path

import numpy as np
from PIL import Image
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


def save(name, rgb, alpha, scale=1.0):
    a = np.clip(alpha, 0, 1)
    pre = np.concatenate([rgb * a, a], -1)
    if scale != 1.0:                       # 縁のぶん大きくなった絵を、コマからはみ出さない大きさへ戻す
        c = N * UP / 2 * (1 - 1 / scale)
        pre = np.stack([nd.affine_transform(pre[..., k], [1 / scale] * 2, [c, c], order=1) for k in range(4)], -1)
    small = np.stack([np.asarray(Image.fromarray(pre[..., k].astype(np.float32)).resize((N, N), Image.BOX)) for k in range(4)], -1)
    al = small[..., 3:]
    out = np.concatenate([small[..., :3] / np.maximum(al, 1e-4), al], -1)
    OUT.mkdir(exist_ok=True)
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT / f"{name}.png")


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


def seven():
    rgb, a = load("seven")
    digit = biggest(a > 0.5, 1.2)
    yy, xx = np.mgrid[0:N * UP, 0:N * UP] / (N * UP)
    d = signed(digit)
    leaves = a[..., None] * (1 - cover(d - 2.0))
    lum = (rgb @ np.array([0.3, 0.59, 0.11]))[..., None] / 0.36
    gold = np.array([0.80, 0.56, 0.16])
    # 金の縁: 上が明るく、下が沈む。縁の丸みは距離から
    smooth = nd.gaussian_filter(d, 2.0 * UP)
    gy, gx = np.gradient(smooth)
    ln = np.maximum(np.hypot(gx, gy), 1e-6)
    face = ((-gx * 0.45 - gy * 0.89) / ln)[..., None]      # 縁の外向きが左上なら +
    rim = gold * (1.02 + 0.42 * face)
    ink = np.array([0.20, 0.07, 0.05])
    red = rgb * np.array([1.0, 0.86, 0.86]) * (1.06 - 0.22 * yy[..., None])
    bevel = cover(-(d + 7.5), 1.2)                        # 字の内側 7.5 画素の面取り
    red = red * (1 + bevel * np.where(face > 0, 0.40, 0.34) * face)
    out = np.clip(np.array([0.60, 0.37, 0.09]) * (0.55 + 0.45 * lum), 0, 1)      # 金の刻印の上でも沈まない、濃い古金
    al = leaves * (1 - cover(d - 9.5))
    out, al = over(out, al, ink, cover(d - 7.0))
    out, al = over(out, al, np.clip(rim, 0, 1), cover(d - 5.4))
    out, al = over(out, al, ink, cover(d - 0.6))
    out, al = over(out, al, np.clip(red, 0, 1), cover(d + 0.8))
    save("seven", out, al, 0.95)


if __name__ == "__main__":
    sword()
    seven()
    print("書き出し:", OUT)
