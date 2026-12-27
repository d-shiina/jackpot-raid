#!/usr/bin/env python3
"""キャラクターの性能（data/characters/kits/*.tres、CharacterKit）を下の表から作る。数値はここで直す。

    python3 tools/data/gen_characters.py

新しいキャラクターの足し方は docs/CHARACTERS.md。リールは 1 本 16 コマ（D-113）・同じ絵柄は 4 枚まで（D-043）で、
配列は tools/sim/reel_layout_search.py で探す。検査（蹴飛ばし、狙えば必ず揃うか）は tests/test_characters.gd が行う。
"""
from collections import Counter
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "data/characters/kits"
SHORT = {"7": "seven", "R": "rainbow_seven", "B": "bar", "W": "wild", "剣": "sword", "盾": "shield", "雷": "bolt",
         "宝": "gem", "心": "heart", "髑": "skull", "・": "blank"}

CHARACTERS = {
    "explorer": {
        "job": "剣士", "difficulty": 1, "max_hp": 60,
        "role_power": {"shield": 10, "bolt": -30},
        "strips": ["7 剣 宝 B 剣 盾 雷 剣 心 雷 B 盾 心 髑 R 盾",
                    "7 盾 W W 髑 宝 剣 R 剣 盾 心 B 心 B 剣 雷",
                    "7 剣 雷 心 宝 盾 B 剣 心 髑 盾 R 剣 盾 B 雷"],
        "favored": ["sword", "shield"],
        "ability": {"id": "chain", "display_name": "連撃",
                    "art": "edge", "art_name": "剣気",
                    "art_values": {"per_attack": 1, "per_perfect": 1, "cap": 9, "power": 3, "echo": 9, "carry": 50, "rush_cap": 5, "rush_power": 4, "rush_echo": 12},
                    "chain_percent": [0, 5, 10, 15], "chain_perfect_steps": 1, "chain_mana": [1, 1, 1],
                    "chase_role": "sword", "chase_percent": 50, "formation_chain_steps": 1, "perfect_resonance_mana": 1},
        "ultimate": {"id": "heaven_slash", "display_name": "天翔斬", "style": "blade", "cost": 5, "cost_step": 3,
                     "role": "sword", "power": 10, "hits": 3, "hits_per_chain": 1, "break_points": 4},
        "build_name": "一閃ビルド", "build_text": "3 回転で 1 つの技を組み立てる。攻撃役と PERFECT で剣気をため、最後の回転を攻撃役で締める。剣を強める装備や、回転を増やすレリックと好相性。",
        "perfect_text": "PERFECT 1 本ごとに剣気が増え、ALL PERFECT で連撃が 2 段進む",
        "play_text": "剣気をため、ターンの最後の回転で一閃を放つ",
    },
    "mage": {
        "job": "魔法使い", "difficulty": 2, "max_hp": 50,
        "role_power": {"sword": -30, "bolt": -40},
        "strips": ["7 宝 心 B 雷 宝 盾 剣 B 盾 R 宝 雷 盾 雷 心",
                    "7 雷 心 雷 宝 W W B 雷 宝 R 盾 B 盾 剣 宝",
                    "7 雷 B 剣 盾 宝 心 雷 B 盾 宝 盾 R 雷 心 宝"],
        "favored": ["bolt", "gem"],
        "ability": {"id": "resonance", "display_name": "魔力共鳴",
                    "art": "chant", "art_name": "詠唱",
                    "art_values": {"size": 4, "powers": {"bolt": 14, "sword": 14, "skull": 18, "gem": 8, "shield": 6, "heart": 6, "wild": 22, "other": 22, "blood": 20},
                                   "gem_percent": 25, "variety": 20, "others": 30, "bolt_spread": 20, "shield_block": 5, "heart_heal": 4, "double_at": 3,
                                   "echo": 14, "echo_support": 6,
                                   "rush_cap": 5, "rush_power": 4, "rush_echo": 10, "rush_others": 50},
                    "mana_roles": ["bolt", "gem"], "mana_per_spin": 2, "mana_perfect_add": 1, "mana_turn_cap": 4,
                    "resonance_mana": {"bolt": 1}, "gem_resonance_stacks": 1, "formation_ultimate_percent": 15, "formation_ultimate_cap": 45},
        "ultimate": {"id": "meteor", "display_name": "メテオ", "style": "meteor", "cost": 6, "cost_step": 3,
                     "role": "bolt", "power": 60, "hits": 1, "others_percent": 60, "gem_percent": 10, "gem_cap_percent": 60, "break_points": 12, "self_block": 45},
        "build_name": "詠唱ビルド", "build_text": "そろえた役が、守りや回復も含めてすべて大魔法の材料になる。雷は広がり、宝石は威力、盾は壁、ハートは回復。どの順で 4 つ集めるかを組む。",
        "perfect_text": "ALL PERFECT で材料が 2 つ入り、共鳴の魔力も増える",
        "play_text": "役を 4 つ集めて大魔法。何を混ぜるかで魔法が変わる",
    },
    # 隠しキャラ（D-120）。配列は魔法使いの並びの絵柄を入れ替えたもの（雷→剣、宝石→雷、剣→宝石）なので、狙えば揃う性質も同じ
    "sakai": {
        "job": "坂井孝信", "difficulty": 2, "max_hp": 60,
        "role_power": {"shield": 5},
        "strips": ["7 雷 心 B 剣 雷 盾 宝 B 盾 R 雷 剣 盾 剣 心",
                    "7 剣 心 剣 雷 W W B 剣 雷 R 盾 B 盾 宝 雷",
                    "7 剣 B 宝 盾 雷 心 剣 B 盾 雷 盾 R 剣 心 雷"],
        "favored": ["sword", "bolt"],
        "ability": {"id": "triple_tap", "display_name": "三点射",
                    "art": "magazine", "art_name": "弾倉",
                    "art_values": {"cap": 30, "burst": 3, "per_perfect": 2, "round": 2, "echo": 7, "reload": 15, "quick": 6, "last_percent": 50, "ultimate_div": 5,
                                   "rush_cap": 6, "rush_step": 1},
                    "chain_percent": [0, 0, 0], "chain_perfect_steps": 1, "chain_mana": [1, 1, 1],
                    "chase_role": "sword", "chase_percent": 50, "formation_chain_steps": 1, "perfect_resonance_mana": 1,
                    "description": "弾は 30 発。攻撃役で 3 発、PERFECT 1 本ごとに 2 発多く撃つ。攻撃役でない回転は 15 発の装填になる。最後の 1 発まで撃ち尽くした射撃は威力 1.5 倍。続けて攻撃役を決めると魔力も得る。剣の共鳴で追撃（50%）。"},
        "ultimate": {"id": "full_auto", "display_name": "フルオート", "style": "gun", "cost": 5, "cost_step": 3,
                     "role": "sword", "power": 5, "hits": 4, "hits_per_chain": 0, "break_points": 2,
                     "description": "魔力 5。M4A1 の弾倉を空にするまで撃ちつづける。4 発当たり、残りの弾 5 発ごとにもう 1 発増える。弾倉は空になる。倒したら次の敵へ続く。"},
        "build_name": "弾倉ビルド", "build_text": "PERFECT で撃つ弾を増やし、弾が切れる前に盾・ハート・宝石をはさんで装填する。満タンのままフルオートか、ぴったり撃ち尽くすか。",
        "perfect_text": "攻撃役の PERFECT 1 本ごとに、撃つ弾が 2 発増える",
        "play_text": "残りの弾を見ながら、撃つ回転と装填する回転を選ぶ",
    },
}


# 武器と心得（data/characters/gear.tres）。数値の成長ではなく、戦い方を変える。得るものと失うものを必ず対にする。
# id, キャラクター（"" = 全員）, 枠, 名前, 得ること, 失うこと, 達成条件, 条件の説明, 固有能力, 必殺技, 心得
GEAR = [
    ("ruin_sword", "explorer", "weapon", "遺跡の剣", "いつもの連撃と天翔斬", "なし", {}, "", {}, {}, {}),
    ("twin_fang", "explorer", "weapon", "双牙の剣", "連撃が 1 段、次のターンへ残る", "連撃 1 段ごとの増加が小さい", {"tier_boss": 1}, "剣士でボスを倒す",
     {"chain_percent": [0, 3, 7, 11], "chain_carry": 1, "description": "攻撃役と PERFECT で剣気がたまり、ターンの最後の回転を攻撃役で締めると一閃。攻撃役が続くたび攻撃力も上がる（+3%→+7%→+11%）。段階が 1 つ、次のターンへ残る。剣の共鳴で追撃（50%）。"}, {}, {}),
    ("cliff_blade", "explorer", "weapon", "断崖の大剣", "天翔斬が重い 1 発になり、ブレイク値が大きい", "連撃で天翔斬の回数が増えない", {"ultimates": 2}, "剣士で 1 戦に天翔斬を 2 回放って勝つ",
     {}, {"hits": 1, "hits_per_chain": 0, "power": 50, "break_points": 26, "description": "魔力 5。跳び上がり、重い 1 撃を叩きつける。ブレイク値が大きい。"}, {}),
    ("star_staff", "mage", "weapon", "星見の杖", "いつもの魔力共鳴とメテオ", "なし", {}, "", {}, {}, {}),
    ("storm_rod", "mage", "weapon", "避雷の杖", "雷で得る魔力が 3 になり、揃えるたびメテオがほかの敵へ届く割合 +10%。狙った敵への威力も上がる", "宝石では魔力を得られない", {"tier_boss": 1}, "魔法使いでボスを倒す",
     {"mana_roles": ["bolt"], "mana_per_spin": 3, "bolt_spread_percent": 10, "description": "雷が成立した回転で魔力を 3 得る（1 ターン 4 まで）。その戦闘の間、メテオがほかの敵へ届く割合も +10%。"}, {"power": 72}, {}),
    ("prayer_staff", "mage", "weapon", "祈りの杖", "メテオと一緒に、味方全員を 3 回復しブロック 3", "メテオの威力が下がる", {"blocked": 40}, "魔法使いで 1 戦に 40 以上のダメージをブロックで防いで勝つ",
     {}, {"power": 45, "party_heal": 3, "party_block": 3, "description": "魔力 6。隕石を落とし、星の光で味方全員を 3 回復してブロック 3 を与える。自分は星の障壁（ブロック 45）も得る。"}, {}),
    ("m4a1", "sakai", "weapon", "M4A1", "いつもの三点射とフルオート", "なし", {}, "", {}, {}, {}),
    ("calm", "", "creed", "平常心", "外した次の回転の攻撃 +25%", "続けて成立させると働かない", {}, "", {}, {}, {"kind": "calm", "percent": 25}),
    ("closing", "", "creed", "締めの構え", "ターンの 3 回転目の攻撃 +15%", "1・2 回転目には働かない", {"perfects": 6}, "1 戦に PERFECT を 6 回決めて勝つ", {}, {}, {"kind": "closing", "percent": 15}),
    ("backs", "", "creed", "背水", "HP が 40% 以下のとき攻撃 +10%", "HP が多いと働かない", {"low_hp": 1}, "HP 25% 以下で勝つ", {}, {}, {"kind": "backs", "percent": 10}),
    ("breath", "", "creed", "守りの呼吸", "防御回転の次の回転の攻撃 +25%", "防御回転をしないと働かない", {"unhurt": 1, "tier_elite": 1}, "強敵に無傷で勝つ", {}, {}, {"kind": "breath", "percent": 25}),
    ("focus", "", "creed", "一点集中", "直前と同じ役を続けた攻撃 +15%", "役が変わると働かない", {"max_hit": 150}, "1 撃で 150 以上のダメージを出して勝つ", {}, {}, {"kind": "focus", "percent": 15}),
    ("variety", "", "creed", "千変万化", "このターンでまだ出ていない役の攻撃 +15%", "1 回転目と、同じ役では働かない", {"tier_elite": 1}, "強敵に勝つ", {}, {}, {"kind": "variety", "percent": 15}),
]


def plain(v):
    if isinstance(v, dict):
        return "{%s}" % ", ".join('"%s": %s' % (k, plain(x)) for k, x in v.items())
    if isinstance(v, list):
        return "[%s]" % ", ".join(plain(x) for x in v)
    return lit(v)


def write_gear():
    t = ['[gd_resource type="Resource" script_class="CharacterGearTable" format=3]', "",
         '[ext_resource type="Script" path="res://src/data/character_gear_table.gd" id="1"]',
         '[ext_resource type="Script" path="res://src/data/character_gear.gd" id="2"]', ""]
    for i, (gid, hero, slot, name, gain, cost, unlock, unlock_text, ability, ultimate, creed) in enumerate(GEAR):
        t += ['[sub_resource type="Resource" id="g%d"]' % i, 'script = ExtResource("2")', 'id = &"%s"' % gid, 'hero = &"%s"' % hero, 'slot = &"%s"' % slot,
              'display_name = "%s"' % name, 'gain_text = "%s"' % gain, 'cost_text = "%s"' % cost, "unlock = " + plain(unlock), 'unlock_text = "%s"' % unlock_text,
              "ability = " + plain(ability), "ultimate = " + plain(ultimate), "creed = " + plain(creed), ""]
    t += ["[resource]", 'script = ExtResource("1")', 'items = Array[ExtResource("2")]([%s])' % ", ".join('SubResource("g%d")' % i for i in range(len(GEAR)))]
    (OUT.parent / "gear.tres").write_text("\n".join(t) + "\n", encoding="utf-8")
    print("武器と心得", len(GEAR))


def describe(c):
    """能力と必殺技の説明は、数値から作る（表を直したときに説明が古くならないように）。"""
    a, u = c["ability"], c["ultimate"]
    if "description" in a:   # 表に説明を書いてある人は、そのまま使う
        return
    if "chain_percent" in a:
        steps = "→".join("+%d%%" % p for p in a["chain_percent"][1:])
        a["description"] = "攻撃役と PERFECT で剣気がたまり、ターンの最後の回転を攻撃役で締めると、量に応じた一閃を放つ。攻撃役が続くたび攻撃力も上がり（%s）、魔力も得る。剣の共鳴で追撃（%d%%）、攻撃役の複合役で段階がもう 1 つ進む。" % (steps, a["chase_percent"])
    else:
        a["description"] = "そろえた役が詠唱の材料になり、4 つで大魔法を放つ（ターンをまたいで残る）。違う役を混ぜるほど強い（1 種類につき +20%%）。雷か宝石が成立した回転で、魔力を %d 得る（1 ターン %d まで）。雷の共鳴でさらに +%d、宝石の共鳴で宝石をもう 1 段。複合役でメテオの威力 +%d%%（%d%% まで）。" % (
            a["mana_per_spin"], a["mana_turn_cap"], a["resonance_mana"]["bolt"], a["formation_ultimate_percent"], a["formation_ultimate_cap"])
    if u["style"] == "blade":
        u["description"] = "魔力 %d。跳び上がって %d 回斬りつける。連撃の段階が高いほど、斬る回数が増える。" % (u["cost"], u["hits"])
    else:
        u["description"] = "魔力 %d。詠唱して隕石を落とす。狙った敵に大ダメージ、ほかの敵にも %d%%。宝石を重ねるほど強い。放ったあと、星の障壁（ブロック %d）が自分を守る。" % (u["cost"], u["others_percent"], u["self_block"])


def lit(v):
    if isinstance(v, str):
        return '"%s"' % v
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


NAMES = {"id", "style", "role", "chase_role", "art"}


def fields(d):
    out = []
    for k, v in d.items():
        if k in ("chain_percent", "chain_mana"):
            out.append("%s = PackedInt32Array(%s)" % (k, ", ".join(map(str, v))))
        elif k == "resonance_mana":
            out.append('%s = Dictionary[StringName, int]({%s})' % (k, ", ".join('&"%s": %d' % kv for kv in v.items())))
        elif k == "art_values":
            out.append("%s = %s" % (k, plain(v)))
        elif k == "mana_roles":
            out.append('%s = Array[StringName]([%s])' % (k, ", ".join('&"%s"' % x for x in v)))
        else:
            out.append("%s = %s%s" % (k, "&" if k in NAMES else "", lit(v)))
    return out


def main():
    write_gear()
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
            assert len(syms) == 16, (cid, i, len(syms))
            assert all(v <= 4 for v in n.values()), (cid, i, n)
            assert n["seven"] == 1 and n["rainbow_seven"] == 1 and n["bar"] == 2 and n["wild"] == (2 if i == 1 else 0), (cid, i, n)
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
