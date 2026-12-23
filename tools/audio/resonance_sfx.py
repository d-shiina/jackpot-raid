"""共鳴（縦役）と複合役の効果音を合成して audio/sfx/ に書き出す（docs/RESONANCE.md 8 章）。

    python3 tools/audio/resonance_sfx.py     # 要 numpy scipy。そのあと --import

共鳴は「土台の音（resonance_base）＋絵柄ごとの音」を重ねて鳴らす。PERFECT 共鳴はさらに金の層を足す。
リールが回っている間に鳴る音は短く、目押しのリズムを隠さない長さ（0.5 秒以内、金の層だけ 0.9 秒）にしてある。
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_sfx import finish, write_wav  # noqa: E402
from dsp import (Mix, bell, decay, fit, glass, lp, metal, noise_burst, note, ramp, reverb, roll, saturate,  # noqa: E402
                 saw, sparkle, st, sub, supersaw, sweep, square, thump)

OUT = Path(__file__).resolve().parents[2] / "audio/sfx"


def _stab(names, sec, tau, cut=6000, seed=0):
    """明るく歪んだ和音の一撃（電子音の主役）。"""
    x = sum(supersaw(note(n), sec, 5, 0.18, seed + i) for i, n in enumerate(names)) / len(names)
    return saturate(lp(x, cut) * decay(sec, tau), 1.8)


def _rise(sec, f0, f1, seed):
    return lp(saw(sweep(f0, f1, sec, 1.6), seed=seed), 5200) * ramp(sec, 0.05, 1.0, 1.8)


def base():
    """上下の光が集まって（0.2 秒）、柱が立つ。"""
    m = Mix(0.5)
    m.add(0.0, _rise(0.19, 260, 1300, 9001), 0.16)
    m.add(0.19, thump(0.22, 190, 62, 0.07), 0.55)
    m.add(0.19, _stab(["A4", "E5", "A5"], 0.28, 0.08, 6500, 9002), 0.30)
    m.add(0.20, sparkle(0.25, 70, 4500, 9500, seed=9003, tau=0.03) * decay(0.25, 0.09)[:, None], 0.10)
    return fit(m.out(), 0.48)


def gold():
    """PERFECT 共鳴の金の層: 駆け上がる 4 音と厚い和音（0.9 秒）。"""
    m = Mix(0.95)
    for i, n in enumerate(["A5", "C#6", "E6", "A6"]):
        m.add(0.18 + i * 0.045, _stab([n], 0.22, 0.06, 9000, 9010 + i), 0.20, -0.3 + 0.2 * i)
        m.add(0.18 + i * 0.045, glass(note(n) * 2, 0.4, 0.12, seed=9020 + i), 0.12, 0.3 - 0.2 * i)
    m.add(0.36, _stab(["A4", "C#5", "E5", "A5", "C#6"], 0.5, 0.17, 8000, 9030), 0.42)
    m.add(0.36, sub(0.35, 82, 0.12), 0.40)
    m.add(0.36, sparkle(0.5, 90, 5000, 11000, seed=9031, tau=0.05) * decay(0.5, 0.2)[:, None], 0.13)
    return fit(m.out(), 0.93)


AT = 0.19   # 土台の音の着地に合わせる


def sym(name):
    m = Mix(0.62)
    if name == "sword":
        m.add(AT - 0.05, noise_burst(0.16, 2500, 11000, 0.05, 9101), 0.22)
        m.add(AT, metal(1180, 0.4, 0.13, seed=9102), 0.32)
    elif name == "shield":
        m.add(AT, metal(290, 0.36, 0.11, seed=9111), 0.38)
        m.add(AT, thump(0.16, 230, 90, 0.05), 0.40)
    elif name == "heart":
        m.add(AT, bell(note("E5"), 0.42, 0.18, seed=9121), 0.26, -0.2)
        m.add(AT + 0.09, bell(note("A5"), 0.34, 0.16, seed=9122), 0.26, 0.2)
    elif name == "bolt":
        z = square(sweep(2400, 240, 0.16, 0.6)) * decay(0.16, 0.05)
        m.add(AT - 0.02, saturate(lp(z, 7000), 2.0), 0.22)
        for i in range(3):
            m.add(AT + 0.05 * i, noise_burst(0.07, 1800, 12000, 0.015, 9131 + i), 0.34 - 0.08 * i, (-0.4, 0.4, 0.0)[i])
    elif name == "skull":
        m.add(AT, lp(saw(sweep(150, 52, 0.36), seed=9141), 900) * decay(0.36, 0.13), 0.42)
        m.add(AT, metal(97, 0.36, 0.12, seed=9142), 0.26)
    elif name == "gem":
        for i, n in enumerate(["E6", "A6", "C#7"]):
            m.add(AT + 0.05 * i, glass(note(n), 0.3, 0.09, seed=9151 + i), 0.24, (-0.3, 0.0, 0.3)[i])
    elif name == "wild":
        for i, n in enumerate(["A5", "B5", "C#6", "E6", "F#6"]):
            m.add(AT + 0.035 * i, _stab([n], 0.18, 0.05, 9000, 9161 + i), 0.16, -0.4 + 0.2 * i)
    elif name == "bar":
        for i in range(3):
            m.add(AT + 0.07 * i, _stab(["D4", "A4", "D5"], 0.16, 0.05, 4500, 9171 + i), 0.34)
            m.add(AT + 0.07 * i, thump(0.09, 170, 70, 0.03), 0.35)
    elif name == "seven":
        for i, n in enumerate(["A4", "A5", "A4", "A5"]):
            m.add(AT + 0.055 * i, _stab([n, "E5"], 0.2, 0.06, 8500, 9181 + i), 0.32)
    else:   # rainbow_seven
        for i, n in enumerate(["C5", "E5", "G5", "B5", "D6", "F#6", "A6"]):
            m.add(AT + 0.032 * i, _stab([n], 0.24, 0.07, 10000, 9191 + i), 0.20, -0.45 + 0.15 * i)
    return fit(m.out(), 0.60)


def formation(names, sec, hits, low, seed, extra=0.0):
    """複合役の着地: 重い一撃と和音の連打。hits は (時刻, 強さ)。"""
    m = Mix(sec)
    for i, (t, g) in enumerate(hits):
        m.add(t, _stab(names, 0.4, 0.13, 7500, seed + i * 9), 0.42 * g)
        m.add(t, thump(0.3, 210, low, 0.09), 0.62 * g)
        m.add(t, noise_burst(0.14, 900, 9000, 0.035, seed + 50 + i), 0.22 * g)
    last = hits[-1][0]
    m.add(last, sub(sec - last, low, 0.25), 0.35)
    if extra > 0.0:
        m.add(last, sparkle(sec - last, 110, 4500, 11000, seed=seed + 80, tau=0.05) * decay(sec - last, 0.3)[:, None], 0.16 * extra)
        m.add(last, metal(note(names[0]) * 2, sec - last, 0.35, seed=seed + 81), 0.16 * extra)
    return fit(m.out(), sec - 0.02)


def tick():
    m = Mix(0.08)
    m.add(0.0, square(note("E6"), 0.06, 0.3) * decay(0.06, 0.016), 0.22)
    m.add(0.0, glass(note("E7"), 0.07, 0.02, seed=9301), 0.14)
    return fit(m.out(), 0.07)


def charge(sec):
    """GRAND CROSS が組み上がる: 上がり続ける唸りと、速くなる連打。"""
    m = Mix(sec)
    m.add(0.0, thump(0.5, 120, 38, 0.16), 0.70)
    m.add(0.0, _stab(["D3", "A3", "D4"], 0.6, 0.25, 3000, 9401), 0.34)
    m.add(0.05, _rise(sec - 0.08, 90, 1700, 9402), 0.20)
    m.add(0.05, supersaw(sweep(note("D4"), note("D6"), sec - 0.08, 1.8), sec - 0.08, 5, 0.3, 9403) * ramp(sec - 0.08, 0.0, 1.0, 2.2), 0.15)
    m.add(0.05, roll(sec - 0.08, 5, 34, 9404) * ramp(sec - 0.08, 0.2, 1.0), 0.30)
    return fit(m.out(), sec - 0.01)


def cut_in():
    m = Mix(0.7)
    m.add(0.0, noise_burst(0.3, 700, 9000, 0.09, 9501), 0.42)
    m.add(0.03, _stab(["D4", "F#4", "A4", "D5"], 0.5, 0.18, 7000, 9502), 0.45)
    m.add(0.03, thump(0.35, 200, 55, 0.1), 0.75)
    return fit(m.out(), 0.68)


def burst():
    """大爆発: 低音の落下、歪んだ和音、降り注ぐ連打（2.4 秒）。"""
    m = Mix(2.6)
    m.add(0.0, thump(1.1, 170, 30, 0.34), 1.0)
    m.add(0.0, noise_burst(1.0, 200, 9000, 0.22, 9601), 0.55)
    m.add(0.0, _stab(["D4", "A4", "D5", "F#5", "A5", "D6"], 1.6, 0.55, 8500, 9602), 0.60)
    scale = ["D6", "A5", "F#6", "D6", "A6", "F#6", "D7", "A6"]
    for i in range(20):
        t = 0.16 + i * 0.062
        m.add(t, _stab([scale[i % 8]], 0.16, 0.05, 11000, 9610 + i), 0.24 * (1.0 - i / 26), (-0.5, 0.5)[i % 2])
    for t in (0.16, 0.408, 0.656, 0.904):
        m.add(t, thump(0.2, 180, 60, 0.06), 0.50)
    m.add(0.1, sparkle(2.0, 130, 5000, 12000, seed=9650, tau=0.06) * decay(2.0, 0.8)[:, None], 0.16)
    return fit(reverb(m.out(), 0.5, 1.2, 8000, 9651)[: int(48000 * 2.6)], 2.5)


SOUNDS = {"resonance_base": base, "resonance_perfect": gold, "resonance_tick": tick,
          "formation_double": lambda: formation(["A4", "E5"], 0.6, [(0.0, 0.8)], 70, 9201),
          "formation_triple": lambda: formation(["A4", "C#5", "E5"], 0.8, [(0.0, 0.7), (0.09, 0.8), (0.18, 1.0)], 64, 9211),
          "formation_t": lambda: formation(["D4", "A4", "D5"], 1.0, [(0.0, 0.7), (0.14, 1.1)], 52, 9221, 0.6),
          "formation_cross": lambda: formation(["D4", "F#4", "A4", "D5"], 1.25, [(0.0, 0.7), (0.10, 0.8), (0.24, 1.15)], 48, 9231, 1.0),
          "formation_x": lambda: formation(["E4", "G#4", "B4", "E5", "G#5"], 1.4, [(0.0, 0.7), (0.07, 0.75), (0.14, 0.8), (0.28, 1.25)], 44, 9241, 1.2),
          "full_charge": lambda: charge(1.0), "full_charge_short": lambda: charge(0.45),
          "full_cut_in": cut_in, "full_burst": burst}
for s in ["sword", "shield", "heart", "bolt", "skull", "gem", "wild", "bar", "seven", "rainbow_seven"]:
    SOUNDS["resonance_" + s] = lambda s=s: sym(s)

for name, fn in SOUNDS.items():
    big = name.startswith(("formation", "full"))
    x, _ = finish(st(fn()), {"id": name, "cat": "大当たり確定" if name == "full_burst" else ("役成立" if big else "通常操作"), "loop": False})
    write_wav(OUT / f"{name}.wav", x)
    print(f"{name:22s} {len(x) / 48000:.2f}s  peak {abs(x).max():.2f}")
