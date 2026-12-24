"""先バレ（回し始めに当たりを知らせる確定告知）の候補を合成して build/sakibare/ に書き出す。

    python3 tools/audio/sakibare.py     # 要 numpy scipy

ねらい: 短い・唐突・2.5〜4kHz へ抜ける・一音で当たりと分かる。すべて式からの合成で、既存機種の音の抽出・計測・再現はしていない。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sounds as S  # noqa: E402
from build_sfx import finish, write_wav  # noqa: E402
from dsp import (Mix, bp, click, decay, fit, fm, glass, glide, hardclip, hp, lay, metal, noise, note,  # noqa: E402
                 ramp, sine, sparkle, square, sub, sweep, thump, tvec, vibrato)

OUT = Path(__file__).resolve().parents[2] / "build/sakibare"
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
    """A 突き抜け: ポッ → 一瞬で 3.5kHz まで駆け上がり、震えながら抜けていく。"""
    m = Mix(1.35)
    m.add(0.0, pop(), 0.95)
    sec = 0.95
    fr = glide([(0, 480), (0.075, A7 * 1.06), (0.10, A7), (sec, A7 * 0.985)], sec)
    fr = vibrato(fr, 13.0, 0.35, start=0.16, ramp=0.10)
    slaps(m, 0.055, beam(fr, sec, 0.30) * 0.62)
    m.add(0.13, sparkle(0.7, 60, 5000, 10000, seed=9410, tau=0.04) * decay(0.7, 0.2)[:, None], 0.14)
    return fit(m.out(), 1.3)


def b_shatter():
    """B 砕けて響く: パキッとガラスが割れた瞬間、澄んだ 2 音がうなりながら残る。"""
    m = Mix(1.55)
    for i, at in enumerate((0.0, 0.012, 0.031)):
        m.add(at, bp(noise(0.03, 9420 + i), 2500, 11000) * decay(0.03, 0.005, 0.0003), 0.8, (-0.5, 0.5, 0.0)[i])
    m.add(0.0, hardclip(metal(2790, 0.25, 0.05, seed=9425), 2.5), 0.40)
    sec = 1.4
    for f, g, p in ((D7, .42, -.35), (D7 * 1.0035, .38, .35), (A7, .40, .3), (A7 * 1.0028, .36, -.3), (D7 * 2, .10, 0)):
        m.add(0.03, sine(np.full(len(tvec(sec)), f)) * decay(sec, 0.36, 0.0015), g, p)
    m.add(0.03, glass(D7, 1.0, 0.25, seed=9427), 0.35)
    m.add(0.04, sparkle(0.9, 90, 4500, 11000, seed=9428, tau=0.05) * decay(0.9, 0.25)[:, None], 0.25)
    return fit(m.out(), 1.45)


def c_triple():
    """C 跳ねて消える: ポッ・ポッと二度跳ね、三度目だけ高く跳ね上がってスパッと切れる。"""
    m = Mix(0.62)
    for i, (at, top, sec) in enumerate(((0.0, 1175, 0.055), (0.075, 1760, 0.055), (0.150, 4000, 0.30))):
        m.add(at, pop(800 + 200 * i, 260 + 60 * i), 0.8, (-0.35, 0.35, 0.0)[i])
        fr = glide([(0, 740), (0.05, 2950), (sec, top)], sec) if i == 2 else sweep(420 + 160 * i, top, sec, 0.8)
        env = np.clip((sec - tvec(sec)) / 0.006, 0, 1) * ramp(sec, 0.75, 1.0)
        m.add(at + 0.012, beam(fr, sec, 0.9, 0.5, 2.8, 0.12) * env, 0.60, (-0.35, 0.35, 0.0)[i])
    m.add(0.475, click(0.006, 9435, 3000, 12000), 0.5)
    return fit(m.out(), 0.55)


def d_overload():
    """D 過負荷: 重い一打と同時に、歪み切った高音が震えながら鳴り続ける。いちばん攻撃的。"""
    m = Mix(1.2)
    m.add(0.0, S._hot_kick(0.3, 240, 48, 0.09, 4.5), 0.85)
    m.add(0.0, sub(0.45, 41.0, 0.16, drop=2.0), 0.40)
    sec = 0.90
    fr = glide([(0, 700), (0.03, D7 * 1.3), (0.055, D7), (sec, D7)], sec)
    fr = vibrato(fr, 17.0, 0.9, start=0.12, ramp=0.05)
    x = S._lead(fr, sec, seed=9440, drive=6.0) + 0.5 * S._lead(fr * 1.5, sec, seed=9441, drive=5.0)
    gate = 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 34 * tvec(sec)))
    env = np.clip((sec - tvec(sec)) / 0.25, 0, 1)
    slaps(m, 0.02, x * np.where(tvec(sec) > 0.12, gate, 1.0) * env * 0.42, ((0.03, 0.25, -0.8), (0.06, 0.15, 0.8)))
    m.add(0.02, S._crash(0.8, 9443), 0.28)
    return fit(m.out(), 1.1)


CANDIDATES = {"a": a_pierce, "b": b_shatter, "c": c_triple, "d": d_overload}


def render(key: str) -> np.ndarray:
    x, _ = finish(CANDIDATES[key](), {"id": f"sakibare_{key}", "cat": "先告知", "loop": False, "hot": True})
    return x


if __name__ == "__main__":
    for key in CANDIDATES:
        x = render(key)
        write_wav(OUT / f"sakibare_{key}.wav", x)
        print(key, CANDIDATES[key].__doc__, f"{len(x) / 48000:.2f}s")
