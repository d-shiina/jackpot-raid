#!/usr/bin/env python3
"""装備（data/equipment/*.tres）とシリーズ（data/equipment/sets/*.tres）を表から生成する。数値の調整はこの表を直して再実行する。
使い方: python3 tools/data/gen_equipment.py
効果は既存のレリックの型をそのまま使う（B = BattleRelicData、T = TimeRelicData、R = RushRelicData）。
名前・数値はすべて暫定（docs/EQUIPMENT_SYSTEM.md、U-130 は推奨案で仮置き）。
"""
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
SCRIPTS = {
    "E": "res://src/data/equipment/equipment_data.gd",
    "S": "res://src/data/equipment/equipment_set_data.gd",
    "B": "res://src/data/run/battle_relic_data.gd",
    "T": "res://src/data/time_relic_data.gd",
    "R": "res://src/data/rush_relic_data.gd",
}
CLASS = {"E": "EquipmentData", "S": "EquipmentSetData"}

# シリーズ: id, 名前, 説明, 素材, ボス, [(部位数, 説明, 型, {効果})]
SETS = [
    ("thunder_legacy", "雷神の遺産", "雷と目押しのシリーズ。", "thunder_core", ["scale_inquisitor"], [
        (2, "雷の効果 +50%", "B", {"role_power_bonus": {"bolt": 50}}),
        (3, "PERFECT のリールの効果 +20%", "B", {"perfect_effect_add": 20}),
        (5, "1 ターンの回転権 +1", "B", {"spins_per_turn_add": 1}),
    ]),
    ("blood_pact", "血族の契約", "自傷を火力に変えるシリーズ。", "blood_crystal", ["dusk_warden"], [
        (2, "ドクロの自傷 -1、ドクロの効果 +20%", "B", {"skull_self_damage_add": -1, "role_power_bonus": {"skull": 20}}),
        (3, "ドクロの効果 +60%", "B", {"role_power_bonus": {"skull": 60}}),
        (5, "最大 HP +20、戦闘に勝つと HP を 15 回復", "B", {"max_hp_add": 20, "heal_after_battle": 15}),
    ]),
]

# 装備: id, 名前, 説明, 部位, レアリティ, シリーズ, 基本効果 [(型, {…})], 強化 [(段階, 型, {…})], 制作 {素材: 個数}
ITEMS = [
    # 筐体（ジョブ相当、U-130 推奨: 初期 + 自傷型・ブロック型・目押し型）
    ("shrine_cabinet", "石の祠", "誰でも使える初期の筐体。防御回転のブロック +2。", "cabinet", "common", "",
     [("B", {"guard_block_add": 2})],
     [(1, "B", {"max_hp_add": 6}), (2, "B", {"attack_bonus_percent": 5}), (3, "B", {"start_block": 6})], {}),
    ("blood_altar_cabinet", "血の祭壇", "自傷型。ドクロの効果 +60%、自傷 +1。", "cabinet", "rare", "blood_pact",
     [("B", {"role_power_bonus": {"skull": 60}, "skull_self_damage_add": 1})],
     [(1, "B", {"max_hp_add": 8}), (2, "B", {"role_power_bonus": {"skull": 30}}), (3, "B", {"attack_bonus_percent": 10})],
     {"blood_crystal": 2}),
    ("bastion_cabinet", "城塞の祠", "ブロック型。盾の効果 +40%、戦闘開始時ブロック 8、防御回転のブロック +4。", "cabinet", "rare", "",
     [("B", {"role_power_bonus": {"shield": 40}, "start_block": 8, "guard_block_add": 4})],
     [(1, "B", {"max_hp_add": 8}), (2, "B", {"guard_block_add": 4}), (3, "B", {"role_power_bonus": {"shield": 40}})],
     {"moth_dust": 2}),
    ("thunder_eye_cabinet", "雷眼の祠", "目押し型。PERFECT のリールの効果 +25%。", "cabinet", "rare", "thunder_legacy",
     [("B", {"perfect_effect_add": 25})],
     [(1, "B", {"perfect_effect_add": 10}), (2, "B", {"role_power_bonus": {"bolt": 25}}), (3, "B", {"perfect_effect_add": 15})],
     {"thunder_core": 2}),
    # 雷神の遺産
    ("thunder_lever", "雷鳴のレバー", "雷の効果 +30%。", "lever", "uncommon", "thunder_legacy",
     [("B", {"role_power_bonus": {"bolt": 30}})],
     [(1, "B", {"role_power_bonus": {"bolt": 15}}), (2, "B", {"attack_bonus_percent": 5}), (3, "B", {"role_power_bonus": {"bolt": 25}})],
     {"thunder_core": 1}),
    ("thunder_button", "雷光のボタン", "PERFECT のリールの効果 +8%。", "button", "uncommon", "thunder_legacy",
     [("B", {"perfect_effect_add": 8})],
     [(1, "B", {"perfect_effect_add": 4}), (2, "B", {"role_power_bonus": {"bolt": 10}}), (3, "B", {"perfect_effect_add": 6})],
     {"thunder_core": 1}),
    # 血族の契約
    ("blood_lever", "血杯のレバー", "ドクロの効果 +30%、最大 HP +6。", "lever", "uncommon", "blood_pact",
     [("B", {"role_power_bonus": {"skull": 30}, "max_hp_add": 6})],
     [(1, "B", {"max_hp_add": 6}), (2, "B", {"role_power_bonus": {"skull": 20}}), (3, "B", {"heal_after_battle": 6})],
     {"blood_crystal": 1}),
    ("fang_button", "牙のボタン", "ドクロの効果 +15%。", "button", "uncommon", "blood_pact",
     [("B", {"role_power_bonus": {"skull": 15}})],
     [(1, "B", {"max_hp_add": 4}), (2, "B", {"role_power_bonus": {"skull": 10}}), (3, "B", {"attack_bonus_percent": 4})],
     {"blood_crystal": 1}),
    # 単品
    ("stone_button", "石のボタン", "盾の効果 +12%。", "button", "common", "",
     [("B", {"role_power_bonus": {"shield": 12}})],
     [(1, "B", {"max_hp_add": 3}), (2, "B", {"guard_block_add": 2}), (3, "B", {"role_power_bonus": {"shield": 12}})], {}),
    ("sword_button", "刃のボタン", "剣の効果 +12%。", "button", "common", "",
     [("B", {"role_power_bonus": {"sword": 12}})],
     [(1, "B", {"role_power_bonus": {"sword": 6}}), (2, "B", {"attack_bonus_percent": 3}), (3, "B", {"role_power_bonus": {"sword": 12}})], {}),
    ("heart_button", "癒しのボタン", "ハートの効果 +20%。", "button", "common", "",
     [("B", {"role_power_bonus": {"heart": 20}})],
     [(1, "B", {"max_hp_add": 3}), (2, "B", {"role_power_bonus": {"heart": 10}}), (3, "B", {"heal_after_battle": 3})], {}),
    ("iron_lever", "鉄のレバー", "最大 HP +8。", "lever", "common", "",
     [("B", {"max_hp_add": 8})],
     [(1, "B", {"max_hp_add": 4}), (2, "B", {"start_block": 4}), (3, "B", {"attack_bonus_percent": 5})], {}),
    ("golden_lever", "黄金のレバー", "戦闘で得るゴールド +25%。", "lever", "uncommon", "",
     [("B", {"gold_percent": 25})],
     [(1, "B", {"gold_percent": 10}), (2, "B", {"shop_price_percent": -10}), (3, "B", {"gold_percent": 15})], {}),
    ("hourglass_lever", "砂時計のレバー", "リーチのとき、最後のリールが遅くなる確率 +15%（ASSIST_SLOW）。", "lever", "rare", "",
     [("T", {"assist_bp": 1500})],
     [(1, "T", {"assist_bp": 500}), (2, "T", {"assist_extra_spins": 1}), (3, "T", {"assist_bp": 1000})], {"moth_dust": 1}),
    ("cursed_idol_button", "呪いの偶像ボタン", "敵へのダメージ +20%、最大 HP -10。", "button", "cursed", "",
     [("B", {"attack_bonus_percent": 20, "max_hp_add": -10})],
     [(1, "B", {"attack_bonus_percent": 5}), (2, "B", {"attack_bonus_percent": 5}), (3, "B", {"attack_bonus_percent": 10})], {}),
    # 魔導基板（強化なし、U-119）。抽選を変える基板は後回し（U-001・U-114 待ち）。今の仕組みで作れるものだけ。
    ("fever_board", "熱狂基板", "RUSH 突入時にストック +1。最大 HP -10%。", "core_board", "epic", "",
     [("R", {"entry_stock": 1, "max_hp_percent": -10})], [], {}),
    ("afterglow_board", "残光基板", "SECOND WIND の回転 +2。", "core_board", "rare", "",
     [("R", {"second_wind_extra_spins": 2})], [], {}),
]


def val(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, list):
        return "Array[StringName]([%s])" % ", ".join('&"%s"' % s for s in v)
    if isinstance(v, dict):
        return "{\n%s\n}" % ",\n".join('&"%s": %s' % (k, n if isinstance(n, int) else '&"%s"' % n) for k, n in v.items())
    return '"%s"' % v


class Writer:
    def __init__(self, kind):
        self.kind = kind
        self.used = []
        self.subs = []

    def sub(self, rid, t, fields):
        if t not in self.used:
            self.used.append(t)
        sid = "e%d" % (len(self.subs) + 1)
        lines = ['[sub_resource type="Resource" id="%s"]' % sid, 'script = ExtResource("%s")' % t, 'id = &"%s"' % rid]
        for k, v in fields.items():
            lines.append("%s = %s" % (k, val(v)))
        self.subs.append("\n".join(lines))
        return 'SubResource("%s")' % sid

    def write(self, path, fields):
        head = ['[gd_resource type="Resource" script_class="%s" load_steps=%d format=3]' % (CLASS[self.kind], 2 + len(self.used) + len(self.subs)), "",
                '[ext_resource type="Script" path="%s" id="%s"]' % (SCRIPTS[self.kind], self.kind)]
        for t in self.used:
            head.append('[ext_resource type="Script" path="%s" id="%s"]' % (SCRIPTS[t], t))
        body = ["[resource]", 'script = ExtResource("%s")' % self.kind] + fields
        with open(path, "w", encoding="utf-8") as f:
            f.write("\n".join(head) + "\n\n" + "\n\n".join(self.subs) + ("\n\n" if self.subs else "") + "\n".join(body) + "\n")


def main():
    out = os.path.join(ROOT, "data", "equipment")
    sets_out = os.path.join(out, "sets")
    os.makedirs(sets_out, exist_ok=True)
    for f in os.listdir(out):
        if f.endswith(".tres"):
            os.remove(os.path.join(out, f))
    for f in os.listdir(sets_out):
        if f.endswith(".tres"):
            os.remove(os.path.join(sets_out, f))
    for sid, name, desc, mat, bosses, bonus in SETS:
        w = Writer("S")
        effs = [w.sub("eq_%s_%d" % (sid, n), t, fl) for n, _, t, fl in bonus]
        w.write(os.path.join(sets_out, sid + ".tres"), [
            'id = &"%s"' % sid, 'display_name = "%s"' % name, 'description = "%s"' % desc,
            "bonus_counts = PackedInt32Array(%s)" % ", ".join(str(n) for n, *_ in bonus),
            "bonus_effects = Array[Resource]([%s])" % ", ".join(effs),
            "bonus_texts = PackedStringArray(%s)" % ", ".join('"%s"' % t for _, t, *_ in bonus),
            'material_id = &"%s"' % mat, "boss_ids = %s" % val(bosses)])
    for iid, name, desc, kind, rarity, set_id, base, ups, recipe in ITEMS:
        w = Writer("E")
        b = [w.sub("eq_%s" % iid, t, fl) for t, fl in base]
        u = [w.sub("eq_%s_up%d" % (iid, lv), t, fl) for lv, t, fl in ups]
        fields = ['id = &"%s"' % iid, 'display_name = "%s"' % name, 'description = "%s"' % desc, 'slot_kind = &"%s"' % kind,
                  'rarity = &"%s"' % rarity, 'set_id = &"%s"' % set_id, "base_effects = Array[Resource]([%s])" % ", ".join(b),
                  "upgrade_effects = Array[Resource]([%s])" % ", ".join(u),
                  "upgrade_levels = PackedInt32Array(%s)" % ", ".join(str(lv) for lv, *_ in ups)]
        if recipe:
            fields.append("recipe = %s" % val(recipe))
        w.write(os.path.join(out, iid + ".tres"), fields)
    print("装備 %d 個、シリーズ %d 個を書き出した" % (len(ITEMS), len(SETS)))


if __name__ == "__main__":
    main()
