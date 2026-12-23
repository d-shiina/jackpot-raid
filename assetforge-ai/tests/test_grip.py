"""握る手の形（grip）が、元のモデルを壊さずに足されているか。"""
import json
import math
import os
import struct
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
BLENDER = Path("/Applications/Blender.app/Contents/MacOS/Blender")
MODELS = Path(os.environ.get("AF_MODELS", ROOT.parent / "assets/models"))     # モデルが別の場所にあるときは AF_MODELS で渡す
pytestmark = [pytest.mark.blender, pytest.mark.skipif(not BLENDER.exists() or not (MODELS / "player_mage.glb").exists(), reason="Blender かモデルがない")]


def _load(path):
    d = path.read_bytes()
    n = struct.unpack("<I", d[12:16])[0]
    return json.loads(d[20:20 + n]), d[28 + n:]


def _vec3(doc, data, i):
    a = doc["accessors"][i]
    at = doc["bufferViews"][a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)
    return list(struct.iter_unpack("<3f", data[at:at + a["count"] * 12]))


@pytest.mark.parametrize("name", ["explorer", "mage"])
def test_grip_only_moves_the_right_hand(name, tmp_path):
    src, dst = MODELS / f"player_{name}.glb", tmp_path / "out.glb"
    run = subprocess.run([BLENDER, "-b", "--factory-startup", "--python", ROOT / "engine/grip.py", "--", src, dst], capture_output=True, text=True, timeout=120)
    line = [x for x in run.stdout.splitlines() if x.startswith("GRIP ")]
    assert line and dst.exists(), run.stdout[-1500:] + run.stderr[-1500:]
    handle = json.loads(line[0][5:])["model"]
    old, old_bin = _load(src)
    new, new_bin = _load(dst)
    assert new_bin[:old["buffers"][0]["byteLength"]] == old_bin[:old["buffers"][0]["byteLength"]]   # 元の形・骨・動き・塗りはそのまま
    assert new["animations"] == old["animations"] and new["skins"] == old["skins"]
    assert new["meshes"][0]["extras"]["targetNames"] == ["grip"]
    moved, stretch = 0, []
    for p in new["meshes"][0]["primitives"]:
        for pos, d in zip(_vec3(new, new_bin, p["attributes"]["POSITION"]), _vec3(new, new_bin, p["targets"][0]["POSITION"])):
            size = sum(x * x for x in d) ** .5
            if size > 1e-6:
                moved += 1
                assert size < .08
                assert sum((a - b) ** 2 for a, b in zip(pos, handle)) ** .5 < .12     # 手のまわりだけ
        a = new["accessors"][p["indices"]]
        at = new["bufferViews"][a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)
        index = struct.unpack_from(f"<{a['count']}{ {5123: 'H', 5125: 'I'}[a['componentType']] }", new_bin, at)
        old_pos, delta = _vec3(new, new_bin, p["attributes"]["POSITION"]), _vec3(new, new_bin, p["targets"][0]["POSITION"])
        for i in range(0, len(index), 3):
            for u, v in ((0, 1), (1, 2), (2, 0)):
                u, v = index[i + u], index[i + v]
                if any(delta[u]) or any(delta[v]):
                    before = [x - y for x, y in zip(old_pos[u], old_pos[v])]
                    after = [x + y - z for x, y, z in zip(before, delta[u], delta[v])]
                    if math.hypot(*before) > .0008:
                        stretch.append(math.hypot(*after) / math.hypot(*before))
    assert 300 < moved < 2500
    # 指が折れたり、つぶれたりしていない（皮の辺の伸び縮みが半分〜2 倍に収まる。折れていた版は 1.4〜2.2% がはみ出した）
    assert sum(x < .5 or x > 2 for x in stretch) / len(stretch) < .006
