#!/usr/bin/env python3
"""育成の比較表を作る。run_sim.gd の JSON を並べて Markdown の表にする（前後の説明は docs/reports/GROWTH_REPORT.md に手で書く）。
使い方: python3 tools/sim/growth_report.py 表示名=ファイル.json[,ファイル.json…] …
"""
import json
import sys


def mean(x):
    x = list(x)
    return sum(x) / len(x) if x else 0.0


def row(name, files):
    runs = [r for f in files.split(",") for r in json.load(open(f))["runs"]]
    battles = [b for r in runs for b in r["battles"]]
    tally = [r["tally"] for r in runs]
    after = [a for t in tally for a in t["after_battle"] if len(a) == 3]
    n = len(runs)
    p = mean(r["won"] for r in runs)
    edits = ("adds", "removes", "enchants", "evolves", "exchanges", "arranges")
    return [
        name, str(n),
        "%.0f%% ± %.0f" % (100 * p, 100 * (p * (1 - p) / n) ** 0.5),
        "%.0f%%" % (100 * mean(r["won"] or r["act"] >= 2 for r in runs)),
        "%.0f%%" % (100 * mean(r["won"] or r["act"] >= 3 for r in runs)),
        "%.0f%%" % (100 * mean(b["win"] for b in battles if b["tier"] == "boss")),
        "%.1f" % mean(b["turns"] for b in battles),
        "%.0f" % mean(b["dealt"] for b in battles),
        "%.1f" % mean(b["taken"] for b in battles),
        "%.1f" % mean(b["mana"] for b in battles),
        "%.1f" % mean(b["ultimates"] for b in battles),
        "%.2f" % mean(len(b["rush"]) for b in battles),
        "%.1f" % mean(sum(t[k] for k in edits) for t in tally),
        "%.1f" % mean(r["relics"] for r in runs),
        "%.0f / %.0f" % (mean(r["stats"].get("gold_earned", 0) for r in runs), mean(r["gold_spent"] for r in runs)),
        "%.1f / %.1f" % (mean(a[0] for a in after), mean(a[1] for a in after)),
    ]


HEAD = ["条件", "ラン", "踏破率", "2 幕へ", "3 幕へ", "主に勝つ", "ターン", "与えた", "受けた", "魔力", "必殺技", "RUSH",
        "リール改造", "レリック", "ゴールド 得た / 使った", "戦闘後の選択 / 画面"]
print("| " + " | ".join(HEAD) + " |")
print("|" + " --- |" * len(HEAD))
for a in sys.argv[1:]:
    print("| " + " | ".join(row(*a.split("=", 1))) + " |")
