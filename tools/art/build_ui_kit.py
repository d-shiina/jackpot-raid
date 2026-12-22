#!/usr/bin/env python3
"""UI の装飾素材（NinePatch のパネル・ボタン・カード）を作る。出力は assets/ui/。
色と寸法は docs/UI_DESIGN.md のデザインシステムに合わせる。実行後に Godot の --import が要る。
    python3 tools/art/build_ui_kit.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "ui")
SS = 4  # 縁を滑らかにするための拡大率

PANEL = (16, 43, 48)
GOLD = (216, 181, 106)
HILITE = (255, 229, 160)
MANA = (77, 227, 207)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def vgrad(w, h, top, bottom):
    t = np.linspace(0.0, 1.0, h)[:, None, None]
    a = np.array(top, dtype=np.float32)[None, None, :]
    b = np.array(bottom, dtype=np.float32)[None, None, :]
    return Image.fromarray(np.broadcast_to(a + (b - a) * t, (h, w, len(top))).astype(np.uint8), "RGBA")


def rounded_mask(w, h, box, r):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle(box, r, fill=255)
    return m


def plate(name, size, pad, radius, top, bottom, border_top, border_bottom, border_w=1.5, shadow=(0.55, 12, 5),
          inner_line=0.0, hilite=0.10, corners=False):
    """size = 中身の大きさ、pad = 影のための余白（NinePatch の外側）。"""
    w = (size[0] + pad * 2) * SS
    h = (size[1] + pad * 2) * SS
    box = [pad * SS, pad * SS, w - pad * SS - 1, h - pad * SS - 1]
    r = radius * SS
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # 影
    if shadow[0] > 0:
        sm = rounded_mask(w, h, [box[0], box[1] + shadow[2] * SS, box[2], box[3] + shadow[2] * SS], r)
        sm = sm.filter(ImageFilter.GaussianBlur(shadow[1] * SS * 0.5))
        sh = Image.new("RGBA", (w, h), (2, 8, 10, 0))
        sh.putalpha(sm.point(lambda v: int(v * shadow[0])))
        out = Image.alpha_composite(out, sh)
    # 金属の縁（上が明るく、下が暗い）
    edge = vgrad(w, h, border_top + (255,), border_bottom + (255,))
    edge.putalpha(rounded_mask(w, h, box, r))
    out = Image.alpha_composite(out, edge)
    # 中身のグラデーション
    bw = int(round(border_w * SS))
    inner = [box[0] + bw, box[1] + bw, box[2] - bw, box[3] - bw]
    fill = vgrad(w, h, top, bottom)
    fm = rounded_mask(w, h, inner, max(r - bw, 0))
    fill.putalpha(Image.fromarray((np.asarray(fm, dtype=np.float32) * (top[3] / 255.0)).astype(np.uint8)))
    # 縁の下を透かさない
    base = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    base.paste(fill, (0, 0), fm)
    out = Image.alpha_composite(out, base)
    d = ImageDraw.Draw(out, "RGBA")
    # 内側のハイライト（上辺）
    if hilite > 0:
        hl = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        hd = ImageDraw.Draw(hl)
        hd.rounded_rectangle([inner[0] + SS, inner[1] + SS, inner[2] - SS, inner[1] + (size[1] * SS) // 2], max(r - bw - SS, 0), fill=(255, 255, 255, int(255 * hilite)))
        fade = np.asarray(hl).copy()
        ramp = np.clip(1.0 - (np.arange(h) - inner[1]) / max(size[1] * SS * 0.5, 1), 0, 1)[:, None]
        fade[..., 3] = (fade[..., 3] * ramp).astype(np.uint8)
        out = Image.alpha_composite(out, Image.fromarray(fade, "RGBA"))
        d = ImageDraw.Draw(out, "RGBA")
        d.line([(inner[0] + r, inner[1] + SS // 2), (inner[2] - r, inner[1] + SS // 2)], fill=(255, 255, 255, 46), width=SS // 2)
    # 内側の細い線
    if inner_line > 0:
        g = 5 * SS
        d.rounded_rectangle([inner[0] + g, inner[1] + g, inner[2] - g, inner[3] - g], max(r - bw - g, 2 * SS), outline=GOLD + (int(255 * inner_line),), width=max(SS // 2, 1))
    # 四隅の小さな菱形
    if corners:
        g = 5 * SS
        for cx, cy in [(inner[0] + g, inner[1] + g), (inner[2] - g, inner[1] + g), (inner[0] + g, inner[3] - g), (inner[2] - g, inner[3] - g)]:
            d.regular_polygon((cx, cy, 4.5 * SS), 4, fill=(12, 25, 32, 255))
            d.regular_polygon((cx, cy, 3.2 * SS), 4, fill=HILITE + (255,))
    out = out.resize((w // SS, h // SS), Image.LANCZOS)
    out.save(os.path.join(OUT, name + ".png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    dark_top = (22, 56, 62, 240)
    dark_bottom = (11, 30, 36, 240)
    # 装飾パネル（影 24px、角丸 12、細い金の縁、内側の線と四隅の菱形）
    plate("panel", (96, 96), 24, 12, dark_top, dark_bottom, HILITE, lerp(GOLD, (60, 45, 20), 0.55), 1.5, (0.55, 14, 6), 0.28, 0.07, True)
    # 小さな板（HUD の数値など。装飾なし）
    plate("chip", (64, 48), 12, 10, (18, 46, 52, 225), (10, 27, 33, 225), lerp(GOLD, HILITE, 0.4), lerp(GOLD, (60, 45, 20), 0.6), 1.25, (0.45, 8, 3), 0.0, 0.08)
    # カード
    plate("card", (96, 96), 20, 14, (24, 60, 66, 244), (12, 33, 39, 244), lerp(GOLD, (20, 40, 44), 0.35), lerp(GOLD, (20, 40, 44), 0.7), 1.25, (0.5, 12, 6), 0.0, 0.09)
    plate("card_selected", (96, 96), 20, 14, (32, 76, 80, 248), (15, 42, 48, 248), HILITE, GOLD, 2.0, (0.6, 14, 8), 0.0, 0.13)
    plate("card_disabled", (96, 96), 20, 14, (20, 34, 38, 215), (12, 22, 26, 215), (70, 78, 78), (44, 50, 50), 1.0, (0.3, 10, 4), 0.0, 0.03)
    # ボタン（濃い青緑に細い金の縁。茶色の板は使わない）
    plate("button_normal", (96, 48), 12, 9, (27, 68, 75, 250), (14, 40, 47, 250), lerp(GOLD, HILITE, 0.3), lerp(GOLD, (60, 45, 20), 0.5), 1.25, (0.45, 8, 3), 0.0, 0.12)
    plate("button_hover", (96, 48), 12, 9, (38, 90, 96, 252), (19, 54, 61, 252), HILITE, GOLD, 1.5, (0.5, 9, 4), 0.0, 0.18)
    plate("button_pressed", (96, 48), 12, 9, (12, 34, 40, 252), (20, 52, 58, 252), GOLD, lerp(GOLD, (60, 45, 20), 0.3), 1.5, (0.3, 5, 1), 0.0, 0.0)
    plate("button_disabled", (96, 48), 12, 9, (22, 36, 40, 215), (14, 24, 28, 215), (74, 82, 82), (46, 52, 52), 1.0, (0.25, 6, 2), 0.0, 0.03)
    # 主ボタン（金の面。決定に使う）
    plate("button_primary", (96, 48), 12, 9, (236, 207, 138, 255), (182, 144, 74, 255), HILITE, (110, 84, 36), 1.25, (0.5, 9, 4), 0.0, 0.30)
    plate("button_primary_hover", (96, 48), 12, 9, (255, 232, 170, 255), (204, 166, 92, 255), (255, 246, 214), (130, 100, 44), 1.5, (0.55, 10, 4), 0.0, 0.36)
    plate("button_primary_pressed", (96, 48), 12, 9, (176, 140, 72, 255), (214, 180, 104, 255), GOLD, (110, 84, 36), 1.5, (0.3, 5, 1), 0.0, 0.0)
    # 下の帯（画面下から立ち上がる暗いグラデーション）
    h = 256
    a = np.zeros((h, 8, 4), dtype=np.uint8)
    a[..., 0:3] = (12, 25, 32)
    a[..., 3] = (np.linspace(0, 1, h) ** 0.85 * 246).astype(np.uint8)[:, None]
    Image.fromarray(a, "RGBA").save(os.path.join(OUT, "fade_bottom.png"))
    a2 = a[::-1].copy()
    a2[..., 3] = (a2[..., 3].astype(np.float32) * 0.85).astype(np.uint8)
    Image.fromarray(a2, "RGBA").save(os.path.join(OUT, "fade_top.png"))
    print("UI の素材を", os.path.normpath(OUT), "へ出力しました。")


if __name__ == "__main__":
    main()
