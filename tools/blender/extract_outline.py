"""原画（assets/art/cabinet/sky_cabinet.png）から筐体上部の外形を読み取り、JSON に書き出す。

使い方: python3 tools/blender/extract_outline.py   （Pillow と numpy が必要）
出力:   tools/blender/sky_cabinet_outline.json
原画を差し替えたらこれを実行し直してから build_cabinet_sky.py を実行する。

原画は少し右から見た絵なので、正面の中心（窓枠の中心）から左半分の輪郭だけを使い、
モデル側で左右対称に写す。
"""
import json
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "..", "assets", "art", "cabinet", "sky_cabinet.png")
OUT = os.path.join(HERE, "sky_cabinet_outline.json")

CENTER_X = 684      # 正面の中心（窓枠の中心）
BODY_BOTTOM = 712   # 上部と操作台の境目
SHOULDER_Y = 236    # ここより上は「上辺」、下は「左辺」として読む
INSET = 4           # 白い背景を拾わないよう内側へ寄せる量
STEP = 10


def main():
    img = np.asarray(Image.open(SRC).convert("RGB")).astype(int)
    h, w = img.shape[:2]
    mask = img.min(axis=2) < 235
    pts = []
    # 左辺: 下から上へ
    for y in range(BODY_BOTTOM, SHOULDER_Y - 1, -STEP):
        xs = np.where(mask[y])[0]
        pts.append([int(xs.min()) + INSET, y])
    # 上辺: 左から中心へ
    x0 = pts[-1][0] + STEP
    for x in list(range(x0, CENTER_X, STEP)) + [CENTER_X]:
        top = int(np.argmax(mask[:, x]))
        top = min(top + INSET, SHOULDER_Y)
        pts.append([x, top])
    json.dump({"image_size": [w, h], "center_x": CENTER_X, "body_bottom": BODY_BOTTOM, "left_half": pts}, open(OUT, "w"))
    print("wrote", OUT, len(pts), "points")


if __name__ == "__main__":
    main()
