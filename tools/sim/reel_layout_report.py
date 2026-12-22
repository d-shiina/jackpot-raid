"""リール配列の比較（tools/sim/reel_layout_sim.gd の結果）を 1 つのレポートにまとめる。
使い方: python3 tools/sim/reel_layout_report.py <出力.md> "<見出し>=<結果.json>,<結果.json>…" ["<見出し>=…" …]
最初の条件が「いまの値」。2 つ目以降は比較する条件（シナジーなし・調整案）。
"""
import json
import sys
from collections import defaultdict

LAYOUTS = [("initial", "初期配列"), ("random", "ランダム追加"), ("even", "均等配置"), ("cluster", "集中配置"), ("best", "おすすめ配置"),
           ("synergy", "シナジー特化"), ("mono_bolt", "雷だけ追加"), ("mono_sword", "剣だけ追加"), ("mono_shield", "盾だけ追加")]
PLAYERS = [("skilled", "上手（±500mk で狙う）"), ("casual", "ふつう（±1000mk で狙う）"), ("random", "狙わない")]


def load(files):
    rows = defaultdict(list)
    for name in files.split(","):
        for r in json.load(open(name)):
            rows[(r["player"], r["layout"])].append(r)
    return rows


def stats(rs):
    n = sum(r["spins"] for r in rs)
    total = lambda k: sum(r[k] for r in rs)
    return {"spins": n, "damage": total("damage") / n, "block": total("block") / n, "heal": total("heal") / n, "max": max(r["max"] for r in rs),
            "hit": 100 * total("hit") / n, "perfect": 100 * total("perfect") / n / 3, "bonus": 100 * total("bonus") / n, "rush": 100 * total("rush_spins") / n}


def main():
    out, conds = sys.argv[1], [a.split("=", 1) for a in sys.argv[2:]]
    data = [(name, load(files)) for name, files in conds]
    base = data[0][1]
    text = ["# リール配列の比較", "", "`tools/sim/reel_layout_sim.gd` で本番の `SlotGame` を回した実測。自動生成（`tools/sim/reel_layout_report.py`）。読み取りと提案は `docs/REEL_CUSTOMIZATION.md` 9 章。", "",
            "- 配列は、初期配列に 9 枚足したもの（単一絵柄だけはその条件の 1 リールの上限まで）。ランダム・均等・集中・おすすめは足す絵柄が同じで、場所だけが違う。",
            "- 1 条件あたり %s 回転以上。大当たりと RUSH を含む通しの平均なので、値は回転ごとのばらつきが大きい。数 %% の差は誤差と見る。" % format(min(stats(r)["spins"] for r in base.values()), ","),
            "- 「狙う」打ち手は、その配列でいちばん効果の大きい役を狙う。盾を狙えばダメージは下がる。",
            "- 均等・集中・おすすめ・シナジー特化の配列と狙う役は、**条件ごとに選び直している**（倍率が変われば、よい場所も変わる）。条件の間で比べるときは、配列が変わらない初期配列・雷だけ・剣だけ・盾だけを見る。", ""]
    for i, (name, rows) in enumerate(data):
        text += ["## %d. %s" % (i + 1, name), ""]
        for pid, pname in PLAYERS:
            present = [(l, t) for l, t in LAYOUTS if (pid, l) in rows]
            if not present:
                continue
            text += ["### %s" % pname, "", "| 配列 | 平均ダメージ | 最大ダメージ | ブロック | 回復 | 役成立率 | PERFECT 率 | ボーナス入賞率 | RUSH の回転の割合 |", "| --- | --: | --: | --: | --: | --: | --: | --: | --: |"]
            for lid, title in present:
                s = stats(rows[(pid, lid)])
                text.append("| %s | %.1f | %s | %.1f | %.1f | %.1f%% | %.1f%% | %.2f%% | %.1f%% |" % (title, s["damage"], format(s["max"], ","), s["block"], s["heal"], s["hit"], s["perfect"], s["bonus"], s["rush"]))
            text.append("")
    if len(data) > 1:
        text += ["## %d. 条件ごとの平均ダメージ（ふつうの打ち手）" % (len(data) + 1), "", "| 配列 | " + " | ".join(n for n, _ in data) + " |", "| --- |" + " --: |" * len(data)]
        for lid, title in LAYOUTS:
            cells = ["%.1f" % stats(rows[("casual", lid)])["damage"] if ("casual", lid) in rows else "—" for _, rows in data]
            text.append("| %s | %s |" % (title, " | ".join(cells)))
        text.append("")
    open(out, "w").write("\n".join(text))


main()
