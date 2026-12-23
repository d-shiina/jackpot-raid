"""吹き出しの場面と顔・記号（data/reactions.tres）を表から生成する。使い方: python3 tools/data/gen_reactions.py
キャラクターはしゃべらない。顔マークと ! ? . だけ（D-084、人間の指示）。"""
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "data" / "reactions.tres"
TALK, SHOUT, MUTTER = 0, 1, 2

# id, 形, 赤く大きく, 優先, 秒, 間隔, 顔（ReactionFace。"" なら無し）, 記号
CUES = [
    # 筐体の画面
    ("aim", SHOUT, False, 3, 1.1, 0, "", "!!"),
    ("omen_weak", TALK, False, 1, 0.9, 0, "", "?"),
    ("omen_strong", SHOUT, False, 2, 1.0, 0, "", "!!"),
    ("confirm", SHOUT, True, 4, 1.3, 0, "star", "!!"),
    ("reach", SHOUT, False, 3, 1.4, 0, "", "!!"),
    ("blunder", MUTTER, False, 3, 1.4, 5, "flat", "...?"),
    ("near_miss", MUTTER, False, 2, 1.2, 0, "sad", ""),
    ("perfect", TALK, False, 2, 1.1, 6, "smile", ""),
    ("big", TALK, False, 1, 1.0, 8, "joy", ""),
    ("jackpot", SHOUT, True, 5, 1.8, 0, "star", "!!"),
    ("miss", MUTTER, False, 1, 1.1, 0, "flat", ""),
    ("danger", MUTTER, False, 2, 1.3, 0, "worry", ""),
    # 3D の戦場
    ("power", SHOUT, False, 2, 0.9, 0, "fight", ""),
    ("guard", TALK, False, 1, 0.9, 4, "smile", ""),
    ("hurt", SHOUT, False, 3, 0.8, 1.5, "pain", ""),
    ("ally_down", SHOUT, False, 3, 1.0, 0, "", "!!"),
    ("rescued", TALK, False, 3, 1.1, 0, "joy", ""),
    ("victory", SHOUT, False, 4, 1.6, 0, "joy", ""),
    ("boss", SHOUT, False, 3, 1.1, 0, "", "!!"),
    ("rare", SHOUT, False, 3, 1.1, 0, "", "!?"),
    # 敵
    ("foe_shock", SHOUT, False, 3, 1.4, 0, "", "!?"),
]
assert all(set(c[7]) <= set("!?.") and (c[6] or c[7]) for c in CUES), "セリフは入れない（顔と記号だけ）"

out = ['[gd_resource type="Resource" script_class="ReactionTable" format=3]', "",
       '[ext_resource type="Script" path="res://src/data/reaction/reaction_table.gd" id="1"]',
       '[ext_resource type="Script" path="res://src/data/reaction/reaction_cue.gd" id="2"]', ""]
for cid, shape, hot, pri, hold, cool, face, mark in CUES:
    out += [f'[sub_resource type="Resource" id="{cid}"]', 'script = ExtResource("2")', f'id = &"{cid}"', f"shape = {shape}", f"hot = {str(hot).lower()}",
            f"priority = {pri}", f"hold = {float(hold)}", f"cooldown = {float(cool)}",
            f'face = &"{face}"', f'mark = "{mark}"', ""]
out += ["[resource]", 'script = ExtResource("1")',
        'cues = Array[ExtResource("2")]([%s])' % ", ".join(f'SubResource("{c[0]}")' for c in CUES)]
OUT.write_text("\n".join(out) + "\n")
print("reactions:", len(CUES), "cues")
