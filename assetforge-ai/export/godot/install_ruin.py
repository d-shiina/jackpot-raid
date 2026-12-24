"""焼き上げた遺跡の部品を、ゲームの assets/ に置く。

使い方: python install_ruin.py <組ごとのフォルダ（part.glb と paint.png）> <ゲームのフォルダ>
行商人は merchant_owl（フクロウの旅商人）を使い、部品の名前を merchant_* に直して置く。
"""
import json
import shutil
import struct
import sys
from pathlib import Path

GROUPS = ("hall", "relics", "debris", "green", "treasure", "camp", "forge", "gate", "walls", "shop", "wares", "map", "marks", "nature")
SHADERS = ("af_paint", "af_glow", "af_crystal", "af_foliage", "af_floor", "af_ground")


def rename(data: bytes, old: str, new: str) -> bytes:
    size = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    for kind in ("nodes", "meshes"):
        for item in doc[kind]:
            item["name"] = item["name"].replace(old, new)
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    rest = data[20 + size:]
    return data[:8] + struct.pack("<II", 20 + len(text) + len(rest), len(text)) + b"JSON" + text + rest


def main(src: Path, game: Path) -> None:
    models, art = game / "assets/models/ruin", game / "assets/art/ruin"
    models.mkdir(parents=True, exist_ok=True)
    art.mkdir(parents=True, exist_ok=True)
    for group in GROUPS + ("merchant",):
        made = src / ("merchant_owl" if group == "merchant" else group)
        data = (made / "part.glb").read_bytes()
        (models / f"{group}.glb").write_bytes(rename(data, "owl_", "merchant_") if group == "merchant" else data)
        shutil.copy(made / "paint.png", art / f"{group}.png")
    for name in SHADERS:
        shutil.copy(Path(__file__).with_name(f"{name}.gdshader"), game / "shaders")


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
