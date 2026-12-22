"""release_sim.gd の結果をまとめて docs/reports/RELEASE_REPORT.md を作る。
使い方: python3 tools/sim/release_report.py docs/reports/RELEASE_REPORT.md /tmp/rel*.json
"""
import json
import sys

out = sys.argv[1]
rows = [r for p in sys.argv[2:] for r in json.load(open(p))]
get = {(r["player"], r["arm"], r["mode"]): r for r in rows}
players = [("random", "完全ランダム"), ("beginner", "初心者（σ45ms）"), ("middle", "中級者（σ22ms）"),
           ("advanced_center", "上級者・ラインぴったり狙い（σ11ms）"), ("advanced", "上級者・少し手前狙い（σ11ms）"), ("optimal", "理論上の最適操作")]
bases = [("three_spins", "画面の判定（当初の指示）"), ("three_spins_press", "滑りを除く"), ("three_spins_target", "狙った絵柄（採用）")]


def pct(a, b, d=1):
    return f"{100 * a / b:.{d}f}%" if b else "-"


def mean_se(r):
    b = r["battles"]
    m = r["battle_damage"] / b
    return m, (max(r["battle_damage_sq"] / b - m * m, 0) / b) ** 0.5


n = rows[0]["spins"]
L = []
w = L.append
w("# 目押し・魔力ゲージ・運命解放の検証（自動生成）\n")
w(f"`tools/sim/release_sim.gd` がゲーム本体の `SlotGame` を各条件 {n} 回転まわした結果。**すべて計算上の打ち手で、人間によるプレイテストではない（人間の実測は未実施）。**\n")
w("- 打ち手: 剣を狙い、押す時刻が正規分布でぶれる（σ は標準偏差）。確定告知・「狙え！」ではボーナス絵柄を推測して狙う。σ の値は想定で、実測ではない。")
w("- 最適操作: 誤差 0 で、リール制御の滑りも知っていて、滑らない位置を選ぶ。人間には再現できない上限。")
w("- 魔力が最大になったらすぐ発動する。設定 1、レリック・装備なし。\n")
w("## 1. PERFECT 率（運命解放なし）\n")
w("| 打ち手 | 左 | 中 | 右 | ALL PERFECT | 滑り 0 だった割合（左/中/右） | 狙った絵柄が中段に 3 つ | 狙った役がどこかのラインで成立 |")
w("| --- | ---: | ---: | ---: | ---: | --- | ---: | ---: |")
for p, name in players:
    r = get[(p, "off", "battle")]
    s = r["spins"]
    w(f"| {name} | " + " | ".join(pct(x, s) for x in r["reel_perfect"]) + f" | {pct(r['all_perfect'], s)} | "
      + " / ".join(pct(x, s, 0) for x in r["reel_slip0"]) + f" | {pct(r['aim_center'], r['aimed'])} | {pct(r['aim_line'], r['aimed'])} |")
w("\n## 2. 魔力が最大になるまで（戦闘が終わらない場合）\n")
w("魔力の条件（`FateReleaseRules.perfect_basis`）ごとの、ALL PERFECT 率（解放中を含む）と、0 から最大までの平均回転数。\n")
w("| 打ち手 | " + " | ".join(b for _, b in bases) + " |")
w("| --- |" + " ---: |" * len(bases))
for p, name in players:
    cells = []
    for arm, _ in bases:
        r = get[(p, arm, "endless")]
        cells.append(f"{pct(r['all_perfect'], r['spins'])} / " + (f"{r['fill_spins'] / r['fills']:.0f} 回転" if r["fills"] >= 5 else "ほぼ到達しない"))
    w(f"| {name} | " + " | ".join(cells) + " |")
w("\n## 3. 1 戦 15 回転（通常スピン）での発動と与ダメージ\n")
w("与ダメージは通常スピンだけの 1 戦合計の平均 ± 標準誤差。\n")
w("| 打ち手 | 魔力の条件 | 効果 | 発動した戦闘 | 1 戦の発動回数 | 与ダメージ | 解放なしとの差 |")
w("| --- | --- | --- | ---: | ---: | ---: | ---: |")
arms = [("three_spins", "画面の判定", "3 回転・70%"), ("one_spin", "画面の判定", "1 回転・50%"), ("three_spins_target", "狙った絵柄", "3 回転・70%"),
        ("three_spins_add_target", "狙った絵柄", "3 回転・70%・足し算"), ("one_spin_target", "狙った絵柄", "1 回転・50%")]
for p, name in players:
    m0, s0 = mean_se(get[(p, "off", "battle")])
    w(f"| {name} | - | なし | - | - | {m0:.0f} ±{s0:.0f} | - |")
    for arm, basis, eff in arms:
        r = get[(p, arm, "battle")]
        m, s = mean_se(r)
        w(f"| {name} | {basis} | {eff} | {pct(r['release_battles'], r['battles'])} | {r['releases'] / r['battles']:.2f} | {m:.0f} ±{s:.0f} | {100 * (m / m0 - 1):+.0f}% |")
w("\n## 4. RUSH への影響\n")
w("継続率・ストックの抽選式には触れていない（自動テストで、発動しなければ結果が完全に一致すること、発動しても内部抽選の列が変わらないことを確認）。")
w("下は 1 回の RUSH の平均連チャン数。リールが遅くなって PERFECT が増えることによる間接的な影響は、打ち手ごとの RUSH の回数が少なく、この回転数では判断できない。\n")
w("| 打ち手 | 解放なし（RUSH 回数） | 狙った絵柄・3 回転（RUSH 回数） |")
w("| --- | ---: | ---: |")
for p, name in players:
    c = []
    for arm in ("off", "three_spins_target"):
        r = get[(p, arm, "battle")]
        c.append(f"{r['rush_chain'] / r['rush_count']:.1f}（{r['rush_count']}）" if r["rush_count"] else "-（0）")
    w(f"| {name} | " + " | ".join(c) + " |")
open(out, "w", encoding="utf-8").write("\n".join(L) + "\n")
