#!/usr/bin/env python3
"""特殊絵柄（data/symbols/special/*.tres）を表から生成する。数値の調整はこの表を直して再実行する。
使い方: python3 tools/data/gen_symbols.py
効果の部品（effect のキー）の意味は src/core/reelbuild/symbol_effects.gd の冒頭。

進化（docs/REEL_BUILD.md 9 章）: evolves_from の絵柄のコマが、報酬の「進化」でこの絵柄に変わる。
evolved_only が真の絵柄（2 段目）は、進化でしか手に入らない（報酬や店の「絵柄を足す」には出ない）。
"""
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
GLOW = {"red": (1.0, .36, .34), "gold": (1.0, .85, .40), "blue": (.45, .76, 1.0), "volt": (1.0, .88, .30), "green": (.50, 1.0, .60), "aqua": (.35, 1.0, .88), "white": (.92, .95, 1.0)}

# id, 名前, 元の絵柄, レア度, 属性, 進化元, 2 段目か, 系譜, 光の色, 説明, 効果
SYMBOLS = [
    # 剣: 連撃の系譜 / 血の系譜
    ("twin_blade", "双刃の剣", "sword", "rare", "none", "sword", False, "連撃", "gold", "剣として成立。2回攻撃", {"hits": 2}),
    ("chase_blade", "追撃の剣", "sword", "epic", "none", "twin_blade", True, "連撃", "gold",
     "剣として成立。2回攻撃。同じターンにすでに剣が成立していると、その回数ぶん 40% の追撃（最大3回）", {"hits": 2, "chase_percent": 40}),
    ("vampire_sword", "吸血の剣", "sword", "rare", "blood", "sword", False, "血", "red", "剣として成立。与ダメージの10%を回復", {"lifesteal_percent": 10}),
    ("crimson_blade", "鮮血の剣", "sword", "epic", "blood", "vampire_sword", True, "血", "red",
     "剣として成立。与ダメージの10%を回復。HPを失っているほど威力が上がる（最大3倍）", {"lifesteal_percent": 10, "wound_percent": 200}),
    ("cursed_sword", "呪われた剣", "sword", "epic", "blood", "vampire_sword", False, "血", "red", "剣として成立。HPを2消費して威力3倍", {"self_damage": 2, "power_percent": 300}),
    # 雷: 蓄電 → 放電 / 感電
    ("charged_bolt", "蓄電の雷", "bolt", "rare", "thunder", "bolt", False, "蓄電", "volt", "雷として成立。次の雷撃の威力+50%", {"charge_next_percent": 50}),
    ("storm_core", "雷霆の核", "bolt", "epic", "thunder", "charged_bolt", True, "放電", "volt",
     "雷として成立。電力を2ためる。6たまると敵全体へ一気に放電する", {"volt": 2}),
    ("shock_bolt", "感電の雷", "bolt", "epic", "thunder", "charged_bolt", True, "感電", "volt",
     "雷として成立。敵を脆弱にする（受けるダメージ+25%、2ターン）", {"shock": 1}),
    # 盾: 反射 → 攻撃 / 守護
    ("reflect_shield", "反射の盾", "shield", "rare", "light", "shield", False, "反射", "blue", "盾として成立。このターン、防いだダメージを反撃", {"reflect_percent": 100}),
    ("bastion_shield", "城塞の盾", "shield", "epic", "light", "reflect_shield", True, "城塞", "blue",
     "盾として成立。ターンの最後に、いまのブロックの80%で殴る", {"bash_percent": 80}),
    ("oath_shield", "守護の盾", "shield", "epic", "light", "reflect_shield", True, "守護", "blue",
     "盾として成立。残ったブロックの半分を次のターンへ持ち越す。協力では、いちばん傷ついた仲間にも同じ盾を張る", {"keep_block_percent": 50, "share_block_percent": 100}),
    # ハート・宝石
    ("undying_heart", "不死の心臓", "heart", "epic", "light", "heart", False, "不死", "green", "ハートとして成立。ラン中の最大HP+1", {"max_hp_gain": 1}),
    ("overflow_heart", "奔流の心臓", "heart", "epic", "blood", "undying_heart", True, "奔流", "green",
     "ハートとして成立。最大HP+1。あふれた回復の2倍を、ターンの最後に敵へ叩きつける", {"max_hp_gain": 1, "overheal_percent": 200}),
    ("greed_gem", "強欲の宝石", "gem", "rare", "none", "gem", False, "富", "aqua", "宝石として成立。ゴールド獲得量増加", {"gold_percent": 20}),
    ("prism_gem", "虹彩の宝石", "gem", "epic", "light", "greed_gem", True, "拡散", "aqua",
     "宝石として成立。ゴールド獲得量増加。このターンの攻撃役が、ほかの敵にも80%届く", {"gold_percent": 20, "splash_percent": 80}),
]


def main():
    out = os.path.join(ROOT, "data", "symbols", "special")
    for sid, name, base, rarity, element, source, only, path, glow, desc, effect in SYMBOLS:
        with open(os.path.join(out, sid + ".tres"), "w", encoding="utf-8") as f:
            f.write("\n".join([
                '[gd_resource type="Resource" script_class="SymbolData" format=3]', "",
                '[ext_resource type="Script" path="res://src/data/symbol_data.gd" id="1"]',
                '[ext_resource type="Texture2D" path="res://assets/symbols/%s.svg" id="2"]' % base, "", "[resource]",
                'script = ExtResource("1")', 'id = &"%s"' % sid, 'display_name = "%s"' % name, 'texture = ExtResource("2")',
                "glow_color = Color(%g, %g, %g, 1)" % GLOW[glow], 'base_symbol = &"%s"' % base, 'rarity = &"%s"' % rarity, 'element = &"%s"' % element,
                'evolves_from = &"%s"' % source, "evolved_only = %s" % str(only).lower(), 'evolve_path = "%s"' % path,
                'description = "%s"' % desc, "effect = {%s}" % ", ".join('&"%s": %d' % kv for kv in effect.items()), ""]))
    print("%d 種類を書き出した" % len(SYMBOLS))


if __name__ == "__main__":
    main()
