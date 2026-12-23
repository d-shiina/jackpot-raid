#!/usr/bin/env python3
"""aim_speed_sim.gd の結果をまとめる。使い方: aim_speed_report.py <出力.md> <結果.json …>"""
import json, sys

out, files = sys.argv[1], sys.argv[2:]
rows = [r for f in files for r in json.load(open(f))]
SPEEDS = [14, 18, 22, 28]
PLAYERS = [("random", "適当押し"), ("s70", "σ70ms"), ("s45", "σ45ms"), ("s25", "σ25ms"), ("s12", "σ12ms")]
HEROES = {"none": "性能なし", "explorer": "剣士", "mage": "魔法使い", "built": "剣を並べた配列"}


def pick(**k):
    return [r for r in rows if all(r[a] == b for a, b in k.items())]


def total(rs, key):
    return sum(r[key] for r in rs)


def rate(rs, a, b, pct=True, digits=1):
    n = total(rs, b)
    if n == 0:
        return "—"
    v = total(rs, a) / n
    return f"{v * 100:.{digits}f}%" if pct else f"{v:.{digits}f}"


def grade(rs, key="grades"):
    g = [sum(r[key][i] for r in rs) for i in range(4)]
    n = max(sum(g), 1)
    return g[0] / n, (n - g[3]) / n


L = []
p = L.append
p("# リールの速さと判定の幅の試算（自動生成）\n")
p("`tools/sim/aim_speed_sim.gd` の出力を `tools/sim/aim_speed_report.py` でまとめたもの。**すべてシミュレーションで、人間の実測ではない。**\n")
each = min(r["spins"] for r in rows)
p(f"- {len(rows)} 条件、条件ごとに {each:,} 回転以上、合わせて {total(rows, 'spins'):,} 回転。ゲーム本体の `SlotGame` をそのまま回した。")
p("- 打ち手は、刻印した剣の中心を狙い、押す時刻が σ ミリ秒の正規分布でぶれる。かたよりは 0（入力の補正が合っている状態）。")
p("- **σ は速さによらず同じと仮定した。** 実際は速いほど見えにくく σ も増えるはずで、逆に遅いほど待ち疲れもある。人間の数字の代わりにはならない。")
p("- 確定告知・「狙え！」・左リール中段へのボーナス絵柄の引き込みを見たら、ボーナスを狙う（適当押しを除く）。引き込みを見て狙いを替えた回転は、評価の集計から外した。")
p("- 敵は標準の 1 体（HP 210）で、プレイヤーは倒れない。\n")

p("## 1. 評価の割合（PERFECT / GOOD 以上）\n")
base = [h for h in HEROES if h != "built"]
for relaxed, name in ((False, "現行の幅（±500 / 1000 / 1500mk）"), (True, "緩和案（±750 / 1250 / 1750mk）")):
    p(f"### {name}\n")
    p("| 打ち手 | " + " | ".join(f"{s} コマ/秒" for s in SPEEDS) + " |")
    p("| --- |" + " --- |" * 4)
    for pid, pname in PLAYERS:
        cells = []
        for s in SPEEDS:
            a, b = grade([r for r in pick(player=pid, speed=s, relaxed=relaxed) if r["hero"] in base])
            cells.append(f"{a * 100:.0f}% / {b * 100:.0f}%")
        p(f"| {pname} | " + " | ".join(cells) + " |")
    p("")

p("## 2. ALL PERFECT・魔力・運命解放（性能なし、魔力は運命解放に使う）\n")
p("ALL PERFECT 率 / 1 回転で得た魔力 / 1 戦あたりの運命解放\n")
for relaxed, name in ((False, "現行の幅"), (True, "緩和案")):
    p(f"### {name}\n")
    p("| 打ち手 | " + " | ".join(f"{s} コマ/秒" for s in SPEEDS) + " |")
    p("| --- |" + " --- |" * 4)
    for pid, pname in PLAYERS:
        cells = []
        for s in SPEEDS:
            rs = pick(hero="none", player=pid, speed=s, relaxed=relaxed)
            cells.append(f"{rate(rs, 'all_perfect', 'judged_spins')} / {rate(rs, 'mana', 'spins', False, 2)} / {rate(rs, 'releases', 'battles', False, 2)}")
        p(f"| {pname} | " + " | ".join(cells) + " |")
    p("")

p("## 3. 必殺技と魔力共鳴（剣士・魔法使い）\n")
p("1 戦あたりの必殺技（剣士 / 魔法使い）と、魔法使いが固有能力（魔力共鳴）で得た 1 回転あたりの魔力。魔力が足りしだい必殺技を使い、運命解放は使わない。"
  "比べやすいように魔法使いも剣を狙わせた。本来の狙い（宝石・雷）なら、共鳴の魔力はもっと多い。\n")
for relaxed, name in ((False, "現行の幅"), (True, "緩和案")):
    p(f"### {name}\n")
    p("| 打ち手 | " + " | ".join(f"{s} コマ/秒" for s in SPEEDS) + " |")
    p("| --- |" + " --- |" * 4)
    for pid, pname in PLAYERS:
        cells = []
        for s in SPEEDS:
            e = pick(hero="explorer", player=pid, speed=s, relaxed=relaxed)
            m = pick(hero="mage", player=pid, speed=s, relaxed=relaxed)
            cells.append(f"{rate(e, 'ultimates', 'battles', False, 2)} / {rate(m, 'ultimates', 'battles', False, 2)}　共鳴 {rate(m, 'ability_mana', 'spins', False, 2)}")
        p(f"| {pname} | " + " | ".join(cells) + " |")
    p("")

p("## 4. 役の成立（現行の幅。幅は役の成立に影響しない）\n")
p("通常役が 1 つ以上揃った回転の割合（性能なし・剣士・魔法使いの合計）\n")
p("| 打ち手 | " + " | ".join(f"{s} コマ/秒" for s in SPEEDS) + " |")
p("| --- |" + " --- |" * 4)
for pid, pname in PLAYERS:
    p(f"| {pname} | " + " | ".join(rate([r for r in pick(player=pid, speed=s, relaxed=False) if r["hero"] in base], "role_spins", "spins") for s in SPEEDS) + " |")
p("")
if any(r["has_resonance"] for r in rows):
    p("縦役と複合役（縦役と複合役を作っているブランチを取り込んで回した数字）。初期の配列には縦に 3 つ並ぶ絵柄が無いので、縦役は起きない（全条件で "
      f"{total([r for r in rows if r['hero'] in base], 'verticals')} 回）。剣を 3 枚まとめた配列での、縦役の出た回転 / PERFECT の縦役の割合 / 複合役の出た回転:\n")
    p("| 打ち手 | " + " | ".join(f"{s} コマ/秒" for s in SPEEDS) + " |")
    p("| --- |" + " --- |" * 4)
    for pid, pname in PLAYERS:
        cells = []
        for s in SPEEDS:
            rs = pick(hero="built", player=pid, speed=s, relaxed=False)
            cells.append(f"{rate(rs, 'vertical_spins', 'spins')} / {rate(rs, 'perfect_verticals', 'verticals', True, 0)} / {rate(rs, 'formation_spins', 'spins')}")
        p(f"| {pname} | " + " | ".join(cells) + " |")
    p("")

p("## 5. RUSH\n")
p("RUSH に入った回転の割合と、1 回の RUSH の平均の回転数・継続率（続いた回転 ÷ RUSH の回転）。速さごとに、すべての役どころと幅を合計。\n")
p("| 打ち手 | " + " | ".join(f"{s} コマ/秒" for s in SPEEDS) + " |")
p("| --- |" + " --- |" * 4)
for pid, pname in PLAYERS:
    cells = []
    for s in SPEEDS:
        rs = pick(player=pid, speed=s)
        enter, spins, end = total(rs, "rush_enter"), total(rs, "rush_spin_end"), total(rs, "rush_end")
        cont = f"{(spins - end) / spins * 100:.0f}%" if spins else "—"
        length = f"{spins / enter:.1f} 回転" if enter else "—"
        cells.append(f"{enter / total(rs, 'normal_spins') * 100:.2f}%・{length}・{cont}（{enter} 回）")
    p(f"| {pname} | " + " | ".join(cells) + " |")
p("\nRUSH は回数が少なく、ばらつきが大きい。速さによる差として読めるほどの精度は無い。\n")

p("## 6. 1 戦の長さと時間（現行の幅、性能なし・剣士・魔法使いの平均）\n")
p("1 戦のターン数 / 1 回転でレバーから 3 本目を止めるまでの時間 / 1 ターン（3 回転）のリールの時間。狙う絵柄が来るまで待つ時間を含み、演出と 3D 戦闘の時間は含まない。\n")
p("| 打ち手 | " + " | ".join(f"{s} コマ/秒" for s in SPEEDS) + " |")
p("| --- |" + " --- |" * 4)
for pid, pname in PLAYERS:
    cells = []
    for s in SPEEDS:
        rs = [r for r in pick(player=pid, speed=s, relaxed=False) if r["hero"] in base]
        sec = total(rs, "reel_usec") / total(rs, "spins") / 1e6
        cells.append(f"{total(rs, 'turns') / total(rs, 'battles'):.1f} / {sec:.2f} 秒 / {sec * 3:.1f} 秒")
    p(f"| {pname} | " + " | ".join(cells) + " |")
p("")
open(out, "w").write("\n".join(L) + "\n")
