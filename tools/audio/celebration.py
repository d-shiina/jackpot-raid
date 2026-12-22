"""大当たり・RUSH 突入・上位 RUSH の祝福演出の音素材（docs/CELEBRATION.md）。

    python3 tools/audio/celebration.py            # 全段階を合成
    python3 tools/audio/celebration.py top        # 1 段階だけ（score.json は全段階ぶん書き直す）

演出 1 本を「層（レイヤー）× 区間」に分けて書き出す。Godot 側（CelebrationVoices）が時刻どおりに継ぎ合わせて、
全層を同じ瞬間に鳴らす。層ごとに別のバスへ送るので、衝撃・低音・高音・残響を個別に調整できる。

  区間 build … 予感と蓄積（1.8 秒）。最後の 40ms は無音にして、静止の 160ms と合わせて 200ms の完全な無音を作る
       lock  … 無音の終わりの「カチッ」（40ms、metal 層だけ）
       burst … 解放（衝撃の瞬間が 0 秒）
       fest  … 多段階の祝福と余韻（解放の 0.4 秒後が 0 秒）

出力: assets/audio/celebration/<段階>_<区間>_<層>.wav（48kHz / 16bit）と score.json（時刻表。演出側もこれを読む）、
      docs/reports/CELEBRATION_AUDIO_REPORT.md、build/audio_preview/celebration_<段階>.wav（試聴用の通し）
既存の遊技機の音源・旋律は使っていない。すべてこのファイルと dsp.py / sounds.py の合成による。
"""
from __future__ import annotations

import json
import sys
import wave
from pathlib import Path

import numpy as np
from scipy.ndimage import maximum_filter1d, uniform_filter1d

sys.path.insert(0, str(Path(__file__).resolve().parent))
import dsp  # noqa: E402
import sounds as S  # noqa: E402
from build_sfx import db, max_rms, true_peak, write_wav  # noqa: E402
from dsp import (SR, Mix, additive, adsr, bell, bp, click, decay, fade, fm, glass, glide, hardclip, hp, lay, lp, metal,  # noqa: E402
                 n_of, noise, noise_burst, note, ramp, reverb, saturate, shepard, sine, sparkle, st, sub, supersaw, sweep,
                 sweep_lp_fast, thump, triangle, tvec, vibrato)

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/audio/celebration"
PREVIEW = ROOT / "build/audio_preview"
REPORT = ROOT / "docs/reports/CELEBRATION_AUDIO_REPORT.md"

# 層 → 送り先のバス・説明。並びはプレビュー画面の並び。
LAYERS = {
    "sub": ("CelLow", "サブベース（低音の振動・心音・重低音の衝撃）"),
    "impact": ("CelImpact", "衝撃（ズドォン。打撃の胴と文字の着地）"),
    "metal": ("CelImpact", "金属（小さな金属音・歯車・カチッ・破裂・鐘）"),
    "beam": ("CelHigh", "突き抜ける電子音（キュイイイ → キュキュキュイーン）"),
    "rise": ("CelHigh", "急上昇する祝福音（チャージ音・駆け上がり）"),
    "crystal": ("CelHigh", "クリスタルの共鳴（シャララララ）"),
    "synth": ("CelTone", "複数オクターブのシンセ・アルペジオ"),
    "choir": ("CelTone", "ブラスと合唱"),
    "reverb": ("CelReverb", "残響（ほかの層から作った響きだけ）"),
}
DRY = [k for k in LAYERS if k != "reverb"]
MONO = {"sub", "impact"}

HUSH = 0.04          # 蓄積の終わりを、静止の手前で切る長さ
LOCK = 0.04          # カチッの長さ（静止の最後に置く）
FEST_AT = 0.4        # fest 区間が始まる時刻（解放から）
FULL = [0.8, 1.0, 0.2, 0.4, 2.1, 1.5]     # 予感・蓄積・静止・解放・祝福・余韻


def n(name: str) -> float:
    return note(name)


class Stems:
    """層ごとの卓。send は残響へ送る量。"""

    def __init__(self, sec: float):
        self.sec = sec
        self.m = {k: Mix(sec) for k in DRY}
        self.wet = Mix(sec)

    def add(self, layer: str, at: float, x: np.ndarray, gain: float = 1.0, pos: float = 0.0, send: float = 0.25) -> None:
        self.m[layer].add(at, x, gain, pos)
        if send > 0:
            self.wet.add(at, x, gain * send, pos)

    def finish(self, decay_s: float, damp: float, wet_gain: float = 1.0, predelay: float = 0.018) -> dict[str, np.ndarray]:
        out = {k: m.out() for k, m in self.m.items()}
        dry = self.wet.out()
        w = reverb(dry, 1.0, decay_s, damp, seed=77, predelay=predelay)[: len(dry)] - dry
        out["reverb"] = hp(w, 160) * wet_gain
        return out


# ================================================================ 共通の部品（最上位では使わない）

def heart(gain=1.0):
    a = thump(0.16, 95, 44, 0.05, 0.02)
    b = thump(0.12, 80, 40, 0.035, 0.02) * 0.6
    m = np.zeros(n_of(0.24))
    m[: len(a)] += a
    m[n_of(0.085): n_of(0.085) + len(b)] += b
    return saturate(m, 2.0) * gain


def heart_times(start=0.12, first=0.42, ratio=0.80, end=1.72, floor=0.085) -> list[float]:
    """間隔が一定の比で縮んでいく心音の時刻。"""
    out, t, gap = [], start, first
    while t < end:
        out.append(t)
        t += gap
        gap = max(gap * ratio, floor)
    return out


def tinks(s: Stems, seed: int, freqs, count=7, gain=0.16):
    """左右から交互に聞こえる小さな金属音。"""
    r = np.random.default_rng(seed)
    for i in range(count):
        t = 0.06 + i * 0.105 + r.uniform(-0.015, 0.015)
        f = freqs[i % len(freqs)] * r.uniform(0.99, 1.01)
        side = -0.9 if i % 2 == 0 else 0.9
        s.add("metal", t, metal(f, 0.3, 0.07, seed=seed + i, bright=1.4), gain * (0.6 + 0.08 * i), side, 0.7)


def gears(s: Stems, seed: int, start=0.8, end=1.74, r0=9.0, r1=46.0, gain=0.30, tone=1.0):
    """歯車の回転音（噛み合いの打音が加速する）。"""
    t, k = start, 0
    while t < end:
        x = (t - start) / (end - start)
        c = lay(click(0.012, seed + k, 1800 * tone, 7500), (metal(780 * tone * (1 + 0.5 * x), 0.05, 0.012, seed=seed + k), 0.5))
        s.add("metal", t, c, gain * (0.35 + 0.65 * x), 0.35 * (-1) ** k, 0.15)
        t += 1.0 / (r0 * (r1 / r0) ** x)
        k += 1


def kyuiii(sec, f0, f1, seed=0, curve=1.5, wob=0.35):
    """キュイイイイ… と連続して上がる電子音。"""
    f = vibrato(sweep(f0, f1, sec, curve), 13.0, wob, start=sec * 0.25, ramp=sec * 0.5)
    x = S._lead(f, sec, seed=seed, crush=False, drive=2.2) * 0.55 + sine(f * 2) * 0.3 + sine(f) * 0.4
    return x * ramp(sec, 0.03, 1.0, 1.8)


def charge(sec, f0, f1, seed=0):
    """高音のチャージ音（ノイズの上昇＋細かく震える倍音）。"""
    nz = sweep_lp_fast(noise(sec, seed), f0, f1, 1.3)
    t = tvec(sec)
    trem = 0.6 + 0.4 * np.sin(2 * np.pi * np.cumsum(sweep(9, 38, sec)) / SR)
    tone = fm(sweep(f0 * 0.8, f1 * 0.45, sec, 1.4), 3.01, 0.9)
    return (hp(nz, 900) * 0.45 + tone * 0.35) * trem * ramp(sec, 0.02, 1.0, 2.0)


def zudon(sec=1.2, f_hi=170, f_lo=33, tau=0.26, drive=4.0, seed=0):
    """ズドォンの胴: 歪んだキック＋爆風。"""
    body = S._hot_kick(sec, f_hi, f_lo, tau, drive)
    blast = lp(noise(sec, seed, "pink"), 900) * decay(sec, tau * 0.8, 0.001)
    return lay(body, (blast, 1.0))


def crack(seed=0, f=1450.0, sec=0.5):
    """鋭い金属の破裂音。"""
    a = noise_burst(0.05, 2500, 14000, 0.008, seed)
    b = metal(f, sec, 0.10, ratios=[1, 1.41, 1.93, 2.57, 3.33, 4.21], amps=[1, .9, .8, .7, .5, .4], seed=seed, bright=2.0)
    return lay((hardclip(a, 2.0), 0.9), (hardclip(b * 0.5, 2.5), 0.6))


def kyukyu(chirps: int, step: float, lo: float, hi: float, hold: float, seed=0, vib=(9.0, 0.5), drive=3.0):
    """キュキュキュキュイーーーン（短いしゃくり上げの連打 → 突き抜けて鳴き続ける）。"""
    sec = chirps * step + hold
    out = np.zeros(n_of(sec) + 8)
    for i in range(chirps):
        top = lo * (hi / lo) ** ((i + 1) / (chirps + 1))
        ln = step * 0.86
        x = S._lead(sweep(top * 0.45, top, ln, 0.6), ln, seed=seed + i, drive=drive) * adsr(ln, 0.002, 0.02, 0.8, 0.012)
        i0 = n_of(i * step)
        out[i0: i0 + len(x)] += x * (0.75 + 0.25 * i / chirps)
    f = glide([(0, hi * 0.4), (0.07, hi * 1.02), (0.12, hi), (hold, hi)], hold)
    f = vibrato(f, vib[0], vib[1], start=0.16, ramp=0.12)
    x = S._lead(f, hold, seed=seed + 50, drive=drive) * 0.8 + sine(f) * 0.4
    x *= adsr(hold, 0.003, 0.12, 0.72, hold * 0.6)
    i0 = n_of(chirps * step)
    out[i0: i0 + len(x)] += x[: len(out) - i0]
    return out


def runup(freqs, step, ring=0.10, seed=0):
    """音程が駆け上がる祝福音（だんだん速く）。"""
    total = step * len(freqs) + 0.35
    out = np.zeros(n_of(total) + 8)
    t = 0.0
    for i, f in enumerate(freqs):
        last = i == len(freqs) - 1
        ln = 0.34 if last else 0.12
        x = fm(np.full(n_of(ln), f), 2.0, 1.4 * decay(ln, 0.05, 0)) * decay(ln, 0.16 if last else ring * 0.5, 0.001)
        x += 0.35 * S._lead(np.full(n_of(ln), f), ln, seed=seed + i, crush=False, drive=2.0) * decay(ln, ring * 0.5, 0.001)
        i0 = n_of(t)
        x = x[: len(out) - i0]
        out[i0: i0 + len(x)] += x * (0.6 + 0.4 * i / len(freqs))
        t += step * (1.0 - 0.45 * i / len(freqs))
    return out


def sharara(sec, notes_, seed=0, rate=34.0, tau=0.22, fall=True):
    """シャララララ（ガラスの粒が音階をなぞって流れ落ちる）。ステレオ。"""
    m = Mix(sec)
    r = np.random.default_rng(seed)
    t, k = 0.0, 0
    order = list(notes_)[::-1] if fall else list(notes_)
    while t < sec * 0.82:
        f = order[k % len(order)] * (1.0 if (k // len(order)) % 2 == 0 else 0.5)
        ln = tau * 4
        x = glass(f, ln, tau, seed=seed + k % 17)
        m.add(t, x, 0.5 * (1 - 0.75 * t / sec) * r.uniform(0.7, 1.0), np.sin(k * 0.7) * 0.85)
        t += (1.0 / rate) * (1 + 1.6 * t / sec) * r.uniform(0.85, 1.15)
        k += 1
    return m.out() + sparkle(sec, 60, 3500, 9500, seed=seed + 5, tau=0.05, env=ramp(sec, 1, 0.1)) * 0.22


def stack(chord, sec, octaves=(0.5, 1, 2, 4), seed=0, a=0.003, r=0.6, bright=9000):
    """複数オクターブのスーパーソウ。左右に開いたステレオ。"""
    m = Mix(sec)
    for i, f in enumerate(chord):
        for j, o in enumerate(octaves):
            if f * o > 5000:
                continue
            x = supersaw(np.full(n_of(sec), f * o), sec, 5, 0.22, seed=seed + 11 * i + j)
            m.add(0, x, 0.30 / (1 + 0.45 * j), (-0.8, 0.0, 0.8, -0.4, 0.4)[(i + j) % 5])
    return lp(m.out(), bright) * adsr(sec, a, 0.18, 0.62, r)[:, None]


def brass(freqs, sec, seed=0, a=0.025, r=0.18, bright=1.0):
    """重厚なブラス（ノコギリ波の束。息の立ち上がりで明るさが開く）。"""
    out = np.zeros(n_of(sec))
    for i, f in enumerate(freqs):
        fr = np.full(n_of(sec), f) * (1 - 0.018 * np.exp(-tvec(sec) / 0.02))
        x = supersaw(vibrato(fr, 5.2, 0.10, start=0.25, ramp=0.2), sec, 5, 0.09, seed=seed + 7 * i)
        lo = lp(x, min(f * 3.0, 3000))
        hi = lp(x, min(f * 9.0 * bright, 9000))
        env = np.clip(tvec(sec) / 0.05, 0, 1) * (0.55 + 0.45 * np.exp(-tvec(sec) / 0.35))
        out += lo * (1 - env) + hi * env
    return saturate(out / len(freqs) ** 0.6 * 0.8, 1.6) * adsr(sec, a, 0.12, 0.78, r)


def taiko(seed=0, f=70.0, sec=0.5, tau=0.14):
    x = thump(sec, f * 2.6, f, tau, 0.025)
    skin = bp(noise(sec, seed), 180, 1400) * decay(sec, 0.03, 0)
    return hardclip(lay(x, (skin, 0.5)), 2.4, 7000)


def low_tail(sec, f=36.7, seed=0, start=0.0):
    """余韻に残る低い振動。"""
    t = tvec(sec)
    x = sine(np.full(len(t), f)) + 0.5 * sine(np.full(len(t), f * 2)) * (0.6 + 0.4 * np.sin(2 * np.pi * 3.2 * t))
    env = np.clip((t - start) / 0.3, 0, 1) * np.clip((sec - t) / (sec * 0.55), 0, 1) ** 1.2
    return x * env


def lock_click(tier: str) -> np.ndarray:
    """カチッ（錠が外れる、ごく短い金属音）。"""
    f = {"bar": 1900, "seven": 3100, "rainbow": 3600, "rush": 2700, "upper": 2300}.get(tier, 2700)
    x = lay(click(0.006, 31, 2500, 12000), (metal(f, LOCK, 0.006, seed=int(f), bright=2.0), 0.7))
    y = np.zeros(n_of(LOCK))
    y[: len(x)] += x[: len(y)]
    k = n_of(0.013)
    y[k:] += 0.55 * x[: len(y) - k]
    return fade(y, 0.0, 0.004)


# ================================================================ 予感と蓄積

def build_common(seed, f_low=36.7, beam=(260, 3400), tink=(2093, 2637, 3136), hearts=None, gear=1.0, shep=0.22, beam_gain=0.34,
                 charge_gain=0.30, start_beam=0.55) -> Stems:
    sec = 1.8
    end = sec - HUSH
    s = Stems(sec)
    t = tvec(end)
    rum = sine(sweep(f_low, f_low * 1.7, end, 2.0)) * (0.7 + 0.3 * np.sin(2 * np.pi * np.cumsum(sweep(5, 24, end)) / SR))
    s.add("sub", 0, saturate(rum, 1.5) * np.clip(t / 0.35, 0, 1) * ramp(end, 0.25, 1.0, 1.3), 0.50, send=0)
    times = hearts or heart_times()
    for i, h in enumerate(times):
        s.add("sub", h, heart(), 0.55 + 0.45 * i / len(times), send=0.05)
    tinks(s, seed, tink)
    if gear > 0:
        gears(s, seed + 100, gain=0.30 * gear)
    bs = end - start_beam
    s.add("beam", start_beam, kyuiii(bs, *beam, seed=seed + 200), beam_gain, send=0.15)
    cs = end - 0.8
    s.add("rise", 0.8, charge(cs, 1200, 11000, seed + 300), charge_gain, send=0.2)
    s.add("crystal", 0.25, S.reverse_swell(end - 0.25, n("A6"), seed + 400, 9000), 0.30, send=0.0)
    s.add("synth", 0.45, shepard(end - 0.45, 110, 7, 1.6, 1.8, seed=seed) * ramp(end - 0.45, 0.05, 1.0, 1.6), shep, send=0.25)
    return s


# ================================================================ 段階ごとの設計

def chord(*names):
    return [n(x) for x in names]


def tier_normal():
    """通常当たり: 短い金属音＋小さな煌めき。"""
    s = Stems(0.75)
    s.add("impact", 0, thump(0.12, 190, 95, 0.03, 0.012), 0.5, send=0.1)
    s.add("metal", 0, metal(n("D6"), 0.45, 0.13, seed=5, bright=1.4), 0.42, -0.25, 0.4)
    s.add("metal", 0.055, metal(n("A6"), 0.5, 0.15, seed=6, bright=1.4), 0.42, 0.25, 0.4)
    s.add("crystal", 0.07, sparkle(0.5, 50, 3500, 8500, seed=8, tau=0.04, env=ramp(0.5, 1, 0)), 0.30, send=0.3)
    return dict(burst=s.finish(0.6, 8000))


def tier_bar():
    """BAR: 低音主体。大太鼓と低いブラス、低い鐘。高い電子音は使わない。"""
    b = build_common(1000, 32.7, (130, 900), (1175, 1480, 880), heart_times(0.1, 0.40, 0.84), 1.2, 0.10, 0.26, 0.12)
    s = Stems(1.6)
    s.add("sub", 0, sub(1.5, 34, 0.55, drop=2.4), 1.0, send=0)
    s.add("impact", 0, zudon(1.4, 140, 29, 0.36, 5.0, 1), 1.0, send=0.2)
    s.add("metal", 0, crack(1, 620, 0.8), 0.45, send=0.4)
    s.add("metal", 0.0, bell(n("D3"), 1.5, 1.3, seed=3), 0.55, send=0.4)
    s.add("choir", 0.02, brass(chord("D2", "A2", "D3", "F#3"), 1.4, 5, r=0.7), 0.75, send=0.3)
    s.add("synth", 0, stack(chord("D3", "A3"), 1.3, (0.5, 1), 9, r=0.8, bright=2600), 0.45, send=0.2)
    s.add("rise", 0.05, runup(chord("D4", "F#4", "A4", "D5", "F#5"), 0.055, 0.12, 4), 0.22, send=0.4)
    f = Stems(4.0)
    beat = 60 / 126
    prog = [(1, ("D2", "A2", "D3", "F#3")), (2.5, ("G2", "D3", "G3", "B3")), (4, ("D2", "A2", "D3", "A3", "D4"))]
    for i, (bt, ch) in enumerate(prog):
        at = bt * beat - FEST_AT
        g = (0.75, 0.85, 1.0)[i]
        s_len = (0.62, 0.62, 1.5)[i]
        f.add("impact", at, taiko(20 + i, 52, 0.9, 0.24), 0.95 * g, send=0.35)
        f.add("impact", at + beat * 0.75, taiko(30 + i, 78, 0.4, 0.09), 0.45 * g, send=0.3)
        f.add("impact", at + beat, taiko(40 + i, 66, 0.4, 0.09), 0.5 * g, send=0.3)
        f.add("sub", at, sub(0.9, 36.7, 0.35, drop=1.9), 0.75 * g, send=0)
        f.add("choir", at, brass(chord(*ch), s_len, 60 + i, r=0.35), 0.8 * g, send=0.35)
        f.add("metal", at, bell(n(ch[-1]), 1.8, 0.9, seed=70 + i), 0.40 * g, -0.3 + 0.3 * i, 0.5)
        f.add("synth", at, stack(chord(*ch[:3]), s_len, (0.5, 1, 2), 80 + i, r=0.4, bright=3200), 0.4 * g, send=0.2)
        f.add("crystal", at + 0.05, sparkle(0.7, 40, 2500, 6000, 90 + i, 0.06, env=ramp(0.7, 1, 0)), 0.16, send=0.4)
    f.add("sub", 1.7, low_tail(2.2, 36.7), 0.5, send=0)
    return dict(build=b.finish(1.0, 5000), burst=s.finish(1.8, 5000), fest=f.finish(2.0, 5000))


def tier_seven():
    """赤7: 高音の電子音と衝撃波。"""
    b = build_common(2000, 36.7, (320, 4200), (2349, 2960, 3520), beam_gain=0.42)
    s = Stems(1.6)
    s.add("sub", 0, sub(1.0, 38, 0.30, drop=2.6), 0.85, send=0)
    s.add("impact", 0, zudon(1.0, 190, 38, 0.20, 4.5, 2), 0.95, send=0.2)
    s.add("impact", 0.03, S.whoosh(0.9, 9000, 300, 3) * decay(0.9, 0.25), 0.55, send=0.3)       # 衝撃波の風
    s.add("metal", 0, crack(2, 1750, 0.5), 0.55, 0.1, 0.35)
    s.add("metal", 0, S._crash(1.3, 21), 0.40, send=0.2)
    s.add("beam", 0.05, kyukyu(4, 0.055, 1100, n("D7"), 1.05, 2100), 0.52, send=0.3)
    s.add("rise", 0.06, runup(chord("D5", "F#5", "A5", "D6", "F#6", "A6", "D7"), 0.042, 0.09, 22), 0.38, 0.3, 0.35)
    s.add("crystal", 0.10, sharara(1.4, chord("D6", "E6", "F#6", "A6", "B6", "D7"), 23), 0.42, send=0.4)
    s.add("synth", 0, stack(chord("D4", "A4", "F#5"), 1.2, (0.5, 1, 2, 4), 24), 0.55, send=0.25)
    f = Stems(4.0)
    fest_steps(f, 140, 2500, [(1, ("D4", "F#4", "A4")), (3, ("B3", "D4", "F#4")), (5, ("D4", "A4", "D5", "F#5"))],
               beam_line=[(1, "D7"), (1.5, "A6"), (2, "D7"), (2.5, "E7"), (3, "F#7"), (4, "E7"), (4.5, "F#7"), (5, "A7")], choir=0.0, brass_g=0.42)
    return dict(build=b.finish(0.8, 8000), burst=s.finish(1.2, 9000), fest=f.finish(1.6, 9000))


def fest_steps(f: Stems, bpm, seed, hits, beam_line=(), choir=0.6, brass_g=0.6, arp_oct=2.0, vowel="a", bells=True, end_low=True):
    """拍に乗った多段階の祝福。hits = [(解放からの拍, 和音)]。段が進むほど大きく・高くなり、最後の段で鳴り響く。"""
    beat = 60 / bpm
    total = f.sec
    for i, (bt, names) in enumerate(hits):
        ch = chord(*names)
        at = bt * beat - FEST_AT
        nxt = hits[i + 1][0] * beat - FEST_AT if i + 1 < len(hits) else total - 1.0
        last = i == len(hits) - 1
        ln = max(0.25, nxt - at) if not last else 1.7
        g = 0.70 + 0.30 * (i + 1) / len(hits)
        f.add("impact", at, zudon(0.7, 165, 42, 0.13 if not last else 0.24, 3.6, seed + i), 0.80 * g, send=0.2)
        f.add("sub", at, sub(0.8, n("D2") / 2 if last else 41, 0.26, drop=2.0), 0.70 * g, send=0)
        f.add("metal", at, S._crash(1.2 if last else 0.6, seed + 20 + i), 0.30 * g, 0.2 * (-1) ** i, 0.25)
        f.add("synth", at, stack(ch, ln, (1, 2, 4), seed + 40 + i, r=min(0.9, ln * 0.55)), 0.42 * g, send=0.3)
        if brass_g:
            f.add("choir", at, brass([x / 2 for x in ch] + [ch[0]], ln, seed + 60 + i, r=min(0.5, ln * 0.5)), brass_g * g, send=0.35)
        if choir:
            f.add("choir", at, S.choir([x * 2 for x in ch], ln + 0.25, vowel, a=0.03, r=min(0.9, ln * 0.6), seed=seed + 80 + i), choir * 6.0 * g, send=0.6)
        # 上昇するアルペジオ（16 分。段ごとに 1 回ずつ高いところまで）
        scale = [x * o for o in (1, 2, 4) for x in ch]
        step = beat / 4
        k, t = 0, at
        while t < (nxt if not last else at + beat * 1.6) - 0.01:
            fr = scale[k % len(scale)] * arp_oct * (1.0 if k < len(scale) else 1.0)
            while fr > 5200:
                fr /= 2
            x = fm(np.full(n_of(0.16), fr), 2.0, 1.6 * decay(0.16, 0.04, 0)) * decay(0.16, 0.05, 0.001)
            f.add("synth", t, x, 0.26 * g, 0.7 * np.sin(k * 1.1), 0.35)
            if bells and k % 2 == 0:
                f.add("metal", t, bell(fr / 2 if fr > 1500 else fr, 0.9, 0.35, seed=seed + k), 0.20 * g, -0.6 * np.sin(k * 0.9), 0.45)
            t += step
            k += 1
        f.add("rise", max(0.0, at - 0.16), runup(sorted(set(scale))[-6:], 0.032, 0.08, seed + 100 + i), 0.26 * g, 0.4 * (-1) ** i, 0.35)
        f.add("crystal", at + 0.04, sharara(1.8 if last else 0.8, [x * 4 for x in ch if x * 4 < 4300] or [2349.0], seed + 120 + i), 0.32 * g, send=0.45)
    for i, (bt, nm) in enumerate(beam_line):
        nxt = beam_line[i + 1][0] if i + 1 < len(beam_line) else bt + 2.2
        ln = (nxt - bt) * beat * 0.92
        fr = glide([(0, n(nm) * 0.7), (0.03, n(nm)), (ln, n(nm))], ln)
        fr = vibrato(fr, 8.5, 0.35, start=0.12, ramp=0.1)
        x = S._lead(fr, ln, seed=seed + 200 + i) * adsr(ln, 0.002, 0.05, 0.7, ln * 0.5)
        f.add("beam", bt * beat - FEST_AT, x, 0.26, 0.15 * (-1) ** i, 0.3)
    if end_low:
        f.add("sub", total - 2.3, low_tail(2.3, 36.7), 0.48, send=0)


def tier_rainbow():
    """虹7: 転調しながら 3 回解放する。合唱つき。"""
    b = build_common(3000, 36.7, (280, 4600), (2637, 3322, 3951, 2093), beam_gain=0.36, shep=0.30)
    b.add("choir", 0.7, S.choir(chord("D5", "A5"), 1.06, "o", a=0.7, r=0.02, seed=31) * ramp(1.06, 0.1, 1, 1.5), 2.6, send=0.2)
    s = Stems(1.6)
    s.add("sub", 0, sub(1.2, 36.7, 0.36, drop=2.5), 0.9, send=0)
    s.add("impact", 0, zudon(1.1, 180, 36, 0.24, 4.2, 3), 0.95, send=0.25)
    s.add("metal", 0, crack(3, 1500, 0.6), 0.5, send=0.35)
    s.add("metal", 0, S._crash(1.5, 32), 0.36, send=0.25)
    s.add("beam", 0.05, kyukyu(5, 0.048, 1000, n("A6"), 0.95, 3100, (7.0, 0.7)), 0.38, send=0.35)
    s.add("rise", 0.05, runup(chord("D5", "E5", "F#5", "A5", "B5", "D6", "E6", "F#6", "A6", "B6", "D7"), 0.034, 0.10, 33), 0.42, -0.2, 0.4)
    s.add("crystal", 0.08, sharara(1.5, chord("D6", "F#6", "A6", "C#7", "E7"), 34, 44), 0.55, send=0.5)
    s.add("synth", 0, stack(chord("D4", "F#4", "A4", "E5"), 1.25, (0.5, 1, 2, 4), 35), 0.5, send=0.3)
    s.add("choir", 0, S.choir(chord("D4", "A4", "D5", "F#5", "A5"), 1.4, "a", a=0.02, r=0.8, seed=36), 5.0, send=0.6)
    f = Stems(4.0)
    # D → F → G → A → D と、段ごとに明るい側へ転調する
    fest_steps(f, 140, 3500, [(1, ("D4", "F#4", "A4")), (2, ("F4", "A4", "C5")), (3, ("G4", "B4", "D5")), (4, ("A4", "C#5", "E5")),
                              (5, ("D4", "A4", "D5", "F#5", "A5"))], choir=0.85, brass_g=0.4,
               beam_line=[(1, "A6"), (2, "C7"), (3, "D7"), (4, "E7"), (5, "F#7")])
    return dict(build=b.finish(1.2, 8000), burst=s.finish(1.8, 9000), fest=f.finish(2.2, 9000))


def tier_rush():
    """RUSH 突入: 専用ファンファーレ（140BPM。そのまま RUSH の BGM へつながる）。"""
    b = build_common(4000, 36.7, (220, 3700), (1760, 2217, 2637), beam_gain=0.34, gear=1.3)
    b.add("impact", 0.8, S.roll(0.96, 8, 40, seed=41), 0.30, send=0.1)       # 加速する太鼓
    s = Stems(1.6)
    s.add("sub", 0, sub(1.1, 36.7, 0.34, drop=2.4), 0.9, send=0)
    s.add("impact", 0, zudon(1.1, 175, 35, 0.24, 4.6, 4), 1.0, send=0.2)
    s.add("metal", 0, crack(4, 1320, 0.5), 0.5, send=0.35)
    s.add("metal", 0, S._crash(1.4, 42), 0.42, send=0.2)
    s.add("beam", 0.05, kyukyu(4, 0.05, 900, n("F#6") * 1.0, 0.6, 4100), 0.38, send=0.3)
    s.add("rise", 0.05, runup(chord("A4", "D5", "F#5", "A5", "D6", "F#6", "A6"), 0.045, 0.1, 43), 0.36, send=0.35)
    s.add("crystal", 0.1, sharara(1.2, chord("D6", "F#6", "A6", "D7"), 44), 0.36, send=0.4)
    s.add("synth", 0, stack(chord("D4", "A4", "D5"), 1.1, (0.5, 1, 2), 45), 0.5, send=0.25)
    s.add("choir", 0, brass(chord("D3", "A3", "D4", "F#4", "A4"), 0.42, 46, r=0.12), 0.7, send=0.3)
    f = Stems(4.0)
    beat = 60 / 140
    # ファンファーレの旋律（拍, 音, 長さ）。3 連の呼びかけ → 5 度の跳躍 → 頂点で伸ばす
    mel = [(1, "D5", .5), (1.5, "D5", .25), (1.75, "D5", .25), (2, "A5", 1.0), (3, "B5", .5), (3.5, "A5", .25), (3.75, "B5", .25), (4, "D6", .5),
           (4.5, "E6", .5), (5, "F#6", 2.4)]
    for i, (bt, nm, ln) in enumerate(mel):
        L = ln * beat * 0.95
        g = 0.62 + 0.04 * i
        fr = n(nm)
        f.add("choir", bt * beat - FEST_AT, brass([fr / 2, fr, fr * (0.75 if nm in ("D5", "A5", "D6") else 0.8)], L, 4600 + i, a=0.008, r=min(0.4, L * 0.35), bright=1.5), g, 0.0, 0.35)
        f.add("beam", bt * beat - FEST_AT, S._lead(np.full(n_of(L), fr * 2), L, seed=4700 + i) * adsr(L, 0.002, 0.04, 0.6, L * 0.4), 0.13, 0.3, 0.3)
    fest_steps(f, 140, 4500, [(1, ("D4", "F#4", "A4")), (2, ("D4", "A4", "D5")), (4, ("G4", "B4", "D5")), (5, ("D4", "A4", "D5", "F#5"))],
               choir=0.28, brass_g=0.30)
    for k in range(8):                                                        # 裏で走る 8 分のキック（BGM の四つ打ちの予告）
        f.add("impact", (1 + k * 0.5) * beat - FEST_AT, S._hot_kick(0.14, 170, 55, 0.04, 2.6), 0.28, send=0.05)
    return dict(build=b.finish(0.8, 8000), burst=s.finish(1.2, 9000), fest=f.finish(1.5, 9000))


def organ(freqs, sec, seed=0, a=0.02, r=0.5):
    """パイプオルガン風（整数倍音の重なり）。"""
    out = np.zeros(n_of(sec))
    for i, f in enumerate(freqs):
        out += additive(f, [(0.5, .5), (1, 1), (2, .7), (3, .35), (4, .45), (6, .2), (8, .22)], sec, seed + i)
    return out / len(freqs) ** 0.7 * 0.35 * adsr(sec, a, 0.1, 0.9, r)


def shatter(sec=1.4, seed=0, count=90):
    """空間が割れて破片が散る音。"""
    m = Mix(sec)
    r = np.random.default_rng(seed)
    m.add(0, noise_burst(0.25, 1800, 15000, 0.05, seed), 0.8)
    for i in range(count):
        t = min(sec - 0.1, r.exponential(0.22))
        f = np.exp(r.uniform(np.log(1600), np.log(8500)))
        m.add(t, glass(f, 0.35, r.uniform(0.02, 0.09), seed=seed + i), 0.42 * np.exp(-t / 0.5) * r.uniform(0.4, 1), r.uniform(-1, 1))
    return m.out()


def tier_upper():
    """上位 RUSH（HEAVEN'S GATE）: 時計が止まり、空間が割れ、門が開く。"""
    b = build_common(5000, 32.7, (200, 2800), (2794, 3520, 4186), beam_gain=0.22, gear=0.5, shep=0.28, charge_gain=0.24)
    t, gap, k = 0.1, 0.085, 0                                                # 間隔が伸びて止まる時計
    while t < 1.75:
        b.add("metal", t, lay(click(0.008, 51 + k, 2500, 9000), (metal(2100 if k % 2 else 1650, 0.08, 0.014, seed=52), 0.7)), 0.55, 0.25 * (-1) ** k, 0.3)
        t += gap
        gap *= 1.23
        k += 1
    s = Stems(1.6)
    s.add("sub", 0, sub(1.5, 32.7, 0.5, drop=2.8), 1.0, send=0)
    s.add("impact", 0, zudon(1.4, 160, 30, 0.34, 5.2, 5), 1.0, send=0.3)
    s.add("crystal", 0, shatter(1.5, 53), 0.75, send=0.45)
    s.add("metal", 0, crack(5, 980, 0.9), 0.55, send=0.4)
    s.add("beam", 0.06, kyukyu(3, 0.075, 700, n("D7"), 1.0, 5100, (5.5, 0.9)), 0.34, send=0.45)
    s.add("rise", 0.05, runup([n("D4") * 2 ** (k / 6) for k in range(17)], 0.026, 0.08, 54), 0.34, send=0.45)
    s.add("synth", 0, stack(chord("D3", "A3", "E4", "F#4"), 1.4, (0.5, 1, 2, 4), 55, r=0.8), 0.55, send=0.3)
    s.add("choir", 0, organ(chord("D3", "A3", "D4", "F#4", "A4"), 1.4, 56, r=0.7), 0.9, send=0.5)
    f = Stems(4.0)
    beat = 60 / 140
    # 門が開く重いきしみ
    door = sweep_lp_fast(noise(1.7, 57, "brown"), 120, 900, 1.2) * (0.6 + 0.4 * np.sin(2 * np.pi * np.cumsum(sweep(14, 5, 1.7)) / SR)) * adsr(1.7, 0.3, 0.2, 0.9, 0.5)
    f.add("impact", 0.0, door, 0.9, send=0.3)
    for i, (bt, ch, ln) in enumerate([(1, ("D3", "A3", "D4", "F#4", "A4"), 2), (3, ("B2", "F#3", "D4", "F#4", "B4"), 1), (4, ("G2", "D3", "D4", "G4", "B4"), 1),
                                      (5, ("D3", "A3", "D4", "A4", "D5", "F#5"), 3.6)]):
        f.add("choir", bt * beat - FEST_AT, organ(chord(*ch), ln * beat, 5600 + 9 * i, r=min(0.9, ln * beat * 0.5)), 0.75 + 0.08 * i, send=0.6)
    fest_steps(f, 140, 5500, [(1, ("D4", "F#4", "A4", "E5")), (3, ("B3", "F#4", "B4", "D5")), (5, ("D4", "A4", "D5", "F#5", "A5"))],
               choir=1.0, brass_g=0.35, beam_line=[(1, "F#6"), (3, "B6"), (5, "D7")])
    return dict(build=b.finish(1.6, 7000), burst=s.finish(2.4, 8000), fest=f.finish(2.8, 8000))


# ================================================================ 最上位（GOD'S DOMAIN）。上の部品は使わず、専用の作り方だけで組む

def g_gong(f, sec, tau, seed=0):
    """神域の大銅鑼（近い固有振動がうなり、打ったあとで高い成分がふくらむ）。"""
    r = np.random.default_rng(seed)
    t = tvec(sec)
    out = np.zeros_like(t)
    for k in range(26):
        fr = f * (1 + 0.37 * k + 0.05 * r.standard_normal())
        swell = 1 - np.exp(-t / (0.01 + 0.012 * k))
        out += np.sin(2 * np.pi * fr * t + r.random() * 6.28) * np.exp(-t / (tau / (1 + 0.07 * k))) * swell / (1 + 0.16 * k)
    return np.tanh(out * 0.35)


def g_voices(freqs, sec, seed=0, open_from=0.0, a=0.05, r=0.8):
    """巨大な合唱（声ごとに揺れの違う 8 人 × 声部。口が「オ」から「ア」へ開く）。ステレオ。"""
    m = Mix(sec)
    r_ = np.random.default_rng(seed)
    x01 = np.clip(tvec(sec) / max(sec * 0.5, 0.1) + open_from, 0, 1)
    for i, f in enumerate(freqs):
        for v in range(6):
            fr = vibrato(np.full(n_of(sec), f * 2 ** (r_.normal(0, 0.07) / 12)), r_.uniform(4.4, 6.2), r_.uniform(0.12, 0.3), start=0.1, ramp=0.3)
            src = dsp.saw(fr, seed=seed + 31 * i + v) + 0.05 * noise(sec, seed + 97 * i + v)
            o = dsp.resonator(src, 430, 5) + 0.5 * dsp.resonator(src, 820, 6) + 0.12 * dsp.resonator(src, 2700, 8)
            ah = dsp.resonator(src, 760, 5) + 0.7 * dsp.resonator(src, 1180, 6) + 0.3 * dsp.resonator(src, 2900, 8)
            m.add(0, o * (1 - x01) + ah * x01, 0.16, r_.uniform(-1, 1))
    return m.out() * adsr(sec, a, 0.2, 0.9, r)[:, None] / len(freqs) ** 0.5


def g_harp(freqs, step, tau=0.5, seed=0):
    """弦をはじくグリッサンド（カープラス・ストロング）。ステレオ。"""
    m = Mix(step * len(freqs) + tau * 2.5)
    for i, f in enumerate(freqs):
        ln = tau * 2.2
        period = max(2, int(round(SR / f)))
        exc = np.zeros(n_of(ln))
        exc[:period] = np.random.default_rng(seed + i).uniform(-1, 1, period)
        a = np.zeros(period + 2)
        g = 0.5 * 10 ** (-3.0 / (f * tau * 1.6))
        a[0], a[period], a[period + 1] = 1.0, -g, -g
        x = dsp.signal.lfilter([1.0], a, exc)
        m.add(i * step, x * np.clip((ln - tvec(ln)) / 0.05, 0, 1), 0.5, -0.9 + 1.8 * i / max(1, len(freqs) - 1))
    return m.out()


def g_light(sec, f, seed=0):
    """光そのものの音: 自然倍音列が下から順に点いていく澄んだ持続音。ステレオ。"""
    m = Mix(sec)
    t = tvec(sec)
    for k in range(1, 21):
        if f * k > 9000:
            break
        on = np.clip((t - 0.018 * k) / 0.05, 0, 1)
        x = np.sin(2 * np.pi * f * k * t) * on * (0.75 + 0.25 * np.sin(2 * np.pi * (0.8 + 0.31 * k) * t))
        m.add(0, x * np.exp(-t / (sec * 0.75)), 0.42 / k ** 0.62, 0.9 * np.sin(k * 2.4))
    return m.out() * adsr(sec, 0.004, 0.2, 0.9, sec * 0.45)[:, None]


def g_quake(sec, seed=0, tau=0.7):
    """天地の割れる音（重い低音の落下＋岩の崩れ）。"""
    t = tvec(sec)
    f = 27.5 + 120 * np.exp(-t / 0.05) + 18 * np.exp(-t / 0.4)
    body = np.tanh(3.2 * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau))
    rock = lp(noise(sec, seed, "brown"), 420) * np.exp(-t / (tau * 0.9)) * (0.6 + 0.4 * np.abs(np.sin(2 * np.pi * 11 * t + 3 * np.sin(5 * t))))
    snap = hp(noise(sec, seed + 1), 1500) * np.exp(-t / 0.012)
    return body * 0.9 + rock * 1.4 + snap * 0.5


def g_ascend(sec, f0, octv, seed=0):
    """魂が引き上げられるような、滑らかで速い上昇（声と電子音の中間）。"""
    f = sweep(f0, f0 * 2 ** octv, sec, 0.7)
    x = fm(f, 1.0, 1.8 * ramp(sec, 1, 0.2)) + 0.6 * fm(f * 1.5, 0.5, 1.2) + 0.3 * triangle(f * 2.0)
    return x * adsr(sec, 0.01, 0.1, 0.8, sec * 0.5) * 0.5


def tier_top():
    """最上位（GOD'S DOMAIN）: 世界が書き換わる神降臨。D リディア、148BPM。専用素材のみ。"""
    end = 1.8 - HUSH
    b = Stems(1.8)
    t = tvec(end)
    # 上がる音と下がる音が同時に進み、天地が離れていく
    b.add("sub", 0, np.tanh(2 * np.sin(2 * np.pi * np.cumsum(sweep(55, 29, end, 1.5)) / SR)) * np.clip(t / 0.5, 0, 1) * ramp(end, 0.3, 1, 1.2), 0.55, send=0)
    for i, h in enumerate(heart_times(0.08, 0.44, 0.80, 1.70, 0.09)):
        x = np.sin(2 * np.pi * np.cumsum(38 + 60 * np.exp(-tvec(0.3) / 0.018)) / SR) * np.exp(-tvec(0.3) / 0.075)
        b.add("sub", h, np.tanh(2.6 * x), 0.7 + 0.05 * i, send=0.1)
    b.add("impact", 0.3, lp(noise(end - 0.3, 61, "brown"), 300) * ramp(end - 0.3, 0.02, 1, 2.2), 0.8, send=0.1)
    r = np.random.default_rng(62)
    for i in range(9):                                                        # 遠くの神殿の小鐘（左右）
        f = [1174.7, 1661.2, 2093.0, 2489.0][i % 4]
        x = additive(f, [(1, 1), (2.76, .5), (5.4, .22)], 0.6, 63 + i) * decay(0.6, 0.16, 0.001)
        b.add("metal", 0.05 + 0.085 * i, x, 0.16 + 0.012 * i, -0.95 if i % 2 == 0 else 0.95, 0.9)
    tt, k = 0.8, 0                                                            # 巨大な天球の歯車
    while tt < 1.73:
        x01 = (tt - 0.8) / 0.93
        x = additive(210 * (1 + x01), [(1, 1), (2.3, .7), (3.9, .5), (6.1, .3)], 0.07, 90 + k) * decay(0.07, 0.016, 0.0005)
        b.add("metal", tt, x, 0.35 + 0.35 * x01, 0.6 * (-1) ** k, 0.2)
        tt += 1 / (7 * 7 ** x01)
        k += 1
    b.add("beam", 0.5, fm(sweep(180, 2960, end - 0.5, 1.7), 1.007, 0.8) * ramp(end - 0.5, 0.02, 1, 2.0), 0.30, send=0.3)
    b.add("beam", 0.5, fm(sweep(5920, 2960, end - 0.5, 1.7), 1.003, 0.4) * ramp(end - 0.5, 0.01, 0.6, 2.0), 0.16, send=0.3)
    b.add("rise", 0.8, hp(sweep_lp_fast(noise(end - 0.8, 64), 700, 14000, 1.0), 1500) * ramp(end - 0.8, 0.0, 1, 2.4), 0.36, send=0.2)
    b.add("crystal", 0.8, dsp.reverse(g_light(end - 0.8, 587.3, 65)), 0.55, send=0.2)
    b.add("choir", 0.35, g_voices(chord("D3", "A3", "D4"), end - 0.35, 66, a=0.9, r=0.01) * ramp(end - 0.35, 0.05, 1, 1.4)[:, None], 1.1, send=0.3)
    b.add("synth", 0.6, additive(sweep(73.4, 146.8, end - 0.6, 2.0), [(k, 1 / k) for k in range(1, 14)], seed=67) * ramp(end - 0.6, 0.02, 1, 2), 0.22, send=0.2)

    s = Stems(2.0)
    s.add("sub", 0, np.tanh(2.2 * np.sin(2 * np.pi * np.cumsum(29 + 90 * np.exp(-tvec(1.9) / 0.09)) / SR)) * np.exp(-tvec(1.9) / 0.75), 1.0, send=0)
    s.add("impact", 0, g_quake(1.8, 68), 1.0, send=0.35)
    s.add("metal", 0, g_gong(98, 2.0, 1.6, 69), 0.85, send=0.5)
    s.add("metal", 0, g_gong(620, 1.2, 0.35, 70), 0.55, 0.3, 0.4)
    # 神の声: 4 度ずつ跳ね上がって突き抜ける、二重の電子音
    for i in range(5):
        f0 = 880 * 2 ** (i * 5 / 12)
        s.add("beam", 0.04 + i * 0.052, g_ascend(0.05, f0 * 0.6, 0.75), 0.42 + 0.04 * i, 0.5 * (-1) ** i, 0.4)
    hold = 1.5
    fr = vibrato(glide([(0, 1200), (0.08, 3000), (0.16, n("F#7")), (hold, n("F#7"))], hold), 6.2, 0.45, start=0.3, ramp=0.3)
    s.add("beam", 0.30, (fm(fr, 1.5, 1.6 * ramp(hold, 1, 0.3)) * 0.6 + fm(fr / 2, 2.002, 1.2) * 0.6) * adsr(hold, 0.004, 0.2, 0.6, 1.0), 0.42, send=0.5)
    s.add("rise", 0.03, g_ascend(0.55, 146.8, 4.5), 0.55, -0.3, 0.4)
    s.add("rise", 0.10, g_ascend(0.60, 220.0, 4.2), 0.42, 0.4, 0.4)
    s.add("crystal", 0.02, g_light(1.9, 293.7, 71), 0.75, send=0.5)
    s.add("crystal", 0.12, g_harp([n("D4") * 2 ** (k / 12) for k in (0, 2, 4, 6, 7, 9, 11, 12, 14, 16, 18, 19, 21, 23, 24, 26, 28, 30, 31, 33, 35, 36)], 0.026, 0.5, 72), 0.55, send=0.5)
    s.add("synth", 0, additive(n("D2"), [(k, 1 / k ** 0.7) for k in range(1, 40)], 1.8, 73) * adsr(1.8, 0.002, 0.4, 0.5, 1.1), 0.34, send=0.3)
    s.add("choir", 0, g_voices(chord("D3", "A3", "D4", "F#4", "A4", "E5"), 1.9, 74, 0.6, 0.015, 1.1), 1.5, send=0.7)

    f = Stems(4.2)
    beat = 60 / 148
    prog = [(1, ("D3", "A3", "D4", "F#4"), 2), (3, ("E3", "B3", "E4", "G#4"), 1), (4, ("F#3", "C#4", "F#4", "A4"), 1), (5, ("G#3", "B3", "E4", "B4"), 1),
            (6, ("D3", "A3", "D4", "A4", "D5", "F#5"), 4)]
    for i, (bt, ch, ln) in enumerate(prog):
        at = bt * beat - FEST_AT
        fs = chord(*ch)
        last = i == len(prog) - 1
        g = 0.7 + 0.075 * i
        L = ln * beat + (0.15 if not last else 0.3)
        f.add("impact", at, g_quake(1.4 if last else 0.6, 610 + i, 0.5 if last else 0.16), 0.85 * g, send=0.3)
        f.add("sub", at, np.tanh(2 * np.sin(2 * np.pi * np.cumsum(36.7 + 50 * np.exp(-tvec(0.9) / 0.05)) / SR)) * np.exp(-tvec(0.9) / 0.32), 0.75 * g, send=0)
        f.add("metal", at, g_gong(fs[0], 2.6 if last else 1.0, 1.5 if last else 0.5, 620 + i), 0.55 * g, 0.3 * (-1) ** i, 0.5)
        f.add("choir", at, g_voices(fs + [fs[-1] * 1.5, fs[-1] * 2], L, 630 + i, 0.5, 0.03, min(1.4, L * 0.6)), 1.45 * g, send=0.8)
        # 低い角笛（ブラス）
        horn = fm(np.full(n_of(L), fs[0]), 1.0, 2.6 * adsr(L, 0.09, 0.3, 0.6, L * 0.4)) + fm(np.full(n_of(L), fs[1]), 1.0, 2.2 * adsr(L, 0.09, 0.3, 0.6, L * 0.4))
        f.add("choir", at, np.tanh(horn * 0.9) * adsr(L, 0.03, 0.2, 0.8, L * 0.4), 0.34 * g, send=0.4)
        f.add("crystal", at + 0.02, g_light(2.2 if last else 0.8, fs[2], 640 + i), 0.42 * g, send=0.5)
        run = [x * o for o in (1, 2, 4) for x in fs if x * o < 4500]
        f.add("synth", at, g_harp(sorted(run), min(0.045, L * 0.8 / len(run)), 0.4, 650 + i), 0.52 * g, send=0.5)
        f.add("synth", at, additive(fs[0] / 2, [(k, 1 / k ** 0.8) for k in range(1, 30)], L, 660 + i) * adsr(L, 0.004, 0.2, 0.6, L * 0.5), 0.20 * g, send=0.3)
        f.add("rise", max(0, at - 0.12), g_ascend(0.32, fs[2], 2.5), 0.34 * g, 0.5 * (-1) ** i, 0.5)
        hi = vibrato(np.full(n_of(L), min(fs[-1] * 4, 2960)), 6.0, 0.35, start=0.15, ramp=0.2)
        f.add("beam", at, (fm(hi, 1.5, 1.0) * 0.6 + sine(hi) * 0.4) * adsr(L, 0.006, 0.1, 0.65, L * 0.6), 0.20 * g, send=0.5)
    f.add("sub", 2.0, np.sin(2 * np.pi * 29.4 * tvec(2.2)) * (0.75 + 0.25 * np.sin(2 * np.pi * 2.1 * tvec(2.2))) * np.clip(tvec(2.2) / 0.4, 0, 1) * np.clip((2.2 - tvec(2.2)) / 1.4, 0, 1), 0.6, send=0)
    return dict(build=b.finish(2.4, 6500), burst=s.finish(3.2, 7500, 1.1, 0.03), fest=f.finish(3.6, 7500, 1.1, 0.03))


def top_lock() -> np.ndarray:
    """最上位のカチッ（巨大な錠の、低く硬い一打）。"""
    x = additive(1240, [(1, 1), (1.62, .8), (2.41, .6), (4.7, .5)], LOCK, 68) * decay(LOCK, 0.007, 0.0002)
    return fade(x + hp(noise(LOCK, 69), 3000) * decay(LOCK, 0.002, 0) * 0.6, 0.0, 0.004)


# 段階の一覧。hits は文字が着地する拍（解放からの拍数）。bgm_beat は BGM が入る拍。loud は最大 300ms の RMS の目標。
TIERS = {
    "normal": dict(fn=tier_normal, label="通常当たり", bpm=140, phases=[0, 0, 0, 0.15, 0.25, 0.35], hits=[], bgm_beat=None, loud=-17.0),
    "bar": dict(fn=tier_bar, label="BAR", bpm=126, phases=[0.8, 1.0, 0.2, 0.4, 2.1, 1.5], hits=[1, 2.5, 4], bgm_beat=None, loud=-10.5),
    "seven": dict(fn=tier_seven, label="赤7", bpm=140, phases=FULL, hits=[1, 3, 5], bgm_beat=None, loud=-10.0),
    "rainbow": dict(fn=tier_rainbow, label="虹7", bpm=140, phases=FULL, hits=[1, 2, 3, 4, 5], bgm_beat=None, loud=-9.7),
    "rush": dict(fn=tier_rush, label="RUSH 突入", bpm=140, phases=FULL, hits=[1, 2, 4, 5], bgm_beat=7, loud=-9.5),
    "upper": dict(fn=tier_upper, label="上位 RUSH", bpm=140, phases=FULL, hits=[1, 3, 5], bgm_beat=7, loud=-9.2),
    "top": dict(fn=tier_top, label="最上位 RUSH", bpm=148, phases=FULL, hits=[1, 3, 4, 5, 6], bgm_beat=8, loud=-8.8),
}
BUILD_LOUD = -17.0       # 蓄積の最後の音量（解放との落差を作る）
CEIL = 10 ** (-1.2 / 20)


# 層の釣り合い（区間ごとの倍率）。耳は 2〜4kHz に敏感で低音に鈍いので、A 特性で見て「上昇音と突き抜ける音が主役、
# 低音は体に来る土台」になるように決めた。段階ごとの性格は TIER_GAIN で足す。
PART_GAIN = {
    "build": {"sub": 0.62, "metal": 1.1, "beam": 2.2, "rise": 1.9, "crystal": 1.5, "synth": 1.4, "choir": 1.2, "reverb": 2.6},
    "burst": {"sub": 0.9, "impact": 0.80, "metal": 1.35, "beam": 1.9, "rise": 1.35, "crystal": 1.35, "synth": 1.35, "choir": 1.0, "reverb": 2.2},
    "fest": {"sub": 0.85, "impact": 0.75, "metal": 1.35, "beam": 1.7, "rise": 1.3, "crystal": 1.35, "synth": 1.35, "choir": 0.95, "reverb": 2.0},
}
TIER_GAIN = {
    "bar": {"sub": 1.15, "impact": 1.15, "beam": 0.7},
    "seven": {"beam": 1.35, "rise": 1.1},
    "top": {"choir": 2.6, "metal": 0.85, "reverb": 0.8},
}


def balance(stems: dict[str, np.ndarray], tier: str, part: str) -> dict[str, np.ndarray]:
    if tier == "normal":
        return stems
    return {k: v * PART_GAIN[part].get(k, 1.0) * TIER_GAIN.get(tier, {}).get(k, 1.0) for k, v in stems.items()}


def limit(stems: dict[str, np.ndarray], target: float) -> dict[str, np.ndarray]:
    """全層の合計で音量を合わせ、合計のピークが上限を超えないよう、全層へ同じゲインの動きを掛ける。"""
    mix = sum(stems.values())
    g0 = 10 ** ((target - db(max_rms(mix))) / 20)
    for _ in range(3):                                      # 抑えたぶん下がるので、目標に近づくまで数回
        m = np.max(np.abs(mix * g0), axis=1)
        need = np.minimum(1.0, CEIL / np.maximum(maximum_filter1d(m, n_of(0.004)), 1e-9))
        g = uniform_filter1d(-maximum_filter1d(-need, n_of(0.006)), n_of(0.006), mode="nearest")
        got = db(max_rms(mix * g0 * g[:, None]))
        if got > target - 0.4:
            break
        g0 *= 10 ** (min(2.5, target - got) / 20)
    env = g0 * g[:, None]
    out = {k: v * env for k, v in stems.items()}
    tp = true_peak(sum(out.values()))
    if tp > CEIL:
        out = {k: v * (CEIL / tp) for k, v in out.items()}
    return out


def polish(x: np.ndarray, layer: str) -> np.ndarray:
    x = hp(x, 24.0, 2)
    return lp(dsp.shelf_tame(x, 11500.0, 0.8), 17500.0, 2) if layer not in MONO else x


def save(tier: str, part: str, stems: dict[str, np.ndarray], fin=0.0004, fout=0.02) -> dict[str, dict]:
    files = {}
    loudest = max(float(np.max(np.abs(v))) for v in stems.values())
    for k, v in stems.items():
        peak = float(np.max(np.abs(v)))
        if peak < loudest * 10 ** (-52 / 20):
            continue                                        # 使っていない層は書き出さない
        idx = np.nonzero(np.max(np.abs(v), axis=1) > 10 ** (-72 / 20))[0]
        y = fade(v[: min(len(v), idx[-1] + n_of(0.01))] if part != "build" else v, fin, fout if part != "build" else 0.0)
        if k in MONO:
            y = np.repeat(y.mean(axis=1, keepdims=True), 2, axis=1)
        name = f"{tier}_{part}_{k}"
        write_wav(OUT / f"{name}.wav", y)
        if k in MONO:                                       # モノラルで保存し直す（大きさを半分に）
            with wave.open(str(OUT / f"{name}.wav"), "rb") as w:
                d = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").reshape(-1, 2)[:, 0]
            with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(SR)
                w.writeframes(d.tobytes())
        files[k] = name
    return files


def render(tier: str) -> tuple[dict, list[str]]:
    spec = TIERS[tier]
    parts = spec["fn"]()
    ph = spec["phases"]
    rows = []
    release = ph[0] + ph[1] + ph[2]
    files: dict = {}
    timeline = np.zeros((n_of(sum(ph) + 0.6), 2))

    def put(at, stems):
        x = sum(stems.values())
        i = n_of(at) if at > 0 else 0
        timeline[i: i + len(x)] += x[: len(timeline) - i]

    if "build" in parts:
        cut = n_of(1.8 - HUSH)
        bl = {k: polish(v, k) for k, v in balance(parts["build"], tier, "build").items()}
        w = np.ones(n_of(1.8))
        f = n_of(0.005)
        w[cut - f: cut] = 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, f))
        w[cut:] = 0
        bl = limit({k: v[: len(w)] * w[:, None] for k, v in bl.items()}, BUILD_LOUD)
        bl = {k: v * (w > 0)[:, None] for k, v in bl.items()}
        files["build"] = save(tier, "build", bl)
        put(0, bl)
        lk = st(top_lock() if tier == "top" else lock_click(tier))
        lk = lk / np.max(np.abs(lk)) * 0.30
        files["lock"] = save(tier, "lock", {"metal": lk}, 0.0, 0.002)
        put(release - LOCK, {"metal": lk})
    # 解放と祝福は、重なったときの合計で音量をそろえる
    burst = {k: polish(v, k) for k, v in balance(parts["burst"], tier, "burst").items()}
    if "fest" in parts:
        fest = {k: polish(v, k) for k, v in balance(parts["fest"], tier, "fest").items()}
        off = n_of(FEST_AT)
        total = off + max(len(v) for v in fest.values())
        def pad(v, at):
            o = np.zeros((total, 2))
            o[at: at + len(v)] += v[: total - at]
            return o
        both = limit({**{("b", k): pad(v, 0) for k, v in burst.items()}, **{("f", k): pad(v, off) for k, v in fest.items()}}, spec["loud"])
        bl = {k: both[("b", k)][: len(v)] for k, v in burst.items()}
        fl = {k: both[("f", k)][off:] for k, v in fest.items()}
        files["burst"], files["fest"] = save(tier, "burst", bl, 0.0), save(tier, "fest", fl, 0.002, 0.05)
        put(release, bl)
        put(release + FEST_AT, fl)
    else:
        bl = limit(burst, spec["loud"])
        files["burst"] = save(tier, "burst", bl, 0.0)
        put(0, bl)
    write_wav(PREVIEW / f"celebration_{tier}.wav", np.clip(timeline, -1, 1))
    hush = ""
    seg = lambda a, b: timeline[n_of(a) if a else 0: n_of(b)]
    r = lambda x: db(float(np.sqrt(np.mean(x ** 2))))
    if "build" in parts:
        quiet = seg(release - ph[2] - HUSH + 0.0005, release - LOCK - 0.0005)
        hush = f"{len(quiet) / SR * 1000:.0f}ms / {db(float(np.max(np.abs(quiet)))):.0f}dB"
        jump = r(seg(release, release + 0.3)) - r(seg(release - ph[2] - HUSH - 0.3, release - ph[2] - HUSH))
    row = f"| {spec['label']} | {sum(ph):.2f} | {db(true_peak(timeline)):.1f} | {db(max_rms(timeline)):.1f} | {hush or '—'} | "
    row += (f"{jump:+.1f}" if hush else "—") + f" | {sum(len(v) for v in files.values())} |"
    rows.append(row)
    print(tier, row)
    return files, rows


def score_entry(tier: str, files: dict) -> dict:
    s = TIERS[tier]
    beat = 60 / s["bpm"]
    return {"label": s["label"], "bpm": s["bpm"], "phases": s["phases"], "hits": [round(h * beat, 4) for h in s["hits"]],
            "bgm_at": round(s["bgm_beat"] * beat, 4) if s["bgm_beat"] else -1.0, "files": files}


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    score_path = OUT / "score.json"
    old = json.loads(score_path.read_text(encoding="utf-8")) if score_path.exists() else {"tiers": {}}
    want = sys.argv[1:] or list(TIERS)
    tiers, rows = {}, []
    for t in TIERS:
        if t in want:
            for p in OUT.glob(f"{t}_*.wav"):
                p.unlink()
            files, r = render(t)
            rows += r
        else:
            files = old["tiers"][t]["files"]
        tiers[t] = score_entry(t, files)
    score = {"lock": LOCK, "fest_at": FEST_AT, "layers": {k: {"bus": v[0], "label": v[1]} for k, v in LAYERS.items()}, "tiers": tiers}
    score_path.write_text(json.dumps(score, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    if len(want) == len(TIERS):
        REPORT.write_text("# 祝福演出の音素材の検証（自動生成: tools/audio/celebration.py）\n\n"
                          "数値の検証だけ。聴いての良し悪しは人間が判断する。無音は「カチッ」の手前までの長さと、その間の最大値。\n\n"
                          "| 段階 | 長さ（秒） | トゥルーピーク dBTP | 最大 300ms RMS dB | 解放前の無音 | 蓄積→解放の落差 dB | ファイル数 |\n"
                          "| --- | --- | --- | --- | --- | --- | --- |\n" + "\n".join(rows) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
