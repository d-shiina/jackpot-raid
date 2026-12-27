"""PERFECT の幅ごとの試算（run_sim.gd の JSON）をまとめる（D-136）。

    python3 tools/sim/aim_width_report.py <フォルダ>     # ファイル名は 主人公_打ち手_幅[c]_装備.json（c は連続で広げる、装備は n 初期 / t 雷神 5 部位）
"""
import json
import sys
from collections import defaultdict
from pathlib import Path

HERO = {"explorer": "剣士", "mage": "魔法使い", "sakai": "坂井"}
GEAR = {"n": "初期装備", "t": "雷神 5 部位"}
SKILL = {"s70": "σ70ms", "s45": "σ45ms", "s25": "σ25ms"}
WIDTH = {"100": "1.0 倍", "120": "1.2 倍", "130": "1.3 倍", "150": "1.5 倍", "100c": "1.0 倍＋連続", "130c": "1.3 倍＋連続"}
KEYS = ("stops", "perfect", "all_perfect", "spins", "dealt", "mana", "ultimates", "ult_dealt", "turns")

data = defaultdict(lambda: defaultdict(float))
for f in sorted(Path(sys.argv[1]).glob("*_*_*_*.json")):
    hero, skill, width, gear = f.stem.split("_")
    runs = json.loads(f.read_text())["runs"]
    for h in (hero, "*"):
        d = data[(h, skill, width, gear)]
        d["runs"] += len(runs)
        d["won"] += sum(bool(r["won"]) for r in runs)
        for r in runs:
            for b in r["battles"]:
                d["battles"] += 1
                for k in KEYS:
                    d[k] += b[k]


def row(d: dict) -> list[str]:
    p = d["won"] / d["runs"]
    return [f"{d['perfect'] / d['stops'] * 100:.0f}%", f"{d['all_perfect'] / d['spins'] * 100:.0f}%", f"{d['dealt'] / d['spins']:.1f}",
            f"{d['mana'] / d['spins'] * 10:.1f}", f"{d['ultimates'] / d['turns'] * 10:.2f}", f"{d['turns'] / d['battles']:.2f}", f"{p * 100:.0f}% ± {(p * (1 - p) / d['runs']) ** 0.5 * 100:.0f}"]


def table(hero: str, gear: str) -> None:
    print("| 打ち手 | PERFECT の幅 | PERFECT（1 本） | ALL PERFECT | 与ダメージ/回転 | 魔力/10 回転 | 必殺技/10 ターン | 1 戦のターン | 踏破率 |\n| --- | --- | " + " | ".join(["---:"] * 7) + " |")
    for s in SKILL:
        for w in WIDTH:
            d = data.get((hero, s, w, gear))
            if d:
                print(f"| {SKILL[s]} | {WIDTH[w]} | " + " | ".join(row(d)) + " |")


print("### 3 人の合計\n")
for g in GEAR:
    print(f"\n**{GEAR[g]}**\n")
    table("*", g)
print("\n### 与ダメージ/回転の、1.0 倍からの増え方\n\n| 主人公 | 装備 | 打ち手 | " + " | ".join(list(WIDTH.values())[1:]) + " |\n| --- | --- | --- | " + " | ".join(["---:"] * (len(WIDTH) - 1)) + " |")
for h in HERO:
    for g in GEAR:
        for s in SKILL:
            base = data.get((h, s, "100", g))
            if not base:
                continue
            cells = []
            for w in list(WIDTH)[1:]:
                d = data.get((h, s, w, g))
                cells.append(f"{(d['dealt'] / d['spins']) / (base['dealt'] / base['spins']) * 100 - 100:+.0f}%" if d else "—")
            print(f"| {HERO[h]} | {GEAR[g]} | {SKILL[s]} | " + " | ".join(cells) + " |")
