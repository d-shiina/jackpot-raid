#!/usr/bin/env python3
"""キャラクターごとの run_sim.gd の結果（JSON）を並べて比べる。
使い方: python3 tools/sim/character_report.py <出力.md または -> 入力.json [...]   （- なら画面に表だけ出す）
入力は `run_sim.gd -- <ラン数> <出力.json> <打ち手> <シード> party<人数> <explorer|mage>` の結果。
"""
import json
import math
import sys
from collections import defaultdict

ORDER = ["aim0", "aim25", "aim50", "aim75", "aim100", "casual", "skilled"]
LABEL = {"casual": "ふつう（±1000mk）", "skilled": "上手（±500mk）", **{"aim%d" % k: "目押し %d%%" % k for k in (0, 25, 50, 75, 100)}}
HERO = {"explorer": "剣士", "mage": "魔法使い", "": "共通の性能（以前）"}


def row(runs):
    n = len(runs)
    bs = [b for r in runs for b in r["battles"]]
    won = sum(r["won"] for r in runs) / n
    spins = max(sum(b["spins"] for b in bs), 1)
    turns = max(sum(b["turns"] for b in bs), 1)
    dealt = max(sum(b["dealt"] for b in bs), 1)
    boss = [b for b in bs if b["tier"] == "boss"]
    return {
        "n": n, "won": 100 * won, "se": 196 * math.sqrt(max(won * (1 - won), 1e-9) / n),
        "bwin": 100 * sum(b["win"] for b in bs) / len(bs), "boss": 100 * sum(b["win"] for b in boss) / max(len(boss), 1),
        "per_spin": dealt / spins, "per_turn": dealt / turns, "turns": turns / len(bs), "run_turns": turns / n,
        "taken": sum(b["taken"] for b in bs) / len(bs), "ult": sum(b["ultimates"] for b in bs) / len(bs),
        "ult_any": 100 * sum(b["ultimates"] > 0 for b in bs) / len(bs), "ult_share": 100 * sum(b["ult_dealt"] for b in bs) / dealt,
        "ult_dmg": sum(b["ult_dealt"] for b in bs) / max(sum(b["ultimates"] for b in bs), 1),
        "boss_turns": sum(b["turns"] for b in boss) / max(len(boss), 1),
    }


def main():
    out, files = sys.argv[1], sys.argv[2:]
    data = defaultdict(list)
    for f in files:
        d = json.load(open(f, encoding="utf-8"))
        p, _, party = d["profile"].partition(" party")
        data[(int(party or 1), p, d["character"])].extend(d["runs"])
    md = []
    for party in sorted({k[0] for k in data}):
        md += ["## %s" % ("1 人" if party == 1 else "%d 人（仲間はコンピューター）" % party), "",
               "| 打ち手 | キャラクター | ラン数 | クリア率 | 戦闘の勝率 | ボスの勝率 | 1 回転の与ダメージ | 1 ターンの与ダメージ | 1 戦の平均ターン | ランで生き延びたターン | 1 戦の被ダメージ | 必殺技（1 戦あたり） | 必殺技を使えた戦闘 | 必殺技 1 回の与ダメージ | 与ダメージに占める必殺技 |",
               "| --- | --- |" + " ---: |" * 13]
        keys = sorted((k for k in data if k[0] == party), key=lambda k: (ORDER.index(k[1]) if k[1] in ORDER else 99, k[2]))
        for k in keys:
            r = row(data[k])
            md.append("| %s | %s | %d | %.1f%% ±%.0f | %.1f%% | %.1f%% | %.1f | %.1f | %.1f | %.1f | %.1f | %.2f 回 | %.0f%% | %.0f | %.0f%% |" % (
                LABEL.get(k[1], k[1]), HERO.get(k[2], k[2]), r["n"], r["won"], r["se"], r["bwin"], r["boss"], r["per_spin"], r["per_turn"],
                r["turns"], r["run_turns"], r["taken"], r["ult"], r["ult_any"], r["ult_dmg"], r["ult_share"]))
        md.append("")
    if out == "-":
        print("\n".join(md))
        return
    head = ["# キャラクターの比較（自動生成）", "",
            "`tools/sim/run_sim.gd` がゲーム本体の `SlotGame` と `RunState` をそのまま動かした結果（作り方は docs/CHARACTERS.md）。打ち手はすべて想定で、人間の実測ではない。",
            "- 目押し N%: 停止ごとに N% の確率で ±150mk の精度で狙い、残りは適当な時刻に押す。ふつう / 上手は毎回狙って、誤差が ±1000 / ±500mk。",
            "- 狙う絵柄: 剣士は剣、魔法使いは 宝石 → 雷 → 雷。大技や大ダメージの予告には盾と防御回転、HP が少なければハート。",
            "- 必殺技は魔力が足りしだい使う。運命解放（魔力 10）は使わない。道・報酬・店の選び方は両キャラクターとも同じ。",
            "- クリア率の ± は 95% の幅。平均のターンと与ダメージには負けた戦闘も含む。「ランで生き延びたターン」は 1 ランの合計。", ""]
    open(out, "w", encoding="utf-8").write("\n".join(head + md))


if __name__ == "__main__":
    main()
