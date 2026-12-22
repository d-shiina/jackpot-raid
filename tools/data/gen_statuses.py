#!/usr/bin/env python3
"""状態異常のデータ（data/statuses/*.tres）を表から生成する。数値の調整はこの表を直して再実行する。
使い方: python3 tools/data/gen_statuses.py
"""
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
# id, 名前, 説明, いつ, 重ね方, 最大, 減り, 1 あたり, 良い状態, アイコン, 色
STATUSES = [
    ("poison", "毒", "ターンの終わりに、強さと同じダメージ。毎ターン 1 弱まる。ブロックで防げない。", "turn_end", "add", 20, 1, 1, False, "skull", (.62, .42, .82)),
    ("burn", "燃焼", "ターンの終わりに、強さ × 2 のダメージ。", "turn_end", "refresh", 5, 0, 2, False, "bolt", (.95, .48, .24)),
    ("bleed", "出血", "ターンの終わりに、強さと同じダメージ。重ねるほど深くなる。", "turn_end", "add", 6, 0, 1, False, "sword", (.86, .24, .28)),
    ("vulnerable", "脆弱", "受けるダメージが 1 につき 25% 増える。", "hit", "refresh", 2, 0, 25, False, "shield", (.90, .62, .36)),
    ("attack_down", "攻撃力低下", "与えるダメージが 1 につき 25% 減る。", "attack", "refresh", 2, 0, 25, False, "sword", (.50, .62, .80)),
    ("defense_down", "防御力低下", "得るブロックが 1 につき 25% 減る。", "hit", "refresh", 2, 0, 25, False, "shield", (.50, .62, .80)),
    ("stun", "スタン", "次の行動ができない。続けては効かない。", "act", "refresh", 1, 1, 1, False, "bolt", (.95, .86, .40)),
    ("regen", "再生", "ターンの終わりに、強さと同じだけ回復する。", "turn_end", "add", 20, 0, 1, True, "heart", (.46, .86, .56)),
]


def main():
    out = os.path.join(ROOT, "data", "statuses")
    os.makedirs(out, exist_ok=True)
    for sid, name, desc, timing, stacking, top, decay, value, good, icon, c in STATUSES:
        with open(os.path.join(out, sid + ".tres"), "w", encoding="utf-8") as f:
            f.write("\n".join([
                '[gd_resource type="Resource" script_class="StatusData" format=3]', "",
                '[ext_resource type="Script" path="res://src/data/battle/status_data.gd" id="1"]', "", "[resource]",
                'script = ExtResource("1")', 'id = &"%s"' % sid, 'display_name = "%s"' % name, 'description = "%s"' % desc,
                'timing = &"%s"' % timing, 'stacking = &"%s"' % stacking, "max_stacks = %d" % top, "decay = %d" % decay, "value = %d" % value,
                "good = %s" % str(good).lower(), 'icon = &"%s"' % icon, "color = Color(%g, %g, %g, 1)" % c, ""]))
    print("%d 種類を書き出した" % len(STATUSES))


if __name__ == "__main__":
    main()
