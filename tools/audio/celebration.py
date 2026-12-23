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
                 n_of, noise, noise_burst, note, ramp, reverb, saturate, sine, square, st, sub, supersaw, sweep,
                 sweep_lp_fast, thump, tvec, vibrato)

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
LAMPS = [0.50, 0.38, 0.26]   # リールの灯りが左から消える時刻（静止の何秒前か）
CUT = 0.135          # 画面がプツンと消え始める時刻（静止の何秒前か）
GAP = 0.055          # 段の頭の直前に、ほかの音を絞る長さ
FEST_AT = 0.4        # fest 区間が始まる時刻（解放から）


def n(name: str) -> float:
    return note(name)


class Stems:
    """層ごとの卓。send は残響へ送る量。"""

    def __init__(self, sec: float):
        self.sec = sec
        self.m = {k: Mix(sec) for k in DRY}
        self.wet = Mix(sec)
        self.gaps: list[float] = []       # 段の頭の時刻。直前を一瞬だけ絞って、次の一撃を際立たせる
        self.kicks: list[float] = []      # キックの時刻。鳴った瞬間だけ和音とベースを引っ込めて、拍を前へ出す

    def add(self, layer: str, at: float, x: np.ndarray, gain: float = 1.0, pos: float = 0.0, send: float = 0.25) -> None:
        self.m[layer].add(at, x, gain, pos)
        if send > 0:
            self.wet.add(at, x, gain * send, pos)

    def finish(self, decay_s: float, damp: float, wet_gain: float = 1.0, predelay: float = 0.018) -> dict[str, np.ndarray]:
        out = {k: m.out() for k, m in self.m.items()}
        t = tvec(self.sec)
        for at in self.gaps:
            gate = 1 - 0.85 * np.clip((t - at + GAP) / 0.006, 0, 1) * np.where(t < at, 1.0, 0.0)
            for k in out:
                if k != "rise":
                    out[k] = out[k] * gate[:, None]
        if self.kicks:
            duck = np.ones(len(t))
            for at in self.kicks:
                duck = np.minimum(duck, np.where(t >= at, 1 - 0.55 * np.exp(-(t - at).clip(0) / 0.06), 1.0))
            for k in ("synth", "choir", "crystal"):
                out[k] = out[k] * duck[:, None]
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


def taiko(seed=0, f=70.0, sec=0.5, tau=0.14):
    x = thump(sec, f * 2.6, f, tau, 0.025)
    skin = bp(noise(sec, seed), 180, 1400) * decay(sec, 0.03, 0)
    return hardclip(lay(x, (skin, 0.5)), 2.4, 7000)


def kyuin(f, sec, seed=0, rise=0.045, start=0.38, drive=5.0, vib=(11.0, 0.55)):
    """キュイン（1 発）。「k」の破裂 → 口が「ウ」から「イ」へ開くように倍音の山が動く、歪んだ電子音。"""
    fr = glide([(0, f * start), (rise, f * 1.05), (rise + 0.02, f), (sec, f)], sec)
    fr = vibrato(fr, vib[0], vib[1], start=rise + 0.06, ramp=0.06)
    src = square(fr, sec, 0.5) * 0.6 + square(fr, sec, 0.2) * 0.4 + dsp.saw(fr * 1.004, seed=seed) * 0.4
    u = bp(src, 500, 1500)
    i = bp(src, 2300, 5200) * 1.6 + bp(src, 700, 1700) * 0.4
    x01 = np.clip(tvec(sec) / (rise * 1.6), 0, 1)
    x = hardclip((u * (1 - x01) + i * x01) * 0.8, drive, 12000) * 0.65
    x += fm(fr, 1.0, 2.2, feedback=0.6) * 0.25 + sine(fr) * 0.25
    k = noise_burst(0.008, 2500, 9000, 0.002, seed)
    x[: len(k)] += k[: len(x)] * 0.9
    return x * adsr(sec, 0.001, 0.05, 0.85, min(0.06, sec * 0.3))


def kyukyu(chirps: int, step: float, lo: float, hi: float, hold: float, seed=0, vib=(12.0, 0.7), drive=5.0):
    """キュキュキュキュイーーーン！（短いキュの連打 → 突き抜けて鳴き続ける）。"""
    out = np.zeros(n_of(chirps * step + hold) + 8)
    for i in range(chirps):
        x = kyuin(lo * (hi / lo) ** (i / chirps), step * 0.88, seed + i, rise=step * 0.45, drive=drive)
        i0 = n_of(i * step)
        out[i0: i0 + len(x)] += x * (0.8 + 0.2 * i / chirps)
    x = kyuin(hi, hold, seed + 50, 0.07, 0.3, drive, vib) * np.clip((hold - tvec(hold)) / (hold * 0.45), 0, 1)
    i0 = n_of(chirps * step)
    out[i0: i0 + len(x)] += x[: len(out) - i0]
    return out


def trill(sec, f0, f1, r0, r1, ratio=1.335, width=0.25, seed=0):
    """ピロピロピロ（2 つの高さを高速で行き来する警報のような電子音。だんだん速く高くなる）。"""
    base = sweep(f0, f1, sec, 1.3) if f0 != f1 else np.full(n_of(sec), f0)
    ph = np.cumsum(sweep(r0, r1, sec) if r0 != r1 else np.full(n_of(sec), r0)) / SR
    fr = base * np.where(ph % 1.0 < 0.5, 1.0, ratio)
    x = square(fr, sec, width) * 0.7 + square(fr * 2, sec, 0.5) * 0.25
    return dsp.presence(hardclip(x * 0.6, 2.5, 11000), 0.5)


def pips(times, f0, f1, ln=0.045, width=0.5):
    """ピッ・ピッ・ピピピピ（せき立てる電子音。時刻は心音と同じ縮み方）。"""
    out = np.zeros(n_of(times[-1] + ln) + 8)
    for i, t in enumerate(times):
        f = f0 * (f1 / f0) ** (i / max(1, len(times) - 1))
        x = hardclip(square(f, ln, width) * 0.6 + square(f * 2, ln, 0.25) * 0.4, 2.0, 11000) * adsr(ln, 0.001, 0.01, 0.9, 0.006)
        i0 = n_of(t)
        out[i0: i0 + len(x)] += x * (0.6 + 0.4 * i / len(times))
    return out


def pulse_arp(freqs, sec, step, seed=0, width=0.125, tau=0.05):
    """細いパルス波の超高速アルペジオ（残響なし。1 音ずつ左右へ振る）。ステレオ。"""
    m = Mix(sec)
    cache = {}
    k, t = 0, 0.0
    while t < sec - 0.01:
        f = freqs[k % len(freqs)]
        if f not in cache:
            ln = step * 1.7
            cache[f] = hardclip((square(f, ln, width) + 0.4 * square(f * 2, ln, 0.5)) * 0.6, 2.4, 11000) * decay(ln, tau, 0.0008)
        m.add(t, cache[f], 0.6, 0.55 * (-1) ** k)
        k += 1
        t += step
    return m.out()


def orch_hit(freqs, sec=0.5, seed=0, tau=0.2, drive=3.5):
    """ジャン！！（和音をまるごと叩きつける。頭で音程がずり落ち、粗いデジタルのざらつきが乗る）。"""
    t = tvec(sec)
    bend = 1 + 0.06 * np.exp(-t / 0.012)
    out = np.zeros(len(t))
    for i, f in enumerate(freqs):
        for j, o in enumerate((0.5, 1, 2)):
            if f * o < 3500:
                out += supersaw(f * o * bend, sec, 3, 0.18, seed=seed + 7 * i + j) * (0.9, 1.0, 0.7)[j]
    out = out / len(freqs) ** 0.5 * 0.5 + noise_burst(sec, 1500, 9000, 0.03, seed) * 0.8
    x = hardclip(out * decay(sec, tau, 0.0008), drive, 9500)
    return dsp.presence(x * 0.7 + dsp.bitcrush(x, 6, 4) * 0.3, 0.5)


def stab(freqs, sec, seed=0, drive=3.0):
    """パパパーン（硬い FM ブラス。息づかいも残響もない、押し出しの強い音）。"""
    idx = 1.2 + 3.2 * np.exp(-tvec(sec) / 0.09)
    out = np.zeros(n_of(sec))
    for i, f in enumerate(freqs):
        fr = f * (1 - 0.03 * np.exp(-tvec(sec) / 0.012))
        out += fm(fr, 1.0, idx, feedback=0.3) + 0.6 * dsp.saw(fr * 1.003, seed=seed + i)
    return dsp.presence(hardclip(out / len(freqs) ** 0.6 * 0.6, drive, 9500), 0.5) * adsr(sec, 0.002, 0.05, 0.8, min(0.12, sec * 0.3))


def lead(f, sec, seed=0, drive=4.0):
    """主旋律（歪んだ矩形波を 1 オクターブ重ね、頭を下からしゃくる）。"""
    fr = f * 2 ** (-2.5 / 12 * np.exp(-tvec(sec) / 0.012))
    fr = vibrato(fr, 10.0, 0.45, start=0.12, ramp=0.05)
    x = square(fr, sec, 0.5) * 0.5 + square(fr * 1.005, sec, 0.25) * 0.4 + square(fr * 0.5, sec, 0.5) * 0.3 + dsp.saw(fr * 0.996, seed=seed) * 0.3
    x = hardclip(x * 0.6, drive, 11500)
    return dsp.presence(x * 0.8 + dsp.bitcrush(x, 6, 3) * 0.2, 0.7) * adsr(sec, 0.001, 0.04, 0.85, min(0.05, sec * 0.25))


def guitar(f, sec, seed=0, mute=False):
    """歪み切った 5 度の低音リフ。mute で短く刻む。"""
    x = sum(dsp.saw(np.full(n_of(sec), f * r), seed=seed + i) * g for i, (r, g) in enumerate([(1, 1), (1.004, .8), (1.498, .9), (2, .6)]))
    x = hardclip(x * (decay(sec, 0.035, 0.001) if mute else 1.0) * 0.6, 9.0, 5200)
    return hp(x, 80) * adsr(sec, 0.001, 0.05, 0.9, min(0.15, sec * 0.3))


def bass(f, sec, seed=0):
    """弾む電子ベース。"""
    x = dsp.saw(np.full(n_of(sec), f), seed=seed) * 0.6 + square(f, sec, 0.5) * 0.5
    a = lp(x, 2600) * decay(sec, 0.03, 0) + lp(x, 500)
    return hardclip(a * 0.8, 3.5, 5000) * adsr(sec, 0.001, 0.05, 0.75, 0.012)


def snare(seed=0, sec=0.18):
    return hardclip(lay((noise_burst(sec, 1400, 9500, 0.055, seed), 1.0), (thump(sec, 420, 195, 0.05, 0.012), 0.9)), 3.5, 11000)


def hat(seed=0, open_=False):
    return hp(noise(0.14 if open_ else 0.04, seed), 7000, 3) * decay(0.14 if open_ else 0.04, 0.05 if open_ else 0.011, 0.0005)


def payout(sec, seed=0, rate=17.0, f=2349.3, fade_to=0.25):
    """ジャラジャラジャラ＋ピピピピ（硬貨があふれ出る音と、数字が回り続ける音）。ステレオ。"""
    m = Mix(sec)
    r = np.random.default_rng(seed)
    coins = [metal(x, 0.16, 0.035, seed=seed + i, bright=2.2) for i, x in enumerate((3300, 3900, 4400, 5200, 6100))]
    t = 0.0
    while t < sec - 0.17:
        g = 1 - (1 - fade_to) * t / sec
        m.add(t, coins[r.integers(5)], 0.42 * g * r.uniform(0.6, 1), r.uniform(-0.9, 0.9))
        t += r.uniform(0.010, 0.034)
    p = hardclip(square(f, 0.03, 0.25), 1.5, 11000) * adsr(0.03, 0.001, 0.005, 0.9, 0.005)
    t, k = 0.0, 0
    while t < sec - 0.05:
        m.add(t, p, 0.22 * (1 - (1 - fade_to) * t / sec), 0.0)
        t += 1.0 / rate
        k += 1
    return m.out()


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

def build_common(seed, f_low=36.7, beam=(260, 3400), tink=(2093, 2637, 3136), hearts=None, gear=1.0, pip=(740, 1480), alarm=(880, 1760),
                 beam_gain=0.40, charge_gain=0.24, alarm_gain=0.26, start_beam=0.55) -> Stems:
    sec = 1.8
    end = sec - HUSH
    s = Stems(sec)
    t = tvec(end)
    rum = sine(sweep(f_low, f_low * 1.7, end, 2.0)) * (0.7 + 0.3 * np.sin(2 * np.pi * np.cumsum(sweep(5, 24, end)) / SR))
    s.add("sub", 0, saturate(rum, 1.5) * np.clip(t / 0.35, 0, 1) * ramp(end, 0.25, 1.0, 1.3), 0.45, send=0)
    times = hearts or heart_times()
    for i, h in enumerate(times):
        s.add("sub", h, heart(), 0.55 + 0.45 * i / len(times), send=0)
    tinks(s, seed, tink, gain=0.11)
    if gear > 0:
        gears(s, seed + 100, gain=0.34 * gear)
    s.add("synth", 0, pips(times, *pip), 0.34, send=0.04)                                             # せき立てるピッ・ピッ・ピピピ
    s.add("impact", 0.8, S.roll(end - 0.8, 10, 44, seed=seed + 500), 0.26, send=0.04)                 # 加速する連打
    bs = end - start_beam
    s.add("beam", start_beam, hardclip(kyuiii(bs, *beam, seed=seed + 200, wob=0.6), 2.5, 12000), beam_gain, send=0.05)
    s.add("beam", 0.95, trill(end - 0.95, *alarm, 9, 34) * ramp(end - 0.95, 0.15, 1.0, 1.4), alarm_gain, send=0.03)
    s.add("rise", 0.8, charge(end - 0.8, 1200, 11000, seed + 300), charge_gain, send=0.05)
    return s


# ================================================================ 段階ごとの設計

def chord(*names):
    return [n(x) for x in names]


def slam(s: Stems, seed, ch, kick=(180, 36, 0.24, 5.0), hit=0.85, crash=0.42, crack_f=1500.0, sub_tau=0.34):
    """解放の瞬間の一撃（低音・破裂・和音の叩きつけ）。"""
    s.add("sub", 0, sub(1.1, 38, sub_tau, drop=2.6), 0.8, send=0)
    s.add("impact", 0, zudon(1.1, *kick[:2], kick[2], kick[3], seed), 1.0, send=0.06)
    s.add("metal", 0, crack(seed, crack_f, 0.45), 0.7, send=0.08)
    s.add("metal", 0, S._crash(1.2, seed + 1), crash, send=0.05)
    s.add("choir", 0, orch_hit(ch, 0.55, seed + 2, 0.2), hit, send=0.08)


def groove(f: Stems, beat, b0, b1, roots, seed, hats=0.20, bass_g=0.42, fill=True):
    """拍 b0〜b1 を四つ打ち・裏拍のハイハット・16 分のベースで走らせる。roots = [(拍, 音名)]。"""
    steps = int(round((b1 - b0) * 4))
    hs = [hat(seed + i) for i in range(4)]
    for k in range(steps):
        b = b0 + k / 4
        at = b * beat - FEST_AT
        root = n([r for t, r in roots if t <= b + 1e-6][-1])
        if k % 4 == 0:
            f.add("impact", at, S._hot_kick(0.2, 210, 50, 0.055, 3.6), 0.80, send=0)
            f.kicks.append(at)
        if k % 8 == 4:
            f.add("impact", at, snare(seed + 9), 0.62, send=0.10)
        if fill and k >= steps - 3:                                      # 次の頭へなだれ込む連打
            f.add("impact", at, snare(seed + 20 + k), 0.40 + 0.08 * (k - steps + 4), send=0.05)
        f.add("metal", at, hat(seed + 5, True) if k % 4 == 2 else hs[k % 4], hats * (1.3 if k % 4 == 2 else 0.8), 0.3 * (-1) ** k, 0)
        f.add("synth", at, bass(root * (2 if k % 2 else 1), beat / 4 * 0.9, seed), bass_g, send=0)


def hook(f: Stems, beat, line, seed, gain=0.42, harmony=None, brass_g=0.30):
    """主旋律。line = [(解放からの拍, 音名, 拍の長さ)]。harmony は下に重ねる度数（半音）。"""
    for i, (b, nm, ln) in enumerate(line):
        L = ln * beat * 0.94
        at = b * beat - FEST_AT
        fr = nm if isinstance(nm, float) else n(nm)
        f.add("beam", at, lead(fr, L, seed + i), gain, 0.0, 0.05)
        if harmony is not None:
            f.add("beam", at, lead(fr * 2 ** (harmony / 12), L, seed + 100 + i), gain * 0.45, 0.35, 0.03)
        if brass_g:
            f.add("choir", at, stab([fr / 4, fr / 2], L, seed + 200 + i), brass_g, -0.2, 0.05)


def frenzy(f: Stems, beat, hits, seed, arp_g=0.24, kyu=("A6", "D7"), hit_g=0.62, tail=1.6, tail_kyu=4, coins=0.42, crash=0.34):
    """段ごとの叩きつけと連打。最後の段のあとは、キュインの連呼と払い出しの音が鳴り続ける。hits = [(拍, 和音)]。"""
    for i, (b, names) in enumerate(hits):
        ch = chord(*names)
        at = b * beat - FEST_AT
        last = i == len(hits) - 1
        L = (hits[i + 1][0] - b) * beat if not last else tail
        g = 0.75 + 0.25 * (i + 1) / len(hits)
        f.gaps.append(at)
        f.add("impact", at, zudon(0.6, 185, 44, 0.24 if last else 0.12, 4.6, seed + i), 0.80 * g, send=0.05)
        f.add("sub", at, sub(0.8, 36.7 if last else 41, 0.24, drop=2.2), 0.6 * g, send=0)
        f.add("metal", at, S._crash(1.1 if last else 0.5, seed + 20 + i), crash * g, 0.2 * (-1) ** i, 0.05)
        f.add("choir", at, orch_hit(ch, 0.8 if last else 0.4, seed + 30 + i, 0.32 if last else 0.14), hit_g * g, send=0.07)
        scale = sorted({x * o for x in ch for o in (2, 4) if x * o < 3000})
        f.add("synth", at, pulse_arp(scale + scale[-2:0:-1], L, beat / 8, seed + 40 + i) * (ramp(L, 1, 0.15) if last else np.ones(n_of(L)))[:, None], arp_g * g, send=0.04)
        f.add("rise", max(0.0, at - 0.13), trill(0.13, 900, 2600, 30, 30, 1.5, seed=seed + i), 0.26 * g, 0.5 * (-1) ** i, 0.03)    # 段の直前のしゃくり
        if not last:
            f.add("beam", at + 0.01, kyuin(n(kyu[0]), 0.13, seed + 60 + i), 0.34 * g, 0.4 * (-1) ** i, 0.04)
        else:
            for k in range(tail_kyu):
                f.add("beam", at + (k + 1) * beat * 0.5, kyuin(n(kyu[1]), beat * 0.46, seed + 70 + k), 0.46 * 0.80 ** k, 0.35 * (-1) ** k, 0.08)
            if coins:                                                         # コインが出ない段階（赤 7・上位）では鳴らさない
                f.add("crystal", at + 0.05, payout(tail, seed + 90), coins, send=0.03)


def tier_normal():
    """通常当たり: ピロリン！＋チャリン。短く、硬く、軽い。"""
    s = Stems(0.75)
    s.add("impact", 0, S._hot_kick(0.12, 260, 110, 0.03, 3.0), 0.5, send=0)
    for i, nm in enumerate(("D6", "A6", "D7")):
        s.add("synth", i * 0.045, hardclip(square(n(nm), 0.2, 0.25), 2.0, 11000) * decay(0.2, 0.03 if i < 2 else 0.075, 0.001), 0.32, send=0.05)
    s.add("metal", 0.0, metal(3900, 0.4, 0.08, seed=5, bright=2.0), 0.40, -0.35, 0.08)
    s.add("metal", 0.07, metal(4700, 0.45, 0.11, seed=6, bright=2.0), 0.40, 0.35, 0.08)
    return dict(burst=s.finish(0.4, 8000))


def tier_bar():
    """BAR: 低音主体。歪み切った低いリフと大太鼓で殴る。高い電子音は使わない。"""
    b = build_common(1000, 32.7, (110, 760), (1175, 1480, 880), heart_times(0.1, 0.40, 0.84), 1.4, (294, 440), (220, 587), 0.42, 0.10, 0.30)
    s = Stems(1.6)
    slam(s, 1, chord("D2", "A2", "D3", "A3"), (150, 29, 0.38, 6.0), 0.9, 0.38, 620.0, 0.55)
    s.add("synth", 0, guitar(n("D2"), 0.75, 5), 0.70, send=0.06)
    s.add("metal", 0, bell(n("D3"), 1.2, 0.8, seed=3), 0.35, send=0.1)
    s.add("beam", 0.04, trill(0.7, 294, 587, 16, 16, 1.5, 0.5) * decay(0.7, 0.35), 0.34, send=0.05)
    f = Stems(4.0)
    beat = 60 / 126
    riff = [(1, "D2", .5, 0), (1.5, "D2", .25, 1), (1.75, "D2", .25, 1), (2, "F2", .25, 0), (2.25, "D2", .25, 1), (2.5, "G2", .5, 0), (3, "G2", .25, 1),
            (3.25, "G2", .25, 1), (3.5, "F2", .25, 0), (3.75, "A2", .25, 0), (4, "D2", 2.6, 0)]
    for i, (bt, nm, ln, mute) in enumerate(riff):
        f.add("synth", bt * beat - FEST_AT, guitar(n(nm), ln * beat * 0.95, 50 + i, bool(mute)), 0.62, -0.25, 0.04)
        f.add("choir", bt * beat - FEST_AT, stab([n(nm), n(nm) * 2, n(nm) * 3], ln * beat * (0.5 if mute else 0.9), 80 + i, 4.0), 0.0 if mute else 0.44, 0.25, 0.05)
    groove(f, beat, 1, 4, [(1, "D1"), (2.5, "G1")], 1100, 0.10, 0.22)
    for i, (bt, ch) in enumerate([(1, ("D2", "A2", "D3")), (2.5, ("G2", "D3", "G3")), (4, ("D2", "A2", "D3", "F#3"))]):
        at, g = bt * beat - FEST_AT, (0.75, 0.88, 1.0)[i]
        f.gaps.append(at)
        f.add("impact", at, taiko(20 + i, 50, 0.9, 0.24), 1.0 * g, send=0.08)
        f.add("impact", at, zudon(0.8, 150, 32, 0.30 if i == 2 else 0.16, 6.0, 30 + i), 0.8 * g, send=0.05)
        f.add("sub", at, sub(0.9, 36.7, 0.35, drop=1.9), 0.7 * g, send=0)
        f.add("choir", at, orch_hit(chord(*ch), 0.9 if i == 2 else 0.45, 40 + i, 0.35 if i == 2 else 0.16, 4.5), 0.7 * g, send=0.07)
        f.add("metal", at, S._crash(0.9, 60 + i), 0.26 * g, send=0.05)
    for k in range(3):                                                    # 余韻に残る低い連打
        f.add("impact", (4.5 + k * 0.5) * beat - FEST_AT, taiko(70 + k, 58, 0.4, 0.1), 0.6 * 0.75 ** k, send=0.05)
    return dict(build=b.finish(0.5, 5000), burst=s.finish(0.7, 5000), fest=f.finish(0.7, 5000))


def tier_seven():
    """赤7: 耳を突き抜けるキュイン連打と、走り続ける旋律。"""
    b = build_common(2000, 36.7, (320, 4200), (2349, 2960, 3520), pip=(880, 1760), alarm=(1175, 2349), beam_gain=0.46, alarm_gain=0.32)
    s = Stems(1.6)
    slam(s, 2, chord("D4", "A4", "D5", "F#5"), (200, 38, 0.18, 5.0), 0.8, 0.45, 1750.0, 0.28)
    s.add("impact", 0.03, S.whoosh(0.7, 9000, 300, 3) * decay(0.7, 0.18), 0.5, send=0.05)
    s.add("beam", 0.03, kyukyu(6, 0.048, 1175, n("D7"), 0.95, 2100), 0.80, send=0.06)
    s.add("rise", 0.06, trill(0.75, n("D6"), n("D6"), 18, 18, 1.4983, seed=4) * decay(0.75, 0.4), 0.30, 0.4, 0.04)
    s.add("synth", 0, pulse_arp(chord("D5", "F#5", "A5", "D6", "F#6", "A6"), 0.9, 0.027, 24) * ramp(0.9, 1, 0.2)[:, None], 0.36, send=0.04)
    f = Stems(4.0)
    beat = 60 / 140
    groove(f, beat, 1, 5, [(1, "D2"), (2, "D2"), (3, "B1"), (4, "A1")], 2100)
    hook(f, beat, [(1, "A5", .5), (1.5, "A5", .25), (1.75, "B5", .25), (2, "D6", .5), (2.5, "B5", .25), (2.75, "D6", .25), (3, "F#6", .25), (3.25, "F#6", .25), (3.5, "E6", .25),
                   (3.75, "F#6", .25), (4, "A6", .5), (4.5, "F#6", .25), (4.75, "A6", .25), (5, "D7", 1.9)], 2200, 0.44, -5)
    frenzy(f, beat, [(1, ("D4", "F#4", "A4")), (3, ("B3", "D4", "F#4")), (5, ("D4", "F#4", "A4", "D5"))], 2500, tail_kyu=5, coins=0)
    lamps_out(b, lamp_off)
    return dict(build=b.finish(0.4, 8000), burst=s.finish(0.5, 9000), fest=f.finish(0.5, 9000))


def tier_rainbow():
    """虹7: 1 拍ごとに転調しながら、解放を 5 回たたみかける。合唱も歪ませて前へ出す。"""
    b = build_common(3000, 36.7, (280, 4600), (2637, 3322, 3951, 2093), pip=(988, 2349), alarm=(1175, 2637), beam_gain=0.44, alarm_gain=0.34)
    # 揃った瞬間: 液晶全体へ広がる虹の衝撃波（重い一打と、左右へ抜けていく 7 つの音）
    b.add("impact", 0, zudon(0.7, 185, 40, 0.18, 4.5, 3020), 0.85, send=0.05)
    b.add("metal", 0, S._crash(0.7, 3021), 0.40, send=0.05)
    b.add("rise", 0, trill(0.6, 2600, 700, 34, 12, 1.4983) * decay(0.6, 0.28), 0.30, send=0.05)
    for i, nm in enumerate(("D5", "E5", "F#5", "A5", "B5", "D6", "F#6")):
        b.add("crystal", 0.02 + 0.07 * i, glass(n(nm) * 2, 0.6, 0.18, seed=3022 + i), 0.34, 0.9 * (-1) ** i * (i + 1) / 7, 0.10)
    s = Stems(1.6)
    slam(s, 3, chord("D4", "F#4", "A4", "E5"), (190, 36, 0.22, 5.0), 0.85, 0.45, 1500.0, 0.32)
    s.add("beam", 0.03, kyukyu(8, 0.040, 988, n("E7"), 0.95, 3100, (13.0, 0.9)), 0.76, send=0.07)
    for i, nm in enumerate(("D6", "F#6", "A6")):                            # 3 か所から別々の速さで鳴く警報
        s.add("rise", 0.05 + 0.03 * i, trill(0.8, n(nm), n(nm), 15 + 4 * i, 15 + 4 * i, 1.4983) * decay(0.8, 0.4), 0.22, (-0.8, 0.0, 0.8)[i], 0.04)
    s.add("synth", 0, pulse_arp(chord("D5", "F#5", "A5", "C#6", "E6", "A6", "C#7"), 0.95, 0.024, 34) * ramp(0.95, 1, 0.2)[:, None], 0.38, send=0.04)
    s.add("crystal", 0.08, payout(1.2, 36, 22, 2637.0), 0.40, send=0.05)
    s.add("choir", 0, hardclip(S.choir(chord("D4", "A4", "D5", "F#5", "A5"), 1.1, "a", a=0.01, r=0.5, seed=36) * 6.0, 1.8, 9000), 0.5, send=0.2)
    f = Stems(4.0)
    beat = 60 / 140
    groove(f, beat, 1, 5, [(1, "D2"), (2, "F2"), (3, "G2"), (4, "A2")], 3100)
    line = []
    for i, up in enumerate((0, 3, 5, 7)):                                   # 同じ呼びかけを 1 拍ごとに高い調へ
        for j, nm in enumerate(("A5", "D6", "F#6", "A6")):
            line.append((1 + i + j / 4, transpose(nm, up - (12 if up >= 5 and j == 0 else 0)), .25))
    hook(f, beat, line + [(5, "D7", .5), (5.5, "A6", .25), (5.75, "B6", .25), (6, "D7", 1.3)], 3200, 0.40, -12)
    hits = [(1, ("D4", "F#4", "A4")), (2, ("F4", "A4", "C5")), (3, ("G4", "B4", "D5")), (4, ("A4", "C#5", "E5")), (5, ("D4", "A4", "D5", "F#5"))]
    frenzy(f, beat, hits, 3500, kyu=("D7", "E7"), tail_kyu=6, coins=0.5)
    for i, (bt, ch) in enumerate(hits):
        L = beat * 0.9 if i < 4 else 1.6
        f.add("choir", bt * beat - FEST_AT, hardclip(S.choir([x * 2 for x in chord(*ch)], L, "a", a=0.01, r=L * 0.4, seed=3600 + i) * 6.0, 1.8, 9000), 0.42, send=0.2)
    lamps_out(b, lamp_off, True)
    return dict(cut=power_cut(0.09, 13), build=b.finish(0.5, 8000), burst=s.finish(0.8, 9000), fest=f.finish(0.8, 9000))


def transpose(nm, semis):
    return n(nm) * 2 ** (semis / 12)


def tier_rush():
    """RUSH 突入: 専用ファンファーレ（140BPM。そのまま RUSH の BGM へつながる）。"""
    b = build_common(4000, 36.7, (220, 3700), (1760, 2217, 2637), gear=1.3, pip=(587, 1175), alarm=(880, 2217), beam_gain=0.40, alarm_gain=0.36)
    s = Stems(1.6)
    slam(s, 4, chord("D3", "A3", "D4", "F#4", "A4"), (185, 35, 0.24, 5.5), 0.95, 0.48, 1320.0)
    s.add("beam", 0.03, kyukyu(5, 0.050, 880, n("A6"), 0.7, 4100), 0.74, send=0.06)
    for k in range(3):                                                    # サイレンの連呼
        s.add("rise", 0.06 + k * 0.17, hardclip(kyuiii(0.16, 700, 2600, seed=44 + k, curve=0.7), 3.0, 11000), 0.40, 0.6 * (-1) ** k, 0.04)
    s.add("synth", 0, guitar(n("D2"), 0.7, 45), 0.42, send=0.04)
    f = Stems(4.0)
    beat = 60 / 140
    groove(f, beat, 1, 5, [(1, "D2"), (3, "G1"), (4, "A1")], 4100, 0.24, 0.48)
    groove(f, beat, 5, 7, [(5, "D2")], 4150, 0.16, 0.36)                  # BGM の頭まで止まらずに走る
    for i, (bt, nm, ln) in enumerate([(1, "D2", .5), (1.75, "D2", .25), (2, "D2", 1), (3, "G2", 1), (4, "A2", 1), (5, "D2", 2)]):
        f.add("synth", bt * beat - FEST_AT, guitar(n(nm), ln * beat * 0.9, 4180 + i), 0.36, 0.3, 0.03)
    # ファンファーレ。3 連打の呼びかけ → 5 度の跳躍 → 頂点で伸ばす
    hook(f, beat, [(1, "A5", .5), (1.5, "A5", .25), (1.75, "A5", .25), (2, "D6", .75), (2.75, "A5", .25), (3, "B5", .5), (3.5, "A5", .25), (3.75, "B5", .25), (4, "D6", .5),
                   (4.5, "C#6", .25), (4.75, "D6", .25), (5, "F#6", 1.6)], 4200, 0.44, 12, 0.62)
    frenzy(f, beat, [(1, ("D4", "F#4", "A4")), (2, ("D4", "A4", "D5")), (4, ("A3", "C#4", "E4", "A4")), (5, ("D4", "F#4", "A4", "D5"))], 4500, tail_kyu=4, kyu=("F#6", "A6"), hit_g=0.7)
    lamps_out(b, lamp_off, True)
    return dict(cut=power_cut(0.09, 14), build=b.finish(0.4, 8000), burst=s.finish(0.5, 9000), fest=f.finish(0.5, 9000))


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


def power_cut(sec=0.09, seed=0, top=5200):
    """世界の電源が落ちる音（高い所から一気に落ちて途切れる）。直後の無音を深くする。"""
    fr = sweep(top, 70, sec, 0.55)
    return hardclip(square(fr, sec, 0.5) * 0.7 + hp(noise(sec, seed), 2000) * decay(sec, 0.01, 0) * 0.8, 3.0, 11000) * adsr(sec, 0.0005, 0.02, 0.9, 0.006)


def lamps_out(b: Stems, lamp, cut=False) -> None:
    """リールの灯りがバツッ・バツッ・バツッと落ちる。cut なら、画面が消える瞬間に、ほかの音も全部切れる（プツンの音は別の素材）。"""
    if cut:
        for m in [*b.m.values(), b.wet]:
            m.buf[n_of(1.8 - CUT):] = 0
    for i, before in enumerate(LAMPS):
        for m in b.m.values():                                                # 灯りが落ちるたびに、溜めの音も一段ずつ痩せる
            m.buf[n_of(1.8 - before):] *= 0.80
        b.add("metal", 1.8 - before, lamp(i), 1.0, (-0.6, 0.0, 0.6)[i], 0)


def lamp_off(i, seed=0):
    """灯りが 1 つ落ちる音（接点の火花と、安定器の低い一打）。"""
    return hardclip(lay((noise_burst(0.05, 1800, 9000, 0.006, seed + i), 1.2), (thump(0.09, 300 - 40 * i, 90, 0.02, 0.01), 0.9)), 3.0, 10000)


def g_lamp_off(i):
    """最上位の灯りが落ちる音（同期波の短い断末魔）。"""
    return g_sync(sweep(900 - 150 * i, 60, 0.07, 0.5), 3.0, 0.07, 900 + i, 6.0) * np.exp(-tvec(0.07) / 0.02)


def g_power_cut():
    """最上位のプツン（世界そのものが吸い込まれて途切れる）。"""
    return g_sync(sweep(3400, 40, 0.09, 0.45), sweep(6.0, 1.0, 0.09), 0.09, 910, 7.0) * adsr(0.09, 0.0005, 0.02, 0.95, 0.006)


def tier_upper():
    """上位 RUSH（HEAVEN'S GATE）: 時計が止まり、電源が落ち、空間が割れて、狂ったように鳴り続ける。"""
    b = build_common(5000, 32.7, (200, 2800), (2794, 3520, 4186), gear=0.5, pip=(1175, 1175), alarm=(740, 2960), beam_gain=0.34, charge_gain=0.22, alarm_gain=0.36)
    t, gap, k = 0.1, 0.085, 0                                                # 間隔が伸びて止まる時計
    while t < 1.6:
        b.add("metal", t, lay(click(0.008, 51 + k, 2500, 9000), (metal(2100 if k % 2 else 1650, 0.08, 0.014, seed=52), 0.7)), 0.7, 0.25 * (-1) ** k, 0.06)
        t += gap
        gap *= 1.23
        k += 1
    s = Stems(1.6)
    slam(s, 5, chord("D3", "A3", "D4", "F#4", "A4"), (170, 30, 0.32, 6.5), 1.0, 0.5, 980.0, 0.5)
    s.add("crystal", 0, shatter(1.3, 53, 130), 0.85, send=0.12)
    s.add("beam", 0.03, kyukyu(10, 0.034, 740, n("D7"), 0.95, 5100, (14.0, 1.1), 7.0), 0.80, send=0.08)
    s.add("beam", 0.37, kyuin(n("F#6"), 0.9, 5150, 0.09, 0.2, 7.0, (14.0, 1.1)) * ramp(0.9, 1, 0), 0.42, -0.4, 0.06)
    for i in range(4):
        s.add("rise", 0.04 + i * 0.11, trill(0.35, 1175 * 2 ** (i / 4), 2349 * 2 ** (i / 4), 24, 40, 1.4983) * decay(0.35, 0.18), 0.34, 0.8 * (-1) ** i, 0.05)
    s.add("synth", 0, guitar(n("D2"), 1.0, 55), 0.55, send=0.05)
    f = Stems(4.0)
    beat = 60 / 140
    groove(f, beat, 1, 5, [(1, "D2"), (3, "B1"), (4, "G1")], 5100, 0.26, 0.50)
    groove(f, beat, 5, 7, [(5, "D2")], 5150, 0.20, 0.42)
    for k in range(16):                                                       # 倍の速さで刻む太鼓
        f.add("impact", (1 + k / 4 + 0.125) * beat - FEST_AT, S._hot_kick(0.08, 230, 80, 0.02, 3.0), 0.34, send=0)
    for i, (bt, nm, ln) in enumerate([(1, "D2", 1.5), (2.5, "D2", .5), (3, "B1", 1), (4, "G2", .5), (4.5, "A2", .5), (5, "D2", 2.4)]):
        f.add("synth", bt * beat - FEST_AT, guitar(n(nm), ln * beat * 0.92, 5180 + i), 0.46, 0.3, 0.04)
    hook(f, beat, [(1, "F#5", .25), (1.25, "A5", .25), (1.5, "D6", .5), (2, "C#6", .25), (2.25, "A5", .25), (2.5, "B5", .25), (2.75, "C#6", .25), (3, "D6", .25), (3.25, "B5", .25),
                   (3.5, "F#6", .5), (4, "G6", .25), (4.25, "F#6", .25), (4.5, "E6", .25), (4.75, "F#6", .25), (5, "A6", 1.6)], 5200, 0.46, 12, 0.55)
    frenzy(f, beat, [(1, ("D4", "F#4", "A4")), (3, ("B3", "D4", "F#4", "B4")), (5, ("D4", "A4", "D5", "F#5"))], 5500, 0.30, ("D7", "F#7"), 0.8, 1.7, 7, 0, 0.42)
    f.add("crystal", 5 * beat - FEST_AT, shatter(1.3, 57, 110), 0.55, send=0.1)
    lamps_out(b, lamp_off, True)
    return dict(cut=power_cut(0.09, 58), build=b.finish(0.5, 7000), burst=s.finish(0.9, 8500), fest=f.finish(0.8, 8500))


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


def g_quake(sec, seed=0, tau=0.7):
    """天地の割れる音（重い低音の落下＋岩の崩れ）。"""
    t = tvec(sec)
    f = 27.5 + 120 * np.exp(-t / 0.05) + 18 * np.exp(-t / 0.4)
    body = np.tanh(3.2 * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau))
    rock = lp(noise(sec, seed, "brown"), 420) * np.exp(-t / (tau * 0.9)) * (0.6 + 0.4 * np.abs(np.sin(2 * np.pi * 11 * t + 3 * np.sin(5 * t))))
    snap = hp(noise(sec, seed + 1), 1500) * np.exp(-t / 0.012)
    return body * 0.9 + rock * 1.4 + snap * 0.5


def g_sync(f, ratio, sec, seed=0, drive=4.0):
    """神の叫び: 硬い同期をかけた発振（親の周期ごとに子の波形を強制的に巻き戻す）。ratio を動かすと喉が裂けるように音色が変わる。"""
    up = 4
    m = n_of(sec) * up
    fr = np.interp(np.linspace(0, 1, m), np.linspace(0, 1, n_of(sec)), np.broadcast_to(np.asarray(f, dtype=float), (n_of(sec),)))
    ra = np.interp(np.linspace(0, 1, m), np.linspace(0, 1, n_of(sec)), np.broadcast_to(np.asarray(ratio, dtype=float), (n_of(sec),)))
    out = np.zeros(m)
    for d, g in ((0.9965, 0.5), (1.0, 0.7), (1.0035, 0.5)):
        p = (np.cumsum(fr * d) / (SR * up) + 0.13 * seed) % 1.0
        out += g * (2 * ((p * ra) % 1.0) - 1) * (1 - p * 0.5)
    x = dsp.signal.resample_poly(np.clip(out * drive * 0.5, -1, 1), 1, up)[: n_of(sec)]
    return hp(lp(x, 12500), 90)


def g_cry(f, sec, seed=0, r0=1.2, r1=4.6, snap=0.05):
    """神の声の 1 発（ギュイーン）。音程が跳ね上がりながら、同期の比が開いて閉じる。"""
    t = tvec(sec)
    fr = f * (1 - 0.7 * np.exp(-t / (snap * 0.4))) * 2 ** (0.9 / 12 * np.sin(2 * np.pi * 13.5 * t) * np.clip((t - snap * 1.6) / 0.06, 0, 1))
    ra = r0 + (r1 - r0) * np.minimum(t / snap, 1.0) - (r1 - r0) * 0.45 * np.clip((t - snap) / max(sec - snap, 0.01), 0, 1)
    return g_sync(fr, ra, sec, seed) * adsr(sec, 0.0008, 0.05, 0.85, min(0.08, sec * 0.3))


def g_strike(freqs, sec, tau, seed=0):
    """天罰の一打（同期波の和音を、岩の破裂と一緒に叩きつける）。"""
    t = tvec(sec)
    x = sum(g_sync(f * (1 + 0.09 * np.exp(-t / 0.015)), 2.0 + 1.5 * np.exp(-t / 0.08), sec, seed + i, 5.0) for i, f in enumerate(freqs)) / len(freqs) ** 0.5
    burst = bp(noise(sec, seed + 7), 900, 8000) * np.exp(-t / 0.035)
    return np.tanh((x * 0.8 + burst * 1.3) * np.exp(-t / tau) * 2.2)


def g_drum(kind, seed=0):
    """神域の太鼓と火花（kick / snare / spark）。"""
    if kind == "kick":
        t = tvec(0.22)
        return np.clip(4.5 * np.sin(2 * np.pi * np.cumsum(48 + 260 * np.exp(-t / 0.011)) / SR) * np.exp(-t / 0.07), -1, 1)
    if kind == "snare":
        t = tvec(0.20)
        return np.tanh(3.5 * (bp(noise(0.20, seed), 1100, 9000) * np.exp(-t / 0.06) + np.sin(2 * np.pi * np.cumsum(170 + 300 * np.exp(-t / 0.01)) / SR) * np.exp(-t / 0.05)))
    t = tvec(0.05)
    return hp(noise(0.05, seed), 6500, 3) * np.exp(-t / 0.013)


def g_storm(freqs, sec, step, seed=0):
    """光の雨（同期波の粒を 64 分音符で左右に撃ち続ける）。ステレオ。"""
    m = Mix(sec)
    ln = step * 1.6
    grains = [g_sync(f, 1.5 + 0.5 * (i % 4), ln, seed + i, 3.0) * np.exp(-tvec(ln) / (step * 0.6)) for i, f in enumerate(freqs)]
    for k in range(int((sec - ln) / step)):
        m.add(k * step, grains[(k * 5) % len(grains)], 0.55, 0.85 * np.sin(k * 2.1))
    return m.out()


def tier_top():
    """最上位（GOD'S DOMAIN）: 世界が書き換わる神降臨。D リディア、148BPM。専用素材のみ。

    ほかの段階（矩形波のキュイン）とは発振のしくみから変え、硬い同期の「叫び」を主役にする。
    """
    end = 1.8 - HUSH
    b = Stems(1.8)
    t = tvec(end)
    b.add("sub", 0, np.tanh(2 * np.sin(2 * np.pi * np.cumsum(sweep(55, 29, end, 1.5)) / SR)) * np.clip(t / 0.5, 0, 1) * ramp(end, 0.3, 1, 1.2), 0.5, send=0)
    times = heart_times(0.08, 0.44, 0.80, 1.70, 0.07)
    for i, h in enumerate(times):
        x = np.sin(2 * np.pi * np.cumsum(38 + 60 * np.exp(-tvec(0.3) / 0.018)) / SR) * np.exp(-tvec(0.3) / 0.075)
        b.add("sub", h, np.tanh(2.6 * x), 0.7 + 0.05 * i, send=0)
        b.add("synth", h, g_sync(587.3 * 2 ** (i / len(times)), 3.0, 0.05, i) * adsr(0.05, 0.001, 0.01, 0.9, 0.008), 0.24 + 0.02 * i, 0.3 * (-1) ** i, 0.05)
    b.add("impact", 0.3, lp(noise(end - 0.3, 61, "brown"), 300) * ramp(end - 0.3, 0.02, 1, 2.2), 0.7, send=0)
    tt, k = 0.8, 0                                                            # 巨大な天球の歯車
    while tt < 1.73:
        x01 = (tt - 0.8) / 0.93
        x = additive(210 * (1 + x01), [(1, 1), (2.3, .7), (3.9, .5), (6.1, .3)], 0.07, 90 + k) * decay(0.07, 0.016, 0.0005)
        b.add("metal", tt, np.tanh(3 * x), 0.35 + 0.35 * x01, 0.6 * (-1) ** k, 0.05)
        b.add("impact", tt, g_drum("snare", 80 + k), 0.10 + 0.22 * x01, send=0.03)
        tt += 1 / (7 * 7 ** x01)
        k += 1
    # 上がる叫びと下がる叫びが同時に進み、天地が離れていく
    L = end - 0.5
    b.add("beam", 0.5, g_sync(sweep(147, 1175, L, 1.6), sweep(1.3, 6.0, L), L, 1) * ramp(L, 0.02, 1, 1.8), 0.46, -0.3, 0.05)
    b.add("beam", 0.5, g_sync(sweep(1175, 294, L, 1.6), sweep(5.0, 1.5, L), L, 2) * ramp(L, 0.01, 0.6, 1.8), 0.26, 0.4, 0.05)
    b.add("rise", 0.8, hp(sweep_lp_fast(noise(end - 0.8, 64), 700, 14000, 1.0), 1500) * ramp(end - 0.8, 0.0, 1, 2.4), 0.36, send=0.03)
    b.add("choir", 0.35, g_voices(chord("D3", "A3", "D4"), end - 0.35, 66, a=0.9, r=0.01) * ramp(end - 0.35, 0.05, 1, 1.4)[:, None], 0.6, send=0.1)

    s = Stems(2.0)
    s.add("sub", 0, np.tanh(2.2 * np.sin(2 * np.pi * np.cumsum(29 + 90 * np.exp(-tvec(1.9) / 0.09)) / SR)) * np.exp(-tvec(1.9) / 0.6), 0.9, send=0)
    s.add("impact", 0, np.clip(1.8 * g_quake(1.8, 68, 0.45), -1, 1), 1.0, send=0.08)
    s.add("metal", 0, np.tanh(2.0 * g_gong(98, 2.0, 0.8, 69)), 0.45, send=0.12)
    s.add("metal", 0, np.tanh(2.5 * g_gong(620, 1.2, 0.3, 70)), 0.45, 0.3, 0.08)
    s.add("choir", 0, g_strike(chord("D3", "A3", "D4", "F#4", "A4"), 0.9, 0.28, 74), 1.0, send=0.10)
    s.add("choir", 0, np.tanh(3.0 * g_voices(chord("D4", "A4", "D5", "F#5"), 1.6, 75, 0.8, 0.01, 0.9)), 0.42, send=0.25)
    for i in range(9):                                                        # ギュギュギュギュ…（4 度と 5 度で跳ね上がる）
        f0 = 440 * 2 ** (((0, 5, 7, 12, 14, 17, 19, 21, 24)[i]) / 12)
        s.add("beam", 0.03 + i * 0.036, g_cry(f0, 0.034, i, 1.2, 4.0, 0.014), 0.55 + 0.03 * i, 0.6 * (-1) ** i, 0.05)
    s.add("beam", 0.36, g_cry(n("F#6"), 1.25, 21, 1.3, 3.4, 0.09) * ramp(1.25, 1, 0.1), 0.80, -0.25, 0.10)
    s.add("beam", 0.40, g_cry(n("A6"), 1.20, 22, 1.2, 2.6, 0.12) * ramp(1.20, 1, 0.1), 0.50, 0.35, 0.10)
    s.add("rise", 0.03, g_sync(sweep(147, 2960, 0.42, 0.7), sweep(4, 1.4, 0.42), 0.42, 5) * adsr(0.42, 0.005, 0.1, 0.9, 0.1), 0.42, 0.0, 0.05)
    s.add("crystal", 0.05, g_storm(chord("D6", "E6", "F#6", "G#6", "A6", "C#7", "D7", "F#7"), 1.5, 0.021, 72) * ramp(1.5, 1, 0.15)[:, None], 0.60, send=0.06)
    s.add("synth", 0, g_sync(n("D2"), 5.0 + 2.0 * np.sin(2 * np.pi * 9.25 * tvec(1.5)), 1.5, 73, 6.0) * adsr(1.5, 0.002, 0.3, 0.6, 0.7), 0.55, send=0.04)

    f = Stems(4.2)
    beat = 60 / 148
    prog = [(1, ("D3", "A3", "D4", "F#4"), 2), (3, ("E3", "B3", "E4", "G#4"), 1), (4, ("F#3", "C#4", "F#4", "A4"), 1), (5, ("G#3", "B3", "E4", "B4"), 1),
            (6, ("D3", "A3", "D4", "F#4", "A4"), 4)]
    drums = {k: g_drum(k, 600) for k in ("kick", "snare", "spark")}
    for k in range(28):                                                       # 拍 1〜8 を止まらずに走る（6 拍目からは倍打ち）
        at = (1 + k / 4) * beat - FEST_AT
        root = fs_root(prog, 1 + k / 4)
        if k % 4 == 0 or (k >= 12 and k % 2 == 0):
            f.add("impact", at, drums["kick"], 0.85, send=0)
            f.kicks.append(at)
        if k % 8 == 4 or 17 <= k < 20:
            f.add("impact", at, drums["snare"], 0.65, send=0.10)
        f.add("metal", at, drums["spark"], 0.34 if k % 4 == 2 else 0.2, 0.5 * (-1) ** k, 0)
        f.add("synth", at, g_sync(root * (2 if k % 2 else 1), 4.0 if k % 4 else 7.0, beat / 4 * 0.9, k, 5.0) * adsr(beat / 4 * 0.9, 0.001, 0.04, 0.7, 0.01), 0.44, send=0)
    for i, (bt, ch, ln) in enumerate(prog):
        at = bt * beat - FEST_AT
        fs = chord(*ch)
        last = i == len(prog) - 1
        g = 0.75 + 0.0625 * i
        L = ln * beat if not last else 1.7
        f.gaps.append(at)
        f.add("impact", at, np.clip(1.6 * g_quake(1.2 if last else 0.5, 610 + i, 0.4 if last else 0.12), -1, 1), 0.8 * g, send=0.06)
        f.add("sub", at, np.tanh(2 * np.sin(2 * np.pi * np.cumsum(36.7 + 50 * np.exp(-tvec(0.9) / 0.05)) / SR)) * np.exp(-tvec(0.9) / 0.26), 0.6 * g, send=0)
        f.add("metal", at, np.tanh(2.0 * g_gong(fs[0], 2.0 if last else 0.8, 0.9 if last else 0.3, 620 + i)), 0.30 * g, 0.3 * (-1) ** i, 0.12)
        f.add("choir", at, g_strike(fs, 1.0 if last else 0.42, 0.36 if last else 0.14, 630 + i), 0.85 * g, send=0.08)
        f.add("choir", at, np.tanh(3.0 * g_voices([x * 2 for x in fs], L, 640 + i, 0.8, 0.01, L * 0.4)), 0.36 * g, send=0.25)
        run = [x * o for o in (4, 8) for x in fs if x * o < 3200]
        f.add("crystal", at, g_storm(run, L, beat / 16, 650 + i) * (ramp(L, 1, 0.1) if last else np.ones(n_of(L)))[:, None], 0.46 * g, send=0.05)
        f.add("rise", max(0.0, at - 0.12), g_sync(sweep(400, 2400, 0.12), 2.5, 0.12, 660 + i), 0.40 * g, 0.5 * (-1) ** i, 0.04)
    # 神の旋律（リディアの #4 を踏み台に、段ごとに高みへ）
    line = [(1, "F#5", .5), (1.5, "A5", .25), (1.75, "D6", .25), (2, "C#6", .25), (2.25, "D6", .25), (2.5, "E6", .5), (3, "G#6", .5), (3.5, "E6", .25), (3.75, "G#6", .25),
            (4, "A6", .5), (4.5, "F#6", .25), (4.75, "A6", .25), (5, "B6", .5), (5.5, "G#6", .25), (5.75, "B6", .25), (6, "D7", 1.0)]
    for i, (bt, nm, ln) in enumerate(line):
        L = ln * beat * 0.95
        f.add("beam", bt * beat - FEST_AT, g_cry(n(nm), L, 670 + i, 1.4, 2.8, 0.02), 0.50, 0.0, 0.06)
        f.add("beam", bt * beat - FEST_AT, g_cry(n(nm) / 2, L, 690 + i, 1.4, 4.4, 0.02), 0.34, 0.3, 0.04)
    for k in range(8):                                                        # 降臨のあとも叫びがこだまする
        f.add("beam", (7 + k * 0.375) * beat - FEST_AT, g_cry(n("F#7" if k % 2 else "D7"), beat * 0.34, 710 + k, 1.3, 3.0, 0.03), 0.52 * 0.84 ** k, 0.6 * (-1) ** k, 0.10)
    lamps_out(b, g_lamp_off, True)
    return dict(cut=g_power_cut(), build=b.finish(0.7, 6500), burst=s.finish(1.2, 8000), fest=f.finish(1.2, 8000))


def fs_root(prog, bt):
    """拍 bt で鳴っている和音の、1 オクターブ下の根音。"""
    return n([ch[0] for b, ch, _ in prog if b <= bt + 1e-6][-1]) / 2


def top_lock() -> np.ndarray:
    """最上位のカチッ（巨大な錠の、低く硬い一打）。"""
    x = additive(1240, [(1, 1), (1.62, .8), (2.41, .6), (4.7, .5)], LOCK, 68) * decay(LOCK, 0.007, 0.0002)
    return fade(x + hp(noise(LOCK, 69), 3000) * decay(LOCK, 0.002, 0) * 0.6, 0.0, 0.004)


# 段階の一覧。hits は文字が着地する拍（解放からの拍数）。bgm_beat は BGM が入る拍。loud は最大 300ms の RMS の目標。
# 格が上がるほど、長く、大きく、闇が深くなる（D-057）。画面が消えるのは cut の音を持つ段階だけ。
TIERS = {
    "normal": dict(fn=tier_normal, label="通常当たり", bpm=140, phases=[0, 0, 0, 0.15, 0.25, 0.35], hits=[], bgm_beat=None, loud=-16.0),
    "bar": dict(fn=tier_bar, label="BAR", bpm=126, phases=[0.5, 0.7, 0.2, 0.4, 1.4, 0.7], hits=[1, 2.5, 4], bgm_beat=None, loud=-11.5, lamps=False),
    "seven": dict(fn=tier_seven, label="赤7", bpm=140, phases=[0.7, 0.9, 0.2, 0.4, 2.1, 1.2], hits=[1, 3, 5], bgm_beat=None, loud=-10.0),
    "rainbow": dict(fn=tier_rainbow, label="虹7", bpm=140, phases=[0.8, 1.0, 1.0, 0.4, 2.3, 1.5], hits=[1, 2, 3, 4, 5], bgm_beat=None, loud=-9.3),
    "rush": dict(fn=tier_rush, label="RUSH 突入", bpm=140, phases=[0.8, 1.0, 0.5, 0.4, 2.1, 1.5], hits=[1, 2, 4, 5], bgm_beat=7, loud=-9.7),
    "upper": dict(fn=tier_upper, label="上位 RUSH", bpm=140, phases=[0.8, 1.0, 1.2, 0.4, 2.4, 1.6], hits=[1, 3, 5], bgm_beat=7, loud=-8.6),
    "top": dict(fn=tier_top, label="最上位 RUSH", bpm=148, phases=[0.8, 1.0, 1.6, 0.4, 2.9, 2.1], hits=[1, 3, 4, 5, 6], bgm_beat=8, loud=-8.4),
}
BUILD_LOUD = -17.0       # 蓄積の最後の音量（解放との落差を作る）
CEIL = 10 ** (-1.2 / 20)


# 層の釣り合い（区間ごとの倍率）。耳は 2〜4kHz に敏感で低音に鈍いので、A 特性で見て「上昇音と突き抜ける音が主役、
# 低音は体に来る土台」になるように決めた。段階ごとの性格は TIER_GAIN で足す。
PART_GAIN = {
    "build": {"sub": 0.62, "metal": 1.0, "beam": 1.5, "rise": 1.5, "synth": 1.2, "reverb": 1.0},
    "burst": {"sub": 0.42, "impact": 0.62, "metal": 0.95, "beam": 1.25, "rise": 1.1, "crystal": 1.0, "synth": 0.9, "choir": 0.8, "reverb": 1.0},
    "fest": {"sub": 0.38, "impact": 0.80, "metal": 1.1, "beam": 1.05, "rise": 1.1, "crystal": 1.0, "synth": 0.85, "choir": 0.75, "reverb": 1.0},
}
TIER_GAIN = {
    "bar": {"sub": 1.7, "impact": 1.2, "beam": 0.7, "synth": 1.25},
}


def balance(stems: dict[str, np.ndarray], tier: str, part: str) -> dict[str, np.ndarray]:
    if tier == "normal":
        return stems
    return {k: v * PART_GAIN[part].get(k, 1.0) * TIER_GAIN.get(tier, {}).get(k, 1.0) for k, v in stems.items()}


def crush_gain(mix: np.ndarray, drive: float) -> np.ndarray:
    """合計を歪ませて音圧を稼ぐためのゲイン。全層へ同じ値を掛けるので、層の合計は「合計を歪ませた音」と一致する。"""
    m = uniform_filter1d(maximum_filter1d(np.max(np.abs(mix), axis=1), n_of(0.0015)), n_of(0.0015), mode="nearest") * drive
    return drive * np.tanh(m) / np.maximum(m, 1e-9)


def limit(stems: dict[str, np.ndarray], target: float) -> dict[str, np.ndarray]:
    """全層の合計で音量を合わせ、合計のピークが上限を超えないよう、全層へ同じゲインの動きを掛ける。"""
    mix = sum(stems.values())
    norm = 1.0 / max(float(np.max(np.abs(mix))), 1e-9)
    drive = 1.0
    for _ in range(12):                                     # 目標の音圧に届くまで、少しずつ強く潰す
        env = norm * crush_gain(mix * norm, drive)
        y = mix * env[:, None]
        m = np.max(np.abs(y), axis=1)
        need = np.minimum(1.0, CEIL / np.maximum(maximum_filter1d(m, n_of(0.003)), 1e-9))
        env = env * uniform_filter1d(need, n_of(0.003), mode="nearest")
        got = db(max_rms(mix * env[:, None]))
        if got > target - 0.2:
            break
        drive *= 10 ** (min(3.0, max(0.5, target - got)) / 20)
    env = env * min(1.0, 10 ** ((target - got) / 20))
    out = {k: v * env[:, None] for k, v in stems.items()}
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
        x = x[n_of(-at) if at < 0 else 0:]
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
        put(ph[0] + ph[1] - 1.8, bl)
        if "cut" in parts:                                  # 画面が消える音。静止の手前で必ず終わる
            ct = st(parts["cut"])
            ct = ct / np.max(np.abs(ct)) * 0.42
            files["cut"] = save(tier, "cut", {"beam": ct}, 0.0, 0.002)
            put(ph[0] + ph[1] - CUT, {"beam": ct})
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
    return {"label": s["label"], "bpm": s["bpm"], "phases": s["phases"], "blackout": "cut" in files, "lamps": LAMPS if "build" in files and s.get("lamps", True) else [], "hits": [round(h * beat, 4) for h in s["hits"]],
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
    score = {"lock": LOCK, "fest_at": FEST_AT, "cut": CUT, "layers": {k: {"bus": v[0], "label": v[1]} for k, v in LAYERS.items()}, "tiers": tiers}
    score_path.write_text(json.dumps(score, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    if len(want) == len(TIERS):
        REPORT.write_text("# 祝福演出の音素材の検証（自動生成: tools/audio/celebration.py）\n\n"
                          "数値の検証だけ。聴いての良し悪しは人間が判断する。無音は「カチッ」の手前までの長さと、その間の最大値。\n\n"
                          "| 段階 | 長さ（秒） | トゥルーピーク dBTP | 最大 300ms RMS dB | 解放前の無音 | 蓄積→解放の落差 dB | ファイル数 |\n"
                          "| --- | --- | --- | --- | --- | --- | --- |\n" + "\n".join(rows) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
