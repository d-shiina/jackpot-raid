"""3D 戦闘の効果音を合成する（振り・斬撃・落雷・大槌・溜め・駆け込み・防御・被弾・大爆発）。

    python3 tools/audio/battle_sfx.py     # 要 numpy scipy。そのあと --import

書き出し先は audio/sfx/。既存の曲・音源は使っていない。当たる瞬間はどれもファイルの先頭（振りと溜めは盛り上がりの途中で当たる）。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import dsp  # noqa: E402
import sounds as S  # noqa: E402
from build_sfx import finish, write_wav  # noqa: E402
from dsp import Mix, decay, fit, glass, n_of, note, sparkle  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "audio/sfx"


def _whoosh(sec, f0, f1, peak, seed, sharp=3.0):
    """風を切る音: 帯域が動く雑音に、山なりの音量。"""
    x = dsp.noise(sec, seed)
    n = len(x)
    out = np.zeros(n)
    edges = np.linspace(0, n, 25).astype(int)
    for i in range(24):
        f = f0 * (f1 / f0) ** (i / 23)
        band = dsp.bp(x, f * 0.7, min(f * 1.5, 16000))
        w = np.interp(np.arange(n), [edges[i] - n / 24, (edges[i] + edges[i + 1]) / 2, edges[i + 1] + n / 24], [0, 1, 0])
        out += band * w
    t = np.arange(n) / n
    return out * np.where(t < peak, (t / peak) ** sharp, np.exp(-(t - peak) * 7))


def _ring(f, sec, tau, seed):
    """刃の鳴り。"""
    return dsp.metal(f, sec, tau, seed=seed)


def battle_swing():
    m = Mix(0.4)
    m.add(0.0, _whoosh(0.30, 700, 4200, 0.35, 9001), 0.9, -0.3)
    m.add(0.02, _whoosh(0.26, 2200, 7800, 0.35, 9002), 0.4, 0.3)
    return fit(m.out(), 0.34)


def battle_swing_heavy():
    m = Mix(0.7)
    m.add(0.0, _whoosh(0.52, 160, 1300, 0.45, 9011, 2.2), 1.0, -0.2)
    m.add(0.03, _whoosh(0.46, 480, 2600, 0.45, 9012, 2.6), 0.5, 0.25)
    return fit(m.out(), 0.6)


def battle_slash():
    m = Mix(0.8)
    m.add(0.0, dsp.noise_burst(0.10, 1800, 9500, 0.022, 9021), 0.75)
    m.add(0.0, _whoosh(0.22, 6500, 1500, 0.06, 9022), 0.6, 0.3)
    m.add(0.0, S._hot_kick(0.16, 260, 78, 0.05, 2.6), 0.55)
    m.add(0.004, _ring(2350, 0.6, 0.16, 9023), 0.16, -0.2)
    for i in range(5):
        m.add(0.03 + 0.022 * i, S._tick(0.02, 9030 + i, 2600 + 700 * i), 0.14, -0.6 + 0.3 * i)
    return fit(m.out(), 0.7)


def battle_slash_heavy():
    m = Mix(1.3)
    m.add(0.0, dsp.noise_burst(0.16, 900, 8500, 0.04, 9041), 0.8)
    m.add(0.0, S._hot_kick(0.42, 210, 44, 0.14, 3.6), 0.95)
    m.add(0.0, _whoosh(0.36, 5200, 700, 0.05, 9042), 0.6)
    m.add(0.006, _ring(1480, 1.0, 0.30, 9043), 0.20, 0.2)
    m.add(0.05, _rubble(0.7, 9044, 26), 0.32)
    return fit(dsp.reverb(m.out(), 0.12, 0.8), 1.2)


def _rubble(sec, seed, count):
    """石のかけらが散る。"""
    r = dsp.rng(seed)
    m = Mix(sec + 0.2)
    for i in range(count):
        t = sec * r.random() ** 1.7
        f = 300 + 1500 * r.random()
        m.add(t, dsp.noise_burst(0.06, f, f * 3.2, 0.010 + 0.018 * r.random(), seed + i), 0.5 * (1 - t / sec) + 0.1, r.uniform(-0.8, 0.8))
    return m.out()


def battle_smash():
    m = Mix(2.0)
    m.add(0.0, S._hot_kick(0.7, 170, 34, 0.24, 5.0), 1.0)
    m.add(0.0, dsp.sub(1.1, 41, 0.42, 0.002), 0.6)
    m.add(0.0, dsp.noise_burst(0.35, 140, 5200, 0.09, 9051), 0.8)
    m.add(0.025, _rubble(1.2, 9052, 54), 0.5)
    m.add(0.03, dsp.lp(dsp.noise(1.4, 9053), 420) * decay(1.4, 0.36), 0.5)
    return fit(dsp.reverb(dsp.saturate(m.out(), 1.6), 0.18, 1.3), 1.9)


def battle_thunder():
    m = Mix(2.4)
    r = dsp.rng(9060)
    for i in range(9):   # 裂ける音: 不規則な連打が一気に落ちる
        m.add(0.012 * i + 0.006 * r.random(), dsp.noise_burst(0.09, 1400 + 500 * r.random(), 12000, 0.012 + 0.012 * r.random(), 9061 + i), 0.75 - 0.05 * i, r.uniform(-0.7, 0.7))
    m.add(0.02, dsp.hardclip(dsp.bp(dsp.noise(0.5, 9071), 300, 3800) * decay(0.5, 0.09), 5.0), 0.45)
    m.add(0.03, S._hot_kick(0.6, 150, 36, 0.22, 4.0), 0.85)
    rumble = dsp.lp(dsp.noise(2.2, 9072), 240, 3)
    wob = 0.55 + 0.45 * np.interp(np.arange(len(rumble)), np.linspace(0, len(rumble), 26), r.random(26))
    m.add(0.05, rumble * wob * decay(2.2, 0.65, 0.02), 1.5)
    for i in range(12):   # 残る放電
        m.add(0.22 + 0.55 * r.random(), S._tick(0.012, 9080 + i, 4200 + 3000 * r.random()), 0.16, r.uniform(-0.9, 0.9))
    return fit(dsp.reverb(m.out(), 0.16, 1.6), 2.3)


def battle_charge():
    """力が集まる: 昇る雑音と、うねる和音。0.75 秒で頂点、そのまま断ち切れる。"""
    sec = 0.95
    m = Mix(1.2)
    up = np.linspace(0, 1, n_of(sec)) ** 1.8
    m.add(0.0, _whoosh(sec, 240, 5200, 0.93, 9091, 1.8), 0.7)
    for i, n in enumerate(["D3", "A3", "D4"]):
        f = note(n) * 2 ** (np.linspace(0, 1, n_of(sec)) ** 2 * (7 / 12))
        m.add(0.0, dsp.lp(dsp.saw(f, None, 9092 + i), 2600) * up, 0.20, -0.4 + 0.4 * i)
    m.add(0.1, sparkle(sec - 0.1, 80, 2600, 8200, seed=9095, tau=0.03) * np.linspace(0, 1, n_of(sec - 0.1))[:, None], 0.22)
    return fit(m.out(), 1.0)


def battle_dash():
    m = Mix(0.5)
    m.add(0.0, dsp.thump(0.12, 150, 60, 0.04), 0.6)
    m.add(0.0, dsp.noise_burst(0.10, 200, 2400, 0.03, 9101), 0.4)
    m.add(0.0, _whoosh(0.40, 420, 2600, 0.30, 9102, 1.6), 0.8)
    return fit(m.out(), 0.45)


def battle_summon():
    m = Mix(1.0)
    m.add(0.0, dsp.reverse(_whoosh(0.22, 3000, 400, 0.1, 9111)), 0.5)
    m.add(0.18, _ring(196, 0.8, 0.28, 9112), 0.45)
    m.add(0.18, S._hot_kick(0.3, 130, 50, 0.1, 2.5), 0.6)
    m.add(0.20, glass(note("D5"), 0.6, 0.18, seed=9113), 0.12, 0.3)
    return fit(m.out(), 0.95)


def battle_guard_up():
    m = Mix(1.0)
    m.add(0.0, dsp.noise_burst(0.10, 700, 5200, 0.03, 9121), 0.3)
    m.add(0.0, _ring(330, 0.9, 0.34, 9122), 0.35)
    for i, n in enumerate(["D5", "A5", "D6"]):
        m.add(0.03 * i, glass(note(n), 0.8, 0.24, seed=9123 + i), 0.24, -0.3 + 0.3 * i)
    return fit(dsp.reverb(m.out(), 0.14, 0.9), 1.0)


def battle_buff():
    m = Mix(1.1)
    for i, n in enumerate(["D4", "A4", "D5", "F#5", "A5"]):
        m.add(0.045 * i, glass(note(n), 0.8, 0.22, seed=9131 + i), 0.24, -0.4 + 0.2 * i)
    m.add(0.0, _whoosh(0.7, 400, 4800, 0.55, 9137, 1.6), 0.35)
    return fit(m.out(), 1.05)


def power_release():
    """起動核が開いて力が放たれる: 金具の外れる音 → 昇っていく風と、澄んだ和音。"""
    m = Mix(1.3)
    m.add(0.0, dsp.thump(0.25, 170, 52, 0.08), 0.55)
    m.add(0.0, _ring(392, 0.6, 0.14, 9401), 0.16)
    m.add(0.03, _whoosh(0.85, 260, 5200, 0.62, 9402, 1.5), 0.55)
    for i, n in enumerate(["D4", "A4", "E5", "A5", "D6"]):
        m.add(0.05 + 0.06 * i, glass(note(n), 0.9, 0.26, seed=9403 + i), 0.17, -0.6 + 0.3 * i)
    m.add(0.10, sparkle(0.9, 70, 3000, 9000, seed=9409, tau=0.04) * np.linspace(1, 0, n_of(0.9))[:, None], 0.16)
    return fit(dsp.reverb(m.out(), 0.22, 1.2), 1.25)


def power_receive():
    """受け取った力が武器に宿る: 低い一打と、刃の鳴り、広がる和音。"""
    m = Mix(1.7)
    m.add(0.0, S._hot_kick(0.42, 180, 44, 0.14, 3.4), 0.85)
    m.add(0.0, dsp.sub(0.8, 73.4, 0.30, 0.002), 0.35)
    m.add(0.0, dsp.noise_burst(0.16, 900, 7600, 0.045, 9421), 0.40)
    m.add(0.01, _ring(740, 1.3, 0.42, 9422), 0.22, 0.15)
    for i, n in enumerate(["D4", "A4", "D5", "F#5", "A5"]):
        m.add(0.02 * i, glass(note(n), 1.2, 0.40, seed=9423 + i), 0.19, -0.5 + 0.25 * i)
    m.add(0.05, _whoosh(0.6, 3600, 500, 0.12, 9429, 1.4), 0.30)
    return fit(dsp.reverb(m.out(), 0.20, 1.3), 1.6)


def battle_block():
    """防ぎ切った: 硬い金属の跳ね返り。"""
    m = Mix(1.2)
    m.add(0.0, S._hot_kick(0.22, 240, 90, 0.06, 3.0), 0.6)
    m.add(0.0, _ring(620, 1.0, 0.26, 9141), 0.5, -0.1)
    m.add(0.003, _ring(1740, 0.9, 0.18, 9142), 0.26, 0.2)
    m.add(0.0, dsp.noise_burst(0.07, 2400, 10000, 0.014, 9143), 0.5)
    return fit(dsp.reverb(m.out(), 0.12, 0.8), 1.1)


def battle_hurt():
    m = Mix(0.8)
    m.add(0.0, S._hot_kick(0.34, 190, 48, 0.11, 4.4), 0.95)
    m.add(0.0, dsp.noise_burst(0.14, 260, 3600, 0.035, 9151), 0.65)
    m.add(0.03, _rubble(0.4, 9152, 12), 0.25)
    return fit(m.out(), 0.7)


def battle_finale():
    """遅れて来る大爆発: 0.06 秒の吸い込み → 三段の爆音 → 和音の残響。"""
    m = Mix(3.4)
    m.add(0.0, S._hot_kick(0.9, 210, 30, 0.32, 6.0), 1.0)
    m.add(0.0, dsp.sub(1.8, 36.7, 0.7, 0.002), 0.75)
    m.add(0.0, dsp.noise_burst(0.6, 120, 9000, 0.14, 9161), 0.9)
    for i, t in enumerate((0.11, 0.24)):
        m.add(t, S._hot_kick(0.5, 150, 40, 0.16, 4.0), 0.6 - 0.15 * i, -0.4 + 0.8 * i)
        m.add(t, dsp.noise_burst(0.4, 200, 6000, 0.09, 9162 + i), 0.5, 0.4 - 0.8 * i)
    m.add(0.05, _rubble(1.8, 9165, 80), 0.45)
    m.add(0.0, S._crash(1.8, 9166), 0.30)
    m.add(0.03, S._stab([note(n) for n in ("D3", "A3", "D4", "F#4", "A4")], 1.0, seed=9167, drive=2.4), 0.34)
    m.add(0.2, sparkle(2.0, 60, 3000, 9000, seed=9168, tau=0.05) * decay(2.0, 0.8)[:, None], 0.16)
    return fit(dsp.reverb(m.out(), 0.22, 2.0), 3.2)


def rare_lever():
    """誰も触れていない起動核が鳴る: 歯車が逆に噛み、音程の合わない鐘が一度だけ響く。"""
    m = Mix(1.5)
    m.add(0.0, S._hot_kick(0.4, 90, 34, 0.14, 2.2), 0.8)
    for i in range(6):
        m.add(0.05 + 0.055 * i + 0.006 * i * i, S._tick(0.02, 9201 + i, 1400 + 260 * i), 0.30, (-1) ** i * 0.5)
    m.add(0.30, dsp.reverse(_whoosh(0.35, 2600, 300, 0.1, 9210)), 0.45)
    m.add(0.62, _ring(note("C#4"), 0.9, 0.34, 9211), 0.34, -0.3)
    m.add(0.62, _ring(note("G4") * 1.018, 0.9, 0.30, 9212), 0.30, 0.3)
    m.add(0.60, dsp.sub(0.8, 41.2, 0.3, 0.01), 0.5)
    return fit(dsp.reverb(m.out(), 0.25, 1.6), 1.5)


def rare_appear():
    """乱入: 深い一撃と金属の震え、上へ駆けのぼる金の粒。"""
    m = Mix(2.4)
    m.add(0.0, S._hot_kick(0.8, 180, 34, 0.28, 5.0), 1.0)
    m.add(0.0, S._crash(1.3, 9221), 0.28)
    m.add(0.0, _ring(147, 1.6, 0.55, 9222), 0.45)
    m.add(0.02, S._stab([note(n) for n in ("D3", "G#3", "C4", "F4")], 1.1, seed=9223, drive=2.0), 0.36)
    for i, n in enumerate(["D5", "G#5", "C6", "D6", "G#6"]):
        m.add(0.30 + 0.07 * i, glass(note(n), 0.8, 0.22, seed=9224 + i), 0.16, -0.5 + 0.25 * i)
    m.add(0.3, sparkle(1.6, 70, 3200, 9400, seed=9230, tau=0.04) * decay(1.6, 0.6)[:, None], 0.18)
    return fit(dsp.reverb(m.out(), 0.22, 1.8), 2.3)


def overkill():
    """余りのダメージ: 割れる音のあと、金貨が跳ねて散る。"""
    m = Mix(1.7)
    m.add(0.0, S._hot_kick(0.5, 200, 44, 0.18, 4.5), 0.9)
    m.add(0.0, dsp.noise_burst(0.25, 400, 9000, 0.06, 9241), 0.6)
    m.add(0.03, S._stab([note(n) for n in ("D4", "F#4", "A4", "D5")], 0.7, seed=9242, drive=1.8), 0.32)
    r = np.random.default_rng(9243)
    for i in range(22):
        f = note(["D6", "F#6", "A6", "D7"][i % 4]) * r.uniform(0.99, 1.01)
        m.add(0.10 + 1.0 * (i / 22) ** 1.3, glass(f, 0.35, 0.07, seed=9244 + i), 0.13 * (1.0 - 0.6 * i / 22), r.uniform(-0.8, 0.8))
    return fit(dsp.reverb(m.out(), 0.14, 1.0), 1.6)


def ult_leap():
    """天翔斬の跳躍: 踏み切りの一撃と、空へ伸びる風、澄んだ刃鳴り。"""
    m = Mix(1.2)
    m.add(0.0, S._hot_kick(0.35, 190, 48, 0.11, 3.4), 0.9)
    m.add(0.0, _rubble(0.5, 9301, 18), 0.30)
    m.add(0.02, _whoosh(0.70, 300, 6400, 0.55, 9302, 2.0), 0.85, -0.2)
    m.add(0.30, _ring(note("A5"), 0.8, 0.26, 9303), 0.20, 0.3)
    return fit(dsp.reverb(m.out(), 0.16, 1.0), 1.1)


def ult_slash():
    """天翔斬の 1 太刀: 短く鋭い。続けて鳴らすので低い音は控えめ。"""
    m = Mix(0.5)
    m.add(0.0, dsp.noise_burst(0.07, 2600, 12000, 0.014, 9311), 0.8)
    m.add(0.0, _whoosh(0.18, 8800, 2100, 0.05, 9312), 0.6, 0.3)
    m.add(0.0, S._hot_kick(0.10, 300, 110, 0.03, 2.2), 0.42)
    m.add(0.003, _ring(3100, 0.4, 0.10, 9313), 0.20, -0.3)
    return fit(m.out(), 0.45)


def ult_dive():
    """天翔斬の締め: 急降下から大地を割る。"""
    m = Mix(2.4)
    m.add(0.0, S._hot_kick(0.7, 230, 34, 0.24, 5.2), 1.0)
    m.add(0.0, dsp.sub(1.2, 41.2, 0.45, 0.002), 0.6)
    m.add(0.0, dsp.noise_burst(0.4, 300, 10000, 0.09, 9321), 0.85)
    m.add(0.0, _whoosh(0.4, 7800, 500, 0.04, 9322), 0.7)
    m.add(0.01, _ring(note("D5"), 1.6, 0.5, 9323), 0.26, -0.2)
    m.add(0.01, _ring(note("A5"), 1.6, 0.42, 9324), 0.18, 0.2)
    m.add(0.04, _rubble(1.3, 9325, 54), 0.42)
    m.add(0.02, S._stab([note(n) for n in ("D3", "A3", "D4", "A4")], 0.9, seed=9326, drive=2.0), 0.28)
    return fit(dsp.reverb(m.out(), 0.18, 1.4), 2.3)


def meteor_chant():
    """メテオの詠唱: 低い唸りの上で、硝子の音が 1 つずつ重なって魔法陣が開く。"""
    m = Mix(2.2)
    n = n_of(1.9)
    t = np.arange(n) / 48000
    swell = np.clip(t / 1.2, 0, 1) ** 1.6 * np.clip((1.9 - t) / 0.4, 0, 1)
    drone = sum(np.sin(2 * np.pi * note(k) * t * d) for k in ("D2", "A2", "D3") for d in (1.0, 1.006)) / 6
    m.add(0.0, drone * swell, 0.55)
    m.add(0.0, dsp.bp(dsp.noise(1.9, 9331), 380, 1500)[:n] * swell, 0.24)
    for i, k in enumerate(("D5", "F5", "A5", "C6", "E6", "A6")):
        m.add(0.10 + 0.21 * i, glass(note(k), 1.2, 0.34, seed=9332 + i), 0.20, -0.6 + 0.24 * i)
    m.add(0.5, sparkle(1.5, 60, 3200, 9600, seed=9340, tau=0.04), 0.12)
    return fit(dsp.reverb(m.out(), 0.28, 1.9), 2.1)


def meteor_fall():
    """落下: 空を裂く轟きが低くなりながら近づく。着弾の直前で途切れる（0.9 秒）。"""
    m = Mix(1.0)
    n = n_of(0.9)
    t = np.arange(n) / 48000
    up = (t / 0.9) ** 2.2
    m.add(0.0, dsp.lp(dsp.noise(0.9, 9341), 900)[:n] * up, 1.0, -0.2)
    m.add(0.0, dsp.bp(dsp.noise(0.9, 9342), 900, 5200)[:n] * up, 0.45, 0.3)
    f = 1500 * (0.16 ** (t / 0.9))
    m.add(0.0, np.sin(2 * np.pi * np.cumsum(f) / 48000) * up * 0.8, 0.22)
    return fit(m.out(), 0.92)


def meteor_impact():
    """着弾: 地の底まで届く爆発、砕ける岩、遅れて広がる衝撃波。"""
    m = Mix(3.8)
    m.add(0.0, S._hot_kick(1.1, 170, 26, 0.40, 6.4), 1.0)
    m.add(0.0, dsp.sub(2.2, 32.7, 0.9, 0.002), 0.85)
    m.add(0.0, dsp.noise_burst(0.8, 70, 7800, 0.20, 9351), 0.95)
    m.add(0.13, S._hot_kick(0.7, 120, 34, 0.24, 4.4), 0.55, -0.4)
    m.add(0.28, S._hot_kick(0.6, 100, 32, 0.22, 4.0), 0.42, 0.4)
    m.add(0.05, _rubble(2.4, 9352, 110), 0.52)
    m.add(0.16, _whoosh(1.1, 1900, 120, 0.12, 9353, 1.6), 0.70)
    m.add(0.0, S._crash(1.6, 9354), 0.20)
    m.add(0.05, S._stab([note(k) for k in ("D2", "A2", "F3", "D4")], 1.4, seed=9355, drive=2.2), 0.26)
    return fit(dsp.reverb(m.out(), 0.26, 2.4), 3.7)


def magic_shot():
    """星の弾: 杖の先から放つ、短い硝子の音と息。"""
    m = Mix(0.6)
    m.add(0.0, _whoosh(0.24, 900, 5600, 0.35, 9361), 0.55)
    m.add(0.0, glass(note("A5"), 0.4, 0.10, seed=9362), 0.34, -0.2)
    m.add(0.05, glass(note("E6"), 0.4, 0.12, seed=9363), 0.26, 0.3)
    return fit(dsp.reverb(m.out(), 0.12, 0.6), 0.5)


def magic_hit():
    """星の弾が弾ける。"""
    m = Mix(0.9)
    m.add(0.0, S._hot_kick(0.22, 240, 70, 0.07, 3.0), 0.7)
    m.add(0.0, dsp.noise_burst(0.14, 1200, 9000, 0.03, 9371), 0.55)
    for i, k in enumerate(("D6", "A5", "F6")):
        m.add(0.01 + 0.03 * i, glass(note(k), 0.6, 0.14, seed=9372 + i), 0.24, -0.4 + 0.4 * i)
    m.add(0.02, sparkle(0.7, 70, 3600, 9800, seed=9376, tau=0.04) * decay(0.7, 0.25)[:, None], 0.18)
    return fit(dsp.reverb(m.out(), 0.12, 0.7), 0.85)


if __name__ == "__main__":
    for fn in (battle_swing, battle_swing_heavy, battle_slash, battle_slash_heavy, battle_smash, battle_thunder, battle_charge, battle_dash,
               battle_summon, battle_guard_up, battle_buff, battle_block, battle_hurt, battle_finale, rare_lever, rare_appear, overkill,
               ult_leap, ult_slash, ult_dive, meteor_chant, meteor_fall, meteor_impact, magic_shot, magic_hit, power_release, power_receive):
        x, _ = finish(fn(), {"id": fn.__name__, "cat": "役成立", "loop": False, "hot": True})
        write_wav(OUT / f"{fn.__name__}.wav", x)
        print(f"{fn.__name__:22s} {len(x) / 48000:.2f}s  peak {abs(x).max():.2f}")
