#!/usr/bin/env python3
"""rush_sim.gd の章 6（調整前後の比較）の出力をまとめて docs/reports/RUSH_TUNING_REPORT.md を作る。

使い方: python3 tools/sim/rush_tuning_report.py 出力先.md 章6の出力1.md 章6の出力2.md ...
（入力は rush_sim.gd -- 試行回数 出力.md 6 "名前:揃える確率bp:PERFECTbp:GREATbp" before|after|attack|promote10|gain_25_10|stockmax3）
"""
import re
import sys

RANKS = ["JACKPOT RUSH", "HEAVEN'S GATE", "GOD'S DOMAIN"]
VARIANT_LABEL = {
    "before": "調整前（倍率 100/100/100）",
    "after": "調整後（倍率 100/50/25）",
    "attack": "調整後＋攻撃振り替え 10%",
    "promote10": "追加候補: PERFECT 昇格 10%",
    "stockmax3": "追加候補: ストック上限 3",
}


def label(variant):
    if variant.startswith("gain_"):
        g = variant.split("_")
        return "追加候補: 倍率 100/%s/%s" % (g[1], g[2])
    return VARIANT_LABEL.get(variant, variant)


def parse(path):
    text = open(path, encoding="utf-8").read()
    m = re.search(r"^### (.+?) / (\S+?)（(.+?)）", text, re.M)
    name, variant, cond = m.group(1), m.group(2), m.group(3)
    rows = {}
    for line in text.splitlines():
        r = re.match(r"\| (.+?) / 設定(\d) \| ([\d.]+) \| (\d+) \| ([\d.]+)% \| ([\d.]+)% \| (\d+) \| ([\d.]+) \|", line)
        if r:
            rows[(r.group(1), int(r.group(2)))] = {
                "avg": float(r.group(3)), "p99": int(r.group(4)), "c100": float(r.group(5)),
                "cap": float(r.group(6)), "dmg": int(r.group(7)), "stock": float(r.group(8)),
            }
    return {"name": name, "variant": variant, "cond": cond, "rows": rows, "text": text}


def main():
    out = sys.argv[1]
    runs = [parse(p) for p in sys.argv[2:]]
    md = []
    md.append("# RUSH 調整前後の比較（U-411・U-501、自動生成）")
    md.append("")
    md.append("`tools/sim/rush_sim.gd` の章 6 を条件ごとに回し、`tools/sim/rush_tuning_report.py` でまとめたもの。")
    md.append("継続率・ボーナスの成立確率は変えていない（人間の指示）。変えたのはストック獲得の倍率と目押し判定幅だけ。")
    md.append("")
    md.append("## 前提")
    md.append("")
    md.append("- プレイヤーのプロフィールは `docs/reports/AIM_REPORT.md`（引き込みあり）の実測から作った。")
    md.append("  「揃える確率」= 告知を見たあとにその回転で揃える割合。PERFECT・GREAT = 揃えたときの判定の内訳（旧幅 / 新幅で別々に実測）。")
    md.append("  - 上手 = 成立した絵柄を知っていて、誤差 ±250mk で早めに押す。人間±500 / ±1000 = 確定告知・「狙え！」から絵柄を推測し、誤差 ±500 / ±1000mk。")
    md.append("  - 旧想定 = 以前のシミュレーションの仮定（揃える 60%、PERFECT 5%・GREAT 15%）。最悪 = 毎回揃えて全部 PERFECT（理論上の上限、アシスト系の装備を重ねた場合の目安）。")
    md.append("- 調整前の「（旧判定）」は旧幅 ±50/150/300mk での判定、「（新判定）」は判定幅だけ広げてストック倍率は 100% のまま（判定緩和だけの影響）。")
    md.append("- 500 回転到達 = 1 回の RUSH が安全装置の上限（500 回転）まで続いた割合。目標は全設定で 1% 未満。")
    md.append("")
    md.append("## まとめ: 500 回転到達率（設定 1〜6 の最大値、ランク別）")
    md.append("")
    md.append("| プレイヤー | 条件 | 試行 | JACKPOT RUSH | HEAVEN'S GATE | GOD'S DOMAIN | 目標（全設定 1% 未満） |")
    md.append("| --- | --- | ---: | ---: | ---: | ---: | --- |")
    for r in runs:
        trials = re.search(r"(\d+) 回$", r["cond"])
        cells = []
        worst = 0.0
        for rank in RANKS:
            vals = [(r["rows"][(rank, s)]["cap"], s) for s in range(1, 7) if (rank, s) in r["rows"]]
            v, s = max(vals)
            worst = max(worst, v)
            cells.append("%.2f%%（設定%d）" % (v, s) if v > 0 else "0.00%")
        ok = "達成" if worst < 1.0 else "**未達**"
        md.append("| %s | %s | %s | %s | %s |" % (r["name"], label(r["variant"]),
                  trials.group(1) if trials else "-", " | ".join(cells), ok))
    md.append("")
    md.append("## まとめ: 設定 6 の平均連チャン・平均総ダメージ・平均ストック獲得")
    md.append("")
    md.append("| プレイヤー | 条件 | " + " | ".join("%s 連チャン / ダメージ / ストック" % k for k in RANKS) + " |")
    md.append("| --- | --- | ---: | ---: | ---: |")
    for r in runs:
        cells = []
        for rank in RANKS:
            x = r["rows"].get((rank, 6))
            cells.append("%.1f / %d / %.2f" % (x["avg"], x["dmg"], x["stock"]) if x else "-")
        md.append("| %s | %s | %s |" % (r["name"], label(r["variant"]), " | ".join(cells)))
    md.append("")
    md.append("## 条件ごとの全表")
    md.append("")
    for r in runs:
        md.append(re.sub(r"^### ", "### ", r["text"].strip()))
        md.append("")
    open(out, "w", encoding="utf-8").write("\n".join(md))
    print(out)


if __name__ == "__main__":
    main()
