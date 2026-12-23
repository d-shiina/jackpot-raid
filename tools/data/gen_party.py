"""協力の調整値（data/party_rules.tres）を下の表から生成する。数値はこの表で直す（docs/MULTIPLAYER.md）。
使い方: python3 tools/data/gen_party.py
"""
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "data/party_rules.tres"

# 人数（1, 2, 3, 4 人）ごとの値
RULES = {
    "enemy_hp_percent": [100, 195, 235, 305],
    "enemy_attack_percent": [100, 155, 150, 165],
    "break_percent": [100, 170, 240, 300],
    "targets": [1, 1, 2, 2],
    "ally_attack_by_act": [100, 165, 480],
    "ally_hp_by_act": [100, 145, 270],
}
REVIVE = 30
AID = {"aid_percent": 125, "rescue_hp_percent": 30, "ally_aid_hp_percent": 50}

# id, 名前, 見た目, 色, 前衛, 狙う役, 目押し%, 誤差, HP%, 攻撃%, 防御の目安%
ALLIES = [
    ("stargazer", "星読みの魔法使い", "mage", (1, 1, 1), False, ["bolt", "bolt", "gem"], 50, 300, 90, 100, 45),
    ("shieldbearer", "遺跡の盾守", "explorer", (0.62, 0.80, 1.0), True, ["shield", "sword", "shield"], 50, 300, 125, 85, 30),
    ("gearhand", "歯車の治療師", "mage", (1.0, 0.80, 0.55), False, ["heart", "sword", "bolt"], 50, 300, 100, 90, 45),
]

# id, 名前, 説明, 対象の役（辞書ならキャラクターごとの担当）, 人数（0 = 全員）, group, 追撃%, ブロック, ブレイク[, 回復]
LINKS = [
    ("ultimate", "究極共鳴", "全員が大当たり。大当たりのダメージの 100% の追撃", ["seven", "rainbow_seven"], 0, "jackpot", 100, 0, 30),
    ("double_jackpot", "ダブルジャックポット", "2 人以上が大当たり。大当たりのダメージの 50% の追撃", ["seven", "rainbow_seven"], 2, "jackpot", 50, 0, 20),
    ("resonance", "全員共鳴", "全員が同じ役を成立。その役のダメージの 40% の追撃と、全員にブロック 4", [], 0, "role", 40, 4, 15),
    ("spellblade", "雷光剣", "剣士が剣、魔法使いが雷を成立。剣と雷のダメージの 30% の追撃", {"explorer": "sword", "mage": "bolt"}, 2, "pair", 30, 0, 10),
    ("sanctified_guard", "祈りの盾", "剣士が盾、魔法使いがハートを成立。全員にブロック 3 と回復 3", {"explorer": "shield", "mage": "heart"}, 2, "pair", 0, 3, 0, 3),
    ("star_offering", "星への供物", "剣士がドクロ、魔法使いが宝石を成立。ドクロのダメージの 40% の追撃", {"explorer": "skull", "mage": "gem"}, 2, "pair", 40, 0, 6),
    ("linked_bolt", "連携雷撃", "2 人以上が雷を成立。雷のダメージの 25% の追撃", ["bolt"], 2, "role", 25, 0, 8),
    ("joint_guard", "共同防衛", "2 人以上が盾を成立。全員にブロック 4", ["shield"], 2, "", 0, 4, 0),
]


def names(v):
    return "Array[StringName]([%s])" % ", ".join(f'&"{x}"' for x in v)


out = ['[gd_resource type="Resource" script_class="PartyRules" format=3]', "",
       '[ext_resource type="Script" path="res://src/data/party/party_rules.gd" id="1"]',
       '[ext_resource type="Script" path="res://src/data/party/ally_data.gd" id="2"]',
       '[ext_resource type="Script" path="res://src/data/party/party_link_data.gd" id="3"]', ""]
for i, (aid, name, char, col, front, fav, aim, err, hp, atk, grd) in enumerate(ALLIES):
    out += [f'[sub_resource type="Resource" id="a{i}"]', 'script = ExtResource("2")', f'id = &"{aid}"', f'display_name = "{name}"',
            f'character = &"{char}"', "tint = Color(%s, %s, %s, 1)" % col, f"front = {str(front).lower()}", f"favors = {names(fav)}",
            f"aim_percent = {aim}", f"aim_error_mk = {err}", f"hp_percent = {hp}", f"attack_percent = {atk}", f"guard_percent = {grd}", ""]
for i, (lid, name, text, roles, n, group, strike, block, brk, *more) in enumerate(LINKS):
    out += [f'[sub_resource type="Resource" id="l{i}"]', 'script = ExtResource("3")', f'id = &"{lid}"', f'label = "{name}"',
            f'description = "{text}"', f"roles = {names([] if isinstance(roles, dict) else roles)}", "pair = {%s}" % ", ".join(f'"{k}": "{v}"' for k, v in roles.items()) if isinstance(roles, dict) else "pair = {}", f"members = {n}", f'group = &"{group}"', f"strike_percent = {strike}",
            f"block = {block}", f"break_points = {brk}", f"heal = {more[0] if more else 0}", ""]
out += ["[resource]", 'script = ExtResource("1")']
out += [f"{k} = PackedInt32Array({', '.join(map(str, v))})" for k, v in RULES.items()]
out += [f"revive_percent = {REVIVE}",
        *[f"{k} = {v}" for k, v in AID.items()],
        'allies = Array[ExtResource("2")]([%s])' % ", ".join(f'SubResource("a{i}")' for i in range(len(ALLIES))),
        'links = Array[ExtResource("3")]([%s])' % ", ".join(f'SubResource("l{i}")' for i in range(len(LINKS)))]
OUT.write_text("\n".join(out) + "\n")
print("party_rules:", len(ALLIES), "allies,", len(LINKS), "links")
