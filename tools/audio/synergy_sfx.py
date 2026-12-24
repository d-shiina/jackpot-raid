"""リールカスタマイズとシナジー成立の音を合成して audio/sfx/ に書き出す。

    python3 tools/audio/synergy_sfx.py     # 要 numpy scipy。そのあと --import

音 ID: reel_set（絵柄を置く）、synergy_tick_1〜3（3 つの絵柄が順に光る）、synergy_on（「キィンッ！」とシナジー成立）。
乾いた近い音にする（残響は使わない。docs/AUDIO.md の方向に合わせる）。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_sfx import finish, write_wav  # noqa: E402
from dsp import Mix, click, decay, fit, hardclip, metal, noise_burst, note, supersaw, thump  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "audio/sfx"
# 硬い鋼を弾いたときの、整数倍でない倍音
STEEL = [1.0, 1.52, 2.31, 2.76, 3.89, 5.13]


def reel_set():
    """石の札が溝にはまる（短い打撃と、小さな金属の留め金）。"""
    m = Mix(0.22)
    m.add(0.0, thump(0.12, 240, 95, 0.035), 0.55)
    m.add(0.0, noise_burst(0.05, 900, 4200, 0.012, seed=8101), 0.35)
    m.add(0.045, metal(2100, 0.14, 0.035, seed=8102), 0.22)
    return fit(m.out(), 0.22)


def tick(i: int):
    """順に発光する 1 つ分。上がっていく。"""
    f = note(["E6", "G6", "B6"][i])
    m = Mix(0.2)
    m.add(0.0, click(0.004, 8110 + i, 2500, 11000), 0.35)
    m.add(0.0, metal(f, 0.2, 0.05, ratios=STEEL, seed=8120 + i), 0.40)
    m.add(0.0, hardclip(np.sin(2 * np.pi * f * 0.5 * np.arange(int(0.06 * 48000)) / 48000) * decay(0.06, 0.018), 3.0), 0.16)
    return fit(m.out(), 0.2)


def synergy_on():
    """「キィンッ！」: 鋭い金属の一撃 → 高く張った余韻。下に短い衝撃と、歪んだ和音の一刺しを敷く。"""
    m = Mix(1.15)
    m.add(0.0, click(0.006, 8130, 3000, 14000), 0.8)
    m.add(0.0, metal(2637, 1.1, 0.34, ratios=STEEL, seed=8131), 0.62)       # キィン
    m.add(0.0, metal(2651, 1.1, 0.30, ratios=STEEL, seed=8132), 0.40, 0.4)  # わずかにずらしたうなり
    m.add(0.0, metal(5274, 0.5, 0.09, ratios=[1.0, 1.41, 1.93], seed=8133), 0.34, -0.3)
    m.add(0.0, thump(0.22, 210, 58, 0.06), 0.75)
    m.add(0.0, noise_burst(0.09, 2500, 9500, 0.02, seed=8134), 0.38)
    for k, n in enumerate(["E4", "B4", "E5", "G#5"]):
        m.add(0.012, hardclip(supersaw(note(n), 0.34, 5, 0.18, seed=8140 + k), 2.2) * decay(0.34, 0.10), 0.13, (-0.5, 0.5, -0.2, 0.2)[k])
    return fit(m.out(), 1.15)


for name, fn in {"reel_set": reel_set, "synergy_tick_1": lambda: tick(0), "synergy_tick_2": lambda: tick(1),
                 "synergy_tick_3": lambda: tick(2), "synergy_on": synergy_on}.items():
    x, _ = finish(fn(), {"id": name, "cat": "UI", "loop": False})
    write_wav(OUT / f"{name}.wav", x)
    print(name, f"{len(x) / 48000:.2f}s", f"peak {abs(x).max():.2f}", f"rms {np.sqrt((x ** 2).mean()):.3f}")
