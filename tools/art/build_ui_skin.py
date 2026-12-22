#!/usr/bin/env python3
"""UI の枠・ボタン・刻印の帯を、受け取った質感（石・真鍮・架空文字）から作る。
出力は assets/art/ui/。実行後に Godot の --import が要る。
    python3 tools/art/build_ui_skin.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
TEX = os.path.join(ROOT, "assets", "art", "textures")
OUT = os.path.join(ROOT, "assets", "art", "ui")

DEEP_GREEN = np.array([0.105, 0.215, 0.185])
TEAL_STONE = np.array([0.150, 0.300, 0.270])
TURQUOISE = (72, 214, 196)
DARK = (22, 17, 10)


def load(name, size=None, box=None):
    im = Image.open(os.path.join(TEX, name)).convert("RGB")
    if box:
        im = im.crop(box)
    if size:
        im = im.resize(size, Image.LANCZOS)
    return im


def tinted_stone(size, tint, contrast=1.0, seed_box=(0, 0, 512, 512)):
    """石の明暗だけを取り出して、深緑に染める。"""
    g = np.asarray(load("stone_mossy.png", size, seed_box).convert("L"), dtype=np.float32) / 255.0
    g = (g - g.mean()) * contrast + 0.62
    rgb = np.clip(g[..., None] * tint[None, None, :] * 1.75, 0, 1)
    return Image.fromarray((rgb * 255).astype(np.uint8), "RGB")


def brass(size, gain=1.0, box=(0, 0, 512, 512)):
    a = np.asarray(load("brass_engraved.png", size, box), dtype=np.float32) / 255.0
    a = np.clip(a * np.array([0.92, 0.80, 0.58]) * gain, 0, 1)
    return Image.fromarray((a * 255).astype(np.uint8), "RGB")


def frame(base, width, gain=1.0, radius=0, gem=False):
    """真鍮の縁。外と内に暗い線、上と左に明るい面取り。"""
    w, h = base.size
    out = base.copy().convert("RGBA")
    br = brass((w, h), gain).convert("RGBA")
    mask = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius, fill=255)
    d.rounded_rectangle([width, width, w - 1 - width, h - 1 - width], max(radius - width, 0), fill=0)
    out.paste(br, (0, 0), mask)
    d = ImageDraw.Draw(out, "RGBA")
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius, outline=DARK + (255,), width=2)
    d.rounded_rectangle([width, width, w - 1 - width, h - 1 - width], max(radius - width, 0), outline=DARK + (230,), width=2)
    # 面取り
    d.line([(3, 3), (w - 4, 3)], fill=(255, 236, 170, 150), width=2)
    d.line([(3, 3), (3, h - 4)], fill=(255, 236, 170, 110), width=2)
    d.line([(3, h - 4), (w - 4, h - 4)], fill=(60, 40, 10, 150), width=2)
    d.line([(w - 4, 3), (w - 4, h - 4)], fill=(60, 40, 10, 120), width=2)
    # 内側の影
    sh = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ds = ImageDraw.Draw(sh)
    ds.rounded_rectangle([width, width, w - 1 - width, h - 1 - width], max(radius - width, 0), outline=(0, 0, 0, 170), width=10)
    sh = sh.filter(ImageFilter.GaussianBlur(6))
    inner = Image.new("L", (w, h), 0)
    ImageDraw.Draw(inner).rounded_rectangle([width + 1, width + 1, w - 2 - width, h - 2 - width], max(radius - width, 0), fill=255)
    out.paste(Image.alpha_composite(out, sh), (0, 0), inner)
    if gem:
        d = ImageDraw.Draw(out, "RGBA")
        r = width // 2 - 3
        for cx, cy in [(width // 2, width // 2), (w - 1 - width // 2, width // 2), (width // 2, h - 1 - width // 2), (w - 1 - width // 2, h - 1 - width // 2)]:
            d.regular_polygon((cx, cy, r + 3), 4, rotation=0, fill=DARK + (255,))
            d.regular_polygon((cx, cy, r), 4, rotation=0, fill=TURQUOISE + (255,))
            d.regular_polygon((cx - 1, cy - 1, max(r - 4, 1)), 4, rotation=0, fill=(190, 255, 244, 255))
    # 角の外を透明に
    if radius > 0:
        a = Image.new("L", (w, h), 0)
        ImageDraw.Draw(a).rounded_rectangle([0, 0, w - 1, h - 1], radius, fill=255)
        out.putalpha(a)
    return out


def glyph_strip():
    """架空文字を横一列に並べた金色の帯。"""
    sheet = Image.open(os.path.join(TEX, "glyph_sheet.png")).convert("RGBA")
    cw, ch = sheet.width // 8, sheet.height // 2
    order = [0, 9, 3, 12, 6, 15, 1, 10, 4, 13, 7, 8, 2, 11, 5, 14]
    gh = 30
    gw = gh * cw // ch
    strip = Image.new("RGBA", (gw * len(order), gh), (0, 0, 0, 0))
    for i, k in enumerate(order):
        g = sheet.crop(((k % 8) * cw, (k // 8) * ch, (k % 8 + 1) * cw, (k // 8 + 1) * ch)).resize((gw, gh), Image.LANCZOS)
        strip.paste(g, (i * gw, 0), g)
    a = np.asarray(strip, dtype=np.float32)
    a[..., 0:3] = np.array([226, 190, 110])
    Image.fromarray(a.astype(np.uint8), "RGBA").save(os.path.join(OUT, "glyph_strip.png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    # 大きな板: 深緑の石に真鍮の縁、四隅にターコイズ
    frame(tinted_stone((384, 384), DEEP_GREEN, 0.9), 22, 1.0, 10, True).save(os.path.join(OUT, "panel.png"))
    # 札: 少し明るい石に細い真鍮の縁
    frame(tinted_stone((192, 192), TEAL_STONE, 0.7, (300, 300, 556, 556)), 6, 0.95, 6).save(os.path.join(OUT, "card.png"))
    frame(tinted_stone((192, 192), DEEP_GREEN * 0.8, 0.5, (300, 300, 556, 556)), 6, 0.45, 6).save(os.path.join(OUT, "card_dim.png"))
    # 小さな板（戦闘 HUD の下地）: 半透明
    hud = frame(tinted_stone((192, 192), DEEP_GREEN * 0.85, 0.6, (500, 100, 756, 356)), 5, 0.9, 8)
    a = np.asarray(hud).copy()
    inner = np.zeros(a.shape[:2], bool)
    inner[6:-6, 6:-6] = True
    a[..., 3] = np.where(inner, (a[..., 3] * 0.86).astype(np.uint8), a[..., 3])
    Image.fromarray(a, "RGBA").save(os.path.join(OUT, "hud_plate.png"))
    # ボタン: 真鍮の札
    for name, gain, edge in [("button_normal", 0.86, None), ("button_hover", 1.08, TURQUOISE), ("button_pressed", 0.66, TURQUOISE), ("button_disabled", 0.36, None)]:
        w, h = 192, 80
        b = brass((w, h), gain, (200, 200, 584, 360)).convert("RGBA")
        d = ImageDraw.Draw(b, "RGBA")
        d.rounded_rectangle([0, 0, w - 1, h - 1], 8, outline=DARK + (255,), width=3)
        d.rounded_rectangle([7, 7, w - 8, h - 8], 4, outline=(60, 40, 12, 170), width=2)
        d.line([(5, 4), (w - 6, 4)], fill=(255, 240, 190, 170), width=2)
        d.line([(5, h - 5), (w - 6, h - 5)], fill=(50, 32, 8, 170), width=2)
        if edge:
            d.rounded_rectangle([2, 2, w - 3, h - 3], 7, outline=edge + (255,), width=2)
        a = Image.new("L", (w, h), 0)
        ImageDraw.Draw(a).rounded_rectangle([0, 0, w - 1, h - 1], 8, fill=255)
        b.putalpha(a)
        b.save(os.path.join(OUT, name + ".png"))
    glyph_strip()
    print("UI の素材を", os.path.normpath(OUT), "へ出力しました。")


if __name__ == "__main__":
    main()
