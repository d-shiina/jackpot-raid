#!/usr/bin/env python3
"""run_sim.gd の JSON から、キャラクター × 装備の表（Markdown）を作る。
使い方: python3 tools/sim/character_build_report.py <run_sim の JSON …>
踏破率は計算上の打ち手のもので、人の実測ではない。"""
import collections
import json
import math
import os
import sys

ART = {"d:art_edge", "d:art", "d:art_magazine"}


def row(path):
    runs = json.load(open(path))["runs"]
    n = len(runs)
    won = sum(r["won"] for r in runs) / n
    battles = [b for r in runs for b in r["battles"]]
    src = collections.Counter()
    late = collections.Counter()
    for b in battles:
        for k, v in b.get("src", {}).items():
            if k.startswith("d:"):
                src[k] += v
                if b["act"] == 3:
                    late[k] += v

    def share(c, pick):
        total = sum(c.values()) or 1
        return 100 * sum(v for k, v in c.items() if pick(k)) / total

    art = lambda k: k.startswith("d:art")
    turns = collections.defaultdict(list)
    for b in battles:
        turns[b["act"]].append(b["turns"])
    top = max(((v, k) for k, v in src.items() if k.startswith("d:role_")), default=(0, "-"))[1][7:]
    return "| %s | %d ± %d%% | %d%% | %d%% | %s | %.1f | %d%% / %d%% | %s %d%% | %.1f | %.2f |" % (
        os.path.basename(path)[2:-5], round(100 * won), round(100 * math.sqrt(won * (1 - won) / n)),
        round(100 * sum(r["act"] >= 2 for r in runs) / n), round(100 * sum(r["act"] >= 3 for r in runs) / n),
        " / ".join("%.1f" % (sum(v) / len(v)) for _, v in sorted(turns.items())),
        sum(b["taken"] for b in battles) / len(battles), round(share(src, art)), round(share(late, art)),
        top, round(share(src, lambda k: k == "d:role_" + top)),
        sum(b["ultimates"] for b in battles) / len(battles), sum(len(b["rush"]) for b in battles) / len(battles))


print("| 条件 | 踏破率 | 1 幕を突破 | 2 幕を突破 | 1 戦のターン（1 / 2 / 3 幕） | 1 戦の被ダメージ | 回し方の技の割合（全体 / 3 幕） | いちばん多い役 | 1 戦の必殺技 | 1 戦の RUSH |")
print("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
for p in sys.argv[1:]:
    if os.path.exists(p):
        print(row(p))
