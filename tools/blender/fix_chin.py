"""主人公の顎を頭の骨だけで動かす後処理（D-072）。

build_character.py は首と頭の境目を高さだけで決めるので、顎先が半分だけ首に付いていき、
頭が傾くと顎が下へ引っぱられて角ばる。前へ出ている顎の肌だけを、頭に付け直す。
頂点の位置や絵は変えない。何度通しても結果は同じ。

使い方: python3 tools/blender/fix_chin.py assets/models/player_explorer.glb explorer   （mage も同じ。要 numpy pillow）
"""
import io
import json
import struct
import sys

import numpy as np
from PIL import Image

CHIN = {"explorer": .720, "mage": .695}   # 顎先の下の面の高さ（身長 1）
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def main(path, name):
    raw = bytearray(open(path, "rb").read())
    size = struct.unpack_from("<I", raw, 12)[0]
    gltf = json.loads(raw[20:20 + size])
    body = memoryview(raw)[28 + size:]

    def view(i):
        a = gltf["accessors"][i]
        v = gltf["bufferViews"][a["bufferView"]]
        t, n = np.dtype(TYPES[a["componentType"]]), WIDTH[a["type"]]
        return np.ndarray((a["count"], n), t, buffer=body, offset=v.get("byteOffset", 0) + a.get("byteOffset", 0),
                          strides=(v.get("byteStride", t.itemsize * n), t.itemsize))

    def picture(material):
        t = gltf["materials"][material]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        v = gltf["bufferViews"][gltf["images"][gltf["textures"][t]["source"]]["bufferView"]]
        at = v.get("byteOffset", 0)
        return np.asarray(Image.open(io.BytesIO(body[at:at + v["byteLength"]])).convert("RGB")).astype(int)

    head = [gltf["nodes"][n].get("name") for n in gltf["skins"][0]["joints"]].index("Head")
    chin = CHIN[name]
    for mesh in gltf["meshes"]:
        for prim in mesh["primitives"]:
            at = prim["attributes"]
            pos, uv, joints, weights = (view(at[k]) for k in ("POSITION", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0"))
            img = picture(prim["material"])
            c = img[(uv[:, 1] * img.shape[0]).astype(int) % img.shape[0], (uv[:, 0] * img.shape[1]).astype(int) % img.shape[1]]
# 肌の色だけ（赤いスカーフ・金の髪留め・髪を除く）
            skin = (c[:, 0] > 140) & (c[:, 0] - c[:, 1] > 8) & (c[:, 1] > c[:, 0] * .62) & (c[:, 1] > c[:, 2]) & (c[:, 2] > c[:, 0] * .42)
            x, y, z = pos.T
            want = skin * (np.abs(x) < .075) * smooth(.015, .05, z) * smooth(chin - .035, chin - .012, y)
            w = weights.astype(float)
            w /= w.sum(1, keepdims=True)
            changed = 0
            for i in np.nonzero(want > 0)[0]:
                slot = np.nonzero((joints[i] == head) & (w[i] > 0))[0]
                slot = slot[0] if len(slot) else w[i].argmin()
                now = w[i, slot] if joints[i, slot] == head else 0.0
                if now >= want[i] - 1e-4:
                    continue
                w[i, slot] = 0
                w[i] *= (1 - want[i]) / max(w[i].sum(), 1e-9)
                joints[i, slot], w[i, slot] = head, want[i]
                changed += 1
            top = 1.0 if weights.dtype == np.float32 else np.iinfo(weights.dtype).max
            touched = np.nonzero(want > 0)[0]
            if top == 1.0:
                weights[touched] = w[touched]
            else:
                q = np.floor(w[touched] * top)
                q[np.arange(len(q)), q.argmax(1)] += top - q.sum(1)
                weights[touched] = q
            print(f"{path} {gltf['materials'][prim['material']]['name']}: 顎 {len(touched)} 点のうち {changed} 点を直した")
    open(path, "wb").write(raw)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
