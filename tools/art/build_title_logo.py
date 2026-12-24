"""タイトルのロゴ（金の彫り文字）を作る。

使い方: python3 tools/art/build_title_logo.py   （要 numpy pillow scipy。数秒）
出力は assets/art/ui/title_logo.png（透過）。その後 Godot で --import。
書体は Cinzel Decorative（SIL OFL、tools/art/fonts/）。ロゴの絵だけに使い、ゲームには同梱しない。
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as nd

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = os.path.join(HERE, "fonts/CinzelDecorative-Black.ttf")
OUT = os.path.join(HERE, "../../assets/art/ui/title_logo.png")
W, H = 1800, 1000
BASE1, BASE2 = 452, 838     # 2 行の下端
MID = 900                   # 飾り罫の中央


def text(d, s, x, base, size, gap=0.0):
    """1 文字ずつ置く。右端と、各文字の左右を返す。"""
    f = ImageFont.truetype(FONT, size)
    spans = []
    for ch in s:
        d.text((x, base), ch, font=f, fill=255, anchor="ls")
        b = f.getbbox(ch, anchor="ls")
        spans.append((x + b[0], x + b[2], b[1]))
        x += f.getlength(ch) + gap
    return x, spans


def gradient(y, stops):
    ys = [s[0] for s in stops]
    return np.stack([np.interp(y, ys, [s[1][c] for s in stops]) for c in range(3)], -1)


def main():
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    end1, _ = text(d, "Slot", 180, BASE1, 400, -8)
    end2, _ = text(d, "Spire", 120, BASE2, 400, -10)
    text(d, "ii", end2 + 78, BASE2, 400, -26)     # 続編の番号。大文字の I は飾りが付いて T に見えるので、小文字の字形を使う
    small = Image.new("L", (W, H), 0)
    ds = ImageDraw.Draw(small)
    text(ds, "the", end1 + 26, BASE1 - 4, 128, 6)
    # 飾り罫（下）
    cy = 930
    for x0, x1 in ((MID - 640, MID - 70), (MID + 70, MID + 640)):
        tip = x0 if x0 < MID else x1
        fat = x1 if x0 < MID else x0
        ds.polygon([(tip, cy), (fat, cy - 4), (fat, cy + 4)], fill=255)
    ds.polygon([(MID, cy - 30), (MID + 30, cy), (MID, cy + 30), (MID - 30, cy)], fill=255)
    for x in (MID - 52, MID + 52):
        ds.polygon([(x, cy - 11), (x + 11, cy), (x, cy + 11), (x - 11, cy)], fill=255)

    m = np.asarray(mask, np.float32) / 255
    s = np.asarray(small, np.float32) / 255
    full = np.maximum(m, s)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)

    # 彫りの面: 縁からの距離を高さにして、左上から照らす
    dist = np.minimum(nd.distance_transform_edt(full > .5), 17.0)
    dist = nd.gaussian_filter(dist, 1.3)
    gy, gx = np.gradient(dist)
    light = np.clip(-(gx * .55 + gy * .83), -1, 1)

    # 行ごとの金のグラデーション（上は明るい金、中ほどに地平の映り込み、下は赤銅）
    line = np.where(yy < BASE1 + 45, (yy - (BASE1 - 290)) / 290, (yy - (BASE2 - 290)) / 290)
    gold = gradient(np.clip(line, 0, 1.12), [(0, (255, 246, 206)), (.30, (246, 212, 128)), (.50, (212, 160, 78)), (.60, (244, 216, 146)), (.82, (206, 146, 70)), (1.12, (120, 70, 36))])
    hi = (.62 * np.clip(light, 0, 1))[..., None]
    col = (gold * (1 - hi) + np.array([255, 248, 222]) * hi) * (1 - .58 * np.clip(-light, 0, 1)[..., None])
    rng = np.random.default_rng(4)
    grain = nd.gaussian_filter(rng.normal(size=(H, W)), (1.0, 7)) * 9
    col += grain[..., None]
    # 明るい細い縁
    edge = np.clip(1 - np.abs(dist - 1.4) / 1.3, 0, 1) * (light > -.15)
    col = col * (1 - .35 * edge[..., None]) + np.array([255, 250, 222]) * .35 * edge[..., None]
    # 罫の中央の宝石
    gem = (np.abs(xx - MID) + np.abs(yy - cy)) < 19
    k = np.clip(1.1 - (yy - cy + 19) / 46, .4, 1.1) + .35 * ((xx - MID) < 0)
    col[gem] = (np.array([70, 226, 206]) * k[..., None])[gem]

    # 下敷き: 濃い縁取り → 青緑のにじみ → 落ち影
    out = nd.distance_transform_edt(full < .5)
    rim = np.clip(9.5 - out, 0, 1)
    glow = nd.gaussian_filter(full, 34) * .85
    shadow = nd.shift(nd.gaussian_filter(np.maximum(rim, full), 9), (12, 0), order=1) * .85
    rgb = np.zeros((H, W, 3), np.float32)
    a = np.zeros((H, W), np.float32)

    def over(c, al):
        nonlocal rgb, a
        na = al + a * (1 - al)
        rgb = (np.asarray(c, np.float32) * al[..., None] + rgb * (a * (1 - al))[..., None]) / np.maximum(na, 1e-4)[..., None]
        a = na

    over((30, 120, 118), np.clip(glow * .55, 0, 1))
    over((3, 12, 16), np.clip(shadow, 0, 1))
    over((34, 20, 12), rim)
    over(np.clip(col, 0, 255), full)
    img = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), a * 255]).astype(np.uint8), "RGBA")
    img = img.crop(img.getbbox())
    img.save(OUT)
    print(img.size, OUT)


if __name__ == "__main__":
    main()
