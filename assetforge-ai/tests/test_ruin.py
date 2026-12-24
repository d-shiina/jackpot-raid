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
    # ここから下の上限は、もとの部品の大きさに少し余裕を足したもの
        "treasure": {"chest_base": (1.04, -0.25, 1.26, 8500), "chest_lid": (1.00, -0.40, 0.85, 5000), "coin_pile": (1.00, -0.29, 0.69, 9000), "coins_scatter": (0.98,
        -0.25, 0.50, 3500), "vase_a": (0.59, -0.25, 1.34, 4000), "vase_b": (0.52, -0.25, 1.60, 5000), "goblet": (0.29, -0.25, 0.75, 1500)},
        "camp": {"tent": (2.22, -0.31, 2.51, 7500), "campfire": (1.13, -0.31, 0.92, 7500), "pot_tripod": (0.97, -0.27, 2.28, 4000), "log_seat": (1.12, -0.27, 1.10,
        3500), "backpack": (0.65, -0.25, 1.34, 5000), "bedroll": (0.67, -0.27, 0.75, 2500), "crate": (0.56, -0.25, 1.13, 4500), "barrel": (0.56, -0.25, 1.30, 4500),
        "lantern": (0.39, -0.25, 1.16, 2500)},
        "forge": {"furnace": (1.73, -0.25, 5.01, 7000), "anvil": (0.97, -0.25, 1.42, 2500), "hammer": (0.40, -0.25, 1.33, 1500), "workbench": (2.28, -0.26, 1.45,
        4000), "tools_set": (0.85, -0.26, 0.62, 3000), "tool_rack": (1.25, -0.27, 1.53, 3000)},
        "gate": {"seal_gate": (5.82, -0.27, 8.28, 18000), "seal_disc": (2.35, -2.45, 2.55, 7000), "gear_b": (1.14, -1.25, 1.35, 9500), "steps": (1.95, -0.26, 1.36,
        1500), "dais": (2.55, -0.26, 1.11, 5500), "plinth": (0.76, -0.26, 1.07, 1000)},
        "walls": {"wall_ruin": (2.21, -0.35, 3.15, 4000), "arch_gate": (3.31, -0.42, 6.17, 8500), "cliff_wall": (5.18, -7.27, 6.29, 10500), "floor_tile": (4.85,
        -0.55, 0.37, 500)},
        "shop": {"shop_shelf": (5.24, -0.31, 5.85, 14500), "shop_awning": (2.85, -1.91, 1.01, 9000)},
        "merchant": {"merchant_body": (1.35, -0.25, 2.71, 14500), "merchant_head": (1.01, -1.06, 1.59, 9500), "merchant_arm": (0.45, -0.25, 1.60, 5500)},
        # 行商人の新しい案（フクロウ）。置き場所は merchant と同じ
        "merchant_owl": {"owl_body": (1.50, -0.25, 3.05, 21000), "owl_head": (1.35, -1.06, 1.95, 9500), "owl_arm": (0.75, -0.25, 1.60, 5500)},
        # 行商人の新しい案（石の精）
        "merchant_spirit": {"spirit_body": (1.35, -0.25, 3.05, 23000), "spirit_head": (1.30, -1.06, 1.65, 11000), "spirit_arm": (0.50, -0.25, 1.60, 5500)},
        "wares": {"item_stand": (0.59, -0.25, 0.45, 1500), "item_potion": (0.54, -0.25, 1.35, 3000), "item_board": (0.70, -0.25, 1.18, 3500), "item_reel": (0.67,
        -0.27, 1.23, 4500)},
        "map": {"map_room": (2.07, -3.17, 0.36, 4500), "map_parapet": (1.09, -0.26, 1.31, 1000), "map_bridge": (0.86, -0.71, 0.56, 1000), "map_step": (0.94, -0.82,
        0.56, 1000), "map_post": (1.02, -4.15, 0.71, 1500)},
        "marks": {"marker_battle": (0.97, -0.25, 2.45, 2500), "marker_elite": (1.04, -0.27, 2.91, 10000), "marker_shop": (1.38, -0.25, 2.27, 4000), "marker_rest":
        (1.60, -0.29, 1.78, 10000), "marker_treasure": (1.09, -0.25, 1.58, 16000), "marker_event": (0.94, -0.27, 2.49, 9000)},
        "nature": {"round_tree": (2.27, -0.37, 5.21, 7000), "ginkgo_branch": (3.26, -1.47, 1.57, 2500), "flowers": (0.45, -0.25, 0.70, 1500), "moss_edge": (0.81,
        -0.60, 0.46, 500), "fallen_leaves": (1.20, -0.26, 0.43, 500), "rock_a": (1.32, -0.33, 1.42, 2000), "rock_b": (1.16, -0.36, 2.00, 1500), "pebbles": (0.74,
        -0.26, 0.43, 4000), "crystal_purple": (0.73, -0.32, 1.49, 3000), "crystal_shard": (0.25, -0.49, 0.65, 500)},
    # 石の番人（敵の見本）。5m で作り、ゲームで 1/5 にする
    "mosslim": {"mos_body": (1.7, .2, 2.6, 7000), "mos_head": (1.8, 2.1, 4.3, 11000), "mos_eye_l": (1.7, 2.4, 3.4, 1800), "mos_eye_r": (1.7, 2.4, 3.4, 1800), "mos_arm_l": (2.7, .3, 2.0, 4300), "mos_arm_r": (2.7, .3, 2.0, 4300),
                "mos_foot_l": (1.6, -.1, .6, 2400), "mos_foot_r": (1.6, -.1, .6, 2400), "mos_leaf_l": (2.2, 3.6, 5.6, 1400), "mos_leaf_r": (2.4, 3.6, 5.8, 1400), "mos_flower": (1.6, 2.8, 4.1, 1400)},
    "wisp": {"wisp_lamp": (2.0, .7, 4.5, 13000), "wisp_body": (1.3, 1.1, 3.4, 3100), "wisp_eye_l": (1.4, 2.0, 2.9, 1800), "wisp_eye_r": (1.4, 2.0, 2.9, 1800), "wisp_tail": (.6, -.8, 1.2, 2800),
             "wisp_hand_l": (2.5, .8, 2.1, 3200), "wisp_hand_r": (2.5, .8, 2.1, 3200), "wisp_orb": (.4, -.5, .2, 1100)},
    "guard": {"guard_body": (1.6, -.1, 5.4, 22000), "guard_arm_l": (1.9, -3.2, 1.3, 15000), "guard_arm_r": (1.9, -3.2, 1.3, 15000), "guard_halo": (2.2, -2.2, 2.2, 5000)},
}
KNOWN = {"af_stone", "af_metal", "af_leaf", "af_cloth", "af_glow", "af_crystal", "af_foliage", "af_enamel", "af_floor", "af_flame", "af_jelly", "map_link"}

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
