"""運命解放のレバーと、必殺技の封印ボタンの音を合成して audio/sfx/ に書き出す。

    python3 tools/audio/trigger_sfx.py     # 要 numpy scipy。そのあと --import

fate_pull は release_start（歯車の連打 → 無音 → 0.50 秒の一撃）の下に重ねる重い金属。時刻は AltarFxConfig.fate_slam_at と合わせる。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_sfx import finish, write_wav  # noqa: E402
from dsp import Mix, bell, bp, click, decay, fit, glass, metal, noise, noise_burst, note, ramp, reverse, sine, st, sub, sweep, thump  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "audio/sfx"
SLAM = 0.50


def _clunk(m: Mix, t: float, f: float, gain: float, seed: int, pan: float = 0.0):
    """歯が 1 つ噛む。"""
    m.add(t, click(0.006, seed, 900, 4200), 0.30 * gain, pan)
    m.add(t, thump(0.10, f * 0.9, f * 0.42, 0.028), 0.55 * gain, pan)
    m.add(t + 0.002, metal(f * 1.7, 0.16, 0.034, seed=seed + 1), 0.22 * gain, pan)


def fate_pull():
    m = Mix(1.1)
    for i in range(3):
        _clunk(m, 0.09 + 0.127 * i, 190 - 22 * i, 0.55 + 0.12 * i, 9100 + 10 * i, -0.2 + 0.2 * i)
    m.add(0.0, bp(noise(0.40, 9140), 180, 900) * ramp(0.40, 0.2, 1.0, 1.4), 0.07)
    m.add(SLAM, thump(0.40, 150, 38, 0.13), 0.90)
    m.add(SLAM, metal(98, 0.55, 0.15, seed=9150), 0.42)
    m.add(SLAM, metal(163, 0.40, 0.09, seed=9151), 0.26, 0.2)
    m.add(SLAM, noise_burst(0.12, 700, 4800, 0.024, 9152), 0.26)
    m.add(SLAM + 0.085, metal(131, 0.20, 0.04, seed=9153), 0.12)
    return fit(m.out(), 1.05)


def fate_notch():
    m = Mix(0.26)
    _clunk(m, 0.0, 210, 0.8, 9200)
    return fit(m.out(), 0.24)


def fate_back():
    m = Mix(0.55)
    m.add(0.0, sine(sweep(150, 260, 0.14), 0.14) * decay(0.14, 0.08, 0.02), 0.12)
    _clunk(m, 0.13, 240, 0.9, 9300)
    _clunk(m, 0.21, 280, 0.35, 9310)
    return fit(m.out(), 0.5)


def seal_open():
    """6 枚の蓋が順に外れ、結晶がせり上がる。"""
    m = Mix(0.75)
    for i in range(6):
        m.add(0.022 * i, click(0.005, 9400 + i, 1500, 6000), 0.17, -0.5 + 0.2 * i)
        m.add(0.022 * i, metal(520 + 46 * i, 0.12, 0.022, seed=9410 + i), 0.12, -0.5 + 0.2 * i)
    m.add(0.06, reverse(glass(note("D5"), 0.22, 0.07, seed=9420)), 0.14)
    for i, n in enumerate(["A5", "D6"]):
        m.add(0.24 + 0.07 * i, glass(note(n), 0.42, 0.12, seed=9421 + i), 0.22, 0.2)
    return fit(m.out(), 0.72)


def seal_close():
    m = Mix(0.32)
    for i in range(6):
        m.add(0.016 * i, metal(700 - 50 * i, 0.10, 0.018, seed=9450 + i), 0.12, 0.5 - 0.2 * i)
    m.add(0.10, thump(0.12, 180, 80, 0.035), 0.40)
    return fit(m.out(), 0.3)


def seal_press():
    """深く沈む一打 → 力が走り出す → 0.26 秒に主人公へ届く。"""
    m = Mix(1.0)
    m.add(0.0, click(0.007, 9500, 1200, 5600), 0.34)
    m.add(0.0, thump(0.30, 200, 44, 0.09), 0.82)
    m.add(0.004, metal(174, 0.30, 0.07, seed=9501), 0.22)
    air = bp(noise(0.26, 9502), 600, 5200) * ramp(0.26, 0.05, 1.0, 1.8)
    m.add(0.02, air, 0.15)
    m.add(0.02, sine(sweep(220, 880, 0.24, 1.6), 0.24) * ramp(0.24, 0.1, 1.0, 1.3), 0.10)
    m.add(0.26, sub(0.55, note("D2"), 0.22, 0.004), 0.36)
    for i, n in enumerate(["D5", "A5", "E6"]):
        m.add(0.26 + 0.02 * i, bell(note(n), 0.65, 0.20, seed=9510 + i, bright=0.6), 0.13, -0.3 + 0.3 * i)
    return fit(m.out(), 0.95)


def seal_cancel():
    m = Mix(0.36)
    m.add(0.0, click(0.005, 9600, 1400, 5000), 0.24)
    m.add(0.0, sine(sweep(620, 300, 0.16), 0.16) * decay(0.16, 0.06), 0.18)
    m.add(0.05, thump(0.10, 170, 90, 0.03), 0.35)
    return fit(m.out(), 0.32)


def seal_refuse():
    """まだ動かない。くぐもった短い 2 打（失敗音にしない）。"""
    m = Mix(0.24)
    for t, g in ((0.0, 0.5), (0.075, 0.32)):
        m.add(t, thump(0.08, 150, 88, 0.022), g)
        m.add(t, metal(310, 0.06, 0.012, seed=9700), 0.09 * g)
    return fit(m.out(), 0.22)


for name, fn in {"fate_pull": fate_pull, "fate_notch": fate_notch, "fate_back": fate_back, "seal_open": seal_open, "seal_close": seal_close,
                 "seal_press": seal_press, "seal_cancel": seal_cancel, "seal_refuse": seal_refuse}.items():
    x, _ = finish(st(fn()), {"id": name, "cat": "通常操作" if name in ("fate_pull", "seal_press") else "UI", "loop": False})
    write_wav(OUT / f"{name}.wav", x)
    print(f"{name:12s} {len(x) / 48000:.2f}s  peak {abs(x).max():.2f}  rms {np.sqrt((x ** 2).mean()):.3f}")
