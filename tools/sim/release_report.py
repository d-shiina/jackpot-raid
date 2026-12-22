"""release_sim.gd の結果をまとめて docs/reports/RELEASE_REPORT.md を作る。修正前後の比較つき。
使い方: python3 tools/sim/release_report.py docs/reports/RELEASE_REPORT.md "修正前=/tmp/rel_before_0.json,..." "修正後=/tmp/rel_after_0.json,..."
"""
import json
import sys

out = sys.argv[1]


def load(spec):
    rows = [r for p in spec.split("=", 1)[1].split(",") for r in json.load(open(p))]
    return {(r["player"], r["arm"], r["mode"]): r for r in rows}


old, new = load(sys.argv[2]), load(sys.argv[3])
players = [("random", "適当押し"), ("beginner", "初心者（σ45ms）"), ("middle", "中級者（σ22ms）"),
           ("advanced_center", "上級者・ラインぴったり狙い（σ11ms）"), ("advanced", "上級者・少し手前狙い（σ11ms）"), ("optimal", "理論上の最適操作")]


def pct(a, b, d=1):
    return f"{100 * a / b:.{d}f}%" if b else "-"


def mean_se(r):
    b = r["battles"]
    m = r["battle_damage"] / b
    return m, (max(r["battle_damage_sq"] / b - m * m, 0) / b) ** 0.5


def reel(r):
    return pct(sum(r["reel_perfect"]), 3 * r["spins"])


def three(r):
    return pct(r["screen_perfect"], r["spins"])


def dmg(a, b):
    (ma, sa), (mb, sb) = mean_se(a), mean_se(b)
    return f"{ma:.0f} ±{sa:.0f} → {mb:.0f} ±{sb:.0f} | {100 * (mb / ma - 1):+.0f}%"


any_row = new[("middle", "three_spins", "battle")]
n, need = any_row["spins"], any_row["gauge_max"]
L = []
w = L.append
w("# 目押し判定の修正前後と、運命解放の検証（自動生成）\n")
w(f"`tools/sim/release_sim.gd` がゲーム本体の `SlotGame` を各条件 {n} 回転まわした結果。**すべて計算上の打ち手で、人間によるプレイテストではない（人間の実測は未実施）。**\n")
w("- 修正前: 押した位置と、滑ったあとに止まった絵柄との距離で評価（コミット b7fcbe4）。魔力は、画面の評価とは別に、刻印した絵柄との差で判定していた。")
w("- 修正後: 入力した瞬間の位置と、刻印した絵柄の中心との差だけで評価（前後対称 ±17.9 / 35.7 / 53.6ms）。魔力も同じ評価を使う（D-045）。")
w("- 打ち手: 剣に刻印して狙い、押す時刻が正規分布でぶれる（σ は標準偏差。想定の値）。確定告知・「狙え！」では、ボーナス絵柄を推測して刻印と狙いを替える。")
w("- 最適操作は、修正前の規則に合わせてどのコマでも 9ms 手前で押す打ち手のまま。刻印なしの 0% は、その押し方が新しい幅では GREAT になるため。")
w("- 「少し手前狙い」のほうが与ダメージが高いのは、リールは先へしか滑らず、行き過ぎると剣が揃わないため（役の成立は変えていない）。")
w(f"- 効果は 3 回転・速度 70%、必要量は {need}。最大になったらすぐ発動する。設定 1、レリック・装備なし。\n")
w("## 1. 目押しの成功率（刻印あり・解放なし）\n")
w("| 打ち手 | 1 リールが PERFECT（修正前 → 後） | ALL PERFECT の表示（修正前 → 後） |")
w("| --- | ---: | ---: |")
for p, name in players:
    a, b = old[(p, "off", "battle")], new[(p, "off", "battle")]
    w(f"| {name} | {reel(a)} → {reel(b)} | {three(a)} → {three(b)} |")
w("\n## 2. 運命解放の発動頻度（1 戦 = 通常 15 回転）\n")
w("| 打ち手 | 1 戦で 1 回以上発動（修正前 → 後） | 1 戦の発動回数（修正前 → 後） | 0 から最大までの平均（修正後・戦闘が終わらない場合） |")
w("| --- | ---: | ---: | ---: |")
for p, name in players:
    a, b, e = old[(p, "three_spins", "battle")], new[(p, "three_spins", "battle")], new[(p, "three_spins", "endless")]
    fill = f"{e['fill_spins'] / e['fills']:.0f} 回転" if e["fills"] >= 5 else "ほぼ到達しない"
    w(f"| {name} | {pct(a['release_battles'], a['battles'])} → {pct(b['release_battles'], b['battles'])} | "
      f"{a['releases'] / a['battles']:.2f} → {b['releases'] / b['battles']:.2f} | {fill} |")
w("\n## 3. 与ダメージ（通常スピンだけの 1 戦合計、平均 ± 標準誤差）\n")
for title, arm in (("解放なし（判定の修正だけの影響）", "off"), ("解放あり（遊んだときの合計の影響）", "three_spins"), ("刻印を使わない・解放なし", "off_free")):
    w(f"{title}\n")
    w("| 打ち手 | 修正前 → 後 | 差 |")
    w("| --- | ---: | ---: |")
    for p, name in players:
        w(f"| {name} | {dmg(old[(p, arm, 'battle')], new[(p, arm, 'battle')])} |")
    w("")
w("修正後の版で、運命解放だけの上乗せ:\n")
w("| 打ち手 | 解放なし → あり | 差 |")
w("| --- | ---: | ---: |")
for p, name in players:
    w(f"| {name} | {dmg(new[(p, 'off', 'battle')], new[(p, 'three_spins', 'battle')])} |")
w("\n## 4. 刻印を使わないときの成功率\n")
w("狙いが分からないので、いちばん近いコマの中心との差を、狭い幅（±4.8 / 9.6 / 14.3ms）で見る。どのコマでも中心まで最大 17.9ms しかなく、同じ幅だと全部 PERFECT になるため。\n")
w("| 打ち手 | 1 リールが PERFECT（修正前 → 後） | ALL PERFECT の表示（修正前 → 後） |")
w("| --- | ---: | ---: |")
for p, name in players:
    a, b = old[(p, "off_free", "battle")], new[(p, "off_free", "battle")]
    w(f"| {name} | {reel(a)} → {reel(b)} | {three(a)} → {three(b)} |")
w("\n## 5. 変わっていないこと\n")
w("修正前の版と修正後の版に同じ時刻の操作を与え、15,000 回転（刻印なし・剣・赤 7 の 5 系列）で、内部抽選・停止位置・成立した役・ボーナスの報酬の判定・RUSH の昇格とストックが 1 件も違わないことを確かめた。")
w("刻印の有無で同じになることは `tests/test_release.gd` でいつでも確かめられる。")
open(out, "w", encoding="utf-8").write("\n".join(L) + "\n")
