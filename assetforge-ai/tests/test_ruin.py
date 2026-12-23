"""遺跡の小物が、ゲームの PropLib と同じ名前・原点・大きさで作られるか。"""
import json
import struct
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
BLENDER = Path("/Applications/Blender.app/Contents/MacOS/Blender")
# 部品: (横の半幅の上限, 下端, 上端, 三角形の上限)。置き場所を変えずに差し替えるための目安
PROPS = {
    "hall": {"wall_arch": (2.6, 0, 5.75, 6000), "pillar": (.8, 0, 5.1, 6000), "pillar_glyph": (.8, 0, 5.1, 8000)},
    "relics": {"gear_giant": (4.7, -4.7, 4.7, 13000), "gear_a": (1.1, -1.1, 1.1, 10000), "brazier": (.5, 0, 1.45, 5000), "banner": (.9, -3.5, .1, 4000)},
    "debris": {"curb": (1.25, 0, .42, 600), "pillar_broken": (1.5, -.2, 3.5, 6000), "wall_low": (1.7, -.2, 1.3, 4000), "rubble_a": (1.3, -.2, .8, 3000),
               "rubble_b": (1.3, -.2, 1.1, 3000), "rubble_c": (1.2, -.2, 1.1, 3000), "crystal_teal": (.9, -.3, 1.6, 5000), "stele": (1.4, -.3, 3.5, 9000)},
    "green": {"ginkgo_tree": (2.7, -.3, 6.1, 12000), "bush": (1.2, -.3, 1.2, 3000), "ivy": (1.0, -2.0, .5, 3000), "grass_tuft": (.4, 0, .5, 60)},
}
KNOWN = {"af_stone", "af_metal", "af_leaf", "af_cloth", "af_glow", "af_crystal", "af_foliage"}

pytestmark = [pytest.mark.blender, pytest.mark.skipif(not BLENDER.exists(), reason="Blender がない")]


@pytest.mark.parametrize("group", PROPS)
def test_props_fit_the_same_places(group, tmp_path):
    run = subprocess.run([BLENDER, "-b", "--factory-startup", "--python", ROOT / "engine/run_altar.py", "--",
                          ROOT / "engine/specs/ruin/ruin_wind.json", group, tmp_path, "256"], capture_output=True, text=True, timeout=120)
    glb = tmp_path / "part.glb"
    assert glb.exists() and (tmp_path / "paint.png").exists(), run.stdout[-1500:] + run.stderr[-1500:]
    data = glb.read_bytes()
    doc = json.loads(data[20:20 + struct.unpack("<I", data[12:16])[0]])
    assert {m["name"] for m in doc["materials"]} <= KNOWN
    made = {n["name"]: doc["meshes"][n["mesh"]]["primitives"] for n in doc["nodes"]}
    assert set(made) == set(PROPS[group])
    for name, prims in made.items():
        half, low, high, most = PROPS[group][name]
        box = [doc["accessors"][p["attributes"]["POSITION"]] for p in prims]
        assert max(max(abs(b["min"][0]), abs(b["max"][0])) for b in box) <= half, name
        assert min(b["min"][1] for b in box) >= low - .02 and max(b["max"][1] for b in box) <= high, name
        assert sum(doc["accessors"][p["indices"]]["count"] for p in prims) / 3 <= most, name
