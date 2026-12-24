"""Slot the Spire 効果音合成の部品（NumPy / SciPy）。

すべて 48kHz・float64 で計算する。モノラルは shape (n,)、ステレオは shape (n, 2)。
既存作品の音源は一切使わない。ここにある関数だけで音を組み立てる。
"""
from __future__ import annotations

import numpy as np
from scipy import signal

SR = 48000


# ---------------------------------------------------------------- 基本

def n_of(sec: float) -> int:
    return max(1, int(round(sec * SR)))


def tvec(sec: float) -> np.ndarray:
    return np.arange(n_of(sec)) / SR


def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def const(value: float, sec: float) -> np.ndarray:
    return np.full(n_of(sec), float(value))


def phase_of(freq: np.ndarray | float, n: int | None = None, start: float = 0.0) -> np.ndarray:
    """周波数（Hz、配列可）から位相（ラジアン）を積分する。"""
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,)) if n is not None else np.asarray(freq, dtype=float)
    return start + 2.0 * np.pi * np.cumsum(f) / SR


# ---------------------------------------------------------------- 周波数の動き

def sweep(f0: float, f1: float, sec: float, curve: float = 1.0) -> np.ndarray:
    """指数（音程として直線）のピッチスイープ。curve < 1 で最初に速く上がる（非線形）。"""
    x = np.linspace(0.0, 1.0, n_of(sec))
    return f0 * (f1 / f0) ** (x ** curve)


def glide(points: list[tuple[float, float]], sec: float) -> np.ndarray:
    """(時刻, 周波数) の折れ線を音程（対数）で補間する。"""
    t = tvec(sec)
    ts = np.array([p[0] for p in points])
    fs = np.log(np.array([p[1] for p in points]))
    return np.exp(np.interp(t, ts, fs))


def vibrato(freq: np.ndarray, rate: float, depth_semi: float, start: float = 0.0, ramp: float = 0.05) -> np.ndarray:
    t = np.arange(len(freq)) / SR
    amt = np.clip((t - start) / max(ramp, 1e-4), 0.0, 1.0) * depth_semi
    return freq * 2.0 ** (amt * np.sin(2 * np.pi * rate * np.maximum(t - start, 0.0)) / 12.0)


def note(name_or_midi: str | int) -> float:
    """'A4' や MIDI 番号から周波数。"""
    if isinstance(name_or_midi, int):
        m = name_or_midi
    else:
        names = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
        s = name_or_midi
        k = names[s[0]]
        i = 1
        while s[i] in "#b":
            k += 1 if s[i] == "#" else -1
            i += 1
        m = 12 * (int(s[i:]) + 1) + k
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


def semi(f: float, s: float) -> float:
    return f * 2.0 ** (s / 12.0)


# ---------------------------------------------------------------- 発振器

def sine(freq, sec: float | None = None, phase0: float = 0.0) -> np.ndarray:
    n = n_of(sec) if sec is not None else len(freq)
    return np.sin(phase_of(freq, n if np.ndim(freq) == 0 else None, phase0))


def triangle(freq, sec: float | None = None) -> np.ndarray:
    n = n_of(sec) if sec is not None else len(freq)
    p = (phase_of(freq, n if np.ndim(freq) == 0 else None) / (2 * np.pi)) % 1.0
    return 4.0 * np.abs(p - 0.5) - 1.0


def _poly_blep(p: np.ndarray, dt: np.ndarray) -> np.ndarray:
    out = np.zeros_like(p)
    a = p < dt
    t = p[a] / dt[a]
    out[a] = t + t - t * t - 1.0
    b = p > 1.0 - dt
    t = (p[b] - 1.0) / dt[b]
    out[b] = t * t + t + t + 1.0
    return out


def saw(freq, sec: float | None = None, seed: int = 0) -> np.ndarray:
    """帯域制限したノコギリ波（polyBLEP）。"""
    n = n_of(sec) if sec is not None else len(freq)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    dt = np.clip(f / SR, 1e-6, 0.5)
    p = (rng(seed).random() + np.cumsum(dt)) % 1.0
    return 2.0 * p - 1.0 - _poly_blep(p, dt)


def square(freq, sec: float | None = None, width: float = 0.5) -> np.ndarray:
    """帯域制限した矩形波（ノコギリ波 2 本の差）。"""
    n = n_of(sec) if sec is not None else len(freq)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    dt = np.clip(f / SR, 1e-6, 0.5)
    p1 = np.cumsum(dt) % 1.0
    p2 = (p1 + width) % 1.0
    s1 = 2.0 * p1 - 1.0 - _poly_blep(p1, dt)
    s2 = 2.0 * p2 - 1.0 - _poly_blep(p2, dt)
    return 0.5 * (s1 - s2)


def fm(carrier, ratio: float, index, sec: float | None = None, feedback: float = 0.0) -> np.ndarray:
    """2 オペレーターの FM。index は配列（時間変化）でもよい。"""
    n = n_of(sec) if sec is not None else len(carrier)
    fc = np.broadcast_to(np.asarray(carrier, dtype=float), (n,))
    pc = phase_of(fc)
    pm = phase_of(fc * ratio)
    idx = np.broadcast_to(np.asarray(index, dtype=float), (n,))
    mod = np.sin(pm)
    if feedback:
        mod = np.sin(pm + feedback * mod)
    return np.sin(pc + idx * mod)


def additive(freq, partials: list[tuple[float, float]], sec: float | None = None, seed: int = 0) -> np.ndarray:
    """倍音合成。partials = [(倍率, 振幅)]。ナイキスト付近の倍音は自動で落とす。"""
    n = n_of(sec) if sec is not None else len(freq)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    out = np.zeros(n)
    r = rng(seed)
    for ratio, amp in partials:
        fr = f * ratio
        guard = np.clip((0.42 * SR - fr) / (0.05 * SR), 0.0, 1.0)
        out += amp * guard * np.sin(phase_of(fr, start=r.random() * 2 * np.pi))
    return out


def noise(sec: float, seed: int = 0, color: str = "white") -> np.ndarray:
    x = rng(seed).standard_normal(n_of(sec))
    if color == "pink":
        b, a = [0.049922035, -0.095993537, 0.050612699, -0.004408786], [1, -2.494956002, 2.017265875, -0.522189400]
        x = signal.lfilter(b, a, x) * 8.0
    elif color == "brown":
        x = np.cumsum(x)
        x = hp(x - x.mean(), 20.0)
        x /= np.max(np.abs(x)) + 1e-9
    return x


# ---------------------------------------------------------------- エンベロープ

def adsr(sec: float, a: float, d: float, s: float, r: float, curve: float = 3.0) -> np.ndarray:
    """ADSR。sec は全長（リリース込み）。curve で指数的な減衰の強さ。"""
    n = n_of(sec)
    t = np.arange(n) / SR
    rel_start = max(sec - r, a + d)
    env = np.empty(n)
    att = t < a
    env[att] = (t[att] / max(a, 1e-5)) ** 0.7
    dec = (t >= a) & (t < a + d)
    x = (t[dec] - a) / max(d, 1e-5)
    env[dec] = s + (1 - s) * np.exp(-curve * x) * (1 - x)
    sus = (t >= a + d) & (t < rel_start)
    env[sus] = s
    rel = t >= rel_start
    x = (t[rel] - rel_start) / max(sec - rel_start, 1e-5)
    env[rel] = s * np.exp(-curve * x) * (1 - x)
    return env


def decay(sec: float, tau: float, attack: float = 0.001) -> np.ndarray:
    t = tvec(sec)
    env = np.exp(-t / tau)
    if attack > 0:
        env *= np.clip(t / attack, 0, 1)
    return env


def ramp(sec: float, v0: float, v1: float, curve: float = 1.0) -> np.ndarray:
    x = np.linspace(0, 1, n_of(sec)) ** curve
    return v0 + (v1 - v0) * x


def fade(x: np.ndarray, fin: float = 0.001, fout: float = 0.005) -> np.ndarray:
    """両端のクリック防止（半余弦フェード）。"""
    y = x.copy()
    ni, no = n_of(fin), n_of(fout)
    if ni > 1:
        w = 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, ni))
        y[:ni] *= w if y.ndim == 1 else w[:, None]
    if no > 1:
        w = 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, no))
        y[-no:] *= w if y.ndim == 1 else w[:, None]
    return y


# ---------------------------------------------------------------- フィルター

def _sos(kind: str, freq, order: int):
    return signal.butter(order, freq, btype=kind, fs=SR, output="sos")


def _apply(sos, x):
    return signal.sosfilt(sos, x, axis=0)


def lp(x, f, order=2):
    return _apply(_sos("lowpass", min(f, SR * 0.49), order), x)


def hp(x, f, order=2):
    return _apply(_sos("highpass", f, order), x)


def bp(x, lo, hi, order=2):
    return _apply(_sos("bandpass", [lo, min(hi, SR * 0.49)], order), x)


def resonator(x: np.ndarray, freq: float, q: float) -> np.ndarray:
    """2 次の共振フィルター（金属・木の鳴り）。"""
    b, a = signal.iirpeak(freq, q, fs=SR)
    return signal.lfilter(b, a, x, axis=0)


def sweep_lp_fast(x: np.ndarray, f_start: float, f_end: float, curve: float = 1.0, segments: int = 48) -> np.ndarray:
    """カットオフを区間ごとに変えるローパス（区間の境目はクロスフェード）。長い音向けの高速版。"""
    n = len(x)
    edges = np.linspace(0, n, segments + 1).astype(int)
    out = np.zeros_like(x)
    ov = n_of(0.01)
    for k in range(segments):
        a, b = edges[k], edges[k + 1]
        frac = ((k + 0.5) / segments) ** curve
        f = f_start * (f_end / f_start) ** frac
        a0, b0 = max(0, a - ov), min(n, b + ov)
        seg = lp(x[a0:b0], f, 2)
        w = np.ones(b0 - a0)
        if a0 < a:
            w[: a - a0] = np.linspace(0, 1, a - a0)
        if b0 > b:
            w[-(b0 - b):] = np.linspace(1, 0, b0 - b)
        out[a0:b0] += seg * (w if x.ndim == 1 else w[:, None])
    return out


def shelf_tame(x: np.ndarray, f: float = 9000.0, amount: float = 0.5) -> np.ndarray:
    """耳に刺さる高域を和らげる（高域だけを amount 倍）。"""
    hi = hp(x, f, 2)
    return x - (1.0 - amount) * hi


# ---------------------------------------------------------------- 素材

def metal(f0: float, sec: float, tau: float = 0.4, ratios=None, amps=None, seed: int = 1,
          bright: float = 1.0, detune: float = 0.002) -> np.ndarray:
    """金属共鳴（非整数倍の固有振動の和）。高い成分ほど早く減衰する。"""
    if ratios is None:
        ratios = [1.0, 2.756, 5.404, 8.933, 13.344]       # 棒の曲げ振動
    if amps is None:
        amps = [1.0, 0.6, 0.38, 0.22, 0.12]
    r = rng(seed)
    t = tvec(sec)
    out = np.zeros_like(t)
    for k, (ra, am) in enumerate(zip(ratios, amps)):
        f = f0 * ra * (1 + detune * r.standard_normal())
        if f > SR * 0.42:
            continue
        td = tau / (1.0 + 0.6 * k / bright)
        beat = 1.0 + 0.15 * np.sin(2 * np.pi * (0.7 + r.random() * 2.0) * t)
        out += am * np.exp(-t / td) * beat * np.sin(2 * np.pi * f * t + r.random() * 6.28)
    return fade(out * np.clip(t / 0.0008, 0, 1), 0.0, min(0.01, sec / 4))


BELL_RATIOS = [0.5, 1.0, 1.183, 1.506, 2.0, 2.514, 2.662, 3.011, 4.166]
BELL_AMPS = [0.35, 1.0, 0.55, 0.45, 0.5, 0.25, 0.2, 0.18, 0.1]


def bell(f0: float, sec: float, tau: float = 1.2, seed: int = 2, bright: float = 1.0) -> np.ndarray:
    return metal(f0, sec, tau, BELL_RATIOS, BELL_AMPS, seed=seed, bright=bright, detune=0.001)


def glass(f0: float, sec: float, tau: float = 0.6, seed: int = 3) -> np.ndarray:
    return metal(f0, sec, tau, [1.0, 2.32, 4.25, 6.63], [1.0, 0.45, 0.25, 0.1], seed=seed, bright=2.0)


def click(sec: float = 0.012, seed: int = 0, lo: float = 1500, hi: float = 9000) -> np.ndarray:
    x = noise(sec, seed) * decay(sec, sec / 5, attack=0.0)
    return bp(x, lo, hi, 2)


def noise_burst(sec: float, lo: float, hi: float, tau: float, seed: int = 0, attack: float = 0.0005) -> np.ndarray:
    return bp(noise(sec, seed), lo, hi, 2) * decay(sec, tau, attack)


def thump(sec: float, f_hi: float, f_lo: float, tau: float, drop: float = 0.03) -> np.ndarray:
    """重さのある低音（ピッチが落ちるサイン波）。"""
    t = tvec(sec)
    f = f_lo + (f_hi - f_lo) * np.exp(-t / drop)
    return sine(f) * decay(sec, tau, attack=0.0008)


def sub(sec: float, f: float, tau: float, attack: float = 0.002, drop: float = 1.0) -> np.ndarray:
    t = tvec(sec)
    fr = f * (1 + (drop - 1) * np.exp(-t / 0.05))
    return sine(fr) * decay(sec, tau, attack)


def sparkle(sec: float, density: float, f_lo: float, f_hi: float, seed: int = 4, tau: float = 0.06,
            stereo: bool = True, env: np.ndarray | None = None) -> np.ndarray:
    """煌めき（短い高音の粒をランダムに散らす）。ステレオで返す。"""
    n = n_of(sec)
    out = np.zeros((n, 2))
    r = rng(seed)
    count = int(density * sec)
    gl = n_of(tau * 5)
    tt = np.arange(gl) / SR
    for _ in range(count):
        pos = int(r.random() * max(1, n - gl))
        f = np.exp(r.uniform(np.log(f_lo), np.log(f_hi)))
        grain = np.sin(2 * np.pi * f * tt) * np.exp(-tt / tau) * np.clip(tt / 0.0015, 0, 1)
        if f * 2.76 < 0.42 * SR:
            grain += 0.3 * np.sin(2 * np.pi * f * 2.76 * tt) * np.exp(-tt / (tau * 0.5))
        a = r.uniform(0.3, 1.0)
        if env is not None:
            a *= env[min(pos, len(env) - 1)]
        p = r.uniform(-0.9, 0.9) if stereo else 0.0
        out[pos:pos + gl] += pan(grain * a, p)
    return out


# ---------------------------------------------------------------- 空間・質感

def pan(x: np.ndarray, pos) -> np.ndarray:
    """定パワーのパン（-1 左 … +1 右）。pos は配列でもよい。"""
    if x.ndim == 2:
        return x
    th = (np.clip(np.asarray(pos, dtype=float), -1, 1) + 1) * np.pi / 4
    return np.stack([x * np.cos(th), x * np.sin(th)], axis=1) * np.sqrt(2)


def st(x: np.ndarray) -> np.ndarray:
    return pan(x, 0.0) / np.sqrt(2) if x.ndim == 1 else x


def widen(x: np.ndarray, ms: float = 12.0, amount: float = 0.5) -> np.ndarray:
    """ハース効果で広げる（左右で少し遅らせた成分を足す）。"""
    s = st(x)
    d = n_of(ms / 1000)
    out = s.copy()
    mono = s.mean(axis=1)
    delayed = np.concatenate([np.zeros(d), mono[:-d]])
    out[:, 0] += amount * 0.5 * (delayed - mono)
    out[:, 1] -= amount * 0.5 * (delayed - mono)
    return out


def delay(x: np.ndarray, time: float, feedback: float, mix: float, pingpong: bool = True,
          tone: float = 6000.0, taps: int = 6) -> np.ndarray:
    """ステレオディレイ（ピンポン）。繰り返すごとに高域を落とす。"""
    s = st(x)
    d = n_of(time)
    out = np.zeros((len(s) + d * taps, 2))
    out[: len(s)] += s
    cur = s.mean(axis=1)
    for k in range(1, taps + 1):
        cur = lp(cur, tone) * feedback
        side = (k % 2) if pingpong else 0
        if pingpong:
            out[d * k: d * k + len(s), side] += cur * mix * 1.4
        else:
            out[d * k: d * k + len(s)] += st(cur) * mix
    return out


_IR_CACHE: dict = {}


def reverb_ir(sec: float, decay_s: float, damp_hz: float, seed: int, predelay: float) -> np.ndarray:
    key = (sec, decay_s, damp_hz, seed, predelay)
    if key in _IR_CACHE:
        return _IR_CACHE[key]
    n = n_of(sec)
    t = np.arange(n) / SR
    ir = np.zeros((n, 2))
    r = rng(seed)
    # 帯域ごとに減衰時間を変える（高い帯域ほど早く消える＝自然な響き）
    bands = [(80, 400, 1.15), (400, 1500, 1.0), (1500, 5000, 0.7), (5000, 14000, 0.4)]
    for lo, hi, k in bands:
        if lo >= min(hi, damp_hz * 1.6):
            continue
        for ch in range(2):
            nz = bp(r.standard_normal(n), lo, min(hi, damp_hz * 1.6), 2)
            ir[:, ch] += nz * np.exp(-6.9 * t / (decay_s * k))
    ir = lp(ir, damp_hz, 1)
    # 初期反射
    for k in range(8):
        pos = int(r.uniform(0.004, 0.035) * SR)
        ir[pos, k % 2] += r.uniform(0.3, 0.7) * (1 if r.random() > 0.5 else -1) * 6
    pd = n_of(predelay)
    ir = np.concatenate([np.zeros((pd, 2)), ir])
    ir /= np.sqrt(np.sum(ir ** 2) / 2)
    _IR_CACHE[key] = ir
    return ir


def reverb(x: np.ndarray, mix: float, decay_s: float = 1.2, damp_hz: float = 7000.0,
           seed: int = 9, predelay: float = 0.012) -> np.ndarray:
    """畳み込みリバーブ（合成した残響を使う）。出力は残響ぶん長くなる。"""
    s = st(x)
    ir = reverb_ir(round(decay_s * 1.3, 3), decay_s, damp_hz, seed, predelay)
    wet = np.stack([signal.fftconvolve(s[:, c], ir[:, c]) for c in range(2)], axis=1)
    out = np.zeros_like(wet)
    out[: len(s)] += s
    return out + wet * mix * 0.35


def saturate(x: np.ndarray, drive: float = 1.5) -> np.ndarray:
    """適度なサチュレーション（tanh）。"""
    return np.tanh(x * drive) / np.tanh(drive)


def reverse(x: np.ndarray) -> np.ndarray:
    return x[::-1].copy()


# ---------------------------------------------------------------- 組み立て

class Mix:
    """時刻を指定して音を重ねる卓。"""

    def __init__(self, sec: float):
        self.buf = np.zeros((n_of(sec), 2))

    def add(self, at: float, x: np.ndarray, gain: float = 1.0, pos: float = 0.0) -> "Mix":
        s = pan(x, pos) / np.sqrt(2) if x.ndim == 1 else x
        s = fade(s, 0.0, 0.004)  # 途中で切れた減衰音の末尾でクリックが出ないように
        i = int(round(at * SR))
        if i >= len(self.buf):
            return self
        end = min(len(self.buf), i + len(s))
        self.buf[i:end] += s[: end - i] * gain
        return self

    def out(self) -> np.ndarray:
        return self.buf


def fit(x: np.ndarray, sec: float) -> np.ndarray:
    """長さをそろえる（足りなければ無音、長ければ切って短くフェード）。"""
    n = n_of(sec)
    s = st(x)
    if len(s) >= n:
        return fade(s[:n], 0.0, 0.02)
    return np.concatenate([s, np.zeros((n - len(s), 2))])


def silence_gap(x: np.ndarray, start: float, end: float, fade_s: float = 0.004) -> np.ndarray:
    """指定区間を無音にする（境目はフェード）。"""
    y = x.copy()
    a, b = int(start * SR), int(end * SR)
    f = n_of(fade_s)
    w = np.ones(len(y))
    w[a:b] = 0
    w[max(0, a - f):a] = np.linspace(1, 0, a - max(0, a - f))
    w[b:b + f] = np.linspace(0, 1, len(w[b:b + f]))
    return y * (w[:, None] if y.ndim == 2 else w)


def lay(*items) -> np.ndarray:
    """長さの違う音を先頭そろえで重ねる。items は 配列 か (配列, 音量)。"""
    arrs = [(it, 1.0) if isinstance(it, np.ndarray) else it for it in items]
    stereo = any(a.ndim == 2 for a, _ in arrs)
    n = max(len(a) for a, _ in arrs)
    out = np.zeros((n, 2) if stereo else n)
    for a, g in arrs:
        s = st(a) if stereo else a
        out[: len(s)] += s * g
    return out


# ---------------------------------------------------------------- 期待と解放のための部品

def shepard(sec: float, f_lo: float = 80.0, octaves: int = 7, rate: float = 1.0, accel: float = 1.0,
            seed: int = 0) -> np.ndarray:
    """シェパード・トーン（終わりなく上がり続けるように聞こえる音）。期待を高める上昇音に使う。
    rate は 1 秒あたり何オクターブ上がるか。accel > 1 で後半ほど速く上がる。"""
    n = n_of(sec)
    t = np.arange(n) / SR
    x = (t / sec) ** accel * sec * rate          # 経過オクターブ
    out = np.zeros(n)
    center = np.log2(f_lo) + octaves / 2
    r = rng(seed)
    for k in range(octaves):
        pos = (k + x) % octaves                   # 各声部のオクターブ位置（上まで行くと下へ戻る）
        lf = np.log2(f_lo) + pos
        f = 2.0 ** lf
        amp = np.exp(-0.5 * ((lf - center) / (octaves / 5)) ** 2)
        ph = r.random() * 2 * np.pi + 2 * np.pi * np.cumsum(f) / SR
        out += amp * np.sin(ph)
    return out / octaves * 2.5


def bloom(x: np.ndarray, start: float, end: float, ramp_s: float = 0.25, at: float = 0.0) -> np.ndarray:
    """モノラルから一気にステレオへ広がる（空間が開く感覚）。at 秒から ramp_s 秒で幅 start → end。"""
    s = st(x)
    mid = s.mean(axis=1)
    d1, d2 = n_of(0.011), n_of(0.017)
    side = np.concatenate([np.zeros(d1), mid[:-d1]]) - np.concatenate([np.zeros(d2), mid[:-d2]])
    side = hp(side, 300)
    t = np.arange(len(mid)) / SR
    w = start + (end - start) * np.clip((t - at) / max(ramp_s, 1e-4), 0, 1)
    return np.stack([mid + side * w * 0.5, mid - side * w * 0.5], axis=1) + (s - mid[:, None]) * 0.5


# ---------------------------------------------------------------- パチスロ全開用（歪み・音圧）

def hardclip(x: np.ndarray, drive: float = 4.0, tone: float = 12000.0) -> np.ndarray:
    """ハードクリップの歪み。2 倍オーバーサンプリングで折り返しを減らし、最後に高域を整える。"""
    up = signal.resample_poly(x, 2, 1, axis=0)
    up = np.clip(up * drive, -1.0, 1.0)
    return lp(signal.resample_poly(up, 1, 2, axis=0), tone, 2)


def bitcrush(x: np.ndarray, bits: int = 6, hold: int = 4) -> np.ndarray:
    """ビット数と標本化を荒くする（8bit 機の電子音のようなザラつき）。"""
    y = x.copy()
    if hold > 1:
        idx = (np.arange(len(y)) // hold) * hold
        y = y[idx]
    q = 2 ** (bits - 1)
    return lp(np.round(y * q) / q, 14000, 2)


def supersaw(freq, sec: float, voices: int = 7, spread: float = 0.25, seed: int = 0) -> np.ndarray:
    """デチューンしたノコギリ波の束（分厚く明るい持続音）。spread は半音。"""
    n = n_of(sec)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    out = np.zeros(n)
    for v in range(voices):
        d = (v - (voices - 1) / 2) / max(1, (voices - 1) / 2) * spread
        out += saw(f * 2 ** (d / 12), seed=seed + v)
    return out / np.sqrt(voices)


def presence(x: np.ndarray, gain: float = 0.6, lo: float = 2200.0, hi: float = 5500.0) -> np.ndarray:
    """2〜5kHz を持ち上げる（耳に飛び込む帯域）。"""
    return x + gain * bp(x, lo, hi, 2)


def siren(sec: float, f_lo: float, f_hi: float, rate: float) -> np.ndarray:
    """上下に揺れる周波数（サイレン）。"""
    t = tvec(sec)
    return f_lo * (f_hi / f_lo) ** (0.5 - 0.5 * np.cos(2 * np.pi * rate * t))


def roll(sec: float, start_rate: float, end_rate: float, seed: int = 0) -> np.ndarray:
    """加速するスネアロール風のノイズ（盛り上げのビルドアップ）。"""
    t = tvec(sec)
    rate = start_rate * (end_rate / start_rate) ** (t / sec)
    ph = np.cumsum(rate) / SR
    env = np.exp(-((ph % 1.0) / 0.18)) * (0.3 + 0.7 * t / sec)
    nz = bp(noise(sec, seed), 1200, 8000, 2) + 0.4 * bp(noise(sec, seed + 1), 180, 400, 2)
    return nz * env
