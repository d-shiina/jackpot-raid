#!/usr/bin/env python3
"""tools/sim/aim_sim.gd の結果（JSON）をまとめて docs/reports/AIM_REPORT.md を作る。
使い方: python3 tools/sim/aim_report.py 出力.md 入力1.json [入力2.json ...]
"""
import json, sys

out, files = sys.argv[1], sys.argv[2:]
rows = []
for f in files:
    rows += json.load(open(f))
order = {"none": 0, "omniscient": 1, "human": 2}
rows.sort(key=lambda r: (not r["pull"], order[r["recog"]], r["aim"] != "center", r["error"]))

def pct(a, b):
    return f"{100.0 * a / b:.1f}%" if b else "-"

name = {"none": "目押ししない", "omniscient": "全知", "human": "人間"}
def who(r):
    if r["recog"] == "none":
        return "目押ししない | - "
    return f"{name[r['recog']]}（{'中心狙い' if r['aim']=='center' else '早め狙い'}） | ±{r['error']} "
L = []
L.append("# 目押し・引き込みの影響の実測（自動生成）")
L.append("")
L.append("`tools/sim/aim_sim.gd` が生成。ゲーム本体の `SlotGame` を各条件 %d 回転、設定 1、告知カスタム normal、レリックなし。" % rows[0]["spins"])
L.append("")
L.append("- 認識: 全知 = 告知・運命干渉・「狙え！」のどれかを見たら成立した絵柄そのものを全リールで狙う。"
         "人間 = 確定告知・「狙え！」ならボーナス絵柄を狙う（どれか分からないので外すたびに赤 7 → BAR → 虹 7 と替える）。運命干渉なら最後のリールでリーチの絵柄をリーチの段に狙う。")
L.append("- 精度と狙い方: 中心狙い = 狙った絵柄の中心 ±誤差 mk（遅れると引き込めない。以前の aimer）。早め狙い = 遅れないように誤差ぶんだけ早めを狙う（中心の 0〜2×誤差 手前で押し、滑りで引き込ませる）。1 コマ = 1000mk。")
L.append("- 引き込み あり = 本番（最大 4 コマ）。なし = 成立中のボーナスを引き込まない（滑り 0 で止まる位置にあるときだけ揃う）。")
L.append("- 判定幅は揃うかどうかに関係しない（評価だけ）。判定の分布は、揃った回転の 3 リールのうち最も悪い判定を、同じ押し位置で旧幅（±50/150/300）と新幅（±500/1000/1500）の両方で付けたもの。")
L.append("")
L.append("## 1. 運命干渉が出た回転")
L.append("")
L.append("内部成立率 = 運命干渉の絵柄が成立していた割合。同回転入賞率 = 成立していた回転のうち、その回転で揃った割合。持ち越し率 = 成立していた回転のうち、揃わずにフラグを持ち越した割合。")
L.append("")
L.append("| 引き込み | 認識 | 誤差 | 運命干渉 | 内部成立率 | 同回転入賞率 | 持ち越し率 | 運命干渉から見た入賞率 |")
L.append("| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |")
for r in rows:
    L.append(f"| {'あり' if r['pull'] else 'なし'} | {who(r)}| {r['fate']} | "
             f"{pct(r['fate_flag'], r['fate'])} | {pct(r['fate_won'], r['fate_flag'])} | {pct(r['fate_carry'], r['fate_flag'])} | {pct(r['fate_won'], r['fate'])} |")
L.append("")
L.append("## 2. フラグを持っている回転全体と、揃ったときの判定")
L.append("")
L.append("揃える確率 = フラグを持っている回転のうち、その回転で揃った割合（持ち越し中の回転を含む）。告知後 = 確定告知か「狙え！」を見た回転だけ。")
L.append("")
L.append("| 引き込み | 認識 | 誤差 | 揃える確率 | 告知後に揃える確率 | 旧幅 P/G/GOOD/MISS | 新幅 P/G/GOOD/MISS |")
L.append("| --- | --- | ---: | ---: | ---: | --- | --- |")
for r in rows:
    w = sum(r["won_grades_new"])
    o = " / ".join(pct(x, w) for x in r["won_grades_old"])
    n = " / ".join(pct(x, w) for x in r["won_grades_new"])
    L.append(f"| {'あり' if r['pull'] else 'なし'} | {who(r)}| "
             f"{pct(r['flag_won'], r['flag_spins'])} | {pct(r['known_won'], r['known_flag_spins'])} | {o} | {n} |")
L.append("")
open(out, "w").write("\n".join(L) + "\n")
print("\n".join(L))
