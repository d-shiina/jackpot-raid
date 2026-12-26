"""縦役（共鳴）・複合役・FULL BOARD の調整値（data/resonance.tres）を下の表から生成する。数値はこの表で直す（docs/RESONANCE.md）。
使い方: python3 tools/data/gen_resonance.py
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# 絵柄, 共鳴の説明, 共鳴の効果, FULL BOARD の報酬
EFFECTS = [
    ("sword", "剣の役の 40% の追加攻撃", {"attack_percent": 40}, {"attack": 360}),
    ("bolt", "雷の役の 40% の追加雷撃、魔力 +1", {"attack_percent": 40, "mana": 1}, {"attack": 1400, "others_percent": 100, "mana": 3}),
    ("skull", "HP を 3 払い、ドクロの役と同じ威力の攻撃", {"attack_percent": 100, "self_damage": 3}, {"attack": 900, "self_damage": 12}),
    ("shield", "盾の役の 40% の追加ブロック", {"block_percent": 40}, {"block": 360}),
    ("heart", "最大 HP の 8% を回復", {"heal_percent": 8}, {"heal_percent": 100, "block": 60}),
    ("gem", "この戦闘で得るゴールド +4%", {"gold_percent": 4}, {"gem": 50, "gold_percent": 40, "attack": 60}),
    ("wild", "次に成立する通常役の威力 +30%、魔力 +1", {"next_role_percent": 30, "mana": 1}, {}),
    ("bar", "この回転の攻撃力 +50%", {"spin_attack_percent": 50}, {"attack": 800}),
    ("seven", "RUSH 中はストック +1、通常時は次の RUSH をストック 1 つで始める", {"rush_stock": 1}, {"attack": 1200}),
    ("rainbow_seven", "威力 60 の虹の一撃、魔力 +3", {"strike_power": 60, "mana": 3}, {"attack": 1600, "others_percent": 100}),
]

TOP, CENTER, BOTTOM, DOWN, UP, V0, V1, V2 = (1 << i for i in range(8))
# 並びが優先順。id, 名称, 説明, 倍率 %, 条件
FORMATIONS = [
    ("full_board", "FULL BOARD", "9 マスすべてが同じ絵柄（ワイルド混じりも可）。ラインの代わりに専用の報酬", 100, {"full": "true"}),
    ("x", "X FORMATION", "斜め 2 本", 200, {"all_of": DOWN | UP}),
    ("cross", "CROSS", "中段の横と、中央リールの縦", 175, {"all_of": CENTER | V1}),
    ("t", "T FORMATION", "中央リールの縦と、上段または下段の横", 150, {"all_of": V1, "any_of": TOP | BOTTOM}),
    ("triple", "TRIPLE LINE", "同じ絵柄が 3 ライン", 150, {"min_lines": 3}),
    ("double", "DOUBLE LINE", "同じ絵柄が 2 ライン", 120, {"min_lines": 2}),
]
RULES = {
    "perfect_add_percent": 50, "perfect_mana": 1, "vertical_max_wild": 1, "full_max_wild": 5,
    "mana_turn_cap": 3, "heal_turn_cap_percent": 30, "gold_battle_cap": 40, "rush_stock_battle_cap": 2,
    "full_repeat_percent": "PackedInt32Array(100, 80)",
}

lines = ['[gd_resource type="Resource" script_class="ResonanceRules" format=3]', "",
         '[ext_resource type="Script" path="res://src/data/resonance/resonance_rules.gd" id="1"]',
         '[ext_resource type="Script" path="res://src/data/resonance/resonance_effect.gd" id="2"]',
         '[ext_resource type="Script" path="res://src/data/resonance/formation_data.gd" id="3"]', ""]
for sym, text, eff, full in EFFECTS:
    lines += [f'[sub_resource type="Resource" id="e_{sym}"]', 'script = ExtResource("2")', f'symbol = &"{sym}"', f'description = "{text}"']
    lines += [f"{k} = {v}" for k, v in eff.items()] + [f"full_{k} = {v}" for k, v in full.items()] + [""]
for fid, label, text, pct, cond in FORMATIONS:
    lines += [f'[sub_resource type="Resource" id="f_{fid}"]', 'script = ExtResource("3")', f'id = &"{fid}"', f'label = "{label}"',
              f'description = "{text}"', f"percent = {pct}"] + [f"{k} = {v}" for k, v in cond.items()] + [""]
lines += ["[resource]", 'script = ExtResource("1")',
          'effects = Array[ExtResource("2")]([%s])' % ", ".join(f'SubResource("e_{e[0]}")' for e in EFFECTS),
          'formations = Array[ExtResource("3")]([%s])' % ", ".join(f'SubResource("f_{f[0]}")' for f in FORMATIONS)]
lines += [f"{k} = {v}" for k, v in RULES.items()]
(ROOT / "data/resonance.tres").write_text("\n".join(lines) + "\n")
print(f"{len(EFFECTS)} effects, {len(FORMATIONS)} formations")
