"""先バレ（回し始めの確定告知）の音を audio/sfx/sakibare.wav へ、RUSH の節目の候補を build/rush_whirl/ へ合成する。

    python3 tools/audio/sakibare.py     # 要 numpy scipy。そのあと --import

先バレのねらい: 短い・唐突・2.5〜4kHz へ抜ける・一音で当たりと分かる。
すべて式からの合成で、既存機種の音の抽出・計測・再現はしていない。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sounds as S  # noqa: E402
from build_sfx import finish, write_wav  # noqa: E402
from dsp import (Mix, click, decay, fit, fm, glide, hardclip, hp, lay, note,  # noqa: E402
                 ramp, sine, sparkle, square, thump, tvec, vibrato)

D7, A7 = note("D7"), note("A7")


def pop(f_hi=900.0, f_lo=260.0, sec=0.045, tau=0.013):
    """ポッ（丸い破裂）。"""
    return lay(thump(sec, f_hi, f_lo, tau, 0.010), (click(0.004, 9401, 1500, 7000), 0.35))


def beam(fr, sec, tau, edge=0.35, index=2.4, bite=0.05):
    """まっすぐ抜ける高い電子音。頭は倍音が多く、すぐ澄んで伸びる。"""
    t = tvec(sec)
    head = np.exp(-t / bite)
    x = sine(fr) * 0.75 + fm(fr, 1.0, index * (0.25 + 0.75 * head)) * 0.45
    x += square(fr * 0.5, sec, 0.25) * edge * (0.3 + 0.7 * head)
    x += sine(fr * 2.003) * 0.16
    return x * decay(sec, tau, 0.001)


def slaps(m, at, x, gains=((0.055, 0.34, -0.7), (0.110, 0.22, 0.7), (0.165, 0.13, -0.8), (0.220, 0.08, 0.8))):
    """左右へ飛ぶ短い跳ね返り（残響の代わり）。"""
    m.add(at, x, 1.0)
    for dt, g, p in gains:
        m.add(at + dt, hp(x, 1200) * g, 1.0, p)


def a_pierce():
    """突き抜け: ポッ → 一瞬で 3.5kHz まで駆け上がり、震えながら抜けていく。"""
    m = Mix(1.35)
    m.add(0.0, pop(), 0.95)
    sec = 0.95
    fr = glide([(0, 480), (0.075, A7 * 1.06), (0.10, A7), (sec, A7 * 0.985)], sec)
    fr = vibrato(fr, 13.0, 0.35, start=0.16, ramp=0.10)
    slaps(m, 0.055, beam(fr, sec, 0.30) * 0.62)
    m.add(0.13, sparkle(0.7, 60, 5000, 10000, seed=9410, tau=0.04) * decay(0.7, 0.2)[:, None], 0.14)
    return fit(m.out(), 1.3)


def whirl(sec, lo, hi, rate0, rate1, tau=None, seed=0):
    """きゅるるるる: 下から上へしゃくる短い滑りを、毎秒 rate0→rate1 回くり返す。lo と hi は数か配列（Hz）。"""
    t = tvec(sec)
    ph = np.cumsum(np.linspace(rate0, rate1, len(t))) / 48000
    u = ph % 1.0
    shape = np.where(u < 0.72, u / 0.72, (1 - u) / 0.28)            # ゆっくり上がり、すばやく戻る（段差を作らない）
    fr = lo * (hi / lo) ** shape
    x = sine(fr) * 0.55 + fm(fr, 1.0, 1.8) * 0.45 + square(fr * 0.5, sec, 0.25) * 0.28 + hardclip(square(fr, sec, 0.3) * 0.5, 3.0) * 0.16
    x *= 0.45 + 0.55 * np.sin(np.pi * np.clip(u / 0.9, 0, 1)) ** 0.7
    return x if tau is None else x * decay(sec, tau, 0.002)


def rush_a():
    """A 抜けて回る: きゅいーんと突き抜け、そのまま高速で回りながら遠ざかる。"""
    m = Mix(1.7)
    m.add(0.0, S._hot_kick(0.22, 230, 55, 0.07, 3.5), 0.38)
    n = 0.46
    fr = glide([(0, 520), (0.10, 2400), (0.17, 3140), (n, 3140)], n)
    m.add(0.0, beam(vibrato(fr, 14.0, 0.3, start=0.2, ramp=0.05), n, 1.2) * np.clip((n - tvec(n)) / 0.03, 0, 1), 0.62)
    n = 1.05
    fall = ramp(n, 1.0, 0.80)
    m.add(0.44, whirl(n, 1570 * fall, 3520 * fall, 19, 15) * ramp(n, 1.0, 0.0, 0.7), 1.05, 0.35 * np.sin(2 * np.pi * 2.2 * tvec(n)))
    m.add(0.10, S._ticks(14, 0.05, seed=9510, f=4800), 0.16, 0.3)
    return fit(m.out(), 1.6)


def rush_b():
    """B 巻き上げ: 低く回り始め、回転がどんどん速く高くなり、てっぺんで弾ける。"""
    m = Mix(1.8)
    n = 0.85
    up = ramp(n, 1.0, 2.5, 1.4)
    m.add(0.0, S._hot_kick(0.16, 220, 70, 0.05, 3.0), 0.5)
    m.add(0.0, whirl(n, 620 * up, 1330 * up, 9, 30) * ramp(n, 0.6, 1.0), 1.0, ramp(n, -0.6, 0.0))
    m.add(n, S._hot_kick(0.3, 240, 50, 0.10, 4.0), 0.45)
    m.add(n, beam(vibrato(np.full(len(tvec(0.75)), A7), 14.0, 0.4, start=0.1), 0.75, 0.24), 0.62)
    m.add(n, beam(np.full(len(tvec(0.75)), D7), 0.75, 0.20), 0.34, -0.5)
    m.add(n, sparkle(0.7, 70, 5000, 10000, seed=9520, tau=0.04) * decay(0.7, 0.22)[:, None], 0.22)
    return fit(m.out(), 1.6)


def rush_c():
    """C 二重らせん: 二つの高音が左右で追いかけ合いながら回り、最後に一つへ重なって抜ける。"""
    m = Mix(1.8)
    n = 0.30
    fr = glide([(0, 480), (0.07, 2800), (n, 2800)], n)
    m.add(0.0, S._hot_kick(0.2, 230, 55, 0.06, 3.5), 0.38)
    m.add(0.0, beam(fr, n, 0.8) * np.clip((n - tvec(n)) / 0.02, 0, 1), 0.60)
    n = 0.80
    a, b = ramp(n, 1.0, 1.2), ramp(n, 1.5, 1.2)
    m.add(0.28, whirl(n, 1320 * a, 2640 * a, 16, 22), 0.72, -0.75)
    m.add(0.28 + 0.03, whirl(n, 1320 * b, 2640 * b, 17, 23), 0.72, 0.75)
    m.add(1.08, pop(), 0.6)
    m.add(1.09, beam(np.full(len(tvec(0.55)), A7), 0.55, 0.17), 0.62)
    return fit(m.out(), 1.6)


SAKIBARE = {"sakibare": a_pierce}
RUSH = {"rush_whirl_a": rush_a, "rush_whirl_b": rush_b, "rush_whirl_c": rush_c}


def render(id: str, fn, cat: str) -> np.ndarray:
    return finish(fn(), {"id": id, "cat": cat, "loop": False, "hot": True})[0]


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[2]
    for table, cat, out in ((SAKIBARE, "先告知", root / "audio/sfx"), (RUSH, "RUSH継続", root / "build/rush_whirl")):
        for key, fn in table.items():
            x = render(key, fn, cat)
            write_wav(out / f"{key}.wav", x)
            print(key, fn.__doc__, f"{len(x) / 48000:.2f}s")
