#!/usr/bin/env python3
"""敵データ（data/enemies/*.tres）を表から生成する。数値の調整はこの表を直して再実行する。
使い方: python3 tools/data/gen_enemies.py
行動: (種類, 値, 回数, 名前)。種類 = attack / multi_attack / charge / guard / buff / poison / jam
"""
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")

# 幕・区分ごとの倍率（%）。下の表の HP と行動の値（攻撃・連撃。毒はブロックで防げないので掛けない）に掛ける。tools/sim/run_sim.gd の結果を見て合わせる。
SCALE = {  # (幕, 区分): (HP %, 攻撃 %)
    (1, "normal"): (115, 115), (1, "elite"): (115, 105), (1, "boss"): (125, 115),
    (2, "normal"): (200, 165), (2, "elite"): (150, 120), (2, "boss"): (160, 130),
    (3, "normal"): (320, 200), (3, "elite"): (260, 165), (3, "boss"): (300, 165),
}

# id, 名前, 区分, 幕, HP, 最初の行動をランダムに, ゴールド(min,max), 色(r,g,b), 大きさ, 発光(r,g,b,a), 説明, 行動
ENEMIES = [
    # 第 1 幕 雲海の回廊
    ("moss_guardian", "苔むした番人", "normal", [1], 64, True, (10, 16), (0.72, 0.86, 0.62), 0.8, (0, 0, 0, 0),
     "回廊を守る小さな石像。素直に殴ってくる。",
     [("attack", 7, 1, ""), ("attack", 9, 1, ""), ("guard", 8, 1, ""), ("attack", 11, 1, "体当たり")]),
    ("dice_imp", "賽振りの小鬼", "normal", [1], 52, True, (10, 16), (0.95, 0.6, 0.5), 0.7, (1.0, 0.5, 0.3, 0.5),
     "賽を投げつけてくる。強化されると痛い。",
     [("multi_attack", 3, 3, "賽つぶて"), ("attack", 8, 1, ""), ("buff", 20, 1, "出目操作"), ("multi_attack", 3, 3, "賽つぶて")]),
    ("rusty_counter", "錆びた計数機", "normal", [1], 72, True, (10, 16), (0.75, 0.62, 0.45), 0.85, (0, 0, 0, 0),
     "歯車の詰まった計数機。回転を狂わせてくる。",
     [("attack", 7, 1, ""), ("jam", 1, 1, "歯車噛み"), ("attack", 10, 1, ""), ("guard", 10, 1, "")]),
    ("vault_colossus", "金庫番の巨像", "elite", [1], 130, False, (25, 35), (0.85, 0.75, 0.45), 1.15, (1.0, 0.85, 0.3, 0.6),
     "大技の前に力を溜める。溜めを見たら防御回転。",
     [("attack", 10, 1, ""), ("charge", 0, 1, ""), ("attack", 24, 1, "金庫落とし"), ("guard", 12, 1, ""), ("attack", 12, 1, "")]),
    ("dusk_warden", "宵の番人", "boss", [1], 210, False, (60, 75), (1, 1, 1), 1.3, (0.9, 0.5, 1.0, 0.7),
     "第 1 幕の主。連撃と大技を織り交ぜる。",
     [("attack", 10, 1, ""), ("multi_attack", 4, 3, "三連の杖"), ("guard", 14, 1, ""), ("charge", 0, 1, ""),
      ("attack", 28, 1, "宵の鉄槌"), ("buff", 15, 1, "宵闇")]),
    # 第 2 幕 沈む賭場
    ("poison_steward", "毒杯の給仕", "normal", [2], 96, True, (14, 22), (0.6, 0.9, 0.6), 0.85, (0.4, 1.0, 0.4, 0.5),
     "毒入りの杯を振る舞う。毒はブロックで防げない。",
     [("poison", 3, 1, "毒杯"), ("attack", 10, 1, ""), ("attack", 12, 1, ""), ("poison", 2, 1, "毒杯")]),
    ("twin_dealers", "双子の札使い", "normal", [2], 104, True, (14, 22), (0.7, 0.7, 1.0), 0.9, (0.5, 0.6, 1.0, 0.5),
     "二人で札を投げる連撃。ブロックを 1 発ずつ削る。",
     [("multi_attack", 5, 2, "札投げ"), ("guard", 12, 1, ""), ("multi_attack", 6, 2, "札投げ"), ("attack", 13, 1, "")]),
    ("iron_collector", "黒鉄の取り立て人", "normal", [2], 118, True, (14, 22), (0.55, 0.55, 0.6), 1.0, (0, 0, 0, 0),
     "取り立ては容赦がない。回転権も奪う。",
     [("attack", 13, 1, ""), ("attack", 15, 1, ""), ("jam", 1, 1, "差し押さえ"), ("attack", 17, 1, "取り立て")]),
    ("silver_tongue", "千枚舌の胴元", "elite", [2], 200, False, (35, 50), (0.95, 0.8, 1.0), 1.15, (1.0, 0.6, 1.0, 0.6),
     "強化、毒、大技と手数が多い。",
     [("buff", 25, 1, "口上"), ("multi_attack", 5, 3, "札の雨"), ("poison", 3, 1, "甘い毒"), ("charge", 0, 1, ""),
      ("attack", 32, 1, "大勝負")]),
    ("scale_inquisitor", "天秤の審問官", "boss", [2], 320, False, (80, 100), (1.0, 0.95, 0.75), 1.4, (1.0, 0.9, 0.4, 0.8),
     "第 2 幕の主。天秤が傾くと大技が来る。",
     [("guard", 20, 1, "天秤の盾"), ("attack", 15, 1, ""), ("poison", 4, 1, "裁きの毒"), ("charge", 0, 1, ""),
      ("attack", 38, 1, "審判"), ("multi_attack", 6, 3, "罰の鎖")]),
    # 第 3 幕 神域の階
    ("halo_sentinel", "光輪の衛士", "normal", [3], 140, True, (18, 28), (1.0, 1.0, 0.85), 1.0, (1.0, 1.0, 0.7, 0.6),
     "硬い守りと重い一撃。",
     [("attack", 16, 1, ""), ("guard", 18, 1, ""), ("attack", 20, 1, "光輪斬"), ("multi_attack", 7, 2, "")]),
    ("time_eater", "時喰い", "normal", [3], 130, True, (18, 28), (0.6, 0.85, 1.0), 0.95, (0.4, 0.8, 1.0, 0.6),
     "時間を喰らう獣。回転権と体力をじわじわ削る。",
     [("jam", 1, 1, "時喰らい"), ("attack", 17, 1, ""), ("poison", 3, 1, "腐食"), ("multi_attack", 6, 3, "")]),
    ("seven_eyed_beast", "七つ目の守護獣", "elite", [3], 270, False, (45, 60), (0.9, 0.5, 0.5), 1.25, (1.0, 0.3, 0.3, 0.7),
     "七つの目で狙いを定め、大技を放つ。",
     [("attack", 18, 1, ""), ("charge", 0, 1, ""), ("attack", 42, 1, "七眼の光"), ("guard", 20, 1, ""), ("buff", 20, 1, "凝視")]),
    ("moth_masked_lord", "蛾の仮面の主", "boss", [3], 440, False, (0, 0), (0.85, 0.8, 1.0), 1.6, (0.8, 0.6, 1.0, 0.9),
     "地獄の賭場の主。最後の勝負。",
     [("attack", 18, 1, ""), ("multi_attack", 7, 3, "鱗粉の嵐"), ("poison", 4, 1, "夜の毒"), ("guard", 25, 1, ""),
      ("charge", 0, 1, ""), ("attack", 48, 1, "終の大勝負"), ("buff", 20, 1, "仮面の笑み")]),
]


def color(c):
    return "Color(%s)" % ", ".join("%g" % v for v in (list(c) + ([1] if len(c) == 3 else [])))


def main():
    out_dir = os.path.join(ROOT, "data", "enemies")
    os.makedirs(out_dir, exist_ok=True)
    for (eid, name, tier, acts, hp, rnd, gold, tint, scale, glow, desc, actions) in ENEMIES:
        lines = ['[gd_resource type="Resource" script_class="EnemyData" load_steps=%d format=3]' % (len(actions) + 3), "",
                 '[ext_resource type="Script" path="res://src/data/run/enemy_data.gd" id="1"]',
                 '[ext_resource type="Script" path="res://src/data/run/enemy_action_data.gd" id="2"]', ""]
        hp_pct, dmg_pct = SCALE[(acts[0], tier)]
        hp = hp * hp_pct // 100
        for i, (kind, value, hits, label) in enumerate(actions):
            if kind in ("attack", "multi_attack"):
                value = max(1, value * dmg_pct // 100)
            lines += ['[sub_resource type="Resource" id="a%d"]' % i, 'script = ExtResource("2")',
                      'kind = &"%s"' % kind, "value = %d" % value, "hits = %d" % hits]
            if label:
                lines.append('label = "%s"' % label)
            lines.append("")
        lines += ["[resource]", 'script = ExtResource("1")', 'id = &"%s"' % eid, 'display_name = "%s"' % name,
                  'tier = &"%s"' % tier, "acts = PackedInt32Array(%s)" % ", ".join(map(str, acts)),
                  "max_hp = %d" % hp,
                  'actions = Array[ExtResource("2")]([%s])' % ", ".join('SubResource("a%d")' % i for i in range(len(actions))),
                  "start_random = %s" % ("true" if rnd else "false"),
                  "gold_min = %d" % gold[0], "gold_max = %d" % gold[1],
                  "tint = %s" % color(tint), "scale = %g" % scale, "glow = %s" % color(glow),
                  'description = "%s"' % desc, ""]
        with open(os.path.join(out_dir, eid + ".tres"), "w", encoding="utf-8") as f:
            f.write("\n".join(lines))
    print("%d 体を書き出した" % len(ENEMIES))


if __name__ == "__main__":
    main()
