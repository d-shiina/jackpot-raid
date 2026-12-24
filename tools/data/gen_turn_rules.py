#!/usr/bin/env python3
"""1 ターン（3 スピン）の組み合わせ（data/turn_rules.tres）を表から生成する。数値の調整はこの表を直して再実行する。
使い方: python3 tools/data/gen_turn_rules.py
欄の意味は src/data/battle/turn_combo_data.gd。並びの先にあるものほど優先（同じ group は 1 つだけ成立する）。
"""
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
BASIC_ATTACK = 4
COMBO_CAP = 40   # 増加（%）の合計の上限。締めの一撃には掛からない

COMBOS = [
    # 役の種類と回数（順番は問わない）
    ("triple", "三連の呼応", "同じ役を 3 回そろえた。その役の効果 +25%", dict(same_role=3, group="same", attack_add=25, guard_add=25, heal_add=25)),
    ("twin", "呼応", "同じ役を 2 回そろえた。その役の効果 +10%", dict(same_role=2, group="same", attack_add=10, guard_add=10, heal_add=10)),
    ("barrage", "連続攻撃", "3 回とも攻撃役。攻撃 +10%", dict(requires={"attack": 3}, attack_add=10)),
    ("thunder_edge", "雷光強化", "雷と宝石。攻撃 +15%", dict(requires={"bolt": 1, "boost": 1}, attack_add=15)),
    ("counter", "カウンター態勢", "守りを 2 回と攻撃役。防いだダメージの 50% を反撃", dict(requires={"attack": 1, "guard": 2}, reflect_percent=50)),
    ("sanctuary", "支援態勢", "回復と守りだけのターン。どちらも +20%", dict(requires={"guard": 1, "heal": 1}, excludes=["attack", "bonus"], guard_add=20, heal_add=20)),
    ("trinity", "三位一体", "攻撃・守り・回復を 1 回ずつ。すべて +10%、ブロック 4", dict(requires={"attack": 1, "guard": 1, "heal": 1}, attack_add=10, guard_add=10, heal_add=10, end_block=4)),
    # 締めの一撃（1 ターンに 1 つ）。順番のあるものは、1 回目で次の狙いが変わる
    ("overcharge", "過充電", "雷を 3 回。たまった電力もまとめて、敵全体へ大放電", dict(requires={"bolt": 3}, group="finisher", volt_strike=5)),
    ("elemental", "属性斬り", "宝石 → 雷 → 剣。与えたダメージの 50% が雷になって敵全体へ。脆弱も付く",
     dict(sequence=["gem", "bolt", "sword"], group="finisher", echo_all=50, echo_symbol="bolt", shock=1)),
    ("blood_rite", "血の儀式", "剣 → ドクロ → ハート。払った HP の 6 倍で斬り、与えたぶんの 40% を回復",
     dict(sequence=["sword", "skull", "heart"], group="finisher", paid_strike=600, strike_heal=40)),
    ("judgement", "断罪", "剣 → 剣 → ドクロ。払った HP の 5 倍の追い打ち", dict(sequence=["sword", "sword", "skull"], group="finisher", paid_strike=500)),
    ("bulwark", "城壁返し", "守り → 守り → 攻撃。貯めたブロックと同じ力で殴る", dict(sequence=["guard", "guard", "attack"], group="finisher", block_strike=100)),
    ("aurora", "極光", "宝石 → 宝石 → 攻撃。与えたダメージの 40% が敵全体へ", dict(sequence=["boost", "boost", "attack"], group="finisher", echo_all=40, echo_symbol="gem")),
    ("feint", "攻防一体", "攻撃 → 守り → 攻撃。貯めたブロックの 80% で殴る", dict(sequence=["attack", "guard", "attack"], group="finisher", block_strike=80)),
    ("rebound", "起死回生", "ハズレ → ハズレ → 攻撃。与えたダメージの 60% が敵全体へ", dict(sequence=["miss", "miss", "attack"], group="finisher", echo_all=60)),
]


def val(v):
    if isinstance(v, int):
        return str(v)
    if isinstance(v, str):
        return '&"%s"' % v
    if isinstance(v, list):
        return "Array[StringName]([%s])" % ", ".join('&"%s"' % s for s in v)
    return "{%s}" % ", ".join('&"%s": %d' % kv for kv in v.items())


def main():
    out = ['[gd_resource type="Resource" script_class="TurnRules" format=3]', "",
           '[ext_resource type="Script" path="res://src/data/battle/turn_combo_data.gd" id="1"]',
           '[ext_resource type="Script" path="res://src/data/battle/turn_rules.gd" id="2"]', ""]
    for i, (cid, label, desc, fields) in enumerate(COMBOS):
        out += ['[sub_resource type="Resource" id="c%d"]' % i, 'script = ExtResource("1")', 'id = &"%s"' % cid, 'label = "%s"' % label, 'description = "%s"' % desc]
        out += ["%s = %s" % (k, val(v)) for k, v in fields.items()] + [""]
    out += ["[resource]", 'script = ExtResource("2")', "basic_attack_power = %d" % BASIC_ATTACK, "combo_cap_percent = %d" % COMBO_CAP,
            'combos = Array[ExtResource("1")]([%s])' % ", ".join('SubResource("c%d")' % i for i in range(len(COMBOS))), ""]
    with open(os.path.join(ROOT, "data", "turn_rules.tres"), "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    print("%d 種類を書き出した" % len(COMBOS))


if __name__ == "__main__":
    main()
