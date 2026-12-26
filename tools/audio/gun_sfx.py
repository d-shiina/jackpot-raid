"""銃（M4A1）の音を合成して audio/sfx/ に書き出す。

    python3 tools/audio/gun_sfx.py     # 要 numpy scipy。そのあと --import

gun_shot は 1 発ぶん。連射は AudioManager が高さを少しずつ変えて重ねる。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_sfx import finish, write_wav  # noqa: E402
from dsp import Mix, bp, click, decay, fit, glass, lp, metal, noise, noise_burst, reverb, sub, thump  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "audio/sfx"


def gun_shot():
    """乾いた破裂 → 低い押し → 石の広間の短い響き（0.55 秒）。"""
    m = Mix(0.55)
    m.add(0.0, click(0.006, 9501, 1500, 9000), 0.5)
    m.add(0.0, np.tanh(3.0 * bp(noise(0.16, 9502), 300, 7000) * decay(0.16, 0.022)), 0.75)
    m.add(0.0, thump(0.18, 260, 62, 0.05), 0.85)
    m.add(0.012, lp(noise(0.34, 9503), 1500) * decay(0.34, 0.075), 0.5)
    m.add(0.03, metal(1900, 0.10, 0.018, seed=9504), 0.10, -0.3)      # 遊底
    return fit(reverb(m.out(), 0.16, 0.7), 0.55)


def gun_load():
    """弾倉を差し込み、槓桿を引いて放す（0.75 秒）。"""
    m = Mix(0.75)
    m.add(0.0, click(0.010, 9511, 700, 4200), 0.5)
    m.add(0.0, thump(0.10, 210, 90, 0.03), 0.4)
    m.add(0.01, metal(620, 0.14, 0.03, seed=9512), 0.3)
    m.add(0.26, bp(noise(0.12, 9513), 1400, 5200) * decay(0.12, 0.05, 0.04), 0.35, 0.2)
    m.add(0.36, click(0.006, 9514, 1200, 6000), 0.45, 0.2)
    m.add(0.46, bp(noise(0.06, 9515), 1700, 6400) * decay(0.06, 0.03), 0.3, 0.2)
    m.add(0.50, click(0.010, 9516, 900, 6500), 0.75)
    m.add(0.50, metal(840, 0.22, 0.045, seed=9517), 0.4)
    m.add(0.50, thump(0.09, 240, 110, 0.025), 0.4)
    return fit(reverb(m.out(), 0.10, 0.5), 0.75)


def gun_shells():
    """薬莢が石の床へ散らばる（0.9 秒）。"""
    m = Mix(0.9)
    g = np.random.default_rng(9520)
    for i in range(9):
        t = 0.03 + 0.055 * i + float(g.random()) * 0.04
        f = 3100 + 1900 * float(g.random())
        for k in range(3):
            m.add(t + (0.07 * k if k else 0.0), glass(f * (1 + 0.02 * k), 0.12, 0.022, seed=9521 + 7 * i + k), 0.22 * 0.5**k, float(g.random()) * 1.4 - 0.7)
    m.add(0.0, noise_burst(0.05, 3000, 9000, 0.01, 9590), 0.05)
    return fit(reverb(m.out(), 0.14, 0.6), 0.9)


def gun_blast():
    """弾倉の最後の 1 発: 重い発射と爆発の尾（1.6 秒）。"""
    m = Mix(1.6)
    m.add(0.0, gun_shot(), 1.0)
    m.add(0.0, thump(0.5, 170, 34, 0.16), 1.0)
    m.add(0.02, sub(1.0, 40, 0.32, 0.02), 0.6)
    m.add(0.02, lp(noise(1.3, 9601), 900) * decay(1.3, 0.34), 0.8)
    return fit(reverb(m.out(), 0.22, 1.5), 1.6)


if __name__ == "__main__":
    for fn in (gun_shot, gun_load, gun_shells, gun_blast):
        x, _ = finish(fn(), {"id": fn.__name__, "cat": "役成立", "loop": False, "hot": True})
        write_wav(OUT / f"{fn.__name__}.wav", x)
        print(f"{fn.__name__:12s} {len(x) / 48000:.2f}s  peak {abs(x).max():.2f}")
