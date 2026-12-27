"""目押しの予兆音と、連続 PERFECT の打音を合成して audio/sfx/ に書き出す（D-136）。

    python3 tools/audio/aim_cue_sfx.py     # 要 numpy scipy。そのあと --import

予兆音（cue_*）は、頭に AimAssist.PAD と同じ 0.2 秒の無音を入れる。ゲームは無音の途中から再生して、鳴る時刻をフレームより細かく合わせる。
音量は小さく短く、BGM と停止音の間に入る高さにした。PERFECT の打音（perfect_1〜3）は、続くほど音程と厚みが上がる。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_sfx import finish, write_wav  # noqa: E402
from dsp import Mix, click, decay, fit, glass, hp, metal, note, saturate, sine, sweep, thump  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "audio/sfx"
PAD = 0.20


def cue_pulse():
    """A 周期音: 心拍のような低い「トクン」。"""
    m = Mix(0.26)
    m.add(0.0, thump(0.10, 190, 92, 0.030), 0.55)
    m.add(0.0, click(0.004, 9001, 1200, 3200), 0.10)   # 小さなスピーカーでも聞こえるように
    m.add(0.085, thump(0.12, 150, 78, 0.034), 0.34)
    return fit(m.out(), 0.26)


def cue_near_1():
    """B の 1 つ目「チッ」。"""
    m = Mix(0.05)
    m.add(0.0, click(0.010, 9010, 3200, 8200), 0.42)
    m.add(0.0, metal(note("D7"), 0.045, 0.010, seed=9011), 0.10)
    return fit(m.out(), 0.05)


def cue_near_2():
    """B の 2 つ目「キュイッ」。短く上がる。"""
    sec = 0.085
    f = sweep(note("A5"), note("A6"), sec, 1.6)
    x = sine(f) + 0.35 * sine(f * 2.0)
    m = Mix(0.10)
    m.add(0.0, saturate(x, 1.6) * decay(sec, 0.040, 0.004), 0.26)
    m.add(0.0, click(0.004, 9020, 3000, 8000), 0.12)
    return fit(m.out(), 0.10)


def cue_single():
    """C 先行音: 木を軽く打つような 1 音。"""
    m = Mix(0.09)
    m.add(0.0, sine(note("A5"), 0.08) * decay(0.08, 0.016), 0.40)
    m.add(0.0, sine(note("E7"), 0.05) * decay(0.05, 0.007), 0.16)
    m.add(0.0, click(0.005, 9030, 1800, 6000), 0.20)
    return fit(m.out(), 0.09)


def perfect(step: int):
    """連続 step 本目の PERFECT。鋭い金属の打音。2 本目は 4 度上がって厚くなり、3 本目は和音と低い衝撃が付く。"""
    notes = {1: ["D6"], 2: ["G6", "D7"], 3: ["A6", "D7", "F#7", "A7"]}[step]
    sec = {1: 0.26, 2: 0.38, 3: 0.75}[step]
    m = Mix(sec)
    m.add(0.0, click(0.006, 9040 + step, 2500, 11000), 0.30)
    for i, n in enumerate(notes):
        m.add(0.0, metal(note(n), sec * 0.95, sec * 0.22, seed=9050 + step * 10 + i), 0.34 / (1 + 0.45 * i), (-0.3, 0.3, 0.0, 0.0)[i] if step > 1 else 0.0)
        m.add(0.004, glass(note(n), sec * 0.9, sec * 0.16, seed=9080 + step * 10 + i), 0.16 / (1 + 0.4 * i))
    if step >= 2:
        m.add(0.0, thump(0.16, 320, 110, 0.040), 0.22 * (step - 1))
    if step == 3:
        ring = hp(metal(note("D5"), sec * 0.95, 0.24, seed=9120), 300)
        m.add(0.0, saturate(ring, 2.2), 0.22)
    return fit(m.out(), sec)


SOUNDS = {
    "cue_pulse": cue_pulse, "cue_near_1": cue_near_1, "cue_near_2": cue_near_2, "cue_single": cue_single,
    "perfect_1": lambda: perfect(1), "perfect_2": lambda: perfect(2), "perfect_3": lambda: perfect(3),
}
for name, fn in SOUNDS.items():
    x, _ = finish(fn(), {"id": name, "cat": "UI" if name.startswith("cue") else "Mechanical", "loop": False})
    if name.startswith("cue"):
        x = np.concatenate([np.zeros((round(PAD * 48000), x.shape[1])), x])
    write_wav(OUT / f"{name}.wav", x)
    env = np.abs(x).max(axis=1)
    print(name, f"{len(x) / 48000:.3f}s", f"peak {env.max():.2f}", f"rms {np.sqrt((x ** 2).mean()):.3f}", f"start {np.argmax(env > 0.1 * env.max()) / 48:.1f}ms")
