"""虹 7 専用の音を合成して audio/sfx/ に書き出す（音 ID: rainbow_reach / rainbow_reach_loop / rainbow_stop）。

    python3 tools/audio/rainbow_sfx.py     # 要 numpy scipy。そのあと --import

予告音は 7 つの音が 1 つずつ積み上がり、最後に上へ突き抜ける。ループは 0.8 秒 1 拍（data/rainbow_seven.tres の reach_beat と同じ）。
rainbow_reach_loop.wav.import は edit/loop_mode=2 にしておく（作り直しても .import は残る）。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import celebration as C  # noqa: E402
import sounds as S  # noqa: E402
from build_sfx import finish, write_wav  # noqa: E402
from dsp import Mix, decay, fit, glass, hp, noise, note, ramp, sparkle, sub, tvec  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "audio/sfx"
SEVEN = ("D5", "E5", "F#5", "A5", "B5", "D6", "F#6")      # 虹の 7 色ぶん、7 つの音
BEAT = 0.8


def rainbow_reach():
    """虹 7 のテンパイ（2.0 秒）: 重い一打 → 7 つの音が加速しながら駆け上がる → キュイーンと突き抜けて光が残る。"""
    m = Mix(2.2)
    m.add(0.0, S._hot_kick(0.4, 190, 42, 0.16, 4.0), 0.80)
    m.add(0.0, sub(0.9, 36.7, 0.35, drop=2.0), 0.45)
    m.add(0.0, S._crash(0.9, 9101), 0.22)
    at = 0.10
    for i, nm in enumerate(SEVEN):
        f = note(nm)
        pos = -0.75 + 0.25 * i
        m.add(at, C.lead(f, 0.12, 9110 + i), 0.24 + 0.03 * i, pos)
        m.add(at, glass(f * 2, 0.7, 0.20, seed=9120 + i), 0.20, pos)
        at += 0.125 * 0.88 ** i
    m.add(at, S._hot_kick(0.3, 230, 60, 0.10, 4.0), 0.55)
    m.add(at, C.kyuin(note("A6"), 0.85, 9140, 0.06, 0.25, 5.0, (12.0, 0.8)) * ramp(0.85, 1.0, 0.0, 1.4), 0.46)
    m.add(at, C.pulse_arp([note(n) * 2 for n in SEVEN], 0.95, 0.028, 9141) * ramp(0.95, 1.0, 0.0)[:, None], 0.24)
    m.add(at, sparkle(1.1, 70, 3500, 9000, seed=9142, tau=0.05) * decay(1.1, 0.5)[:, None], 0.22)
    return fit(m.out(), 2.0)


def rainbow_reach_loop():
    """テンパイの間のループ（2 拍 = 1.6 秒）: 心音の上で、7 つの音が細かく回り続ける。"""
    sec = BEAT * 2
    m = Mix(sec)
    for b in range(2):
        m.add(b * BEAT, S._hot_kick(0.22, 150, 44, 0.09, 3.0), 0.62)
        m.add(b * BEAT + 0.17, S._hot_kick(0.18, 130, 42, 0.07, 2.6), 0.36)
    step = BEAT / 8
    order = (0, 2, 4, 6, 5, 3, 1, 3, 1, 3, 5, 6, 4, 2, 0, 4)
    for k in range(16):
        f = note(SEVEN[order[k]])
        ln = min(0.16, sec - k * step)                    # 継ぎ目をまたがない
        env = decay(ln, 0.045) * np.clip((ln - tvec(ln)) / 0.02, 0, 1)
        m.add(k * step, C.lead(f, ln, 9200 + k) * env, 0.22 + 0.06 * (k % 4 == 0), 0.7 * np.sin(k * 0.8))
    air = hp(noise(sec, 9230), 6000) * (0.4 + 0.6 * np.cos(np.pi * tvec(sec) / BEAT) ** 2)
    m.add(0.0, air, 0.02)
    return fit(m.out(), sec)


def rainbow_stop():
    """虹 7 が止まって粒が舞う（0.7 秒）: 高い水晶 3 音と、散る光。"""
    m = Mix(0.8)
    for i, nm in enumerate(("D6", "F#6", "A6")):
        m.add(0.045 * i, glass(note(nm), 0.55, 0.13, seed=9300 + i), 0.30, -0.4 + 0.4 * i)
    m.add(0.05, sparkle(0.6, 60, 4000, 9500, seed=9310, tau=0.04) * decay(0.6, 0.2)[:, None], 0.20)
    return fit(m.out(), 0.7)


if __name__ == "__main__":
    for fn, cat, loop in [(rainbow_reach, "役成立", False), (rainbow_reach_loop, "役成立", True), (rainbow_stop, "UI", False)]:
        x, _ = finish(fn(), {"id": fn.__name__, "cat": cat, "loop": loop, "hot": fn is not rainbow_stop})
        write_wav(OUT / f"{fn.__name__}.wav", x)
        print(fn.__name__, f"{len(x) / 48000:.2f}s", f"peak {abs(x).max():.2f}")
