"""縦役・複合役のバランス検証のまとめ。
使い方: python3 tools/sim/resonance_report.py <出力.md> <resonance_sim の JSON …> [--runs <run_sim の JSON …>] [--off <off で回した resonance_sim の JSON …>]
"""
import json
import sys

BUILDS = {
    "initial": "初期リール", "run3": "剣 3 連続（3 本とも）", "run5": "剣 5 連続（3 本とも、検証専用）", "compress": "極端な圧縮（15 コマ・剣 3 連続）",
    "wild": "ワイルド特化（各 2 枚＋剣 3 連続）", "vertical": "縦役特化（刻印・黄金・レリック 5 つ）", "perfect": "PERFECT 特化（目押しの効果 +50%）",
    "swordsman": "剣士（剣 3 連続）", "mage": "魔法使い（雷 3 連続）",
}
PLAYERS = {"beginner": "初心者", "middle": "中級者", "advanced": "上級者", "optimal": "理論値"}


def load(paths):
    out = {}
    for p in paths:
        for r in json.load(open(p)):
            out[(r["build"], r["player"])] = r
    return out


def table(head, rows):
    return ["| " + " | ".join(head) + " |", "|" + " --- |" * len(head)] + ["| " + " | ".join(r) + " |" for r in rows] + [""]


def pct(a, b):
    return "%.1f%%" % (100 * a / b) if b else "—"


def main():
    out, rest = sys.argv[1], sys.argv[2:]
    groups, cur = {"on": [], "--runs": [], "--off": []}, "on"
    for a in rest:
        if a in groups:
            cur = a
        else:
            groups[cur].append(a)
    on, off = load(groups["on"]), load(groups["--off"])
    n = min(r["spins"] for r in on.values())
    md = ["# 縦役（共鳴）・複合役のバランス検証", "",
          "自動生成: `tools/sim/resonance_sim.gd`・`tools/sim/run_sim.gd` → `tools/sim/resonance_report.py`。**人間の実測ではない。**", "",
          "ゲーム本体の `SlotGame` をそのまま回した（リール制御・内部抽選・RUSH・3 スピン制の戦闘を含む）。各条件 %s 回転。" % f"{n:,}",
          "打ち手のぶれは正規分布（初心者 σ45ms・中級者 σ22ms・上級者 σ11ms）、理論値は誤差 0 で滑りまで知っている。同じ絵柄が縦に 3 つ並ぶ場所があれば、そのまん中を狙う。",
          "敵は倒れず、HP は毎回転 半分に戻す（回復の量を測るため）。1 戦は 5 ターン（15 回転。追加の回転と RUSH があればその分だけ長い）。", ""]
    keys = [(b, p) for b in BUILDS for p in PLAYERS if (b, p) in on]
    f = lambda r, k: r["formations"].get(k, 0)
    md += ["## 1. 成立率（1 回転あたり）", "",
           "横・斜めの役（通常役）、縦役、PERFECT 共鳴、複合役（同じ回転に 1 つ以上）と、その内訳。", ""]
    md += table(["構成", "打ち手", "通常役", "縦役", "PERFECT 共鳴", "DOUBLE", "TRIPLE", "T", "CROSS", "X", "FULL BOARD"],
                [[BUILDS[b], PLAYERS[p]] + [pct(on[b, p][k], on[b, p]["spins"]) for k in ("hit", "vertical", "perfect_vertical")]
                 + [pct(f(on[b, p], k), on[b, p]["spins"]) for k in ("double", "triple", "t", "cross", "x", "full_board")] for b, p in keys])
    md += ["## 2. 効果（1 回転あたりの平均と最大）", "",
           "「導入前」は、同じ構成・同じ打ち手で縦役と複合役を外して回した値。最大は 1 ターン（3 回転ぶんの戦闘）で与えたダメージ。", ""]
    rows = []
    for b, p in keys:
        r = on[b, p]
        o = off.get((b, p))
        s = r["spins"]
        rows.append([BUILDS[b], PLAYERS[p], "%.1f" % (r["damage"] / s), "%.1f" % (o["damage"] / o["spins"]) if o else "—", f'{r["max_turn"]:,}', f'{o["max_turn"]:,}' if o else "—",
                     "%.2f" % (r["block"] / s), "%.2f" % (r["heal"] / s), "%.2f" % (r["mana"] / s)])
    md += table(["構成", "打ち手", "平均ダメージ", "導入前", "最大（1 ターン）", "導入前", "ブロック", "回復", "魔力"], rows)
    md += ["## 3. RUSH と追加の回転", "",
           "RUSH の突入率は内部抽選と目押しで決まり、縦役は関わらない。継続の長さは、突入 1 回あたりの RUSH の回転数。「最長の 1 戦」が有限なら、回転が無限に続くことはない。", ""]
    rows = []
    for b, p in keys:
        r, o = on[b, p], off.get((b, p))
        s = r["spins"]
        rows.append([BUILDS[b], PLAYERS[p], "%.2f" % (1000 * r["rush_count"] / s), "%.2f" % (1000 * o["rush_count"] / o["spins"]) if o else "—",
                     "%.1f" % (r["rush_spins"] / max(r["rush_count"], 1)), "%.1f" % (o["rush_spins"] / max(o["rush_count"], 1)) if o else "—",
                     "%.4f" % (r["free"] / s), str(r["battle_max_spins"]), str(r["stuck"])])
    md += table(["構成", "打ち手", "突入（1000 回転）", "導入前", "継続（回転）", "導入前", "追加回転の期待値", "最長の 1 戦（回転）", "進めなくなった回数"], rows)
    if groups["--runs"]:
        md += ["## 4. ラン全体の勝率（改造の前後）", "",
               "`run_sim.gd`。「ふつう」は誤差 ±1000mk、「上手」は ±500mk。",
               "「並べる」は、改造をすべて得意な絵柄を縦に並べるために使い、そこを狙って押す打ち手。「導入前」は、縦役・複合役・レア改造・共鳴のレリックが無い同じ条件。", ""]
        rows = []
        for path in groups["--runs"]:
            d = json.load(open(path))
            r = d["runs"]
            m = len(r)
            w = sum(x["won"] for x in r) / m
            name = path.split("/")[-1]
            b = [y for x in r for y in x["battles"]]
            rows.append([{"explorer": "剣士", "mage": "魔法使い"}.get(d["character"], "共通"), {"casual": "ふつう", "skilled": "上手", "aim100": "目押し 100%"}.get(d["profile"], d["profile"]),
                         "並べる" if "hunt" in name else "育て方を決めない", "導入前" if "off" in name else "導入後", str(m),
                         "%.1f%% ±%.1f" % (100 * w, 196 * (w * (1 - w) / m) ** .5), "%.2f" % (sum(x["turns"] for x in b) / len(b)),
                         "%.1f" % (sum(x["dealt"] for x in b) / sum(x["spins"] for x in b)), pct(sum(x.get("runs3", 0) == 3 for x in r), m)])
        rows.sort(key=lambda x: (x[0], x[1], x[2], x[3] == "導入後"))
        md += table(["キャラクター", "腕", "育て方", "条件", "ラン数", "踏破率（95% 区間）", "1 戦のターン", "ダメージ/回転", "3 本とも縦役にできたラン"], rows)
    extra = out.replace(".md", ".notes.md")
    try:
        md += [open(extra).read()]
    except FileNotFoundError:
        pass
    open(out, "w").write("\n".join(md))


main()
