#!/usr/bin/env python3
"""キャラクターの性能（data/characters/kits/*.tres、CharacterKit）を下の表から作る。数値はここで直す。

    python3 tools/data/gen_characters.py

新しいキャラクターの足し方は docs/CHARACTERS.md。リールは 1 本 21 コマ・同じ絵柄は 4 枚まで（D-043）で、
配列の検査（蹴飛ばし）は tests/test_characters.gd が行う。
"""
from collections import Counter
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "data/characters/kits"
SHORT = {"7": "seven", "R": "rainbow_seven", "B": "bar", "W": "wild", "剣": "sword", "盾": "shield", "雷": "bolt",
         "宝": "gem", "心": "heart", "髑": "skull", "・": "blank"}

CHARACTERS = {
    "explorer": {
        "job": "剣士", "difficulty": 1, "max_hp": 60,
        "role_power": {"shield": 20, "bolt": -30},
        "strips": ["7 剣 ・ 盾 雷 B 心 ・ 宝 剣 髑 盾 R 雷 剣 W 心 B 盾 剣 ・",
                   "7 盾 剣 ・ 雷 心 B 宝 ・ 剣 髑 剣 雷 R 心 剣 W 盾 B ・ 盾",
                   "7 雷 ・ 剣 盾 宝 B 心 剣 雷 髑 R 盾 剣 W 心 B ・ ・ 剣 盾"],
        "favored": ["sword", "shield"],
        "ability": {"id": "chain", "display_name": "連撃",
                    "chain_percent": [0, 10, 20, 25], "chain_perfect_steps": 1, "chain_mana": [1, 1, 1],
                    "chase_role": "sword", "chase_percent": 50, "formation_chain_steps": 1, "perfect_resonance_mana": 1},
        "ultimate": {"id": "heaven_slash", "display_name": "天翔斬", "style": "blade", "cost": 5, "cost_step": 3,
                     "role": "sword", "power": 10, "hits": 3, "hits_per_chain": 1, "break_points": 4},
        "build_name": "連撃ビルド", "build_text": "剣と盾を絡め、3 回転とも攻撃役を狙う。剣の効果を上げる装備や、回転を増やすレリックと好相性。",
        "perfect_text": "攻撃役の ALL PERFECT で連撃が 2 段進む",
        "play_text": "攻撃を途切れさせず、ターンの後半ほど強くなる",
    },
    "mage": {
        "job": "魔法使い", "difficulty": 2, "max_hp": 45,
        "role_power": {"sword": -30, "shield": -30},
        "strips": ["7 雷 ・ 盾 宝 B 心 雷 ・ 剣 ・ 盾 R 雷 宝 W 心 B 盾 雷 宝",
                   "7 盾 雷 ・ 宝 心 B 雷 ・ 盾 ・ 雷 宝 R 心 剣 W 盾 B 宝 雷",
                   "7 宝 ・ 雷 盾 ・ B 心 雷 宝 ・ R 盾 雷 W 心 B 宝 雷 剣 盾"],
        "favored": ["bolt", "gem"],
        "ability": {"id": "resonance", "display_name": "魔力共鳴",
                    "mana_roles": ["bolt", "gem"], "mana_per_spin": 2, "mana_perfect_add": 1, "mana_turn_cap": 4,
                    "resonance_mana": {"bolt": 1}, "gem_resonance_stacks": 1, "formation_ultimate_percent": 15, "formation_ultimate_cap": 45},
        "ultimate": {"id": "meteor", "display_name": "メテオ", "style": "meteor", "cost": 6, "cost_step": 3,
                     "role": "bolt", "power": 40, "hits": 1, "others_percent": 60, "gem_percent": 10, "gem_cap_percent": 60, "break_points": 12},
        "build_name": "メテオビルド", "build_text": "雷と宝石で魔力を集め、宝石を重ねてからメテオを落とす。宝石や雷を強める装備、盾で耐えるレリックと好相性。",
        "perfect_text": "雷・宝石の ALL PERFECT で共鳴の魔力が増える",
        "play_text": "HP は低い。守りながら魔力をため、大技で一気に崩す",
    },
}


def describe(c):
    """能力と必殺技の説明は、数値から作る（表を直したときに説明が古くならないように）。"""
    a, u = c["ability"], c["ultimate"]
    if "chain_percent" in a:
        steps = "→".join("+%d%%" % p for p in a["chain_percent"][1:])
        a["description"] = "同じターンに攻撃役が成立するたび、攻撃力が段階的に上がる（%s）。続けて決めると魔力も得る。剣の共鳴で追撃（%d%%）、攻撃役の複合役で段階がもう 1 つ進む。" % (steps, a["chase_percent"])
    else:
        a["description"] = "雷か宝石が成立した回転で、魔力を %d 得る（1 ターン %d まで）。雷の共鳴でさらに +%d、宝石の共鳴で宝石をもう 1 段。複合役でメテオの威力 +%d%%（%d%% まで）。" % (
            a["mana_per_spin"], a["mana_turn_cap"], a["resonance_mana"]["bolt"], a["formation_ultimate_percent"], a["formation_ultimate_cap"])
    if u["style"] == "blade":
        u["description"] = "魔力 %d。跳び上がって %d 回斬りつける。連撃の段階が高いほど、斬る回数が増える。" % (u["cost"], u["hits"])
    else:
        u["description"] = "魔力 %d。詠唱して隕石を落とす。狙った敵に大ダメージ、ほかの敵にも %d%%。宝石を重ねるほど強い。" % (u["cost"], u["others_percent"])


def lit(v):
    if isinstance(v, str):
        return '"%s"' % v
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


NAMES = {"id", "style", "role", "chase_role"}


def fields(d):
    out = []
    for k, v in d.items():
        if k in ("chain_percent", "chain_mana"):
            out.append("%s = PackedInt32Array(%s)" % (k, ", ".join(map(str, v))))
        elif k == "resonance_mana":
            out.append('%s = Dictionary[StringName, int]({%s})' % (k, ", ".join('&"%s": %d' % kv for kv in v.items())))
        elif k == "mana_roles":
            out.append('%s = Array[StringName]([%s])' % (k, ", ".join('&"%s"' % x for x in v)))
        else:
            out.append("%s = %s%s" % (k, "&" if k in NAMES else "", lit(v)))
    return out


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for cid, c in CHARACTERS.items():
        describe(c)
        t = ['[gd_resource type="Resource" script_class="CharacterKit" format=3]', ""]
        for i, s in enumerate(("character_kit", "character_ability", "ultimate_data", "reel_strip"), 1):
            t.append('[ext_resource type="Script" path="res://src/data/%s.gd" id="%d"]' % (s, i))
        t += ["", '[sub_resource type="Resource" id="ability"]', 'script = ExtResource("2")', *fields(c["ability"]), ""]
        t += ['[sub_resource type="Resource" id="ultimate"]', 'script = ExtResource("3")', *fields(c["ultimate"]), ""]
        for i, s in enumerate(c["strips"]):
            syms = [SHORT[x] for x in s.split()]
            n = Counter(syms)
            assert len(syms) == 21, (cid, i, len(syms))
            assert all(v <= 4 for v in n.values()), (cid, i, n)
            assert n["seven"] == 1 and n["rainbow_seven"] == 1 and n["bar"] == 2 and n["wild"] == 1, (cid, i, n)
            t += ['[sub_resource type="Resource" id="strip%d"]' % i, 'script = ExtResource("4")',
                  "symbols = Array[StringName]([%s])" % ", ".join('&"%s"' % x for x in syms), ""]
        t += ["[resource]", 'script = ExtResource("1")', 'id = &"%s"' % cid]
        for k in ("job", "difficulty", "max_hp"):
            t.append("%s = %s" % (k, lit(c[k])))
        t.append("role_power = Dictionary[StringName, int]({%s})" % ", ".join('&"%s": %d' % kv for kv in c["role_power"].items()))
        t.append('strips = Array[ExtResource("4")]([%s])' % ", ".join('SubResource("strip%d")' % i for i in range(3)))
        t += ['ability = SubResource("ability")', 'ultimate = SubResource("ultimate")',
              "favored = Array[StringName]([%s])" % ", ".join('&"%s"' % x for x in c["favored"])]
        for k in ("build_name", "build_text", "perfect_text", "play_text"):
            t.append("%s = %s" % (k, lit(c[k])))
        (OUT / (cid + ".tres")).write_text("\n".join(t) + "\n", encoding="utf-8")
        print(cid, "HP", c["max_hp"], c["ability"]["description"], c["ultimate"]["description"])


if __name__ == "__main__":
    main()
