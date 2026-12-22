#!/usr/bin/env python3
"""tools/sim/run_sim.gd の結果（JSON）から docs/reports/RUN_SIM_REPORT.md を作る。
使い方: python3 tools/sim/run_report.py 出力.md 入力1.json [入力2.json ...]
"""
import json, sys
from collections import defaultdict

out, files = sys.argv[1], sys.argv[2:]
profiles = {}
for f in files:
    d = json.load(open(f))
    profiles.setdefault(d["profile"], []).extend(d["runs"])
ORDER = ["random", "aim0", "aim25", "aim50", "aim75", "aim100", "casual", "skilled"]
profiles = dict(sorted(profiles.items(), key=lambda kv: (ORDER.index(kv[0].split()[0]) if kv[0].split()[0] in ORDER else 99, kv[0])))
LABEL = {"random": "狙わない", "casual": "ふつう（±1000mk）", "skilled": "上手（±500mk）", **{"aim%d" % k: "目押し %d%%" % k for k in (0, 25, 50, 75, 100)}}
LABEL.update({"%s party%d" % (p, k): "%s・%d 人" % (LABEL[p].split("（")[0], k) for p in ("casual", "skilled") for k in (2, 3, 4)})
md = ["# ラン全体のシミュレーション（自動生成）", "",
      "`tools/sim/run_sim.gd` がゲーム本体の `SlotGame` と `RunState` をそのまま動かした結果。打ち手はすべて想定（人間の実測ではない）。",
      "- 狙わない: 適当な時刻に押す。防御回転なし。道・報酬は先頭。",
      "- ふつう / 上手: 剣（大技や大ダメージの予告なら盾、HP が少なければハート）を中段へ早めに狙う。誤差 ±1000 / ±500mk。",
      "  確定告知・「狙え！」でボーナス絵柄を推測して狙う。大技の準備・大ダメージの予告で防御回転。道は HP とゴールドで選ぶ。",
      "- 目押し N%: 1 回の停止ごとに N% の確率で ±150mk の精度で狙い、残りは適当な時刻に押す。ほかの判断は「ふつう」と同じ。",
      "- リール改造の確定時の蹴飛ばし検査は省いている（速度のため）。",
      "- 装備: 初期の筐体（石の祠）から始まり、報酬の装備は 1 つ目を受け取って空いているスロットに付ける。部位強化・付け替え・ショップの装備は使わない。", ""]
md += ["## ランの結果", "", "| 打ち手 | ラン数 | クリア | 第 1 幕で終了 | 第 2 幕で終了 | 第 3 幕で終了 | 平均レリック | 平均の戦闘数 |",
       "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
for p, runs in profiles.items():
    n = len(runs)
    won = sum(r["won"] for r in runs)
    died = defaultdict(int)
    for r in runs:
        if not r["won"]:
            died[r["act"]] += 1
    md.append("| %s | %d | %.1f%% | %.1f%% | %.1f%% | %.1f%% | %.1f | %.1f |" % (
        LABEL.get(p, p), n, 100 * won / n, 100 * died[1] / n, 100 * died[2] / n, 100 * died[3] / n,
        sum(r["relics"] for r in runs) / n, sum(len(r["battles"]) for r in runs) / n))
md.append("")
md += ["## 戦闘の中身", "",
       "- 被ダメージ・最大は 1 戦闘あたりの平均と、敵の番 1 回で受けた最大値。妨害はリールの加速・図柄の封印・スピンの減少のどれかがかかったターンの割合。",
       "- RUSH 突入は 1 戦闘あたりの回数。継続は RUSH 1 回で消化した回転数の平均。上位 RUSH 継続は、上位まで行った RUSH で上位のあいだに消化した回転数の平均。",
       "- 報酬はラン 1 回で得たゴールド（使ったぶんを引いた残り）・レリック・素材の数の平均。オーバーキルは、倒した敵のうち余剰ダメージが最大 HP の 75% 以上（OVERKILL）だった割合。", "",
       "| 打ち手 | 雑魚のターン | エリートのターン | ボスのターン | 1 戦のスピン | 被ダメージ | 最大の被ダメージ | ブレイクのあった戦闘 | 妨害のあったターン | PERFECT 率 | RUSH 突入 | RUSH 継続 | 上位 RUSH まで行った割合 | 上位 RUSH 継続 | オーバーキル | ゴールド残 | 素材 |",
       "| --- |" + " ---: |" * 16]
for p, runs in profiles.items():
    bs = [b for r in runs for b in r["battles"]]
    if not bs or "rush" not in bs[0]:
        continue
    av = lambda xs: sum(xs) / max(len(xs), 1)
    tier = lambda t: "%.1f" % av([b["turns"] for b in bs if b["tier"] == t])
    rush = [x for b in bs for x in b["rush"]]
    upper = [x["upper"] for x in rush if x["top"] > 0]
    kills = [k for b in bs for k in b["overkill"] if k >= 0]
    md.append("| %s | %s | %s | %s | %.1f | %.1f | %d | %.0f%% | %.0f%% | %.0f%% | %.2f 回 | %.1f | %.0f%% | %.1f | %.0f%% | %.0f | %.1f |" % (
        LABEL.get(p, p), tier("normal"), tier("elite"), tier("boss"), av([b["spins"] for b in bs]), av([b["taken"] for b in bs]), max(b["worst_turn"] for b in bs),
        100 * av([b["breaks"] > 0 for b in bs]), 100 * sum(b["jams"] for b in bs) / max(sum(b["turns"] for b in bs), 1),
        100 * sum(b["perfect"] for b in bs) / max(sum(b["stops"] for b in bs), 1), len(rush) / len(bs), av([x["chain"] for x in rush]),
        100 * len(upper) / max(len(rush), 1), av(upper), 100 * av([k >= 75 for k in kills]), av([r["gold"] for r in runs]), av([sum(r["materials"].values()) for r in runs])))
md.append("")
for p, runs in profiles.items():
    md += ["## 敵ごと（%s）" % LABEL.get(p, p), "",
           "| 敵 | 区分 | 幕 | 戦闘数 | 勝率 | 平均ターン | 平均被ダメージ | 1 回転の与ダメージ |", "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |"]
    agg = defaultdict(lambda: {"n": 0, "w": 0, "turns": 0, "loss": 0, "dealt": 0, "spins": 0})
    meta = {}
    for r in runs:
        for b in r["battles"]:
            a = agg[b["id"]]
            a["n"] += 1
            a["w"] += b["win"]
            a["turns"] += b["turns"]
            a["loss"] += b["hp_before"] - b["hp_after"]
            a["dealt"] += b["dealt"]
            a["spins"] += b["spins"]
            meta[b["id"]] = (b["tier"], b["act"])
    order = sorted(agg, key=lambda k: (meta[k][1], ["normal", "elite", "boss"].index(meta[k][0]), k))
    for k in order:
        a = agg[k]
        md.append("| %s | %s | %d | %d | %.1f%% | %.1f | %.1f | %.1f |" % (k, meta[k][0], meta[k][1], a["n"], 100 * a["w"] / a["n"],
                  a["turns"] / a["n"], a["loss"] / a["n"], a["dealt"] / max(a["spins"], 1)))
    md.append("")
open(out, "w", encoding="utf-8").write("\n".join(md))
print(out)
