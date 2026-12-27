"""予兆音に反応して押すだけで PERFECT が出てしまわないかの試算（D-136）。人の実測ではない。

    python3 tools/sim/aim_cue_bot.py

仮定: 音を聞いてから押すまでの時間は平均 160ms・標準偏差 25ms の正規分布（単純な反応の一般的な目安を置いたもの）。
「間合いを覚えた人」は、最後の音から中心までの間を数えて押す。ばらつきは 指 12ms と、間の長さの 6%（どちらも想定）。
"""
from math import erf, hypot, sqrt

RT, RT_SD, MOTOR, WEBER = 160.0, 25.0, 12.0, 0.06


def within(mean: float, sd: float, half: float) -> float:
    c = lambda x: 0.5 * (1 + erf(x / sqrt(2)))
    return c((half - mean) / sd) - c((-half - mean) / sd)


print("| 最後の音から中心まで | 速さ | PERFECT の幅 | 音に反応するだけ | 間合いを覚えた人 |\n| --- | ---: | ---: | ---: | ---: |")
rows = [(f"C {lead}ms", lead, 18) for lead in (100, 150, 200, 250)]
for speed in (14, 18, 22, 28):
    rows += [("A 6 コマ", max(6000 / speed, 240), speed), ("B 5 コマ", max(5000 / speed, 240), speed)]
for name, lead, speed in rows:
    for width in (1.0, 1.3):
        half = 500 * width / speed
        late = max(RT - lead, -lead)
        print(f"| {name}（{lead:.0f}ms） | {speed} | {width:.1f} 倍 ±{half:.1f}ms | {within(late, RT_SD, half) * 100:.0f}% | {within(0, hypot(MOTOR, WEBER * lead), half) * 100:.0f}% |")
