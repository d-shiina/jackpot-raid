#!/usr/bin/env python3
"""血族のセットを着けているあいだのハート（牙の生えたハート）を、元の絵 assets/art/symbols/heart.png から作る。
輪郭は変えない（刻印の縁取りは絵柄の輪郭から作るため）。出力 assets/symbols/reel/heart_blood.png。その後 --import。"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
SRC = Image.open(ROOT / "assets/art/symbols/heart.png").convert("RGBA").resize((1024, 1024), Image.LANCZOS)


def main():
    a = np.asarray(SRC).astype(np.float32)
    alpha = a[..., 3] / 255.0
    body = ndimage.binary_fill_holes(alpha > 0.5)
    solid = np.maximum(alpha, body.astype(np.float32))
    lum = a[..., :3].mean(-1) / 255.0
    lum = np.where(alpha > 0.5, lum, 0.5)
    depth = np.clip(ndimage.distance_transform_edt(body) / 150.0, 0.0, 1.0)[..., None]
    tex = (0.55 + 0.9 * lum)[..., None]
    rgb = (np.array([176, 14, 34]) * (1 - depth) + np.array([96, 4, 22]) * depth) * tex
    out = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), solid * 255]).astype(np.uint8), "RGBA")
    # 口と牙は 2 倍で描いて縮める
    big = Image.new("RGBA", (2048, 2048), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.polygon([(x * 2, y * 2) for x, y in _mouth()], fill=(34, 0, 10, 255))
    for side in (-1, 1):
        for x0, w, h, tone in ((118, 104, 250, (248, 236, 214, 255)), (232, 62, 120, (236, 218, 190, 255))):
            cx = 512 + side * x0
            top = 440 - abs(x0) * 0.16
            pts = [(cx - w / 2, top), (cx + w / 2, top), (cx + side * -4 + w * 0.10, top + h * 0.62), (cx - side * 12, top + h), (cx - side * 4 - w * 0.24, top + h * 0.58)]
            d.polygon([(x * 2, y * 2) for x, y in pts], fill=tone)
    out.alpha_composite(big.resize((1024, 1024), Image.LANCZOS))
    out.resize((512, 512), Image.LANCZOS).save(ROOT / "assets/symbols/reel/heart_blood.png")


def _mouth():
    """上が少しへこみ、下がふくらむ口の形。"""
    xs = np.linspace(-300, 300, 40)
    top = [(512 + x, 440 - abs(x) * 0.16) for x in xs]
    low = [(512 + x, 440 - abs(x) * 0.16 + 230 * (1 - (x / 300) ** 2)) for x in xs[::-1]]
    return top + low


if __name__ == "__main__":
    main()
