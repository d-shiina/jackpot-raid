"""Slot the Spire の効果音の設計図。1 関数 = 1 音源。

音の高さは D（レ）を主音にそろえる。停止音・先告知・確定音・RUSH の和音がすべて
同じ調に乗るので、続けて鳴っても濁らず「音が完成していく」ように聞こえる。

@sound の引数:
  id       ゲームから鳴らす音 ID（ファイル名）
  cat      分類（サウンドテストの見出し、正規化の目標値）
  bus      Godot の Audio Bus
  desc     説明（サウンドテストに表示）
  group    同じ用途の候補をまとめる名前（A/B 比較・採用の単位）
  loop     ループ音源か
  markers  演出と合わせる時刻 [(秒, 名前)]（サウンドテストの「VFX 同期」で使う）
"""
from __future__ import annotations

import numpy as np

from dsp import (SR, Mix, lay, shepard, bloom, hardclip, bitcrush, supersaw, presence, siren, roll, adsr, bell, bp, click, decay, delay, fade, fit, fm, glass, glide, hp, lp,
                 metal, n_of, noise, noise_burst, note, pan, ramp, resonator, reverb, reverse, saturate,
                 saw, semi, silence_gap, sine, sparkle, square, st, sub, sweep, sweep_lp_fast, thump,
                 triangle, tvec, vibrato, widen, additive)

REGISTRY: list[dict] = []


def sound(id, cat, bus, desc, group=None, loop=False, markers=None, default=False, hot=False):
    """hot=True は「パチスロ全開」版。音圧を上げ、高域を削りすぎない仕上げにする。"""
    def deco(fn):
        REGISTRY.append(dict(id=id, cat=cat, bus=bus, desc=desc, group=group or id, loop=loop,
                             markers=markers or [], default=default, hot=hot, fn=fn))
        return fn
    return deco


# 主な音高（D を主音に）
D4, Fs4, A4 = note("D4"), note("F#4"), note("A4")
D5, E5, Fs5, G5, A5, B5 = note("D5"), note("E5"), note("F#5"), note("G5"), note("A5"), note("B5")
D6, E6, Fs6, G6, A6, B6 = note("D6"), note("E6"), note("F#6"), note("G6"), note("A6"), note("B6")
D7 = note("D7")
D3, A3, D2, A2 = note("D3"), note("A3"), note("D2"), note("A2")


# ================================================================ 共通の部品

def blip(f, sec, kind="fm", bright=1.0, chirp=0.0, seed=0):
    """電子音の 1 音。chirp は鳴り始めのしゃくり上げ（半音）。"""
    t = tvec(sec)
    fr = f * 2.0 ** (-chirp * np.exp(-t / 0.012) / 12.0)
    if kind == "fm":
        idx = 1.2 * bright * np.exp(-t / 0.05) + 0.35 * bright
        x = fm(fr, 2.0, idx) * 0.8 + 0.25 * sine(fr * 2)
    elif kind == "square":
        x = lp(square(fr, width=0.35), min(float(np.mean(f)) * 6 * bright, 14000)) * 0.6 + 0.4 * sine(fr)
    elif kind == "metalfm":
        idx = 2.4 * bright * np.exp(-t / 0.04) + 0.5
        x = fm(fr, 1.414, idx)
    else:
        x = triangle(fr) * 0.7 + 0.3 * sine(fr * 2)
    return x


def pad(freqs, sec, a=0.05, r=0.4, voices=3, cutoff=3500, seed=0, kind="saw"):
    """持続する和音（デチューンしたノコギリ波＋ローパス）。"""
    out = np.zeros(n_of(sec))
    for k, f in enumerate(freqs):
        for v in range(voices):
            det = 2 ** (((v - (voices - 1) / 2) * 0.12) / 12)
            if kind == "saw":
                out += saw(np.full(n_of(sec), f * det), seed=seed + k * 7 + v) / voices
            else:
                out += triangle(np.full(n_of(sec), f * det)) / voices
    out = lp(out, cutoff, 2)
    return out * adsr(sec, a, 0.1, 0.8, r) / max(1, len(freqs)) ** 0.5


def choir(freqs, sec, vowel="a", a=0.12, r=0.5, seed=0):
    """合唱風（ノコギリ波をフォルマントで通す）。"""
    forms = {"a": [(800, 1.0), (1150, 0.6), (2900, 0.25)], "o": [(450, 1.0), (800, 0.5), (2830, 0.15)],
             "i": [(300, 0.7), (2300, 0.6), (3000, 0.3)]}[vowel]
    src = np.zeros(n_of(sec))
    for k, f in enumerate(freqs):
        for v in range(4):
            det = 2 ** ((v - 1.5) * 0.08 / 12)
            fv = vibrato(np.full(n_of(sec), f * det), 5.0 + v * 0.3, 0.12, start=0.05)
            src += saw(fv, seed=seed + 13 * k + v)
    out = np.zeros_like(src)
    for fc, g in forms:
        out += g * resonator(src, fc, 4.0)
    out = lp(out, 5000)
    return out * adsr(sec, a, 0.2, 0.85, r) / (len(freqs) * 4)


def stone_hit(sec=0.15, f_hi=220, f_lo=110, tau=0.04, seed=0, grit=0.6):
    """石同士がぶつかる低い打撃（ピッチが落ちる胴鳴り＋砂粒のようなノイズ）。"""
    body = thump(sec, f_hi, f_lo, tau, drop=0.015)
    crunch = noise_burst(sec, 300, 2500, tau * 0.5, seed=seed) * grit
    wood = resonator(noise(sec, seed + 1) * decay(sec, 0.004, 0), f_hi * 2.1, 12) * 0.15
    return body + crunch + wood


def whoosh(sec, f0, f1, seed=0, curve=1.0, q_lo=0.6):
    """風切り（カットオフが動くノイズ）。"""
    nz = noise(sec, seed, "pink")
    x = sweep_lp_fast(nz, f0, f1, curve)
    return hp(x, 120) * q_lo


def riser(sec, f0, f1, seed=0):
    """上昇するノイズと音程（たまっていく感じ）。"""
    nz = sweep_lp_fast(noise(sec, seed), f0, f1, 1.6) * ramp(sec, 0.1, 1.0, 2.0)
    tone = fm(sweep(f0 * 0.25, f1 * 0.25, sec, 1.6), 2.01, 1.5) * ramp(sec, 0.0, 0.6, 2.0)
    return hp(nz, 200) * 0.7 + tone * 0.3


def reverse_swell(sec, f=None, seed=0, bright=6000):
    """逆再生風の吸い込み音（残響つきの音を反転して、最後に向かって大きくなる）。"""
    src = noise_burst(0.05, 400, bright, 0.02, seed)
    if f is not None:
        src = src * 0.4 + bell(f, 0.05, 0.03, seed=seed)
    w = reverb(src, 1.0, decay_s=sec, damp_hz=bright, seed=seed + 50, predelay=0.0)
    w = w[: n_of(sec)]
    w = np.concatenate([w, np.zeros((max(0, n_of(sec) - len(w)), 2))])
    return reverse(w) * ramp(sec, 0.0, 1.0, 1.5)[:, None]


def wings(sec, seed=0, flaps=2):
    """黄金の翼が開く音（左右に広がる羽ばたき状の風＋高い煌めき）。"""
    t = tvec(sec)
    env = np.zeros_like(t)
    for k in range(flaps):
        c = 0.06 + k * sec / (flaps + 0.5)
        env += np.exp(-((t - c) / 0.07) ** 2) * (1.0 - 0.25 * k)
    env += 0.3 * np.exp(-t / (sec * 0.5)) * np.clip(t / 0.05, 0, 1)
    l = bp(noise(sec, seed, "pink"), 700, 7000) * env
    r = bp(noise(sec, seed + 1, "pink"), 700, 7000) * env
    spread = np.clip(t / (sec * 0.5), 0, 1)
    out = np.stack([l * (1 - 0.3 * spread) + r * 0.3 * (1 - spread), r * (1 - 0.3 * spread) + l * 0.3 * (1 - spread)], 1)
    out += sparkle(sec, 60, 3000, 8000, seed=seed + 5, tau=0.05, env=env / (env.max() + 1e-9)) * 0.3
    return out


def gem(f=None, sec=0.6, seed=0):
    """宝石が光る音（ガラスの鳴り＋微細な煌めき）。"""
    f = f or A6
    g = glass(f, sec, 0.35, seed=seed) + 0.5 * glass(f * 1.5, sec, 0.25, seed=seed + 1)
    return st(g) + sparkle(sec, 40, 4000, 9000, seed=seed + 2, tau=0.04) * 0.25


# ================================================================ 2. 通常操作音

@sound("lever_on", "通常操作", "Mechanical", "レバーON。ガコンという噛み合い＋80〜150Hz の重み＋魔力の短い始動音")
def lever_on():
    m = Mix(0.24)
    m.add(0.000, stone_hit(0.18, 150, 82, 0.05, seed=1, grit=0.35), 1.0)
    m.add(0.000, click(0.012, 2, 900, 5000), 0.7)
    m.add(0.034, click(0.010, 3, 2000, 9000), 0.45)                  # 歯車が噛む 2 段目
    m.add(0.034, metal(640, 0.12, 0.05, seed=4), 0.25, -0.2)
    m.add(0.034, metal(1420, 0.08, 0.03, seed=5), 0.18, 0.25)
    f = sweep(520, 1760, 0.13, 0.6)
    spark = fm(f, 2.0, 1.2) * adsr(0.13, 0.01, 0.04, 0.6, 0.06) * 0.22
    m.add(0.07, spark, 1.0, 0.1)
    return reverb(m.out(), 0.18, 0.3, 6000)


def _reel_layer(sec, rate_hz, pan_pos, seed, rev_hz):
    """リール 1 本分の回転音（石の円筒のゴロゴロ＋絵柄が通るカチカチ＋モーターのうなり）。"""
    t = tvec(sec)
    rumble = lp(noise(sec, seed, "brown"), 260) * (0.8 + 0.2 * np.sin(2 * np.pi * rev_hz * t))
    tick_env = (0.5 + 0.5 * np.cos(2 * np.pi * rate_hz * t)) ** 12
    grit = bp(noise(sec, seed + 1), 1300, 3800) * tick_env * 0.35
    whirr = bp(noise(sec, seed + 2, "pink"), 400, 1200) * 0.25 * (0.85 + 0.15 * np.sin(2 * np.pi * rev_hz * 2 * t))
    hum = lp(saw(np.full(len(t), 55.0 * (1 + 0.02 * seed % 3)), seed=seed), 400) * 0.08
    return pan(rumble * 0.9 + grit + whirr + hum, pan_pos)


def _reel_loop(count):
    sec, xf = 1.0, 0.25
    total = sec + xf
    out = np.zeros((n_of(total), 2))
    layers = [(16.0, -0.55, 11, 2.0), (17.0, 0.0, 21, 3.0), (18.0, 0.55, 31, 2.0)][3 - count:]
    for rate, p, seed, rev in layers:
        out += _reel_layer(total, rate, p, seed, rev)
    # 継ぎ目処理: 末尾 xf 秒を先頭に等パワーでクロスフェードして、ちょうど sec 秒にする
    n, nx = n_of(sec), n_of(xf)
    head, tail = out[:nx].copy(), out[n:n + nx]
    w = np.linspace(0, np.pi / 2, nx)[:, None]
    loop = out[:n].copy()
    loop[:nx] = head * np.sin(w) + tail * np.cos(w)
    return loop * (0.85 ** (3 - count))


@sound("reel_spin_3", "通常操作", "Reel", "リール回転（3 本）。1 秒のループ。pitch_scale で回転速度と音程が連動", group="reel_spin", loop=True)
def reel_spin_3():
    return _reel_loop(3)


@sound("reel_spin_2", "通常操作", "Reel", "リール回転（残り 2 本）。第一停止後に切り替える", group="reel_spin", loop=True)
def reel_spin_2():
    return _reel_loop(2)


@sound("reel_spin_1", "通常操作", "Reel", "リール回転（残り 1 本）。第二停止後に切り替える", group="reel_spin", loop=True)
def reel_spin_1():
    return _reel_loop(1)


@sound("reel_start", "通常操作", "Reel", "リールが回り始める立ち上がり（加速する回転音）")
def reel_start():
    sec = 0.4
    t = tvec(sec)
    rate = 4 + 14 * np.clip(t / 0.3, 0, 1) ** 0.7
    ph = np.cumsum(rate) / SR
    ticks = (0.5 + 0.5 * np.cos(2 * np.pi * ph)) ** 10
    x = bp(noise(sec, 7), 1000, 3500) * ticks * 0.5 + lp(noise(sec, 8, "brown"), 300) * ramp(sec, 0.3, 1.0)
    x += fm(sweep(90, 260, sec, 0.6), 1.0, 0.8) * 0.15
    return fade(st(x) * adsr(sec, 0.02, 0.1, 0.8, 0.12)[:, None])


@sound("reel_stop_1", "通常操作", "Reel", "第一停止。短く硬い金属クリック（D6 の小さな鳴り）", group="reel_stop")
def reel_stop_1():
    m = Mix(0.18)
    m.add(0, click(0.010, 21, 2200, 9000), 0.9, -0.45)
    m.add(0, stone_hit(0.12, 260, 150, 0.022, seed=22, grit=0.3), 0.55, -0.45)
    m.add(0.002, metal(D6, 0.16, 0.035, seed=23), 0.22, -0.45)
    return reverb(m.out(), 0.08, 0.25, 7000)


@sound("reel_stop_2", "通常操作", "Reel", "第二停止。第一停止より高い（A6）。金属の共鳴を少し足す", group="reel_stop")
def reel_stop_2():
    m = Mix(0.26)
    m.add(0, click(0.010, 31, 2600, 10000), 0.85)
    m.add(0, stone_hit(0.13, 290, 160, 0.022, seed=32, grit=0.3), 0.5)
    m.add(0.002, metal(A6, 0.24, 0.07, seed=33), 0.28)
    m.add(0.002, metal(D7, 0.2, 0.05, seed=34, ratios=[1.0, 2.0, 3.01], amps=[1, 0.3, 0.1]), 0.1, 0.3)
    return reverb(m.out(), 0.12, 0.35, 7000)


@sound("reel_stop_3", "通常操作", "Reel", "第三停止。いちばん重く気持ちよく止まる（石の胴鳴り＋サブベース＋D5/A5 の鳴りで和音が完成）", group="reel_stop")
def reel_stop_3():
    m = Mix(0.45)
    m.add(0, click(0.012, 41, 1800, 8000), 0.8, 0.45)
    m.add(0, stone_hit(0.3, 170, 62, 0.07, seed=42, grit=0.5), 1.0, 0.3)
    m.add(0, sub(0.3, 48, 0.09, 0.002, drop=1.6), 0.6)
    m.add(0.003, metal(D5, 0.4, 0.14, seed=43), 0.22, 0.4)
    m.add(0.003, metal(A5, 0.35, 0.10, seed=44), 0.14, 0.5)
    return saturate(reverb(m.out(), 0.15, 0.5, 6500), 1.3)


@sound("reel_stop_3_win", "通常操作", "Jackpot", "第三停止で役が成立したときに重ねる追加レイヤー（D メジャーの速い上行＋煌めき）", group="reel_stop")
def reel_stop_3_win():
    m = Mix(0.7)
    for k, f in enumerate([D6, Fs6, A6, D7]):
        m.add(0.012 + k * 0.035, blip(f, 0.25, "fm", 0.8) * decay(0.25, 0.08), 0.22, -0.4 + 0.27 * k)
    m.add(0.03, sparkle(0.5, 50, 3500, 8000, seed=45, tau=0.05) * ramp(0.5, 1, 0)[:, None], 0.25)
    return delay(reverb(m.out(), 0.25, 0.7, 7000), 0.09, 0.3, 0.25)


@sound("stop_button", "通常操作", "Mechanical", "停止ボタンを押した手応え（真鍮のボタンの軽いクリック）")
def stop_button():
    m = Mix(0.08)
    m.add(0, click(0.006, 51, 2500, 7000), 0.6)
    m.add(0, resonator(noise(0.04, 52) * decay(0.04, 0.003, 0), 1900, 18), 0.25)
    m.add(0, thump(0.05, 400, 250, 0.01), 0.3)
    return m.out()


@sound("button_empty", "通常操作", "Mechanical", "受け付けない操作（鈍いコツッ）")
def button_empty():
    return st(lp(lay(thump(0.08, 300, 180, 0.012), (click(0.008, 53, 400, 1500), 0.5)), 2000))


# ================================================================ 3. 先告知「ポキュィィィン」

def _po(sec=0.06, f_hi=240, f_lo=110, seed=0):
    return lay(thump(sec, f_hi, f_lo, 0.022, 0.012), (click(0.006, seed, 600, 3000), 0.35))


def _kyuin(sec, glide_pts, timbre, vib_start, seed=0, vib_depth=0.35):
    f = glide(glide_pts, sec)
    f = vibrato(f, 7.0, vib_depth, start=vib_start, ramp=0.06)
    t = tvec(sec)
    if timbre == "a":   # FM の金属的な倍音
        idx = 3.2 * np.exp(-t / 0.06) + 0.7
        x = fm(f, 1.414, idx) * 0.7 + 0.22 * sine(f * 0.5) + 0.15 * triangle(f)
    else:               # 結晶のように澄んだ倍音
        x = additive(f, [(1, 1.0), (2, 0.35), (3, 0.28), (5, 0.1)], seed=seed) * 0.6 + 0.2 * fm(f, 3.0, 0.8 * np.exp(-t / 0.08))
    env = adsr(sec, 0.004, 0.06, 0.75, sec * 0.55, curve=2.5)
    return x * env


def _announce(tier, timbre):
    if tier == "normal":
        sec = 0.48
        m = Mix(sec)
        m.add(0, _po(), 0.9)
        k = _kyuin(0.44, [(0, 400), (0.045, 1500), (0.11, 2400), (0.16, 2460), (0.22, 2400)], timbre, 0.3)
        m.add(0.022, k, 0.5)
        m.add(0.13, glass(2400 * 2, 0.3, 0.12, seed=61), 0.06, 0.3)
        out = delay(m.out(), 0.075, 0.33, 0.28, tone=5000, taps=3)
        return fit(reverb(out, 0.18, 0.5, 7000), 0.75)
    if tier == "strong":
        sec = 0.6
        m = Mix(sec)
        m.add(0, _po(0.08, 220, 70), 1.0)
        m.add(0, sub(0.2, 52, 0.07), 0.6)
        # 2 段で上がる（キュッ・キュィィン）。最後は通常より高い 2700Hz
        pts = [(0, 400), (0.04, 1200), (0.07, 1150), (0.1, 1600), (0.16, 2700), (0.2, 2760), (0.26, 2700)]
        k = _kyuin(0.55, pts, timbre, 0.34, vib_depth=0.45)
        m.add(0.02, k, 0.5)
        m.add(0.02, _kyuin(0.55, [(a, b * 0.5) for a, b in pts], timbre, 0.34), 0.25, -0.3)
        m.add(0.02, _kyuin(0.55, [(a, b * 1.5) for a, b in pts], "b", 0.34), 0.12, 0.3)
        m.add(0.17, metal(2700, 0.4, 0.15, seed=62), 0.1, 0.4)
        out = delay(m.out(), 0.07, 0.38, 0.3, tone=5500, taps=4)
        return fit(reverb(out, 0.22, 0.7, 7000), 0.95)
    # premium: ポポポ・キュィィィン（3 連の前打ち→和音で開く）＋虹色の粒
    sec = 0.72
    m = Mix(sec)
    for i, (fh, fl) in enumerate([(200, 100), (260, 130), (330, 165)]):
        m.add(i * 0.055, _po(0.05, fh, fl, seed=63 + i), 0.75 + 0.1 * i, -0.3 + 0.3 * i)
    m.add(0.12, sub(0.3, 46, 0.1, drop=1.5), 0.7)
    base = [(0, 300), (0.05, 1300), (0.12, 2400), (0.18, 2480), (0.24, 2400)]
    for ratio, g, p in [(1.0, 0.45, 0.0), (0.5, 0.22, -0.4), (0.75, 0.2, 0.4), (1.25, 0.12, -0.2), (1.5, 0.1, 0.2)]:
        m.add(0.13, _kyuin(0.56, [(a, b * ratio) for a, b in base], timbre, 0.38), g, p)
    m.add(0.25, choir([D5, Fs5, A5], 0.45, "a", a=0.05, r=0.3), 0.5)
    arp = [D6, Fs6, A6, D7, A6, Fs6]
    for i, f in enumerate(arp):
        m.add(0.26 + i * 0.045, glass(f * 2, 0.2, 0.06, seed=70 + i), 0.08, -0.7 + 0.28 * i)
    m.add(0.2, sparkle(0.5, 80, 3500, 9000, seed=64, tau=0.04), 0.18)
    out = delay(m.out(), 0.065, 0.4, 0.3, tone=6000, taps=4)
    return fit(reverb(out, 0.3, 0.9, 7500), 1.15)


for _tier, _jp in [("normal", "通常先告知。低いアタック→400Hz から 2400Hz へ急上昇→余韻にビブラート"),
                   ("strong", "強先告知。2 段で上がり最後は 2700Hz、オクターブ下と 5 度上を重ね、サブベースと金属の鳴りを追加"),
                   ("premium", "プレミア先告知。ポポポと 3 連の前打ちから和音で開き、合唱と虹色の粒が続く")]:
    for _tb, _tbjp in [("a", "A: FM の金属音"), ("b", "B: 結晶の澄んだ音")]:
        sound(f"announce_{_tier}_{_tb}", "先告知", "Announcement", f"{_jp}（{_tbjp}）",
              group=f"announce_{_tier}", default=False)(lambda t=_tier, b=_tb: _announce(t, b))


# ================================================================ 4. 大当たり確定音

JP_MARKERS = [(0.0, "第三停止"), (0.15, "低音インパクト"), (0.23, "電子音1"), (0.35, "電子音2"), (0.5, "電子音3"),
              (0.65, "黄金の解放"), (0.8, "鐘・煌めき")]


def _jp_common(m, release_freqs, bell_root, seed=0, impact=1.0):
    """確定音の共通部分: 第三停止→静寂→0.15 の衝撃と高音の急上昇、0.65 の解放、0.80 からの鐘。"""
    m.add(0.0, lay(stone_hit(0.03, 200, 110, 0.012, seed=seed, grit=0.4), (metal(D6, 0.03, 0.02, seed=seed + 1), 0.3)), 1.0)
    m.add(0.15, thump(0.5, 140, 42, 0.09, 0.03), 0.9 * impact)
    m.add(0.15, sub(0.6, 41, 0.1, 0.003, drop=1.4), 0.55 * impact)
    m.add(0.15, noise_burst(0.15, 80, 1200, 0.03, seed + 2), 0.35 * impact)
    m.add(0.15, sine(sweep(1400, 5200, 0.07, 0.5)) * decay(0.07, 0.03), 0.12)   # 高音の急上昇
    # 0.50〜0.615 解放の直前に吸い込むように膨らむ（クレッシェンド）→ 0.615〜0.65 の短い息継ぎ（_jp_finish で無音にする）
    m.add(0.43, reverse_swell(0.185, D6, seed=seed + 8, bright=7000), 0.25)
    # 0.65 黄金の解放（持続する高音＋明るい和音＋上へ抜ける風）
    rel = Mix(1.0)
    rel.add(0, pad(release_freqs, 0.95, a=0.02, r=0.6, cutoff=6000, seed=seed + 3), 0.55)
    rel.add(0, whoosh(0.5, 1500, 9000, seed + 4) * decay(0.5, 0.2, 0.02), 0.25)
    # 新しい声部の登場（合唱）と、高い倚音 E7 → D7 の解決（鳥肌の引き金として知られる型）
    rel.add(0, choir([D5, A5, D6], 0.9, "a", a=0.03, r=0.5, seed=seed + 9), 0.35)
    app = glide([(0, note("E7")), (0.11, note("E7")), (0.16, D7), (0.6, D7)], 0.6)
    rel.add(0, sine(vibrato(app, 6.0, 0.15, start=0.2)) * adsr(0.6, 0.01, 0.1, 0.7, 0.35), 0.07)
    # 音域が上下に一気に広がる（サブベースを同時に）
    rel.add(0, sub(0.6, D2 / 2, 0.3, 0.004), 0.5)
    rel.add(0, thump(0.4, 120, 40, 0.15), 0.5)
    m.add(0.65, widen(rel.out(), 14, 0.6), 1.0)
    # 0.80 以降 鐘の倍音と煌めき
    m.add(0.8, bell(bell_root, 0.85, 0.5, seed=seed + 5), 0.18, -0.25)
    m.add(0.84, bell(bell_root * 1.5, 0.8, 0.4, seed=seed + 6), 0.12, 0.3)
    m.add(0.8, sparkle(0.8, 70, 3000, 8500, seed=seed + 7, tau=0.05) * ramp(0.8, 1, 0, 0.6)[:, None], 0.22)


def _jp_finish(m, sec=1.65):
    out = silence_gap(m.out(), 0.03, 0.15, 0.003)
    out = silence_gap(out, 0.615, 0.65, 0.003)
    out = reverb(out, 0.22, 0.9, 7000)
    # 解放の瞬間に、狭いステレオから一気に広がる
    out = bloom(out, 0.2, 1.0, ramp_s=0.2, at=0.65)
    out = saturate(out, 1.2)
    return fit(out, sec)


def _jp_a():
    """A: 鋭い高音の上昇型。1 音ごとにしゃくり上げ、最後は A6 の上で持続。"""
    m = Mix(1.7)
    _jp_common(m, [D6, Fs6, A6, D7], D6, seed=100)
    for at, f, p in [(0.23, E6, -0.3), (0.35, A6, 0.0), (0.5, D7, 0.3)]:
        m.add(at, blip(f, 0.12, "square", 1.2, chirp=4) * adsr(0.12, 0.003, 0.03, 0.6, 0.05), 0.33, p)
        m.add(at, blip(f * 2, 0.06, "fm", 1.0) * decay(0.06, 0.02), 0.06, -p)
    hold = vibrato(sweep(D7, semi(D7, 2), 0.5, 0.3), 6.5, 0.25, start=0.15)
    m.add(0.65, blip(hold, 0.5, "square", 1.0) * adsr(0.5, 0.01, 0.1, 0.7, 0.3), 0.2)
    return _jp_finish(m)


def _jp_b():
    """B: 連続する電子音の三連型。各打点が 3 連打（タタタ）で、D6→F#6→A6 と上がる。"""
    m = Mix(1.7)
    _jp_common(m, [D5, A5, D6, Fs6], A5, seed=200)
    for at, f, p in [(0.23, D6, -0.35), (0.35, Fs6, 0.0), (0.5, A6, 0.35)]:
        for j in range(3):
            m.add(at + j * 0.032, blip(f * (1 + 0.0 * j), 0.03, "fm", 1.1) * adsr(0.03, 0.002, 0.01, 0.5, 0.012), 0.3, p)
    m.add(0.65, blip(np.full(n_of(0.45), D7), 0.45, "fm", 0.6) * adsr(0.45, 0.01, 0.1, 0.6, 0.3), 0.14)
    return _jp_finish(m)


def _jp_c():
    """C: 低音から一気に解放する重厚型。電子音を低い D3→A3→D4 で鳴らし、0.65 で 3 オクターブ上へ抜ける。"""
    m = Mix(1.7)
    _jp_common(m, [D5, Fs5, A5, D6, A6], D5, seed=300, impact=1.2)
    for at, f in [(0.23, D3), (0.35, A3), (0.5, D4)]:
        x = saw(np.full(n_of(0.13), f), seed=int(f)) * 0.5 + square(np.full(n_of(0.13), f * 0.5)) * 0.4
        x = lp(saturate(x, 2.5), 1800) * adsr(0.13, 0.002, 0.04, 0.6, 0.05)
        m.add(at, x, 0.45)
        m.add(at, sub(0.15, f * 0.5, 0.06), 0.35)
    m.add(0.62, sine(sweep(300, D7, 0.06, 0.5)) * adsr(0.06, 0.005, 0.02, 0.8, 0.02), 0.12)
    m.add(0.65, thump(0.4, 110, 38, 0.18), 0.6)
    m.add(0.65, blip(np.full(n_of(0.55), A6), 0.55, "square", 0.8) * adsr(0.55, 0.01, 0.12, 0.6, 0.35), 0.13, 0.15)
    return _jp_finish(m)


def _jp_d():
    """D: 神聖な鐘と電子音の融合型。電子音それぞれに鐘を重ね、0.65 で合唱と鐘の和音。"""
    m = Mix(1.7)
    _jp_common(m, [A5, D6, Fs6], D5, seed=400)
    for at, f, p in [(0.23, A5, -0.3), (0.35, D6, 0.0), (0.5, Fs6, 0.3)]:
        m.add(at, blip(f, 0.11, "tri") * adsr(0.11, 0.003, 0.03, 0.6, 0.05), 0.28, p)
        m.add(at, bell(f, 0.5, 0.3, seed=int(f)), 0.16, p)
    m.add(0.65, choir([D5, A5, D6], 0.9, "o", a=0.05, r=0.5, seed=401), 0.5)
    m.add(0.65, bell(D4, 1.0, 0.8, seed=402), 0.18)
    return _jp_finish(m)


def _jp_e():
    """E: 短い無音を挟む変則リズム型。タッ・タ・（無音）・ターン。最後の音の前に 60ms の空白。"""
    m = Mix(1.7)
    _jp_common(m, [D6, E6, A6, D7], E6, seed=500)
    m.add(0.23, blip(D6, 0.09, "metalfm", 1.0) * adsr(0.09, 0.002, 0.03, 0.5, 0.04), 0.3, -0.3)
    m.add(0.31, blip(E6, 0.05, "metalfm", 1.0) * adsr(0.05, 0.002, 0.02, 0.5, 0.02), 0.26, 0.2)
    m.add(0.5, blip(A6, 0.16, "metalfm", 1.2, chirp=3) * adsr(0.16, 0.002, 0.05, 0.6, 0.06), 0.34, 0.0)
    out = m.out()
    out = silence_gap(out, 0.4, 0.48, 0.004)  # 衝撃の余韻も切って「間」を作る
    m.buf = out
    m.add(0.66, blip(np.full(n_of(0.4), D7), 0.4, "metalfm", 0.7) * adsr(0.4, 0.01, 0.1, 0.6, 0.25), 0.13)
    return _jp_finish(m)


def _jp_f():
    """F: 報酬予測型。短調の 3 音（D・F・A）で期待を溜め、脈打つ間隔が縮まりながら無限上昇音が昇り、
    息継ぎのあと長調（F# に変わる）で解放する。予想外の和音・新しい声部・音域とステレオの拡大・倚音を重ねる。"""
    m = Mix(1.7)
    _jp_common(m, [D5, Fs5, A5, D6, Fs6, A6], D6, seed=600, impact=1.1)
    m.add(0.15, shepard(0.465, 110, 7, rate=2.2, accel=1.6, seed=601) * ramp(0.465, 0.1, 1.0, 2.0), 0.13)
    t_prev, gap = 0.15, 0.1
    while t_prev < 0.6:                                     # 脈の間隔が縮む（心拍が速くなる感覚）
        m.add(t_prev, thump(0.08, 120, 60, 0.02), 0.18)
        t_prev += gap
        gap *= 0.78
    for at, f, p in [(0.23, D6, -0.3), (0.35, note("F6"), 0.0), (0.5, A6, 0.3)]:
        m.add(at, blip(f, 0.11, "fm", 1.1, chirp=2) * adsr(0.11, 0.002, 0.03, 0.6, 0.05), 0.3, p)
    m.add(0.65, blip(np.full(n_of(0.5), Fs6), 0.5, "fm", 0.7) * adsr(0.5, 0.01, 0.1, 0.6, 0.3), 0.16)
    return _jp_finish(m)


for _k, _fn, _jp in [("a", _jp_a, "A 鋭い高音の上昇型"), ("b", _jp_b, "B 連続する電子音の三連型"),
                     ("c", _jp_c, "C 低音から一気に解放する重厚型"), ("d", _jp_d, "D 神聖な鐘と電子音の融合型"),
                     ("e", _jp_e, "E 短い無音を挟む変則リズム型"),
                     ("f", _jp_f, "F 報酬予測型（短調で溜めて長調で解放、無限上昇音と加速する脈）")]:
    sound(f"jackpot_confirm_{_k}", "大当たり確定", "Jackpot", f"大当たり確定音 {_jp}（1.65 秒）",
          group="jackpot_confirm", markers=JP_MARKERS, default=False)(_fn)


# ================================================================ 5. JACKPOT RUSH 突入

RUSH_MARKERS = [(0.0, "無音化"), (0.15, "紋章発光"), (0.4, "亀裂の光"), (0.75, "魔法陣"), (1.0, "衝撃波とタイトル"),
                (1.5, "BGM 開始")]


def _rush_enter(chord, style, seed):
    sec = 2.3
    m = Mix(sec)
    # 0.00〜0.15 魔力が吸い込まれる（逆再生風）→ 0.15 紋章の光でキン
    m.add(0.0, reverse_swell(0.15, A6, seed=seed), 0.5)
    m.add(0.15, glass(D7, 0.4, 0.18, seed=seed + 1), 0.12, -0.2)
    # 0.15〜0.80 回転数が急上昇する電子音＋重低音の蓄積
    rs = 0.65
    t = tvec(rs)
    rpm = 6 + 44 * (t / rs) ** 1.8
    gate = (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * np.cumsum(rpm) / SR))) * 0.85 + 0.15
    gate = lp(gate, 400)
    if style == "c":
        tone = fm(sweep(70, 900, rs, 1.5), 2.0, ramp(rs, 1.0, 3.5)) * gate
    else:
        tone = saw(sweep(80, 700, rs, 1.5), seed=seed) * gate
        tone = lp(tone, 3000)
    m.add(0.15, tone * ramp(rs, 0.1, 1.0, 1.5), 0.28 if style != "d" else 0.12)
    if style == "d":   # 終わりなく昇る音と、間隔が縮む脈で期待を溜める
        m.add(0.15, shepard(rs, 90, 7, rate=2.6, accel=1.7, seed=seed + 20) * ramp(rs, 0.15, 1.0, 1.4), 0.3)
        tp, gp = 0.15, 0.13
        while tp < 0.78:
            m.add(tp, thump(0.09, 110, 50, 0.025), 0.35)
            tp += gp
            gp *= 0.8
    m.add(0.15, riser(rs, 400, 9000, seed + 2), 0.3)
    bass = sine(sweep(32, 52, rs, 1.2)) * ramp(rs, 0.0, 1.0, 2.0) * (0.8 + 0.2 * np.sin(2 * np.pi * 12 * t))
    m.add(0.15, bass, 0.6)
    # 0.40 亀裂の光（細かな破砕音）
    crack = np.zeros(n_of(0.25))
    rr = np.random.default_rng(seed + 3)
    for _ in range(18):
        i = int(rr.random() * n_of(0.18))
        c = click(0.008, int(rr.random() * 1e6), 2500, 11000)
        crack[i:i + len(c)] += c * rr.uniform(0.3, 1.0)
    m.add(0.4, lay(crack, (metal(3100, 0.25, 0.06, seed=seed + 4), 0.3)), 0.5, 0.25)
    # 0.75 魔法陣が閉じる（キュッと締まる音）→ 0.80〜1.00 無音
    m.add(0.75, lay(glass(A6, 0.05, 0.03, seed=seed + 5), (sine(sweep(2000, 3600, 0.05, 0.5)), 0.3)), 0.25)
    out = silence_gap(m.out(), 0.8, 1.0, 0.004)
    m.buf = out
    # 1.00 巨大なインパクト
    m.add(1.0, thump(0.9, 120, 32, 0.28, 0.04), 1.0)
    m.add(1.0, sub(1.0, 36, 0.45, 0.003, drop=1.5), 0.6)
    m.add(1.0, noise_burst(0.4, 60, 3000, 0.08, seed + 6), 0.5)
    m.add(1.0, metal(D4, 0.9, 0.5, seed=seed + 7), 0.15)
    # 上昇する和音
    if style == "d":
        # 予想外の和音（B♭ の長和音）で衝撃を受け、0.18 秒後に主調 D の長和音へ解決する
        for i, f in enumerate([note("Bb3"), D4, note("F4"), note("Bb4")]):
            m.add(1.0, pad([f], 0.24, a=0.005, r=0.08, cutoff=4500, seed=seed + 30 + i), 0.45, -0.3 + 0.2 * i)
        m.add(1.18, choir([D4, A4, D5, Fs5], 1.0, "a", a=0.03, r=0.6, seed=seed + 40), 0.7)
        app = glide([(0, note("E6")), (0.14, note("E6")), (0.2, D6), (0.9, D6)], 0.9)
        m.add(1.18, sine(vibrato(app, 6.0, 0.15, start=0.25)) * adsr(0.9, 0.01, 0.1, 0.7, 0.5), 0.12)
        chord = [D4 * 2, Fs4 * 2, A4 * 2, D6]
    for i, f in enumerate(chord):
        p = -0.6 + 1.2 * i / max(1, len(chord) - 1)
        if style == "b":
            v = choir([f], 1.1, "a", a=0.04, r=0.6, seed=seed + 10 + i)
        elif style == "c":
            v = blip(np.full(n_of(0.9), f), 0.9, "square", 0.9) * adsr(0.9, 0.01, 0.15, 0.55, 0.5)
        else:
            v = pad([f], 1.1, a=0.01, r=0.6, cutoff=5000, seed=seed + 10 + i)
        m.add((1.18 if style == "d" else 1.0) + 0.06 * i, v, 0.4, p)
    # 金属の煌めき・黄金の翼
    m.add(1.05, sparkle(1.0, 90, 3000, 9000, seed=seed + 8, tau=0.05) * ramp(1.0, 1, 0, 0.7)[:, None], 0.25)
    m.add(1.08, wings(0.9, seed=seed + 9, flaps=2), 0.4)
    m.add(1.1, bell(D5, 1.1, 0.6, seed=seed + 11), 0.15)
    out = reverb(m.out(), 0.25, 1.1, 7000)
    out = bloom(out, 0.3, 1.0, ramp_s=0.3, at=1.0)   # 衝撃と同時に空間が開く
    return fit(saturate(out, 1.3), sec)


for _k, _ch, _jp in [("a", [D4, Fs4, A4, D5, Fs5, A5], "A 黄金の翼（明るい長和音の上行）"),
                     ("b", [D4, A4, E5, Fs5, A5, D6], "B 神秘の合唱（sus2 から長和音へ、合唱の和音）"),
                     ("c", [D4, A4, D5, Fs5, A5, D6], "C 電子の高揚（FM の回転音を強く、矩形波の和音）"),
                     ("d", [D4, A4, D5, Fs5, A5, D6], "D 報酬予測型（無限上昇音と加速する脈で溜め、予想外の B♭ 和音から D へ解決、合唱と倚音）")]:
    sound(f"rush_enter_{_k}", "RUSH突入", "Rush", f"JACKPOT RUSH 突入 {_jp}。VFX と同じ時刻で区切る（2.3 秒）",
          group="rush_enter", markers=RUSH_MARKERS, default=False)(
        lambda c=_ch, s=_k, sd={"a": 600, "b": 700, "c": 800, "d": 850}[_k]: _rush_enter(c, s, sd))


# ================================================================ 6. RUSH 継続

def _rush_cont(tier):
    sec = 0.5 if tier == 5 else 0.42
    m = Mix(sec)
    m.add(0, click(0.006, 900 + tier, 2500, 9000), 0.4)
    m.add(0, blip(D6, 0.2, "fm", 0.9, chirp=2) * decay(0.2, 0.06), 0.32)
    m.add(0, blip(A6, 0.16, "fm", 0.7) * decay(0.16, 0.05), 0.14, 0.2)
    if tier >= 2:   # 和音を足す
        for i, f in enumerate([Fs6, A6, D7]):
            m.add(0.025 + 0.018 * i, blip(f, 0.18, "tri") * decay(0.18, 0.06), 0.12, -0.4 + 0.4 * i)
    if tier >= 3:   # 高音と翼の展開
        m.add(0.04, glass(D7 * 1.5, 0.25, 0.08, seed=910), 0.08, 0.4)
        m.add(0.02, wings(0.3, seed=911, flaps=1), 0.2)
    if tier >= 4:   # 荘厳なコーラス調
        m.add(0.0, choir([D5, A5, D6], 0.38, "a", a=0.02, r=0.25, seed=912), 0.45)
    if tier >= 5:   # 神域の共鳴
        m.add(0.0, bell(D5, 0.5, 0.4, seed=913), 0.16)
        m.add(0.0, sub(0.35, 41, 0.12), 0.45)
        m.add(0.05, sparkle(0.4, 80, 3000, 8000, seed=914, tau=0.04), 0.2)
    out = delay(m.out(), 0.06, 0.25, 0.2, tone=5000, taps=2)
    return fit(reverb(out, 0.15 + 0.03 * tier, 0.5 + 0.1 * tier, 7000), sec)


for _t, _jp in [(1, "1〜3 連: 基本音"), (2, "4〜6 連: 和音を追加"), (3, "7〜9 連: 高音と翼の展開音"),
                (4, "10〜19 連: 荘厳なコーラス調"), (5, "20 連以上: 神域の共鳴音")]:
    sound(f"rush_continue_{_t}", "RUSH継続", "Rush", f"RUSH 継続 {_jp}。段階内では半音ずつ上げ、上限 +4 半音",
          group="rush_continue")(lambda t=_t: _rush_cont(t))


# ================================================================ 7. 運命干渉・スローモーション

@sound("fate_enter", "運命干渉", "Battle", "運命干渉の始まり（BGM が急に沈む感覚: 下降する風＋低い衝撃）")
def fate_enter():
    m = Mix(0.9)
    m.add(0, whoosh(0.6, 6000, 300, 1001, 0.5) * decay(0.6, 0.25, 0.01), 0.6)
    m.add(0, sine(sweep(900, 120, 0.5, 0.6)) * decay(0.5, 0.18), 0.12)
    m.add(0.05, thump(0.5, 90, 40, 0.2), 0.6)
    return reverb(m.out(), 0.3, 1.4, 3000)


@sound("heartbeat", "運命干渉", "Ambient", "心臓の鼓動（1 秒のループ、ドクン・ドクン）", loop=True)
def heartbeat():
    m = Mix(1.0)
    m.add(0.0, lp(thump(0.2, 75, 48, 0.05, 0.02), 300), 1.0)
    m.add(0.17, lp(thump(0.2, 65, 44, 0.04, 0.02), 300), 0.6)
    out = m.out()
    return fade(out, 0.0005, 0.005)


@sound("clock_tick", "運命干渉", "Ambient", "時計の針（1 秒のループ、チッ・タッ）", loop=True)
def clock_tick():
    m = Mix(1.0)
    for at, f, p in [(0.0, 3400, -0.15), (0.5, 2900, 0.15)]:
        m.add(at, lay(click(0.008, int(f), 1800, 7000), (metal(f, 0.08, 0.012, seed=int(f)), 0.4)), 0.6, p)
        m.add(at, resonator(noise(0.03, int(f) + 1) * decay(0.03, 0.003, 0), 900, 10), 0.2, p)
    out = lp(reverb(m.out(), 0.35, 0.8, 5000), 6500)
    n = n_of(1.0)
    loop = np.zeros((n, 2))
    for s in range(0, len(out), n):      # 残響を先頭に回り込ませてループの継ぎ目をなくす
        part = out[s:s + n]
        loop[: len(part)] += part
    return loop


@sound("fate_metal_far", "運命干渉", "Ambient", "遠くで響く金属共鳴（長い残響、こもった音）")
def fate_metal_far():
    x = metal(D3, 2.5, 1.4, seed=1100, bright=0.6) + 0.5 * metal(A3, 2.5, 1.1, seed=1101, bright=0.6)
    x = lp(x, 1800)
    return fit(reverb(st(x), 0.9, 2.5, 2500, predelay=0.05), 3.0)


@sound("reel_slowdown", "運命干渉", "Reel", "リール回転の減速（カチカチの間隔が開き、音程が下がる）")
def reel_slowdown():
    sec = 1.6
    t = tvec(sec)
    rate = 18 * (1 - t / sec) ** 1.4 + 1.2
    ph = np.cumsum(rate) / SR
    ticks = (0.5 + 0.5 * np.cos(2 * np.pi * ph)) ** 14
    fc = 3000 * (1 - 0.6 * t / sec)
    x = bp(noise(sec, 1200), 800, 3600) * ticks * 0.6
    x += lp(noise(sec, 1201, "brown"), 250) * ramp(sec, 1.0, 0.2)
    x += fm(sweep(160, 50, sec, 0.8), 1.0, 0.5) * ramp(sec, 0.25, 0.0)
    return fade(st(sweep_lp_fast(x, 5000, 900, 1.0)), 0.005, 0.1)


@sound("aim_release", "運命干渉", "Jackpot", "目押し成功で張り詰めた音が解き放たれる（吸い込み→明るい和音）")
def aim_release():
    m = Mix(1.1)
    m.add(0, reverse_swell(0.22, D6, seed=1300), 0.6)
    m.add(0.22, thump(0.4, 130, 45, 0.14), 0.7)
    m.add(0.22, pad([D5, Fs5, A5, D6], 0.8, a=0.005, r=0.5, cutoff=6000, seed=1301), 0.45)
    m.add(0.22, sparkle(0.7, 70, 3000, 7500, seed=1302, tau=0.05) * ramp(0.7, 1, 0)[:, None], 0.25)
    return fit(reverb(m.out(), 0.3, 1.0, 7000), 1.2)


# ================================================================ 8. SECOND WIND

def _sw_fall():
    sec = 2.0
    m = Mix(sec)
    # 消えていく魔力（こもっていく持続音）
    shimmer = pad([D5, A5, D6], 1.4, a=0.02, r=0.9, cutoff=6000, seed=1400)
    shimmer = sweep_lp_fast(shimmer, 6000, 250, 0.7)
    m.add(0, shimmer, 0.5)
    # 下がっていく電子音（だんだん遅く、音程も少しずれる）
    for i, (at, f) in enumerate([(0.0, A6), (0.18, Fs6), (0.4, D6), (0.68, A5), (1.02, Fs5)]):
        m.add(at, blip(f * (1 - 0.006 * i), 0.16, "square", 0.9 - 0.12 * i) * adsr(0.16, 0.003, 0.04, 0.5, 0.08),
              0.28 * (1 - 0.13 * i), 0.4 - 0.2 * i)
    m.add(1.15, sine(sweep(400, 60, 0.35, 0.7)) * decay(0.35, 0.12), 0.15)
    return fade(reverb(m.out(), 0.3, 1.2, 4000)[: n_of(sec)], 0.001, 0.3)


def _sw_return():
    sec = 2.6
    m = Mix(sec)
    # 宝石の再点灯（小さな光→大きな光）
    m.add(0.0, gem(A6, 0.5, seed=1500), 0.35, -0.3)
    m.add(0.18, gem(D7, 0.5, seed=1501), 0.3, 0.3)
    # 逆再生風の吸引
    m.add(0.25, reverse_swell(0.6, D6, seed=1502), 0.6)
    m.add(0.25, sine(sweep(60, 220, 0.6, 2.0)) * ramp(0.6, 0, 1, 2), 0.3)
    # 0.85〜0.95 静寂のあと、確定音の変奏（短調の 3 音 → 長調で解決）
    for at, f in [(0.95, D6), (1.07, note("F6")), (1.22, A6)]:
        m.add(at, blip(f, 0.1, "fm", 1.0) * adsr(0.1, 0.002, 0.03, 0.5, 0.04), 0.28)
    m.add(1.37, blip(np.full(n_of(0.6), Fs6), 0.6, "fm", 0.7) * adsr(0.6, 0.005, 0.1, 0.6, 0.4), 0.2)
    # 重低音とともに復活
    m.add(1.37, thump(0.8, 120, 34, 0.25), 1.0)
    m.add(1.37, sub(0.9, 38, 0.4, drop=1.5), 0.55)
    m.add(1.37, pad([D4, A4, D5, Fs5, A5], 1.1, a=0.01, r=0.7, cutoff=5500, seed=1503), 0.45)
    m.add(1.4, wings(0.8, seed=1504), 0.35)
    m.add(1.45, bell(D5, 1.1, 0.6, seed=1505), 0.15)
    out = silence_gap(m.out(), 0.85, 0.95, 0.003)
    return fit(saturate(reverb(out, 0.25, 1.1, 7000), 1.2), sec)


@sound("second_wind_fall", "SECOND WIND", "Jackpot", "SECOND WIND 前半: 消えていく魔力と下降する電子音（最後は静寂）", group="second_wind")
def second_wind_fall():
    return _sw_fall()


@sound("second_wind_return", "SECOND WIND", "Jackpot", "SECOND WIND 後半: 宝石の再点灯→吸引→確定音の変奏→重低音で復活", group="second_wind")
def second_wind_return():
    return _sw_return()


@sound("second_wind_full", "SECOND WIND", "Jackpot", "SECOND WIND 通し（前半＋静寂＋鼓動 3 回＋後半）。試聴用", group="second_wind")
def second_wind_full():
    fall, ret, hb = _sw_fall(), _sw_return(), heartbeat()
    parts = [fall, np.zeros((n_of(0.35), 2)), hb, hb * 1.1, hb[: n_of(0.6)] * 1.2, ret]
    return np.concatenate(parts)


# ================================================================ 9. その他

@sound("win_normal", "役成立", "Battle", "通常役の成立（軽い 2 音の上行）")
def win_normal():
    m = Mix(0.5)
    m.add(0, blip(D6, 0.15, "fm", 0.7) * decay(0.15, 0.05), 0.35, -0.2)
    m.add(0.07, blip(A6, 0.25, "fm", 0.7) * decay(0.25, 0.08), 0.35, 0.2)
    return fit(reverb(m.out(), 0.15, 0.5), 0.6)


@sound("win_rare", "役成立", "Battle", "レア役の成立（鐘を重ねた 4 音のアルペジオと煌めき）")
def win_rare():
    m = Mix(0.9)
    for i, f in enumerate([D6, Fs6, A6, D7]):
        m.add(i * 0.06, blip(f, 0.25, "fm", 0.8) * decay(0.25, 0.08), 0.3, -0.5 + 0.33 * i)
        m.add(i * 0.06, bell(f, 0.4, 0.2, seed=1600 + i), 0.08, -0.5 + 0.33 * i)
    m.add(0.2, sparkle(0.6, 60, 3500, 7500, seed=1605) * ramp(0.6, 1, 0)[:, None], 0.25)
    return fit(delay(reverb(m.out(), 0.2, 0.7), 0.08, 0.3, 0.2), 1.0)


def _reach_tone(sec, f0, f1, seed, pos):
    t = tvec(sec)
    f = sweep(f0, f1, sec, 0.7)
    trem = 0.6 + 0.4 * np.sin(2 * np.pi * (8 + 10 * t / sec) * t)
    x = fm(f, 1.5, 1.8 + 1.0 * t / sec) * trem * adsr(sec, 0.02, 0.1, 0.8, 0.15)
    return pan(x, pos)


@sound("reach", "役成立", "Announcement", "リーチ（期待が高まる上昇トレモロ＋低い脈動）")
def reach():
    m = Mix(0.9)
    m.add(0, click(0.01, 1700, 1500, 6000), 0.4)
    m.add(0, _reach_tone(0.8, 440, 880, 1701, 0.0), 0.22)
    m.add(0, shepard(0.85, 150, 6, rate=1.6, accel=1.3, seed=1703) * adsr(0.85, 0.08, 0.1, 0.9, 0.15), 0.25)
    m.add(0, sub(0.8, 55, 0.5) * (0.6 + 0.4 * np.sin(2 * np.pi * 6 * tvec(0.8))), 0.35)
    m.add(0.0, metal(A5, 0.6, 0.25, seed=1702), 0.1)
    return fit(reverb(m.out(), 0.2, 0.7), 1.0)


@sound("reach_double", "役成立", "Announcement", "ダブルリーチ（5 度ずれた 2 本の上昇が左右で交互に脈打つ）")
def reach_double():
    m = Mix(1.1)
    m.add(0, click(0.01, 1800, 1500, 6000), 0.4)
    t = tvec(1.0)
    alt = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 7 * t))
    m.add(0, _reach_tone(1.0, 440, 880, 1801, -0.6) * lp(alt, 60)[:, None], 0.3)
    m.add(0, _reach_tone(1.0, 660, 1320, 1802, 0.6) * lp(1 - alt, 60)[:, None], 0.25)
    m.add(0, sub(1.0, 49, 0.6) * (0.6 + 0.4 * np.sin(2 * np.pi * 7 * t)), 0.4)
    m.add(0, shepard(1.05, 150, 6, rate=2.2, accel=1.4, seed=1804) * adsr(1.05, 0.08, 0.1, 0.9, 0.15), 0.25)
    m.add(0.0, metal(D6, 0.8, 0.3, seed=1803), 0.1)
    return fit(reverb(m.out(), 0.22, 0.8), 1.2)


@sound("aim_perfect", "目押し", "UI", "目押し PERFECT（オクターブで重なる明るいキン＋煌めき）")
def aim_perfect():
    m = Mix(0.45)
    m.add(0, blip(A6, 0.3, "fm", 1.0, chirp=2) * decay(0.3, 0.09), 0.3)
    m.add(0, glass(A6 * 2, 0.3, 0.1, seed=1900), 0.12, 0.3)
    m.add(0, glass(D7, 0.3, 0.12, seed=1901), 0.1, -0.3)
    m.add(0.03, sparkle(0.3, 70, 4000, 9000, seed=1902, tau=0.03) * ramp(0.3, 1, 0)[:, None], 0.2)
    return fit(reverb(m.out(), 0.15, 0.4), 0.5)


@sound("aim_good", "目押し", "UI", "目押し GOOD（控えめな 1 音）")
def aim_good():
    m = Mix(0.3)
    m.add(0, blip(Fs6, 0.2, "tri") * decay(0.2, 0.06), 0.35)
    m.add(0, click(0.006, 2000, 2000, 6000), 0.2)
    return fit(reverb(m.out(), 0.12, 0.3), 0.35)


@sound("aim_miss", "目押し", "UI", "目押し MISS（低く鈍い下降。責めすぎない音）")
def aim_miss():
    m = Mix(0.32)
    m.add(0, lp(triangle(sweep(330, 200, 0.22, 0.6)), 1500) * adsr(0.22, 0.005, 0.05, 0.5, 0.12), 0.4)
    m.add(0, thump(0.1, 220, 120, 0.02), 0.3)
    return fit(reverb(m.out(), 0.1, 0.3, 3000), 0.35)


@sound("stock_gain", "ストック", "Jackpot", "ストック獲得（宝石が光り、3 音で上がる）")
def stock_gain():
    m = Mix(0.7)
    m.add(0, metal(2200, 0.3, 0.08, seed=2100), 0.2, -0.2)
    for i, f in enumerate([A5, D6, A6]):
        m.add(0.04 + i * 0.05, blip(f, 0.2, "fm", 0.8) * decay(0.2, 0.06), 0.28, -0.3 + 0.3 * i)
    m.add(0.18, gem(D7, 0.45, seed=2101), 0.3)
    return fit(reverb(m.out(), 0.18, 0.6), 0.8)


@sound("stock_use", "ストック", "Jackpot", "ストック消費（宝石へ吸い込まれて弾ける）")
def stock_use():
    m = Mix(0.7)
    m.add(0, reverse_swell(0.25, A6, seed=2200), 0.5)
    m.add(0.25, glass(D7, 0.4, 0.12, seed=2201), 0.2)
    m.add(0.25, thump(0.25, 160, 60, 0.06), 0.6)
    m.add(0.25, blip(D6, 0.2, "fm") * decay(0.2, 0.06), 0.25)
    return fit(reverb(m.out(), 0.2, 0.6), 0.8)


@sound("rush_end", "RUSH継続", "Rush", "RUSH 終了（穏やかに下りて主音で落ち着く。翼が閉じる）")
def rush_end():
    m = Mix(1.8)
    for i, (at, f) in enumerate([(0.0, A6), (0.14, Fs6), (0.28, E6), (0.46, D6)]):
        m.add(at, blip(f, 0.35, "tri") * decay(0.35, 0.15), 0.3, 0.3 - 0.2 * i)
    m.add(0.46, pad([D4, A4, D5, Fs5], 1.2, a=0.05, r=0.9, cutoff=2500, seed=2300), 0.4)
    m.add(0.46, bell(D5, 1.2, 0.7, seed=2301), 0.12)
    m.add(0.1, whoosh(0.6, 4000, 600, 2302) * decay(0.6, 0.25, 0.05), 0.25)
    return fit(reverb(m.out(), 0.3, 1.2, 5000), 1.8)


@sound("heavens_gate", "RUSH継続", "Rush", "HEAVEN'S GATE 突入（門が開く低い地鳴り→天上の合唱と明るい和音）")
def heavens_gate():
    sec = 2.6
    m = Mix(sec)
    m.add(0, lp(noise(1.2, 2400, "brown"), 180) * ramp(1.2, 0.0, 1.0, 1.5), 0.6)
    m.add(0.2, riser(0.9, 500, 8000, 2401), 0.25)
    m.add(1.1, thump(0.7, 110, 36, 0.25), 0.9)
    m.add(1.1, choir([D5, Fs5, A5, D6], 1.4, "a", a=0.08, r=0.7, seed=2402), 0.6)
    m.add(1.1, pad([D4, A4, Fs5], 1.4, a=0.05, r=0.8, cutoff=4000, seed=2403), 0.3)
    m.add(1.15, bell(A5, 1.4, 0.8, seed=2404), 0.15, -0.3)
    m.add(1.25, bell(D6, 1.3, 0.7, seed=2405), 0.12, 0.3)
    m.add(1.15, sparkle(1.3, 60, 3000, 8000, seed=2406) * ramp(1.3, 1, 0, 0.6)[:, None], 0.22)
    return fit(saturate(reverb(m.out(), 0.35, 1.6, 6500), 1.2), sec)


@sound("gods_domain", "RUSH継続", "Rush", "GOD'S DOMAIN 突入（深い重低音のうねり→鐘の群れと神域の和音。HEAVEN'S GATE より低く重い）")
def gods_domain():
    sec = 3.2
    m = Mix(sec)
    t = tvec(1.4)
    m.add(0, sine(sweep(28, 46, 1.4, 1.5)) * ramp(1.4, 0, 1, 1.5) * (0.7 + 0.3 * np.sin(2 * np.pi * 3 * t)), 0.7)
    m.add(0.1, reverse_swell(1.2, D5, seed=2500), 0.55)
    out = silence_gap(m.out(), 1.3, 1.45, 0.004)
    m.buf = out
    m.add(1.45, thump(1.0, 100, 28, 0.35), 1.0)
    m.add(1.45, sub(1.2, 33, 0.6, drop=1.4), 0.55)
    m.add(1.45, choir([D4, A4, D5, E5, A5], 1.7, "o", a=0.06, r=0.9, seed=2501), 0.6)
    for i, f in enumerate([D5, A5, E6, Fs6, A6]):
        m.add(1.5 + 0.09 * i, bell(f, 1.5, 0.9, seed=2502 + i), 0.1, -0.6 + 0.3 * i)
    m.add(1.5, wings(1.0, seed=2510, flaps=3), 0.3)
    return fit(saturate(reverb(m.out(), 0.4, 2.0, 6000), 1.2), sec)


@sound("equip_upgrade", "装備", "UI", "装備強化（金床を打つ金属音＋上へ抜ける光）")
def equip_upgrade():
    m = Mix(0.8)
    m.add(0, metal(880, 0.5, 0.22, seed=2600, ratios=[1, 2.32, 4.25, 6.63, 9.38], amps=[1, 0.7, 0.4, 0.25, 0.15]), 0.4)
    m.add(0, click(0.01, 2601, 2000, 9000), 0.6)
    m.add(0, thump(0.15, 220, 120, 0.03), 0.4)
    m.add(0.1, sine(sweep(800, 3200, 0.3, 0.6)) * adsr(0.3, 0.01, 0.1, 0.5, 0.15), 0.12)
    m.add(0.15, sparkle(0.5, 50, 3000, 8000, seed=2602) * ramp(0.5, 1, 0)[:, None], 0.2)
    return fit(reverb(m.out(), 0.2, 0.6), 0.9)


@sound("set_bonus", "装備", "UI", "セットボーナス発動（3 つの部品がカチッとはまり、和音が広がる）")
def set_bonus():
    m = Mix(1.1)
    for i, f in enumerate([1800, 2100, 2500]):
        m.add(i * 0.08, lay(click(0.01, 2700 + i, 1500, 8000), (metal(f, 0.15, 0.04, seed=2710 + i), 0.3)), 0.5, -0.5 + 0.5 * i)
    m.add(0.26, pad([D5, Fs5, A5, D6], 0.8, a=0.02, r=0.5, cutoff=5000, seed=2720), 0.4)
    m.add(0.26, gem(A6, 0.6, seed=2721), 0.25)
    return fit(reverb(m.out(), 0.2, 0.8), 1.2)


@sound("enchant_awaken", "装備", "Jackpot", "エンチャント覚醒（渦巻く FM の上昇→ガラスの鳴りと和音）")
def enchant_awaken():
    m = Mix(1.3)
    t = tvec(0.6)
    swirl = fm(sweep(300, 1800, 0.6, 1.3), 1.5, 2.0 + np.sin(2 * np.pi * 9 * t)) * ramp(0.6, 0.1, 1.0, 1.5)
    m.add(0, pan(swirl, np.sin(2 * np.pi * 3 * t) * 0.7), 0.25)
    m.add(0.6, thump(0.4, 140, 50, 0.12), 0.6)
    m.add(0.6, glass(A6, 0.6, 0.25, seed=2800), 0.2)
    m.add(0.6, pad([D5, A5, E6], 0.7, a=0.01, r=0.4, cutoff=5500, seed=2801), 0.35)
    m.add(0.62, sparkle(0.6, 60, 3000, 8000, seed=2802) * ramp(0.6, 1, 0)[:, None], 0.2)
    return fit(reverb(m.out(), 0.25, 0.9), 1.4)


@sound("true_awaken", "装備", "Jackpot", "真覚醒（吸い込み→静寂→衝撃→合唱と鐘。エンチャント覚醒の上位）")
def true_awaken():
    sec = 2.3
    m = Mix(sec)
    m.add(0, reverse_swell(0.7, D6, seed=2900), 0.6)
    m.add(0, riser(0.7, 300, 7000, 2901), 0.25)
    m.add(0.85, thump(0.8, 120, 32, 0.28), 1.0)
    m.add(0.85, sub(0.9, 37, 0.4, drop=1.5), 0.5)
    m.add(0.85, choir([D5, A5, D6, Fs6], 1.3, "a", a=0.03, r=0.8, seed=2902), 0.55)
    m.add(0.9, bell(D5, 1.3, 0.8, seed=2903), 0.15)
    m.add(0.9, wings(0.8, seed=2904), 0.3)
    out = silence_gap(m.out(), 0.72, 0.85, 0.004)
    return fit(saturate(reverb(out, 0.3, 1.3, 6500), 1.2), sec)


@sound("boss_defeat", "戦闘", "Battle", "ボス撃破（巨大な衝撃→崩れる石→勝利の和音と鐘）")
def boss_defeat():
    sec = 2.8
    m = Mix(sec)
    m.add(0, thump(1.0, 110, 30, 0.35), 1.0)
    m.add(0, sub(1.0, 34, 0.5, drop=1.6), 0.6)
    m.add(0, noise_burst(0.6, 60, 4000, 0.12, 3000), 0.6)
    rr = np.random.default_rng(3001)
    for _ in range(30):   # 崩れる石
        at = rr.uniform(0.1, 1.3)
        f = rr.uniform(140, 420)
        m.add(at, stone_hit(0.15, f, f * 0.55, 0.025, seed=int(rr.random() * 1e6), grit=0.7),
              rr.uniform(0.05, 0.22) * (1 - at / 1.6), rr.uniform(-0.8, 0.8))
    for i, f in enumerate([D5, Fs5, A5, D6]):
        m.add(0.6 + i * 0.09, blip(f, 0.4, "square", 0.8) * decay(0.4, 0.2), 0.2, -0.5 + 0.33 * i)
    m.add(0.95, pad([D4, A4, D5, Fs5, A5], 1.6, a=0.02, r=1.0, cutoff=5000, seed=3002), 0.45)
    m.add(1.0, bell(D5, 1.6, 0.9, seed=3003), 0.15)
    return fit(saturate(reverb(m.out(), 0.3, 1.4, 6000), 1.2), sec)


# ================================================================ パチスロ全開版（2026-12-22 人間の指示「日本のパチスロを見習え」）
# 歪ませた矩形波とノコギリ波の束、2〜5kHz の張り出し、ビットクラッシュ、サイレン、32 分音符の高速アルペジオ、
# 加速するロール、そして音圧。上限（-1dBTP）は守るが、音量は通常版より 5dB ほど大きい。

def _hot_kick(sec=0.35, f_hi=180, f_lo=45, tau=0.12, drive=3.0):
    k = lay(thump(sec, f_hi, f_lo, tau, 0.02), (click(0.01, 7001, 1000, 6000), 0.6))
    return hardclip(k, drive, 9000)


def _crash(sec=1.2, seed=0):
    nz = hp(noise(sec, seed), 3500) * decay(sec, sec * 0.35, 0.002)
    mt = metal(4200, sec, sec * 0.3, seed=seed + 1, ratios=[1, 1.47, 2.09, 2.56, 3.37], amps=[1, .8, .6, .5, .3]) * 0.4
    return lp(nz * 0.7 + mt, 11000)


def _lead(f, sec, seed=0, crush=True, drive=3.0):
    """攻めた電子音のリード（矩形波＋ノコギリ波の束を歪ませ、少しビットクラッシュ）。"""
    x = square(f, sec, width=0.5) * 0.6 + supersaw(f, sec, 5, 0.12, seed=seed) * 0.5 + 0.3 * square(np.asarray(f) * 2 if np.ndim(f) else f * 2, sec, 0.25)
    x = hardclip(x * 0.5, drive, 11000)
    if crush:
        x = x * 0.75 + bitcrush(x, 7, 3) * 0.25
    return presence(x, 0.5)


def _arp(notes, sec, step, seed=0, gain_decay=0.04):
    """高速アルペジオ（step 秒ごとに notes を巡回）。"""
    out = np.zeros(n_of(sec))
    k = 0
    t = 0.0
    while t < sec - 0.01:
        f = notes[k % len(notes)]
        ln = min(step * 1.6, sec - t)
        x = _lead(f, ln, seed=seed + k, crush=False, drive=2.0) * decay(ln, gain_decay, 0.001)
        i = int(t * SR)
        out[i:i + len(x)] += x[: len(out) - i]
        k += 1
        t += step
    return out


def _hot_announce(tier):
    if tier == "normal":
        sec = 0.62
        m = Mix(sec)
        m.add(0, _hot_kick(0.12, 260, 120, 0.03, 2.5), 0.7)
        f = vibrato(glide([(0, 400), (0.05, 1700), (0.1, 2400), (0.5, 2400)], 0.5), 9.0, 0.5, start=0.28, ramp=0.05)
        m.add(0.02, _lead(f, 0.5, seed=7100) * adsr(0.5, 0.003, 0.05, 0.85, 0.2), 0.45)
        m.add(0.02, fm(f * 2, 1.414, 2.0) * adsr(0.5, 0.003, 0.05, 0.6, 0.2), 0.12, 0.3)
        out = delay(m.out(), 0.06, 0.35, 0.3, tone=7000, taps=3)
        return fit(reverb(out, 0.15, 0.5, 9000), 0.9)
    if tier == "strong":
        sec = 0.75
        m = Mix(sec)
        m.add(0, _hot_kick(0.2, 220, 60, 0.06, 3.0), 0.8)
        m.add(0, sub(0.3, 50, 0.1), 0.5)
        pts = [(0, 400), (0.035, 1300), (0.06, 1150), (0.09, 1800), (0.14, 3200), (0.6, 3200)]
        f = vibrato(glide(pts, 0.6), 10.0, 0.7, start=0.3, ramp=0.05)
        m.add(0.02, _lead(f, 0.6, seed=7200) * adsr(0.6, 0.003, 0.05, 0.85, 0.25), 0.4)
        m.add(0.02, _lead(f * 0.5, 0.6, seed=7210) * adsr(0.6, 0.003, 0.05, 0.85, 0.25), 0.25, -0.4)
        m.add(0.02, _lead(f * 0.75, 0.6, seed=7220, crush=False) * adsr(0.6, 0.003, 0.05, 0.85, 0.25), 0.18, 0.4)
        m.add(0.16, _crash(0.5, 7230), 0.25)
        out = delay(m.out(), 0.055, 0.4, 0.3, tone=8000, taps=4)
        return fit(reverb(out, 0.18, 0.6, 9000), 1.1)
    # premium: ポポポ→キュイィィン（サイレンで揺れる和音）＋虹色の 32 分音符
    sec = 0.95
    m = Mix(sec)
    for i, (fh, fl) in enumerate([(240, 110), (300, 140), (380, 170)]):
        m.add(i * 0.05, _hot_kick(0.08, fh, fl, 0.02, 2.5), 0.6, -0.4 + 0.4 * i)
    m.add(0.12, _hot_kick(0.4, 160, 40, 0.15, 3.5), 0.8)
    base = glide([(0, 300), (0.06, 1500), (0.12, 2400), (0.65, 2400)], 0.65)
    wob = siren(0.65, 1.0, 2 ** (0.8 / 12), 7.0)
    for ratio, g, p in [(1.0, 0.35, 0), (0.5, 0.22, -0.5), (0.75, 0.2, 0.5), (1.25, 0.15, -0.2)]:
        m.add(0.13, _lead(base * ratio * np.where(tvec(0.65) > 0.3, wob, 1.0), 0.65, seed=7300 + int(ratio * 10))
              * adsr(0.65, 0.003, 0.05, 0.85, 0.3), g, p)
    m.add(0.28, _arp([D6, Fs6, A6, D7, A6, Fs6], 0.55, 1 / 32 * 2, seed=7350), 0.18, 0.2)
    m.add(0.25, _crash(0.7, 7360), 0.3)
    out = delay(m.out(), 0.05, 0.4, 0.3, tone=8000, taps=4)
    return fit(reverb(out, 0.2, 0.8, 9000), 1.4)


for _tier, _jp in [("normal", "全開 通常先告知: 歪んだ矩形波の束が 2400Hz へ駆け上がり、速いビブラートで鳴き続ける"),
                   ("strong", "全開 強先告知: 2 段で 3200Hz へ。オクターブ下と 5 度を重ね、シンバルの炸裂"),
                   ("premium", "全開 プレミア先告知: ポポポの 3 連打→サイレンで揺れる和音のキュイィン＋32 分音符の虹色アルペジオ")]:
    sound(f"announce_{_tier}_c", "先告知", "Announcement", _jp, group=f"announce_{_tier}", default=True, hot=True)(
        lambda t=_tier: _hot_announce(t))


def _jp_hot():
    """G: パチスロ全開。歪んだ和音の連打が上がり、0.65 から鳴き続ける高音・サイレン・高速アルペジオ・シンバル。"""
    m = Mix(1.8)
    m.add(0.0, _hot_kick(0.03, 260, 140, 0.01, 2.0), 0.8)
    m.add(0.15, _hot_kick(0.5, 170, 38, 0.14, 4.0), 1.0)
    m.add(0.15, sub(0.4, 41, 0.12, drop=1.5), 0.5)
    m.add(0.15, _lead(sweep(600, 4000, 0.08, 0.5), 0.08, seed=7400) * decay(0.08, 0.04), 0.35)
    for at, (r, f5) in [(0.23, (D5, A5)), (0.35, (Fs5, note("C#6"))), (0.5, (A5, note("E6")))]:
        ln = 0.11
        stab = _lead(np.full(n_of(ln), r * 2), ln, seed=int(r)) + _lead(np.full(n_of(ln), f5 * 2), ln, seed=int(f5)) * 0.8
        m.add(at, stab * adsr(ln, 0.001, 0.03, 0.7, 0.03), 0.4)
        m.add(at, _hot_kick(0.1, 200, 90, 0.025, 2.5), 0.45)
    m.add(0.43, roll(0.185, 16, 48, seed=7410), 0.35)
    # 0.65 鳴き続ける高音（ピーーー）と和音
    hold = 1.1
    f = vibrato(np.full(n_of(hold), D7), 8.5, 0.45, start=0.2, ramp=0.15)
    m.add(0.65, _lead(f, hold, seed=7420) * adsr(hold, 0.002, 0.1, 0.8, 0.45), 0.3)
    m.add(0.65, supersaw(np.full(n_of(hold), D5), hold, 7, 0.3, seed=7430) * adsr(hold, 0.002, 0.15, 0.7, 0.5), 0.3, -0.3)
    m.add(0.65, supersaw(np.full(n_of(hold), A5), hold, 7, 0.3, seed=7440) * adsr(hold, 0.002, 0.15, 0.7, 0.5), 0.25, 0.3)
    m.add(0.65, supersaw(np.full(n_of(hold), Fs5), hold, 7, 0.3, seed=7445) * adsr(hold, 0.002, 0.15, 0.7, 0.5), 0.2)
    m.add(0.65, _lead(siren(hold, A6, D7, 3.0), hold, seed=7450, crush=True) * adsr(hold, 0.05, 0.1, 0.6, 0.4), 0.1, 0.5)
    m.add(0.65, _arp([D6, Fs6, A6, D7, Fs6, A6, D7, Fs6 * 2], 1.0, 1 / 32 * 2, seed=7460), 0.16, -0.4)
    m.add(0.65, _hot_kick(0.6, 150, 36, 0.2, 4.0), 0.9)
    m.add(0.65, sub(0.8, 37, 0.35, drop=1.6), 0.5)
    m.add(0.65, _crash(1.1, 7470), 0.4)
    m.add(0.8, sparkle(0.9, 120, 3000, 9000, seed=7480, tau=0.04), 0.3)
    out = silence_gap(m.out(), 0.03, 0.15, 0.003)
    out = silence_gap(out, 0.615, 0.65, 0.003)
    out = bloom(reverb(out, 0.18, 0.8, 9000), 0.3, 1.0, 0.15, at=0.65)
    return fit(saturate(out, 1.8), 1.8)


sound("jackpot_confirm_g", "大当たり確定", "Jackpot", "大当たり確定音 G パチスロ全開（歪んだ和音の連打→鳴き続ける高音・サイレン・32 分音符・シンバル）",
      group="jackpot_confirm", markers=JP_MARKERS, default=True, hot=True)(_jp_hot)


def _rush_hot():
    """E: パチスロ全開の RUSH 突入。加速するロールとサイレンで溜め、無音、爆発的な衝撃と歪んだファンファーレ。"""
    sec = 2.4
    m = Mix(sec)
    m.add(0.0, reverse_swell(0.15, A6, seed=7500), 0.5)
    m.add(0.15, _lead(np.full(n_of(0.08), D7), 0.08, seed=7501) * decay(0.08, 0.03), 0.3)
    rs = 0.65
    t = tvec(rs)
    m.add(0.15, roll(rs, 8, 64, seed=7502) * ramp(rs, 0.3, 1.0, 1.2), 0.5)
    m.add(0.15, _lead(sweep(220, 1760, rs, 1.4), rs, seed=7503) * ramp(rs, 0.1, 1.0, 1.5), 0.25)
    m.add(0.15, _lead(siren(rs, 600, 1400, 4.0) * sweep(1, 2, rs, 1.5), rs, seed=7504) * ramp(rs, 0.0, 1.0, 2.0), 0.12, 0.4)
    m.add(0.15, shepard(rs, 100, 7, 2.8, 1.7, seed=7505) * ramp(rs, 0.1, 1.0, 1.5), 0.25)
    m.add(0.15, sine(sweep(32, 55, rs, 1.2)) * ramp(rs, 0, 1, 2), 0.6)
    m.add(0.4, _crash(0.3, 7506), 0.3, 0.3)
    m.add(0.75, _lead(sweep(2000, 4200, 0.05, 0.5), 0.05, seed=7507), 0.3)
    out = silence_gap(m.out(), 0.8, 1.0, 0.004)
    m.buf = out
    m.add(1.0, _hot_kick(0.9, 160, 30, 0.3, 4.5), 1.0)
    m.add(1.0, sub(1.0, 34, 0.45, drop=1.6), 0.6)
    m.add(1.0, _crash(1.3, 7508), 0.5)
    # 歪んだファンファーレ（D の長和音を 16 分で駆け上がり、最後は鳴き続ける）
    fan = [D5, Fs5, A5, D6, Fs6, A6]
    for i, f in enumerate(fan):
        ln = 0.09 if i < len(fan) - 1 else 1.1
        x = _lead(np.full(n_of(ln), f), ln, seed=7510 + i)
        if i == len(fan) - 1:
            x = _lead(vibrato(np.full(n_of(ln), f), 8.0, 0.4, start=0.25), ln, seed=7510 + i)
        m.add(1.0 + i * 0.045, x * adsr(ln, 0.001, 0.03, 0.8, min(ln * 0.5, 0.5)), 0.3, -0.5 + 0.2 * i)
    hold = 1.2
    for f, p in [(D4, -0.4), (A4, 0.4), (Fs5, 0.0), (D5, 0.0)]:
        m.add(1.0, supersaw(np.full(n_of(hold), f), hold, 7, 0.3, seed=int(f)) * adsr(hold, 0.002, 0.2, 0.7, 0.6), 0.2, p)
    m.add(1.27, _arp([D7, A6, Fs6, D6, Fs6, A6], 0.9, 1 / 32 * 2, seed=7520), 0.14, 0.4)
    m.add(1.05, wings(1.0, seed=7530), 0.45)
    m.add(1.1, sparkle(1.1, 120, 3000, 9000, seed=7531, tau=0.04), 0.3)
    out = bloom(reverb(m.out(), 0.2, 1.0, 9000), 0.3, 1.0, 0.25, at=1.0)
    return fit(saturate(out, 1.8), sec)


sound("rush_enter_e", "RUSH突入", "Rush", "JACKPOT RUSH 突入 E パチスロ全開（加速するロールとサイレン→無音→爆発と歪んだファンファーレ）",
      group="rush_enter", markers=RUSH_MARKERS, default=True, hot=True)(_rush_hot)


# ================================================================ 戦闘・汎用（仮音源の置き換え）

@sound("freeze", "演出", "Jackpot", "フリーズ（レバーがガコッとロック→無音の中で身震いが強まり、最後に吸い込んで解放へ）。3.1 秒")
def freeze():
    sec = 3.1
    m = Mix(sec)
    m.add(0, _hot_kick(0.4, 150, 45, 0.12, 3.0), 0.9)
    m.add(0, metal(310, 0.6, 0.25, seed=8001), 0.3)
    m.add(0, click(0.02, 8002, 600, 4000), 0.7)
    m.add(0.02, sine(sweep(1200, 80, 0.4, 0.5)) * decay(0.4, 0.12), 0.2)   # 電源が落ちるような下降
    # 身震い（だんだん強く・速く）
    t, gap, k = 0.6, 0.45, 0
    while t < 2.85:
        m.add(t, stone_hit(0.12, 140, 70, 0.03, seed=8010 + k, grit=0.5), 0.08 + 0.05 * k, (-1) ** k * 0.4)
        t += gap
        gap = max(0.18, gap * 0.85)
        k += 1
    m.add(0.5, lp(noise(2.4, 8003, "brown"), 120) * ramp(2.4, 0.0, 1.0, 2.0), 0.35)
    m.add(2.55, reverse_swell(0.55, D6, seed=8004), 0.7)
    return fit(reverb(m.out(), 0.25, 1.2, 4000), sec)


@sound("reverse", "演出", "Reel", "逆回転（リールが巻き戻る。逆向きの回転音と下降する魔力）")
def reverse_spin():
    sec = 1.5
    t = tvec(sec)
    rate = 6 + 18 * np.sin(np.pi * t / sec)
    ph = np.cumsum(rate) / SR
    ticks = (0.5 + 0.5 * np.cos(2 * np.pi * ph)) ** 12
    x = bp(noise(sec, 8100), 900, 3200) * ticks * 0.6 + lp(noise(sec, 8101, "brown"), 300) * 0.8
    x = st(x) * np.sin(np.pi * t / sec)[:, None] ** 0.5
    m = Mix(sec)
    m.add(0, x, 1.0)
    m.add(0, reverse(st(fm(sweep(200, 1400, sec, 0.7), 1.5, 1.5) * decay(sec, 0.6))), 0.15)
    return fade(reverb(m.out(), 0.15, 0.6)[: n_of(sec)], 0.01, 0.1)


@sound("impact", "戦闘", "Battle", "重い衝撃（被弾・フリーズ解放・画面の揺れ）")
def impact():
    m = Mix(0.8)
    m.add(0, _hot_kick(0.6, 150, 38, 0.16, 2.5), 0.9)
    m.add(0, noise_burst(0.3, 80, 2500, 0.05, 8200), 0.5)
    m.add(0, stone_hit(0.3, 200, 90, 0.05, seed=8201), 0.4)
    return fit(reverb(m.out(), 0.2, 0.7, 4000), 0.9)


@sound("hit", "戦闘", "Battle", "攻撃が当たった（短く芯のある打撃＋金属のきらめき）")
def hit():
    m = Mix(0.4)
    m.add(0, _hot_kick(0.2, 220, 70, 0.05, 2.5), 0.7)
    m.add(0, noise_burst(0.1, 1500, 7000, 0.02, 8300), 0.45)
    m.add(0.005, metal(1760, 0.25, 0.06, seed=8301), 0.15, 0.3)
    return fit(reverb(m.out(), 0.12, 0.35), 0.45)


@sound("spark", "戦闘", "Battle", "火花（パチパチと散る高い粒）")
def spark():
    m = Mix(0.6)
    m.add(0, click(0.015, 8400, 2000, 9000), 0.6)
    m.add(0, sparkle(0.5, 90, 2500, 7500, seed=8401, tau=0.025) * ramp(0.5, 1, 0, 0.6)[:, None], 0.5)
    return fit(reverb(m.out(), 0.1, 0.3), 0.6)


@sound("glow", "戦闘", "Battle", "魔力の光（柔らかく膨らんで消える和音）")
def glow():
    m = Mix(0.9)
    m.add(0, pad([D5, A5, D6], 0.8, a=0.08, r=0.5, cutoff=4000, seed=8500, kind="tri"), 0.5)
    m.add(0.05, glass(A6, 0.6, 0.2, seed=8501), 0.12)
    m.add(0.05, sparkle(0.6, 30, 3000, 7000, seed=8502), 0.15)
    return fit(reverb(m.out(), 0.3, 0.8), 1.0)


@sound("hum", "演出", "Ambient", "低い魔力のうなり（SECOND WIND の始まり・不穏な気配）")
def hum():
    sec = 1.6
    t = tvec(sec)
    x = saw(np.full(n_of(sec), D2), seed=8600) + saw(np.full(n_of(sec), D2 * 1.006), seed=8601)
    x = lp(x, 500) * (0.7 + 0.3 * np.sin(2 * np.pi * 4 * t)) * adsr(sec, 0.15, 0.2, 0.8, 0.6)
    m = Mix(sec)
    m.add(0, x, 0.5)
    m.add(0, metal(D3, sec, 0.8, seed=8602, bright=0.5), 0.15)
    return fit(reverb(m.out(), 0.4, 1.2, 2500), 1.9)


@sound("bell", "演出", "Jackpot", "遺跡の鐘（天国の扉・神聖な場面）")
def temple_bell():
    m = Mix(2.6)
    m.add(0, bell(D4, 2.4, 1.6, seed=8700), 0.6)
    m.add(0, bell(A4, 2.2, 1.2, seed=8701), 0.25, 0.3)
    m.add(0, thump(0.3, 120, 60, 0.08), 0.3)
    return fit(reverb(m.out(), 0.5, 2.0, 5000), 2.8)


@sound("count", "演出", "UI", "カウント（数字が進む短い電子音）")
def count():
    m = Mix(0.12)
    m.add(0, blip(A6, 0.08, "square", 0.8) * decay(0.08, 0.02), 0.4)
    m.add(0, click(0.005, 8800, 2000, 6000), 0.2)
    return m.out()


# ================================================================ ラン画面の UI（マップ・報酬・ショップ・休憩・イベント・設定）
# 短く控えめに。主音 D の系統で、ゲーム中の音と調がそろう。

@sound("ui_select", "UI", "UI", "選択・決定（真鍮を軽く弾く 2 音）")
def ui_select():
    m = Mix(0.25)
    m.add(0, blip(A5, 0.1, "fm", 0.6) * decay(0.1, 0.03), 0.3)
    m.add(0.035, blip(D6, 0.15, "fm", 0.6) * decay(0.15, 0.045), 0.3)
    m.add(0, click(0.005, 9001, 2000, 6000), 0.15)
    return fit(reverb(m.out(), 0.08, 0.3), 0.28)


@sound("ui_cancel", "UI", "UI", "できない・戻る（低く短い下降）")
def ui_cancel():
    m = Mix(0.22)
    m.add(0, lp(triangle(sweep(440, 300, 0.12, 0.6)), 2000) * decay(0.12, 0.04), 0.35)
    m.add(0, thump(0.06, 260, 160, 0.012), 0.25)
    return fit(reverb(m.out(), 0.06, 0.25, 3000), 0.24)


@sound("ui_open", "UI", "UI", "画面が開く（紙と風がふわっと広がる）")
def ui_open():
    m = Mix(0.4)
    m.add(0, whoosh(0.3, 800, 5000, 9100) * adsr(0.3, 0.06, 0.1, 0.6, 0.15), 0.4)
    m.add(0.08, glass(D6 * 2, 0.25, 0.08, seed=9101), 0.06, 0.2)
    return fit(reverb(m.out(), 0.12, 0.4), 0.45)


@sound("map_move", "UI", "UI", "マップのマスへ進む（石の上の足音＋小さな鈴）")
def map_move():
    m = Mix(0.35)
    m.add(0, stone_hit(0.1, 240, 140, 0.018, seed=9200, grit=0.6), 0.5, -0.2)
    m.add(0.09, stone_hit(0.1, 220, 130, 0.018, seed=9201, grit=0.6), 0.4, 0.2)
    m.add(0.12, glass(A6, 0.2, 0.06, seed=9202), 0.06)
    return fit(reverb(m.out(), 0.1, 0.35), 0.38)


@sound("gold_gain", "UI", "UI", "ゴールドを得る（硬貨が触れ合うチャリン）")
def gold_gain():
    m = Mix(0.5)
    for i, f in enumerate([3200, 4100, 3700]):
        m.add(i * 0.045, metal(f, 0.3, 0.08, seed=9300 + i, ratios=[1, 1.47, 2.09, 2.56], amps=[1, .6, .4, .3]), 0.18,
              -0.3 + 0.3 * i)
    m.add(0, click(0.006, 9310, 2500, 8000), 0.25)
    return fit(reverb(m.out(), 0.1, 0.35), 0.5)


@sound("shop_buy", "UI", "UI", "購入（硬貨を置く音と、決まった 3 音）")
def shop_buy():
    m = Mix(0.55)
    m.add(0, metal(2900, 0.2, 0.05, seed=9400, ratios=[1, 1.47, 2.09], amps=[1, .5, .3]), 0.2)
    m.add(0, thump(0.06, 400, 250, 0.012), 0.2)
    for i, f in enumerate([D6, Fs6, A6]):
        m.add(0.06 + i * 0.05, blip(f, 0.15, "fm", 0.6) * decay(0.15, 0.05), 0.2, -0.2 + 0.2 * i)
    return fit(reverb(m.out(), 0.12, 0.4), 0.55)


@sound("relic_gain", "UI", "UI", "レリックを得る（宝石の光と、上へ開く短い和音）")
def relic_gain():
    m = Mix(0.9)
    m.add(0, gem(A6, 0.6, seed=9500), 0.3)
    m.add(0.05, pad([D5, A5, D6, Fs6], 0.7, a=0.02, r=0.45, cutoff=5000, seed=9501, kind="tri"), 0.35)
    m.add(0.05, sparkle(0.6, 50, 3000, 7500, seed=9502) * ramp(0.6, 1, 0)[:, None], 0.15)
    return fit(reverb(m.out(), 0.2, 0.7), 0.95)


@sound("rest_heal", "UI", "UI", "休憩で回復（焚き火のぬくもりと、ゆっくり満ちる和音）")
def rest_heal():
    sec = 1.3
    m = Mix(sec)
    m.add(0, pad([D4, A4, D5, Fs5], 1.2, a=0.35, r=0.6, cutoff=2500, seed=9600, kind="tri"), 0.4)
    crackle = np.zeros(n_of(1.2))
    rr = np.random.default_rng(9601)
    for _ in range(25):
        i = int(rr.random() * n_of(1.1))
        c = click(0.004, int(rr.random() * 1e6), 1500, 6000)
        crackle[i:i + len(c)] += c * rr.uniform(0.2, 0.7)
    m.add(0, crackle, 0.2)
    m.add(0.4, glass(D6, 0.6, 0.25, seed=9602), 0.06)
    return fit(reverb(m.out(), 0.25, 0.9, 5000), sec)


@sound("reel_edit", "UI", "UI", "リール改造の確定（歯車が噛み合い、石の円筒が 1 コマ回る）")
def reel_edit():
    m = Mix(0.6)
    m.add(0, click(0.01, 9700, 1500, 7000), 0.4)
    m.add(0.03, metal(900, 0.2, 0.05, seed=9701), 0.15)
    m.add(0.08, stone_hit(0.2, 200, 100, 0.04, seed=9702, grit=0.5), 0.5)
    m.add(0.12, blip(D6, 0.2, "fm", 0.6) * decay(0.2, 0.06), 0.2)
    m.add(0.12, glass(A6, 0.3, 0.1, seed=9703), 0.08, 0.3)
    return fit(reverb(m.out(), 0.12, 0.45), 0.65)


@sound("run_won", "UI", "Jackpot", "ラン踏破（短いファンファーレ: D の長和音を駆け上がり、鐘で締める）")
def run_won():
    sec = 2.4
    m = Mix(sec)
    for i, (at, f, ln) in enumerate([(0.0, D5, 0.14), (0.14, Fs5, 0.14), (0.28, A5, 0.14), (0.42, D6, 0.9)]):
        m.add(at, blip(np.full(n_of(ln), f), ln, "square", 0.8) * adsr(ln, 0.005, 0.05, 0.7, min(0.3, ln * 0.4)), 0.25,
              -0.3 + 0.2 * i)
    m.add(0.42, pad([D4, A4, D5, Fs5, A5], 1.6, a=0.02, r=1.0, cutoff=5000, seed=9800), 0.45)
    m.add(0.42, thump(0.5, 120, 40, 0.15), 0.6)
    m.add(0.45, bell(D5, 1.8, 1.0, seed=9801), 0.15)
    m.add(0.45, sparkle(1.3, 60, 3000, 8000, seed=9802) * ramp(1.3, 1, 0, 0.7)[:, None], 0.2)
    return fit(reverb(m.out(), 0.25, 1.2), sec)


@sound("run_lost", "UI", "Battle", "力尽きた（光が消え、低い和音へ沈む）")
def run_lost():
    sec = 2.2
    m = Mix(sec)
    for i, (at, f) in enumerate([(0.0, A5), (0.25, note("F5")), (0.55, D5)]):
        m.add(at, blip(f, 0.5, "tri") * decay(0.5, 0.25), 0.25, 0.2 - 0.2 * i)
    m.add(0.55, pad([D3, A3, note("F4")], 1.6, a=0.05, r=1.2, cutoff=1500, seed=9900), 0.45)
    m.add(0.55, thump(0.6, 90, 35, 0.25), 0.5)
    m.add(0.6, metal(D3, 1.5, 1.0, seed=9901, bright=0.5), 0.1)
    return fit(reverb(m.out(), 0.3, 1.5, 3000), sec)


# ================================================================ ホール直撃版（2026-12-22 夜 人間の指示「まだ上品すぎる」）
# 残響と合唱を外し、耳元で鳴る乾いた音にする。主役は 2〜5kHz に張り出した歪んだ電子音（_lead）、
# 機械の連打（金属のチッ・カッ）、硬いキックとスネア。残響の代わりに 20〜40ms の短い跳ね返り（slap）だけ使う。
# 既存の部品の音は変えない（他のスレッドも使うため）。この節の関数は新しい名前で足し、
# 同じ音 ID の中身をここで差し替える（_override）。以前の版は Git の履歴に残る。

def _override(id, fn, desc=None, default=None):
    """登録済みの音 ID の中身を差し替える（ホール直撃版）。"""
    for e in REGISTRY:
        if e["id"] == id:
            e["fn"] = fn
            e["hot"] = True
            if desc:
                e["desc"] = desc
            if default is not None:
                e["default"] = default
            return
    raise KeyError(id)


def _slap(x, time=0.028, mix=0.18):
    """残響の代わりの短い跳ね返り（狭い部屋の壁 1 枚ぶん）。"""
    return delay(x, time, 0.25, mix, tone=7000, taps=2)


def _tick(sec=0.018, seed=0, f=3400):
    """機械のチッ（金属片が当たる、乾いた高い粒）。"""
    return click(sec, seed, 2500, 11000) * 0.8 + resonator(noise(sec, seed + 1) * decay(sec, 0.002, 0), f, 25) * 0.35


def _snare_raw(sec=0.16, seed=0):
    body = thump(sec, 330, 200, 0.03, 0.008)
    nz = bp(noise(sec, seed), 1500, 7500) * decay(sec, 0.045, 0.0005)
    return hardclip(body * 0.6 + nz, 2.5, 10000)


def _stab(freqs, sec, seed=0, drive=3.0, rel=0.4):
    """歪んだ和音の一撃（矩形波とノコギリ波の束）。"""
    x = np.zeros(n_of(sec))
    for i, f in enumerate(freqs):
        x += _lead(np.full(n_of(sec), f), sec, seed=seed + 11 * i, crush=False, drive=drive)
    return x / max(1, len(freqs)) ** 0.6 * adsr(sec, 0.001, 0.02, 0.75, sec * rel)


def _ticks(count, step, seed=0, f=3400, accel=1.0):
    """連打（メダルが数えられていくチチチチ）。accel < 1 で間隔が縮む。"""
    out, t, g = [], 0.0, step
    for k in range(count):
        out.append((t, _tick(0.018, seed + k, f * (1 + 0.03 * (k % 3)))))
        t += g
        g *= accel
    total = Mix(t + 0.05)
    for at, x in out:
        total.add(at, x, 1.0)
    return total.out().mean(axis=1)


# ---- 通常操作

def _lever_raw():
    m = Mix(0.22)
    m.add(0.000, _hot_kick(0.14, 240, 70, 0.045, 3.0), 0.9)
    m.add(0.000, click(0.010, 8001, 1500, 9000), 0.9)
    m.add(0.026, _tick(0.02, 8002, 2900), 0.8, -0.15)           # 歯車が噛む 2 段目（ガ・コン）
    m.add(0.026, metal(1180, 0.06, 0.018, seed=8003), 0.3, 0.2)
    m.add(0.05, _lead(sweep(380, 1500, 0.07, 0.5), 0.07, seed=8004, drive=2.5) * decay(0.07, 0.03), 0.2)  # ギュン
    return _slap(m.out(), 0.022, 0.12)


def _stop_raw(order):
    """停止音。カッと乾いて止まる。1→2→3 で D6 → A6 → D5+A5（和音の完成）。"""
    if order == 3:
        m = Mix(0.3)
        m.add(0, click(0.012, 8101, 1800, 10000), 1.0, 0.4)
        m.add(0, _hot_kick(0.22, 200, 52, 0.06, 3.5), 1.0, 0.25)
        m.add(0, _tick(0.02, 8102, 3000), 0.7, 0.4)
        m.add(0.002, _stab([D5, A5], 0.09, seed=8103, drive=2.5) * decay(0.09, 0.03), 0.3, 0.3)
        m.add(0.002, metal(D6, 0.12, 0.03, seed=8104), 0.2, 0.5)
        return _slap(m.out(), 0.03, 0.16)
    f = D6 if order == 1 else A6
    p = -0.45 if order == 1 else 0.0
    m = Mix(0.16)
    m.add(0, click(0.010, 8110 + order, 2200, 11000), 1.0, p)
    m.add(0, _hot_kick(0.08, 320, 140, 0.018, 2.5), 0.5, p)
    m.add(0, _tick(0.016, 8120 + order, 3600 if order == 1 else 4200), 0.6, p)
    m.add(0.002, _lead(np.full(n_of(0.05), f), 0.05, seed=8130 + order, crush=False, drive=2.0) * decay(0.05, 0.014), 0.22, p)
    return _slap(m.out(), 0.024, 0.12)


def _button_raw():
    m = Mix(0.06)
    m.add(0, click(0.006, 8201, 3000, 11000), 0.9)
    m.add(0, _tick(0.012, 8202, 4400), 0.4)
    m.add(0, thump(0.04, 500, 300, 0.008), 0.35)
    return m.out()


def _stop3_win_raw():
    m = Mix(0.55)
    m.add(0.01, _arp([D6, Fs6, A6, D7, A6, D7, Fs6 * 2, D7], 0.32, 1 / 32 * 1.1, seed=8301, gain_decay=0.025), 0.4)
    m.add(0.01, _ticks(6, 0.04, seed=8302, f=4200), 0.3, 0.3)
    return _slap(m.out(), 0.03, 0.2)


# ---- 先告知（ポキュイン）

def _ann_raw(tier):
    if tier == "normal":
        m = Mix(0.62)
        m.add(0, _hot_kick(0.1, 280, 120, 0.025, 3.0), 0.8)                       # ポ
        m.add(0, click(0.008, 8401, 2000, 9000), 0.5)
        f = vibrato(glide([(0, 500), (0.035, 1800), (0.075, 2600), (0.5, 2600)], 0.5), 11.0, 0.55, start=0.22, ramp=0.04)
        m.add(0.018, _lead(f, 0.5, seed=8402, drive=4.0) * adsr(0.5, 0.002, 0.04, 0.9, 0.16), 0.5)
        m.add(0.018, _lead(f * 2, 0.5, seed=8403, crush=False, drive=3.0) * adsr(0.5, 0.002, 0.04, 0.6, 0.16), 0.12, 0.3)
        return fit(_slap(m.out(), 0.032, 0.2), 0.7)
    if tier == "strong":
        m = Mix(0.82)
        for i in range(2):                                                          # ポポッ
            m.add(i * 0.05, _hot_kick(0.09, 260 + 40 * i, 110, 0.022, 3.0), 0.7)
        m.add(0.1, _hot_kick(0.25, 200, 50, 0.07, 4.0), 0.8)
        pts = [(0, 500), (0.03, 1500), (0.05, 1300), (0.08, 2000), (0.12, 3300), (0.6, 3300)]
        f = vibrato(glide(pts, 0.62), 12.0, 0.75, start=0.24, ramp=0.04)
        m.add(0.1, _lead(f, 0.62, seed=8410, drive=4.5) * adsr(0.62, 0.002, 0.04, 0.9, 0.2), 0.42)
        m.add(0.1, _lead(f * 0.5, 0.62, seed=8411, drive=4.0) * adsr(0.62, 0.002, 0.04, 0.9, 0.2), 0.28, -0.45)
        m.add(0.1, _lead(f * 0.75, 0.62, seed=8412, crush=False) * adsr(0.62, 0.002, 0.04, 0.9, 0.2), 0.2, 0.45)
        m.add(0.12, _ticks(10, 0.045, seed=8413, f=4600, accel=0.9), 0.3, 0.2)       # 機械の連打
        return fit(_slap(m.out(), 0.03, 0.22), 0.95)
    # premium: ポポポポ→サイレンで揺れる和音のキュイィン→32 分音符と連打
    m = Mix(1.05)
    for i in range(4):
        m.add(i * 0.042, _hot_kick(0.08, 230 + 50 * i, 110 + 15 * i, 0.02, 3.0), 0.6, -0.45 + 0.3 * i)
        m.add(i * 0.042, _tick(0.016, 8420 + i, 3000 + 400 * i), 0.4, -0.45 + 0.3 * i)
    m.add(0.17, _hot_kick(0.35, 170, 40, 0.13, 4.5), 0.9)
    m.add(0.17, _snare_raw(0.16, 8425), 0.45)
    sec = 0.72
    base = glide([(0, 400), (0.04, 1700), (0.09, 2600), (sec, 2600)], sec)
    wob = siren(sec, 1.0, 2 ** (1.0 / 12), 8.0)
    tt = tvec(sec)
    for ratio, g, p in [(1.0, 0.36, 0), (0.5, 0.24, -0.5), (0.75, 0.22, 0.5), (1.25, 0.16, -0.2), (2.0, 0.08, 0.3)]:
        m.add(0.17, _lead(base * ratio * np.where(tt > 0.22, wob, 1.0), sec, seed=8430 + int(ratio * 10), drive=4.5)
              * adsr(sec, 0.002, 0.04, 0.9, 0.22), g, p)
    m.add(0.32, _arp([D6, Fs6, A6, D7, Fs6 * 2, D7, A6, Fs6], 0.55, 1 / 32 * 1.6, seed=8440), 0.22, 0.3)
    m.add(0.32, _ticks(12, 0.042, seed=8450, f=4800, accel=0.95), 0.25, -0.3)
    return fit(_slap(m.out(), 0.034, 0.24), 1.15)


# ---- リーチ・役成立・目押し・ストック

def _reach_raw(double=False):
    sec = 1.15 if double else 0.95
    m = Mix(sec)
    m.add(0, _hot_kick(0.14, 260, 80, 0.04, 3.0), 0.7)
    m.add(0, _tick(0.02, 8501, 3000), 0.6)
    t, g, k = 0.12, 0.14, 0
    while t < sec - 0.1:                                       # 間隔が縮むキック（ドッ・ドッ・ドドド）
        m.add(t, _hot_kick(0.08, 200, 70, 0.025, 2.5), 0.45)
        m.add(t, _tick(0.014, 8510 + k, 3800), 0.3, 0.3 * (-1) ** k)
        t += g
        g = max(0.045, g * 0.84)
        k += 1
    body = sec - 0.08
    f = sweep(700, 1760, body, 0.8)
    trem = 0.55 + 0.45 * (np.sin(2 * np.pi * (12 + 14 * tvec(body) / body) * tvec(body)) > 0)
    lead = _lead(f, body, seed=8520, drive=4.0) * lp(trem, 120) * adsr(body, 0.01, 0.05, 0.9, 0.08)
    if double:
        alt = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 8 * tvec(body)))
        a = lp(alt, 80)
        m.add(0.05, lead * a, 0.34, -0.6)
        m.add(0.05, _lead(f * 1.5, body, seed=8521, drive=4.0) * lp(trem, 120) * (1 - a) * adsr(body, 0.01, 0.05, 0.9, 0.08), 0.3, 0.6)
    else:
        m.add(0.05, lead, 0.36)
    m.add(0.05, roll(body, 10, 40, seed=8530) * ramp(body, 0.2, 1.0, 1.4), 0.3)
    m.add(0.05, sub(body, 49 if double else 55, body) * ramp(body, 0.4, 1.0), 0.3)
    return fit(_slap(m.out(), 0.03, 0.18), sec + 0.1)


def _win_normal_raw():
    m = Mix(0.4)
    for i, f in enumerate([D6, A6, D7]):                          # ピ・ロ・リン
        ln = 0.045 if i < 2 else 0.16
        m.add(i * 0.04, _lead(np.full(n_of(ln), f), ln, seed=8601 + i, crush=False, drive=2.5) * adsr(ln, 0.001, 0.01, 0.8, ln * 0.5), 0.33, -0.3 + 0.3 * i)
    m.add(0.0, _ticks(5, 0.03, seed=8605, f=4200), 0.28, 0.2)
    m.add(0.0, _hot_kick(0.08, 260, 120, 0.02, 2.0), 0.4)
    return fit(_slap(m.out(), 0.028, 0.16), 0.45)


def _win_rare_raw():
    m = Mix(0.85)
    m.add(0, _hot_kick(0.2, 220, 55, 0.06, 3.5), 0.8)
    m.add(0, _snare_raw(0.16, 8701), 0.4)
    m.add(0.02, _arp([D6, Fs6, A6, D7, Fs6 * 2, D7, A6, D7], 0.45, 1 / 32 * 1.3, seed=8702), 0.34)
    m.add(0.02, _ticks(14, 0.032, seed=8703, f=4400), 0.25, 0.3)
    m.add(0.45, _stab([D6, A6, D7], 0.32, seed=8704, drive=3.5), 0.3)
    return fit(_slap(m.out(), 0.03, 0.2), 0.9)


def _aim_perfect_raw():
    m = Mix(0.32)
    m.add(0, _tick(0.018, 8801, 4400), 0.7)
    f = glide([(0, A6), (0.02, A6 * 2), (0.25, A6 * 2)], 0.25)
    m.add(0, _lead(f, 0.25, seed=8802, drive=3.0) * adsr(0.25, 0.001, 0.03, 0.7, 0.12), 0.36)
    m.add(0, _lead(np.full(n_of(0.2), D7), 0.2, seed=8803, crush=False) * decay(0.2, 0.06), 0.16, -0.3)
    return fit(_slap(m.out(), 0.026, 0.16), 0.36)


def _aim_good_raw():
    m = Mix(0.2)
    m.add(0, _tick(0.016, 8811, 3800), 0.5)
    m.add(0, _lead(np.full(n_of(0.12), Fs6), 0.12, seed=8812, crush=False, drive=2.0) * decay(0.12, 0.035), 0.3)
    return fit(_slap(m.out(), 0.024, 0.12), 0.22)


def _stock_gain_raw():
    m = Mix(0.55)
    m.add(0, _hot_kick(0.1, 260, 110, 0.025, 2.5), 0.5)
    for i, f in enumerate([A5, D6, A6, D7]):
        m.add(i * 0.04, _lead(np.full(n_of(0.06), f), 0.06, seed=8901 + i, crush=False) * decay(0.06, 0.025), 0.32, -0.4 + 0.27 * i)
        m.add(i * 0.04, _tick(0.014, 8910 + i, 4000), 0.3)
    m.add(0.16, _stab([D6, Fs6, A6], 0.3, seed=8920, drive=3.0), 0.28)
    return fit(_slap(m.out(), 0.03, 0.18), 0.6)


def _stock_use_raw():
    m = Mix(0.6)
    m.add(0, roll(0.22, 14, 64, seed=8951) * ramp(0.22, 0.2, 1.0, 1.5), 0.45)
    m.add(0, _lead(sweep(600, 2400, 0.22, 1.5), 0.22, seed=8952) * ramp(0.22, 0.1, 1.0, 1.5), 0.2)
    m.add(0.22, _hot_kick(0.3, 190, 45, 0.1, 4.0), 0.9)
    m.add(0.22, _stab([D6, A6, D7], 0.3, seed=8953, drive=3.5), 0.32)
    m.add(0.22, _ticks(6, 0.03, seed=8954, f=4600), 0.25, 0.3)
    return fit(_slap(m.out(), 0.03, 0.2), 0.65)


# ---- RUSH 継続（段階ごとに足す。合唱と鐘は使わない）

def _rush_cont_raw(tier):
    sec = 0.42 + 0.04 * tier
    m = Mix(sec)
    m.add(0, _hot_kick(0.16 + 0.03 * tier, 230, 55 - 3 * tier, 0.05 + 0.01 * tier, 3.0 + 0.3 * tier), 0.75)
    m.add(0, _tick(0.018, 9000 + tier, 3600), 0.6)
    m.add(0, _stab([D6, A6], 0.09, seed=9010, drive=3.0) * decay(0.09, 0.04), 0.32)
    m.add(0.07, _stab([Fs6, D7] if tier >= 2 else [A6], 0.16, seed=9020, drive=3.0), 0.3)
    if tier >= 2:   # 32 分音符の駆け上がり
        m.add(0.02, _arp([D6, Fs6, A6, D7], 0.2, 1 / 32 * 1.2, seed=9030), 0.2, 0.3)
    if tier >= 3:   # スネアと連打
        m.add(0.07, _snare_raw(0.14, 9040), 0.35)
        m.add(0.0, _ticks(8, 0.03, seed=9041, f=4400), 0.22, -0.3)
    if tier >= 4:   # サイレンで鳴き続ける高音
        h = sec - 0.1
        m.add(0.08, _lead(siren(h, D7, semi(D7, 2), 9.0), h, seed=9050, drive=4.0) * adsr(h, 0.002, 0.03, 0.8, h * 0.5), 0.2, 0.2)
        m.add(0.08, supersaw(np.full(n_of(h), D5), h, 7, 0.3, seed=9051) * adsr(h, 0.002, 0.05, 0.7, h * 0.5), 0.16, -0.3)
    if tier >= 5:   # 地鳴りとシンバル
        m.add(0.0, sub(0.4, 41, 0.14, drop=1.6), 0.45)
        m.add(0.07, _crash(sec - 0.07, 9060), 0.3)
        m.add(0.1, _lead(np.full(n_of(sec - 0.15), D7 * 2), sec - 0.15, seed=9061, crush=True) * adsr(sec - 0.15, 0.002, 0.03, 0.6, 0.15), 0.08, 0.4)
    return fit(_slap(m.out(), 0.03, 0.18 + 0.02 * tier), sec + 0.06)


# ---- 差し替え

_override("lever_on", _lever_raw, "レバー ON。硬いガ・コンの 2 段打ち＋短いギュン（乾いた近い音、残響なし）")
_override("reel_stop_1", lambda: _stop_raw(1), "第一停止。カッと乾いた金属音＋D6 の短い電子音（左）")
_override("reel_stop_2", lambda: _stop_raw(2), "第二停止。カッ＋A6（中央）")
_override("reel_stop_3", lambda: _stop_raw(3), "第三停止。硬いキックと D5/A5 の歪んだ和音で止め、和音が完成する（右）")
_override("reel_stop_3_win", _stop3_win_raw, "第三停止で役が成立したときに重ねる。32 分音符の駆け上がり＋メダルの連打")
_override("stop_button", _button_raw, "停止ボタンの手応え（乾いた高いカチッ）")
_override("reach", lambda: _reach_raw(False), "リーチ。間隔が縮むキックと連打、トレモロで刻む歪んだ高音が上がる")
_override("reach_double", lambda: _reach_raw(True), "ダブルリーチ。5 度ずれた 2 本の歪んだ高音が左右で交互に刻み、キックが詰まる")
_override("win_normal", _win_normal_raw, "通常役。ピ・ロ・リンの 3 音とメダルの連打（短く乾いた音）")
_override("win_rare", _win_rare_raw, "レア役。キックとスネア、32 分音符の駆け上がり、連打、歪んだ和音で締める")
_override("aim_perfect", _aim_perfect_raw, "目押し PERFECT。チッ＋オクターブ上へ跳ねる歪んだキュイン")
_override("aim_good", _aim_good_raw, "目押し GOOD。チッ＋短い 1 音")
_override("stock_gain", _stock_gain_raw, "ストック獲得。4 音の連打で上がり、歪んだ和音で光る")
_override("stock_use", _stock_use_raw, "ストック消費。ロールで吸い込み、キックと和音で弾ける")
for _t in range(1, 6):
    _override(f"rush_continue_{_t}", lambda t=_t: _rush_cont_raw(t),
              {1: "1〜3 連: キックと歪んだ 2 音", 2: "4〜6 連: 32 分音符の駆け上がりを追加", 3: "7〜9 連: スネアと連打を追加",
               4: "10〜19 連: サイレンで鳴き続ける高音と厚い和音", 5: "20 連以上: 地鳴りとシンバル"}[_t]
              + "。段階内では半音ずつ上げ、上限 +4 半音（乾いた近い音）")

for _tier in ["normal", "strong", "premium"]:
    _override(f"announce_{_tier}_c", REGISTRY[[e["id"] for e in REGISTRY].index(f"announce_{_tier}_c")]["fn"], default=False)
for _tier, _jp in [("normal", "直撃 通常先告知: 乾いたポ→歪んだ束が 2600Hz へ駆け上がり、速いビブラートで鳴く。残響なし"),
                   ("strong", "直撃 強先告知: ポポッ→2 段で 3300Hz、オクターブ下と 5 度を重ね、機械の連打が詰まる"),
                   ("premium", "直撃 プレミア先告知: ポポポポの 4 連打とスネア→サイレンで揺れる 5 声のキュイィン＋32 分音符と連打")]:
    sound(f"announce_{_tier}_d", "先告知", "Announcement", _jp, group=f"announce_{_tier}", default=True, hot=True)(
        lambda t=_tier: _ann_raw(t))
