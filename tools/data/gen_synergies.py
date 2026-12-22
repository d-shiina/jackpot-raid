"""シナジーの定義（data/synergies/*.tres）を下の表から生成する。数値はこの表で直す（docs/REEL_CUSTOMIZATION.md）。
使い方: python3 tools/data/gen_synergies.py
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "data/synergies"

# id, 名称, 並び, 上限, 色, 説明, 効果
TABLE = [
    ("thunder_chain", "雷鳴連鎖", ["bolt"] * 3, 2, (1.0, 0.88, 0.3), "雷属性ダメージ +{role}%", {"role_power": {"bolt": 30}}),
    ("capacitor", "蓄電回路", ["bolt", "gem", "bolt"], 2, (0.45, 0.95, 1.0), "雷攻撃時に {chance}% で追加攻撃（威力 {power}%）",
     {"follow_role": "bolt", "follow_chance_bp": 2000, "follow_power_percent": 100, "follow_symbol": "bolt"}),
    ("sword_dance", "剣の舞", ["sword"] * 3, 2, (0.82, 0.9, 1.0), "剣のダメージ +{role}%", {"role_power": {"sword": 25}}),
    ("magic_sword", "魔剣", ["sword", "bolt", "sword"], 2, (0.75, 0.6, 1.0), "剣攻撃時に {power}% の雷属性の追加ダメージ",
     {"follow_role": "sword", "follow_chance_bp": 10000, "follow_power_percent": 20, "follow_symbol": "bolt"}),
    ("iron_wall", "鉄壁", ["shield"] * 3, 2, (0.4, 0.9, 0.6), "盾のブロック +{role}%", {"role_power": {"shield": 30}}),
    ("counter_stance", "反撃の構え", ["shield", "sword", "shield"], 2, (1.0, 0.6, 0.35), "防いだダメージの {counter}% を反撃", {"counter_percent": 50}),
    ("guardian_prayer", "守護の祈り", ["shield", "heart", "shield"], 2, (0.6, 1.0, 0.85), "回復量の {block}% のブロックを得る", {"heal_to_block_percent": 50}),
    ("life_cycle", "生命循環", ["heart"] * 3, 2, (1.0, 0.45, 0.5), "ハートの回復 +{role}%", {"role_power": {"heart": 30}}),
    ("greed", "強欲", ["gem"] * 3, 2, (0.35, 1.0, 0.8), "戦闘で得るゴールド +{gold}%", {"gold_percent": 25}),
]


def val(v):
    if isinstance(v, dict):
        return "{" + ", ".join(f'&"{k}": {x}' for k, x in v.items()) + "}"
    return f'&"{v}"' if isinstance(v, str) else str(v)


OUT.mkdir(parents=True, exist_ok=True)
for i, (sid, name, pat, cap, col, text, eff) in enumerate(TABLE):
    lines = ['[gd_resource type="Resource" script_class="SynergyData" format=3]', "",
             '[ext_resource type="Script" path="res://src/data/synergy_data.gd" id="1"]', "", "[resource]", 'script = ExtResource("1")',
             f'id = &"{sid}"', f'display_name = "{name}"', f'effect_template = "{text}"', f"order = {(i + 1) * 10}",
             "color = Color(%s, %s, %s, 1)" % col, "pattern = Array[StringName]([%s])" % ", ".join(f'&"{p}"' for p in pat),
             "allow_reverse = true", f"max_stacks = {cap}"] + [f"{k} = {val(v)}" for k, v in eff.items()]
    (OUT / f"{sid}.tres").write_text("\n".join(lines) + "\n")
print(f"{len(TABLE)} synergies")
