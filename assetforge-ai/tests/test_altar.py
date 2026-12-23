"""祭壇の部品セットが、ゲームの取り決め（名前・材質・窓の寸法）を守っているか。"""
import json
import struct
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
BLENDER = Path("/Applications/Blender.app/Contents/MacOS/Blender")
PARTS = {
    "deck": {"body", "circuit_shard", "circuit_main", "circuit_wings", "circuit_reel_0", "circuit_reel_1", "circuit_reel_2"},
    "frame": {"reel"},
    "core": {"core_base", "core_outer", "core_inner", "core_emblem", "core_crystal", "core_petal"},
    "button": {"button_base", "button_cap"},
    "shard": {"socket", "shard", "shard_glyph", "counter"},
    "dial": {"board"},
}
LIT = {"core_outer": "rune", "button_base": "rune", "shard_glyph": "rune", "core_crystal": "shell", "button_cap": "shell", "shard": "shell",
       "core_emblem": "emblem", "reel": "gem", "circuit_main": "circuit"}


KNOWN = {"gem", "shell", "emblem", "rune", "circuit", "af_stone", "af_metal", "af_enamel", "af_leaf", "af_glow", "af_flow"}


def _build(style, part, out):
    run = subprocess.run([BLENDER, "-b", "--factory-startup", "--python", ROOT / "engine/run_altar.py", "--",
                          ROOT / f"engine/specs/altar/altar_{style}.json", part, out, "256"], capture_output=True, text=True, timeout=120)
    glb = out / "part.glb"
    assert glb.exists() and (out / "paint.png").exists(), run.stdout[-1500:] + run.stderr[-1500:]
    data = glb.read_bytes()
    doc = json.loads(data[20:20 + struct.unpack("<I", data[12:16])[0]])
    mesh = {n["name"]: doc["meshes"][n["mesh"]] for n in doc["nodes"]}
    names = {k: {doc["materials"][p["material"]]["name"] for p in m["primitives"]} for k, m in mesh.items()}
    assert set().union(*names.values()) <= KNOWN
    return doc, mesh, names


pytestmark = [pytest.mark.blender, pytest.mark.skipif(not BLENDER.exists(), reason="Blender がない")]


CASES = [("plain", "frame")] + [(s, p) for s in ("origin", "wind", "star", "ember") for p in PARTS if p != "frame"]


@pytest.mark.parametrize("style,part", CASES)
def test_part_is_independent(style, part, tmp_path):
    """パーツは 1 つだけで作れて、名前と材質が取り決めどおり。"""
    doc, mesh, names = _build(style, part, tmp_path)
    assert set(mesh) == PARTS[part]
    for node, material in LIT.items():
        if node in mesh:
            assert material in names[node], node
    if part == "core":
        assert "af_glow" in names["core_petal"]          # 開いたときに見える光
    if part == "frame":                                  # 目押しの基準の印は左右対称
        mark = [p for p in mesh["reel"]["primitives"] if doc["materials"][p["material"]]["name"] == "gem"]
        box = doc["accessors"][mark[0]["attributes"]["POSITION"]]
        assert box["min"][0] == pytest.approx(-box["max"][0], abs=1e-3)


@pytest.mark.parametrize("style", ["wind", "star"])
def test_set_grows_in_three_steps(style, tmp_path):
    _, mesh, _ = _build(style, "set", tmp_path)
    assert {n.split("_")[1] for n in mesh} == {"2", "3", "5"}
    assert not any(n.startswith("rise") for n in mesh)   # リールは筐体と別物。飾りを付けない
