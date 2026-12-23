"""吹き出しの場面と言葉（data/reactions.tres）を表から生成する。使い方: python3 tools/data/gen_reactions.py
言葉を足す・替えるときは CUES を直す。explorer = 少年、mage = 少女、"" = だれでも（敵も）。同じ場面に複数書くと、その中から選ぶ。"""
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "data" / "reactions.tres"
TALK, SHOUT, MUTTER = 0, 1, 2

# id, 形, 赤く大きく, 優先, 秒, 間隔, 言葉
CUES = [
    # 筐体の画面。目押しの最中に出るものは、読まなくてよい記号だけにする
    ("aim", SHOUT, False, 3, 1.1, 0, {"": ["！！"]}),
    ("omen_weak", TALK, False, 1, 0.9, 0, {"": ["？", "！？"]}),
    ("omen_strong", SHOUT, False, 2, 1.0, 0, {"": ["！！"]}),
    ("confirm", SHOUT, True, 4, 1.3, 0, {"": ["！！！"]}),
    ("reach", SHOUT, False, 3, 1.4, 0, {"": ["！！"]}),
    ("near_miss", MUTTER, False, 2, 1.2, 0, {"explorer": ["ああっ…", "おしいっ"], "mage": ["そんな…", "あと少し…"]}),
    ("perfect", TALK, False, 2, 1.1, 6, {"explorer": ["よしっ！", "見えた！"], "mage": ["ふふっ", "読み通り！"]}),
    ("big", TALK, False, 1, 1.0, 8, {"explorer": ["いいぞ！", "おおっ！"], "mage": ["やった！", "きれい…！"]}),
    ("jackpot", SHOUT, True, 5, 1.8, 0, {"explorer": ["きたーっ！！", "うおおっ！！"], "mage": ["きたっ！！", "すごいっ！！"]}),
    ("miss", MUTTER, False, 1, 1.1, 0, {"": ["……"]}),
    ("danger", MUTTER, False, 2, 1.3, 0, {"explorer": ["まずい…", "あと少しだけ…"], "mage": ["まずいかも…", "落ちついて…"]}),
    # 3D の戦場
    ("power", SHOUT, False, 2, 0.9, 0, {"explorer": ["いくぞ！！"], "mage": ["いきます！！"]}),
    ("guard", TALK, False, 1, 0.9, 4, {"explorer": ["へへっ", "効かない！"], "mage": ["ふう…", "平気です！"]}),
    ("hurt", SHOUT, False, 3, 0.8, 1.5, {"explorer": ["ぐっ…！", "いてっ！"], "mage": ["きゃっ！", "いたっ！"]}),
    ("ally_down", SHOUT, False, 3, 1.0, 0, {"": ["！！"]}),
    ("rescued", TALK, False, 3, 1.1, 0, {"explorer": ["助かった！"], "mage": ["ありがとう！"]}),
    ("victory", SHOUT, False, 4, 1.6, 0, {"explorer": ["やったー！！", "勝ったぞ！！"], "mage": ["やりました！！", "勝てた…！"]}),
    ("boss", SHOUT, False, 3, 1.1, 0, {"": ["！！"]}),
    ("rare", SHOUT, False, 3, 1.1, 0, {"": ["！？"]}),
    # 敵
    ("foe_shock", SHOUT, False, 3, 1.4, 0, {"": ["！？"]}),
]

out = ['[gd_resource type="Resource" script_class="ReactionTable" format=3]', "",
       '[ext_resource type="Script" path="res://src/data/reaction/reaction_table.gd" id="1"]',
       '[ext_resource type="Script" path="res://src/data/reaction/reaction_cue.gd" id="2"]', ""]
for cid, shape, hot, pri, hold, cool, lines in CUES:
    words = ", ".join('&"%s": PackedStringArray(%s)' % (k, ", ".join(f'"{w}"' for w in v)) for k, v in lines.items())
    out += [f'[sub_resource type="Resource" id="{cid}"]', 'script = ExtResource("2")', f'id = &"{cid}"', f"shape = {shape}", f"hot = {str(hot).lower()}",
            f"priority = {pri}", f"hold = {float(hold)}", f"cooldown = {float(cool)}",
            "lines = Dictionary[StringName, PackedStringArray]({%s})" % words, ""]
out += ["[resource]", 'script = ExtResource("1")',
        'cues = Array[ExtResource("2")]([%s])' % ", ".join(f'SubResource("{c[0]}")' for c in CUES)]
OUT.write_text("\n".join(out) + "\n")
print("reactions:", len(CUES), "cues")
