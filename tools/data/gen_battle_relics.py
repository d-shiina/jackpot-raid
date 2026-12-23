#!/usr/bin/env python3
"""戦闘レリック（data/relics/battle/*.tres）を表から生成する。数値の調整はこの表を直して再実行する。
使い方: python3 tools/data/gen_battle_relics.py
名前は仮（GAME_DESIGN.md D-016 の案をそのまま使っている）。
"""
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")

# id, 名前, 説明, {フィールド: 値}
RELICS = [
    # 役の成立条件を壊す（D-016）
    ("compromise_demon", "妥協の悪魔", "通常役が同じ絵柄 2 つで成立する。", {"min_match": 2}),
    ("traitor_mask", "裏切りの仮面", "ドクロをワイルドとして扱う。", {"extra_wild_symbols": ["skull"]}),
    ("greed_crown", "強欲の王冠", "斜めのラインの効果が 3 倍。", {"diagonal_line_percent": 300}),
    ("forbidden_pact", "禁断の契約", "中央リールの中段が、すべての通常役を兼ねる。", {"center_wild": True}),
    ("demon_duplicator", "悪魔の複製機", "判定のとき、右リールの出目を左リールと同じものとして扱う。", {"copy_left_to_right": True}),
    # 数値の強化
    ("whetstone", "砥石", "剣の効果 +30%。", {"role_power_bonus": {"sword": 30}}),
    ("bulwark_crest", "城壁の紋章", "盾の効果 +30%。", {"role_power_bonus": {"shield": 30}}),
    ("healer_bell", "癒しの鈴", "ハートの効果 +50%。", {"role_power_bonus": {"heart": 50}}),
    ("storm_rod", "嵐の避雷針", "雷の効果 +40%。", {"role_power_bonus": {"bolt": 40}}),
    ("bone_dice", "骨の賽", "ドクロの効果 +40%、自傷 +2。", {"role_power_bonus": {"skull": 40}, "skull_self_damage_add": 2}),
    ("jeweler_loupe", "宝石商のルーペ", "宝石 1 段の与ダメージ増加 +10%。", {"gem_bonus_add": 10}),
    ("iron_heart", "鉄の心臓", "最大 HP +12。", {"max_hp_add": 12}),
    ("morning_shield", "朝露の盾", "戦闘開始時にブロック 10。", {"start_block": 10}),
    ("field_ration", "携帯食", "戦闘に勝つと HP を 6 回復。", {"heal_after_battle": 6}),
    ("fourth_coin", "四枚目の硬貨", "1 ターンの回転権 +1。", {"spins_per_turn_add": 1}),
    ("tower_shield", "大盾", "防御回転の基礎ブロック +6。", {"guard_block_add": 6}),
    ("war_drum", "戦太鼓", "敵へのダメージ +15%。", {"attack_bonus_percent": 15}),
    ("lucky_purse", "招き財布", "戦闘で得るゴールド +30%。", {"gold_percent": 30}),
    # 共鳴（縦役）と複合役（D-061）
    ("resonance_stone", "共鳴石", "縦役（共鳴）の効果 +50%。", {"resonance_power_add": 50, "needs_vertical": "any"}),
    ("twin_gears", "双子の歯車", "同じ回転で縦役が 2 つ以上そろうと、威力 18 の追撃。", {"twin_strike_power": 18, "needs_vertical": "any"}),
    ("cross_sigil", "十字の聖印", "CROSS が成立すると、魔力 +2。", {"cross_mana": 2, "needs_vertical": "any"}),
    ("chain_lightning", "連鎖する雷", "雷の共鳴のたび、その 60% の雷撃をもう 1 回放つ。", {"bolt_resonance_chase": 60, "needs_vertical": "bolt"}),
    ("phoenix_plume", "不死鳥の羽", "ハートの共鳴であふれた回復を、ブロックに変える。", {"heart_overflow_block": 100, "needs_vertical": "heart"}),
    ("berserker_mark", "狂戦士の刻印", "ドクロの共鳴で HP を払うたび、この戦闘の攻撃力 +10%（50% まで）。", {"skull_rage_percent": 10, "needs_vertical": "skull"}),
    ("fate_gear", "運命の歯車", "1 戦闘に 1 回、複合役が成立すると追加の回転を 1 つ得る。", {"formation_free_spin": True, "needs_vertical": "any"}),
    ("sage_eye", "賢者の瞳", "リール編集で、共鳴にできる場所が光る。縦役の効果 +15%。", {"resonance_sight": True, "resonance_power_add": 15, "needs_vertical": "any"}),
    ("merchant_seal", "商人の印章", "ショップの値段 2 割引。", {"shop_price_percent": -20}),
]


def val(v):
    if isinstance(v, str):
        return '&"%s"' % v
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, list):
        return "Array[StringName]([%s])" % ", ".join('&"%s"' % s for s in v)
    if isinstance(v, dict):
        return "{\n%s\n}" % ",\n".join('&"%s": %d' % (k, n) for k, n in v.items())
    return '"%s"' % v


def main():
    out = os.path.join(ROOT, "data", "relics", "battle")
    os.makedirs(out, exist_ok=True)
    for rid, name, desc, fields in RELICS:
        lines = ['[gd_resource type="Resource" script_class="BattleRelicData" format=3]', "",
                 '[ext_resource type="Script" path="res://src/data/run/battle_relic_data.gd" id="1"]', "",
                 "[resource]", 'script = ExtResource("1")', 'id = &"%s"' % rid, 'display_name = "%s"' % name,
                 'description = "%s"' % desc]
        for k, v in fields.items():
            lines.append("%s = %s" % (k, val(v)))
        lines.append("")
        with open(os.path.join(out, rid + ".tres"), "w", encoding="utf-8") as f:
            f.write("\n".join(lines))
    print("%d 個を書き出した" % len(RELICS))


if __name__ == "__main__":
    main()
