#!/usr/bin/env python3
"""PERFECT 魔法陣演出の音素材を作る（docs/PERFECT_SIGIL.md）。

人間から受け取った参考音源 tools/audio/source/Sigil.wav（4 秒）を場面ごとに切り分け、足りない層を合成して重ねる。
参考音源は E を主音にしているので、2 半音下げてゲームの主音 D にそろえる。

    python3 tools/audio/sigil.py        # assets/audio/sigil/*.wav と docs/reports/SIGIL_AUDIO_REPORT.md

止める間隔はプレイヤーしだいなので、1 本の長い音にはせず、停止ごとに鳴らせる独立した音にする。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.ndimage import maximum_filter1d, uniform_filter1d

sys.path.insert(0, str(Path(__file__).resolve().parent))
import celebration as C  # noqa: E402
from build_sfx import db, max_rms, read_wav, true_peak, write_wav  # noqa: E402
from dsp import (SR, Mix, bell, click, decay, fade, fm, glass, hardclip, hp, lp, metal, n_of, noise, noise_burst,  # noqa: E402
                 note, ramp, reverb, saturate, shelf_tame, sine, st, sub, sweep, sweep_lp_fast, tvec, widen)

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "tools/audio/source/Sigil.wav"
OUT = ROOT / "assets/audio/sigil"
REPORT = ROOT / "docs/reports/SIGIL_AUDIO_REPORT.md"

CEIL = 10 ** (-1.2 / 20)
TO_D = -2              # 参考音源（E）→ ゲームの主音（D）
LOCK_SEC = 0.095       # ロック音の長さ。100ms からの完全な無音に食い込ませない
STAMP = 0.20           # 解放から ALL PERFECT の文字が着地するまで（PerfectSigilConfig.title_at - release_at と同じ）
LOOP_SEC = 4.0


def shift(x: np.ndarray, semis: float) -> np.ndarray:
    """音程を変える（長さも変わる。テープの早回しと同じで、音が濁らない）。"""
    up = 1000
    down = int(round(up * 2 ** (semis / 12)))
    return signal.resample_poly(x, up, down, axis=0)


def cut(src: np.ndarray, a: float, b: float, fin: float = 0.001, fout: float = 0.02) -> np.ndarray:
    return fade(src[n_of(a) if a > 0 else 0: n_of(b)].copy(), fin, fout)


def tail(x: np.ndarray, start: float, tau: float) -> np.ndarray:
    """start 秒から自然に消えていく。"""
    t = np.arange(len(x)) / SR
    return x * np.where(t < start, 1.0, np.exp(-(t - start).clip(0) / tau))[:, None]


def level(x: np.ndarray, target: float) -> np.ndarray:
    """300ms の最大 RMS を target dB に合わせ、頂点は -1.2dBTP で抑える。"""
    x = shelf_tame(hp(x, 24.0), 11500.0, 0.8)
    for _ in range(6):
        x = x * 10 ** ((target - db(max_rms(x))) / 20)
        peak = np.max(np.abs(x), axis=1)
        need = np.minimum(1.0, CEIL * 0.97 / np.maximum(maximum_filter1d(peak, n_of(0.003)), 1e-9))
        x = x * uniform_filter1d(need, n_of(0.003), mode="nearest")[:, None]
    tp = true_peak(x)
    return x * min(1.0, CEIL / tp)


def outer(src):
    """第 1 停止: 金属の鍵が回り、澄んだ音が円を描くように駆け上がる。"""
    m = Mix(1.35)
    # 参考の駆け上がり（0.10〜0.92 秒）。低い持続音は抜いて、充填の音に回す
    m.add(0, tail(hp(shift(cut(src, 0.098, 0.92), TO_D), 380, 4), 0.62, 0.16), 1.0)
    m.add(0, click(0.01, 5, 2200, 11000), 0.5)
    m.add(0, metal(note("D6"), 0.5, 0.11, seed=8, bright=1.6), 0.34, -0.2)
    m.add(0.055, metal(note("A6"), 0.5, 0.10, seed=9, bright=1.5), 0.22, 0.3)
    # 円環を描く筆先が走る音（左から右へ一周）
    sec = 0.6
    w = hp(sweep_lp_fast(noise(sec, 12), 1800, 9000, 0.8), 1500) * np.sin(np.pi * np.linspace(0, 1, n_of(sec))) ** 1.5
    m.add(0, w, 0.16, np.sin(np.linspace(0, 2 * np.pi, n_of(sec))) * 0.8)
    # 古代文字が 1 つずつ点くカチカチ
    for i in range(12):
        m.add(0.05 + i * 0.045, click(0.006, 40 + i, 3000, 10000), 0.12 + 0.01 * i, 0.8 * np.sin(i / 12 * 2 * np.pi))
    m.add(0.5, bell(note("D7"), 0.8, 0.28, seed=4), 0.10)
    return level(m.out(), -19.0)


def inner(src):
    """第 2 停止: 同じ駆け上がりを 5 半音高く（未解決の和音のまま止めて「あと 1 回」にする）。下から打撃が 3 つ押し上げる。"""
    m = Mix(1.25)
    m.add(0, tail(hp(shift(cut(src, 0.298, 0.96), TO_D + 5), 500, 4), 0.42, 0.14), 0.85)
    m.add(0, tail(shift(cut(src, 1.303, 1.765), TO_D), 0.40, 0.08), 0.62)
    m.add(0, metal(note("G6"), 0.5, 0.10, seed=18, bright=1.7), 0.32, 0.25)
    for i, k in enumerate(("A6", "D7", "G7")):
        m.add(0.08 + 0.15 * i, glass(note(k), 0.5, 0.16, seed=20 + i), 0.20, (-0.6, 0.6, 0.0)[i])
    # 魔力が中央へ吸い込まれる
    sec = 0.55
    m.add(0.12, widen(hp(sweep_lp_fast(noise(sec, 22), 900, 9500, 1.4), 700) * ramp(sec, 0.02, 1.0, 2.2)) * 1.0, 0.13)
    m.add(0.12, C.kyuiii(sec, note("A4"), note("A6"), seed=23), 0.10)
    x = m.out()
    x[n_of(0.67):] *= np.exp(-np.arange(len(x) - n_of(0.67)) / SR / 0.16)[:, None]
    return level(x, -17.0)


def charge_loop(src):
    """充填: 参考の低い持続音（D2＋A3）を継ぎ目なく回し、うねりを足す。音程と音量は再生側が待ち時間に応じて上げる。"""
    n = n_of(LOOP_SEC)
    # 参考の持続音だけを取り出し、半分ずつ重ねて途切れない帯にする
    g = lp(shift(cut(src, 0.22, 0.98, 0.0, 0.0), TO_D), 320, 6)
    w = np.sin(np.pi * (np.arange(len(g)) + 0.5) / len(g)) ** 2
    # 粒の間隔を持続音の周期の整数倍にして、重なりで打ち消し合わないようにする
    hop = round(LOOP_SEC * SR / 10)
    per = SR / (82.41 * 2 ** (TO_D / 12))
    out = np.zeros((n, 2))
    for i in range(10):
        at = round(round(i * hop / per) * per)
        idx = (at + np.arange(len(g))) % n
        np.add.at(out, idx, g * w[:, None])
    t = np.arange(n) / SR
    q = lambda f: round(f * LOOP_SEC) / LOOP_SEC          # ループの長さで割り切れる周波数
    beat = 0.5 + 0.5 * np.cos(2 * np.pi * q(4.0) * t)
    low = sum(np.sin(2 * np.pi * q(f) * t + p) * a for f, a, p in ((36.7, 0.7, 0), (73.4, 0.8, 1), (73.75, 0.5, 2), (110.0, 0.25, 3)))
    low = np.tanh(low * (0.7 + 0.5 * beat)) * 0.22
    hum = sum(np.sin(2 * np.pi * q(f) * t + p) * a for f, a, p in ((587.3, 0.5, 0), (589.3, 0.5, 1), (880.0, 0.35, 2), (1174.7, 0.2, 3)))
    hum = hum * (0.35 + 0.65 * beat ** 2) * 0.035
    out = out * 0.7 + (low + hum)[:, None]
    pan = np.sin(2 * np.pi * q(0.5) * t)
    out[:, 0] += hum * pan * 0.6
    out[:, 1] -= hum * pan * 0.6
    out *= 10 ** ((-23.0 - db(max_rms(out))) / 20)
    return out


def lock(src):
    """第 3 停止: 全部の円環が噛み合って止まる「ガキンッ」。95ms で完全に切れる。"""
    m = Mix(LOCK_SEC)
    m.add(0, shift(cut(src, 1.303, 1.40), TO_D)[: n_of(LOCK_SEC)], 0.5)
    m.add(0, C.crack(3, 1175.0, LOCK_SEC)[: n_of(LOCK_SEC)], 0.8)
    m.add(0, C.zudon(LOCK_SEC, 210, 60, 0.03, 4.0, 5)[: n_of(LOCK_SEC)], 0.7)
    m.add(0.034, metal(1760, 0.06, 0.02, seed=6, bright=2.0), 0.5, 0.2)
    m.add(0.052, click(0.008, 9, 2500, 12000), 0.8)
    m.add(0.052, metal(2349, 0.043, 0.016, seed=7, bright=2.2), 0.7)
    x = level(m.out()[: n_of(LOCK_SEC)], -13.0)
    return fade(x, 0.0, 0.022)


def release(src):
    """解放: 参考の爆発（2.00 秒〜）に、重低音・突き抜ける電子音・金属と水晶の余韻を足す。0.2 秒後に文字が着地する。"""
    m = Mix(2.6)
    m.add(0, shift(cut(src, 1.999, 4.0, 0.0, 0.2), TO_D), 1.0)
    m.add(0, C.zudon(1.3, 190, 34, 0.32, 5.0, 11), 0.75)
    m.add(0, C.crack(12, 1480.0, 0.5), 0.55)
    m.add(0, C.orch_hit([note(k) for k in ("D3", "A3", "D4", "F#4", "A4", "D5")], 0.7, 13, 0.22), 0.45)
    # 突き抜ける高音（キュキュキュイーン）
    m.add(0.0, C.kyukyu(3, 0.045, note("D6"), note("D7"), 0.62, seed=14), 0.42)
    m.add(0.13, C.pulse_arp([note(k) for k in ("D6", "F#6", "A6", "D7", "A6", "F#6")], 0.8, 0.032, 15) * ramp(0.8, 1.0, 0.05, 0.7)[:, None], 0.20)
    # 文字の着地
    m.add(STAMP, C.zudon(0.5, 230, 55, 0.10, 4.0, 16), 0.50)
    m.add(STAMP, metal(note("D5"), 1.4, 0.45, seed=17, bright=1.4), 0.34)
    m.add(STAMP, C.crack(19, 2100.0, 0.3), 0.32)
    # 破片と水晶が左右へ飛び散る余韻
    r = np.random.default_rng(21)
    keys = [note(k) for k in ("D6", "F#6", "A6", "B6", "D7", "F#7", "A7")]
    for i in range(34):
        at = 0.10 + 1.5 * (i / 34) ** 1.5 + r.uniform(0, 0.03)
        f = glass if i % 2 else metal
        m.add(at, f(keys[r.integers(7)], 0.5, 0.13, seed=50 + i), 0.17 * (1 - i / 40), r.uniform(-0.95, 0.95))
    for k, p in (("D6", -0.4), ("A6", 0.4), ("D7", 0.0)):
        m.add(0.02, bell(note(k), 2.3, 0.75, seed=30), 0.13, p)
    # 魔力が敵へ流れ込む
    sec = 0.42
    m.add(0.10, hp(sweep_lp_fast(noise(sec, 24), 700, 10000, 1.2), 500) * ramp(sec, 0.05, 1.0, 1.8), 0.26)
    x = m.out()
    x = x + 0.10 * (reverb(x, 1.0, 1.1, 7000, seed=5, predelay=0.02)[: len(x)] - x)
    return fade(level(np.tanh(x * 1.15), -10.0), 0.0, 0.25)


def breaking(src):
    """途切れたとき: 薄いガラスがほどけて、下へ散っていく。責める音にしない（低いブザー・不協和音は使わない）。"""
    m = Mix(0.95)
    m.add(0, noise_burst(0.05, 3000, 9000, 0.010, 61), 0.22)
    r = np.random.default_rng(62)
    for i, k in enumerate(("A6", "F#6", "E6", "D6", "B5", "A5", "D5")):
        m.add(0.015 + 0.055 * i + r.uniform(0, 0.01), glass(note(k), 0.5, 0.12, seed=63 + i), 0.34 * 0.86 ** i, r.uniform(-0.7, 0.7))
    x = m.out()
    x = x + 0.22 * (reverb(x, 1.0, 0.6, 6000, seed=6)[: len(x)] - x)
    return fade(level(lp(x, 9000), -27.0), 0.0, 0.2)


SOUNDS = {
    "sigil_outer": (outer, "第1停止 外周の展開", "0.10〜0.92 秒の駆け上がり", "金属の鍵・筆先の走る音・文字の点灯"),
    "sigil_inner": (inner, "第2停止 内周の展開（5 半音高い）", "0.30〜0.96 秒の駆け上がり、1.30〜1.76 秒の 3 打", "水晶・吸い込み"),
    "sigil_charge_loop": (charge_loop, "充填（ループ）", "0.22〜0.98 秒の持続低音", "うねり・D の倍音"),
    "sigil_lock": (lock, "第3停止 円環のロック", "1.30〜1.40 秒の打撃", "金属の破裂・錠の音"),
    "sigil_release": (release, "解放", "2.00〜4.00 秒の爆発と余韻", "重低音・突き抜ける電子音・文字の着地・破片"),
    "sigil_break": (breaking, "途切れ", "（参考に該当する音がないため新規）", "すべて新規"),
}


def main() -> None:
    src = read_wav(SOURCE)
    rows = []
    for name, (fn, what, used, new) in SOUNDS.items():
        x = fn(src)
        write_wav(OUT / f"{name}.wav", np.clip(x, -1, 1))
        first = int(np.argmax(np.max(np.abs(x), axis=1) > 0.02)) / SR * 1000
        row = f"| `{name}` | {what} | {len(x) / SR:.3f} | {db(true_peak(x)):.1f} | {db(max_rms(x)):.1f} | {first:.1f} | {used} | {new} |"
        rows.append(row)
        print(row)
    REPORT.write_text("""# PERFECT 魔法陣演出の音素材（自動生成: tools/audio/sigil.py）

数値の検証だけ。聴いての良し悪しは人間が判断する。参考音源は人間から受け取った `Sigil.wav`（主音 E）を 2 半音下げて使った。

| 音源 | 場面 | 長さ（秒） | トゥルーピーク dBTP | 最大 300ms RMS dB | 立ち上がり ms | 参考音源から使った部分 | 新しく足した層 |
| --- | --- | --- | --- | --- | --- | --- | --- |
""" + "\n".join(rows) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
