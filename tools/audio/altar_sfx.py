"""祭壇（起動核・停止結晶・運命の欠片・共鳴・覚醒）の音を合成して audio/sfx/ に書き出す。

    python3 tools/audio/altar_sfx.py     # 要 numpy scipy。そのあと --import

1 回の回転ごとに何度も聞く音なので短く、2〜5kHz を出しすぎない。大当たりや予告の音が上に抜けるように、音量も低め（docs/FATE_ENGINE.md）。
効果音の一覧（sounds.py・build_sfx.py・sfx_manifest.json）とは別に持つ。AudioManager は audio/sfx/ も読む。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_sfx import finish, write_wav  # noqa: E402
from dsp import (Mix, bell, bp, click, decay, fit, glass, lp, metal, noise, noise_burst, note, ramp, reverb, reverse, saw,  # noqa: E402
                 sine, sparkle, st, sub, sweep, sweep_lp_fast, thump)

OUT = Path(__file__).resolve().parents[2] / "audio/sfx"


def core_press():
    """起動核: 重い機械が沈む音 → 低い唸り → 魔力が抜ける（0.5 秒）。"""
    m = Mix(0.52)
    m.add(0.0, click(0.008, 8101, 1200, 5000), 0.22)
    m.add(0.0, thump(0.24, 190, 52, 0.075), 0.62)
    m.add(0.012, metal(236, 0.20, 0.045, seed=8102), 0.12)
    whirr = sweep_lp_fast(saw(sweep(58, 104, 0.34), 0.34, seed=3), 220, 1100) * decay(0.34, 0.13, 0.05)
    m.add(0.07, whirr, 0.20)
    air = bp(noise(0.34, 8103), 500, 3600) * decay(0.34, 0.10, 0.06)
    m.add(0.10, air, 0.12)
    m.add(0.12, glass(note("D5"), 0.36, 0.11, seed=8104), 0.13)
    m.add(0.14, glass(note("A5"), 0.34, 0.10, seed=8105), 0.08, 0.2)
    return fit(m.out(), 0.5)


def core_ring():
    """魔導リングが速く回る重低音（0.45 秒）。起動核の 80ms あと。"""
    m = Mix(0.48)
    m.add(0.0, sub(0.42, 46, 0.16, 0.02), 0.5)
    m.add(0.0, sweep_lp_fast(saw(sweep(92, 138, 0.42, 1.5), 0.42, seed=5), 260, 900) * decay(0.42, 0.14, 0.03), 0.18)
    for i in range(7):                       # 歯が噛む細かい音。だんだん遅く
        m.add(0.02 + 0.034 * i + 0.003 * i * i, click(0.004, 8120 + i, 900, 3600), 0.055 * 0.86**i, (-1) ** i * 0.25)
    return fit(m.out(), 0.46)


def _shard_load(n: str, seed: int):
    def make():
        m = Mix(0.36)
        m.add(0.0, click(0.004, seed, 2400, 7000), 0.12)
        m.add(0.0, glass(note(n), 0.34, 0.085, seed=seed + 1), 0.34)
        m.add(0.004, glass(note(n) * 2, 0.26, 0.05, seed=seed + 2), 0.10, 0.2)
        m.add(0.0, metal(note(n) * 0.5, 0.10, 0.02, seed=seed + 3), 0.10)
        return fit(m.out(), 0.34)
    return make


def shard_spend():
    """欠片が砕けて（ガラスの分解）、破片が起動核へ吸い込まれる（0.42 秒）。"""
    m = Mix(0.44)
    g = np.random.default_rng(8200)
    m.add(0.0, noise_burst(0.09, 2600, 8200, 0.018, 8201), 0.16)
    m.add(0.0, glass(note("F#6"), 0.14, 0.03, seed=8202), 0.20)
    for i in range(9):
        m.add(0.012 + 0.017 * i + float(g.random()) * 0.012, glass(1500 + 2600 * float(g.random()), 0.10, 0.018, seed=8210 + i),
              0.085 * 0.88**i, float(g.random()) * 1.4 - 0.7)
    pull = reverse(bp(noise(0.24, 8230), 700, 4200) * decay(0.24, 0.07))
    m.add(0.10, pull, 0.13)
    m.add(0.12, sine(sweep(980, 330, 0.24, 0.7), 0.24) * ramp(0.24, 0.0, 1.0, 1.6), 0.10)
    m.add(0.35, thump(0.09, 160, 80, 0.03), 0.24)
    return fit(m.out(), 0.42)


def shard_gain():
    """追加回転: 逆再生で集まり、上へ駆け上がる 4 音（0.75 秒）。"""
    m = Mix(0.8)
    m.add(0.0, reverse(glass(note("D6"), 0.20, 0.06, seed=8301)), 0.18)
    for i, n in enumerate(["D5", "A5", "D6", "F#6"]):
        m.add(0.15 + 0.062 * i, glass(note(n), 0.5, 0.13 + 0.02 * i, seed=8310 + i), 0.26, -0.3 + 0.2 * i)
        m.add(0.15 + 0.062 * i, click(0.005, 8320 + i, 3000, 8000), 0.06)
    m.add(0.36, sparkle(0.34, 70, 4200, 8600, seed=8330, tau=0.03) * decay(0.34, 0.12)[:, None], 0.10)
    return fit(m.out(), 0.76)


def stop_crystal():
    """停止結晶: 短く硬い（0.09 秒）。"""
    m = Mix(0.10)
    m.add(0.0, click(0.005, 8401, 1800, 8000), 0.40)
    m.add(0.0, thump(0.06, 260, 120, 0.014), 0.34)
    m.add(0.001, metal(1180, 0.07, 0.012, seed=8402), 0.14)
    m.add(0.001, glass(note("A6"), 0.07, 0.014, seed=8403), 0.09)
    return fit(m.out(), 0.09)


def set_resonance():
    """セット成立: D・A・E・F# の水晶が時間差で鳴り、重なって響く（1.5 秒）。"""
    m = Mix(1.4)
    for i, n in enumerate(["D4", "A4", "E5", "F#5", "A5"]):
        m.add(0.09 * i, bell(note(n), 1.2 - 0.09 * i, 0.42, seed=8501 + i, bright=0.5), 0.16, -0.5 + 0.25 * i)
        m.add(0.09 * i, glass(note(n) * 2, 0.7, 0.2, seed=8511 + i), 0.05, 0.5 - 0.25 * i)
    m.add(0.0, sub(0.9, note("D2"), 0.4, 0.08), 0.24)
    return fit(reverb(m.out(), 0.26, 1.1, 6500), 1.7)


def altar_awaken():
    """真覚醒: 0.76 秒の溜め → 装甲が開く衝撃 → 和音（2.6 秒）。時刻は AltarFxConfig.awaken_time × 0.40 に合わせる。"""
    hit = 0.76
    m = Mix(2.6)
    rise = lp(saw(sweep(73.4, 293.7, hit, 1.8), hit, seed=9), 2400) * ramp(hit, 0.02, 1.0, 2.0)
    m.add(0.0, rise, 0.13)
    m.add(0.0, bp(noise(hit, 8601), 400, 5200) * ramp(hit, 0.0, 1.0, 2.6), 0.12)
    for i in range(10):                      # 文字が左右へ灯る
        m.add(0.06 * i + 0.06, glass(note("D5") * 2 ** (i / 6), 0.18, 0.04, seed=8610 + i), 0.05 + 0.006 * i, (-1) ** i * 0.6)
    m.add(hit, thump(0.5, 210, 40, 0.16), 0.75)
    m.add(hit, noise_burst(0.35, 300, 6000, 0.07, 8602), 0.20)
    m.add(hit, metal(146.8, 0.9, 0.24, seed=8603), 0.20)
    m.add(hit + 0.10, metal(196, 0.5, 0.10, seed=8604), 0.12)
    for i, n in enumerate(["D3", "D4", "A4", "D5", "F#5", "A5", "D6"]):
        m.add(hit + 0.02 * i, bell(note(n), 1.6, 0.55, seed=8620 + i, bright=0.8), 0.12, -0.5 + 0.16 * i)
    m.add(hit + 0.1, sparkle(1.0, 60, 3500, 8000, seed=8640, tau=0.05) * decay(1.0, 0.35)[:, None], 0.09)
    return fit(reverb(m.out(), 0.18, 1.3, 7000), 2.7)


# ---- シリーズごとに、起動核と停止結晶へ薄く重ねる音 ----

def core_thunder():
    """雷神: 放電（0.3 秒）。"""
    g = np.random.default_rng(8701)
    m = Mix(0.32)
    for i in range(9):
        m.add(0.05 + 0.02 * i + float(g.random()) * 0.012, noise_burst(0.02, 1800, 7000, 0.004, 8710 + i), 0.20 * 0.88**i, float(g.random()) - 0.5)
    m.add(0.05, lp(saw(np.full(int(48000 * 0.2), 100.0), seed=4), 1800) * decay(0.2, 0.06), 0.10)
    return fit(m.out(), 0.3)


def core_blood():
    """血の祭壇: 心臓が 2 つ打つ（0.5 秒）。"""
    m = Mix(0.5)
    m.add(0.03, thump(0.2, 96, 42, 0.07), 0.60)
    m.add(0.22, thump(0.2, 82, 38, 0.06), 0.42)
    return fit(m.out(), 0.48)


def core_bastion():
    """城塞: 分厚い鋼の扉が噛み合う（0.4 秒）。"""
    m = Mix(0.42)
    m.add(0.0, metal(128, 0.38, 0.09, seed=8801), 0.30)
    m.add(0.015, metal(187, 0.26, 0.06, seed=8802), 0.18, 0.2)
    m.add(0.09, thump(0.16, 130, 60, 0.05), 0.35)
    return fit(m.out(), 0.4)


def stop_bastion():
    """城塞の停止結晶に重ねる、重い金属（0.14 秒）。"""
    m = Mix(0.15)
    m.add(0.0, metal(262, 0.14, 0.03, seed=8811), 0.32)
    m.add(0.0, thump(0.08, 170, 80, 0.022), 0.30)
    return fit(m.out(), 0.14)


SOUNDS = {"core_press": core_press, "core_ring": core_ring, "shard_load_1": _shard_load("D5", 8151), "shard_load_2": _shard_load("F#5", 8161),
          "shard_load_3": _shard_load("A5", 8171), "shard_spend": shard_spend, "shard_gain": shard_gain, "stop_crystal": stop_crystal,
          "set_resonance": set_resonance, "altar_awaken": altar_awaken, "core_thunder": core_thunder, "core_blood": core_blood,
          "core_bastion": core_bastion, "stop_bastion": stop_bastion}

for name, fn in SOUNDS.items():
    # 手で押す音は、ほかの操作音と同じ大きさにそろえる。それ以外は控えめ
    cat = "通常操作" if name in ("core_press", "stop_crystal", "shard_spend") else "UI"
    x, _ = finish(st(fn()), {"id": name, "cat": cat, "loop": False})
    write_wav(OUT / f"{name}.wav", x)
    print(f"{name:14s} {len(x) / 48000:.2f}s  peak {abs(x).max():.2f}  rms {np.sqrt((x ** 2).mean()):.3f}")
