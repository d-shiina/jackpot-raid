"""BGM をプロシージャルに合成して audio/bgm/ に書き出す（継ぎ目のないループ）。

使い方: python3 tools/audio/bgm.py [曲 ID ...]
  bgm_battle  通常戦闘（D ドリア、116BPM、謎めいた遺跡の賭場）
  bgm_rush    JACKPOT RUSH（D メジャー、140BPM、硬い四つ打ち・16 分の連打・歪んだリード。残響ほぼなし）
  bgm_heavens HEAVEN'S GATE（D メジャー、140BPM、サイレンとシンバルを足した上位）
  bgm_escape  隠し脱出ゲーム（A マイナー、96BPM、とぼけた低音と爪弾き。考えごとの邪魔をしない）
  bgm_gods    GOD'S DOMAIN（D リディア、148BPM、重低音と 2 本の歪んだリード）
既存曲のメロディ・音源は使っていない。曲はここで決めた和音進行と音型から合成する。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import dsp  # noqa: E402
from dsp import SR, adsr, bp, decay, hp, lp, n_of, noise, note, saturate, saw, sine, square  # noqa: E402
import sounds as S  # noqa: E402
from build_sfx import write_wav, true_peak, max_rms, db  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "audio/bgm"


# ---------------------------------------------------------------- 楽器

def kick(hard=False):
    k = dsp.lay(dsp.thump(0.35, 150, 45, 0.11, 0.025), (dsp.click(0.006, 1, 800, 4000), 0.3))
    return dsp.hardclip(k, 2.0 if hard else 1.2, 8000)


def snare(seed=0):
    body = dsp.thump(0.2, 260, 180, 0.04, 0.01)
    nz = bp(noise(0.2, seed), 1500, 8000) * decay(0.2, 0.06, 0.001)
    return dsp.lay((body, 0.5), (nz, 0.8))


def hat(open_=False, seed=0):
    sec = 0.25 if open_ else 0.06
    return hp(noise(sec, seed), 7000) * decay(sec, 0.08 if open_ else 0.015, 0.0005) * 0.6


def pluck(f, sec=0.35, seed=0, bright=1.0):
    t = dsp.tvec(sec)
    x = dsp.fm(np.full(n_of(sec), f), 2.0, (2.5 * np.exp(-t / 0.04) + 0.3) * bright) * decay(sec, 0.12, 0.002)
    return x


def bass(f, sec, hard=False, seed=0):
    x = saw(np.full(n_of(sec), f), seed=seed) * 0.7 + 0.5 * sine(np.full(n_of(sec), f))
    x = lp(x, 900 if hard else 600) * adsr(sec, 0.004, 0.08, 0.7, 0.05)
    return saturate(x, 2.0 if hard else 1.3)


# ---------------------------------------------------------------- 組み立て

class Song:
    def __init__(self, bpm: float, bars: int, beats: int = 4):
        self.beat = 60.0 / bpm
        self.bar = self.beat * beats
        self.length = self.bar * bars
        self.mix = dsp.Mix(self.length + 4.0)   # 末尾の余韻は先頭へ回り込ませる

    def at(self, bar: float, beat: float = 0.0) -> float:
        return bar * self.bar + beat * self.beat

    def add(self, t, x, g=1.0, p=0.0):
        self.mix.add(t, x, g, p)

    def render(self, reverb_mix=0.2, decay_s=1.6) -> np.ndarray:
        wet = dsp.reverb(self.mix.out(), reverb_mix, decay_s, 6000)
        n = n_of(self.length)
        loop = np.zeros((n, 2))
        for s in range(0, len(wet), n):
            part = wet[s:s + n]
            loop[: len(part)] += part
        return loop


def chord_tones(root_midi: int, quality: str) -> list[int]:
    iv = {"maj": [0, 4, 7], "min": [0, 3, 7], "sus2": [0, 2, 7], "maj7": [0, 4, 7, 11], "min7": [0, 3, 7, 10],
          "lyd": [0, 4, 6, 11]}[quality]
    return [root_midi + i for i in iv]


def mf(m: int) -> float:
    return note(m)


def battle() -> np.ndarray:
    # Dm - C - B♭ - C（D ドリア）を 2 小節ずつ、8 小節
    song = Song(116, 8)
    prog = [(50, "min"), (48, "maj"), (46, "maj"), (48, "sus2")]
    for b in range(8):
        root, q = prog[(b // 2) % 4]
        tones = chord_tones(root, q)
        t0 = song.at(b)
        # ドラム: 1・3 拍キック、2・4 拍スネア（控えめ）、8 分のハイハット（少し跳ねる）
        for beat in range(4):
            if beat in (0, 2) or (beat == 3 and b % 2 == 1):
                song.add(t0 + beat * song.beat + (0.5 * song.beat if beat == 3 else 0), kick(), 0.55)
            if beat in (1, 3):
                song.add(t0 + beat * song.beat, snare(seed=b * 4 + beat), 0.22, 0.1)
            for h in range(2):
                song.add(t0 + (beat + h * 0.56) * song.beat, hat(seed=b * 8 + beat * 2 + h), 0.12 if h else 0.18, 0.35)
        # ベース: 根音を 8 分で刻み、小節の最後で 5 度へ
        for e in range(8):
            f = mf(root - 12) if e < 7 else mf(root - 12 + 7)
            if e in (0, 3, 4, 6, 7):
                song.add(t0 + e * song.beat / 2, bass(f, song.beat / 2 * 0.9, seed=b * 8 + e), 0.35)
        # 撥弦のアルペジオ（16 分、上下）
        arp = tones + [tones[0] + 12] + tones[::-1][1:]
        for s16 in range(16):
            f = mf(arp[s16 % len(arp)] + 12)
            song.add(t0 + s16 * song.beat / 4, pluck(f, 0.3, seed=b * 16 + s16, bright=0.8), 0.07, -0.4 + 0.8 * ((s16 % 4) / 3))
        # 和音の持続（2 小節ごと）
        if b % 2 == 0:
            song.add(t0, S.pad([mf(m) for m in tones], song.bar * 2, a=0.4, r=0.6, cutoff=1800, seed=b, kind="tri"), 0.22)
        # 4 小節ごとに鐘
        if b % 4 == 0:
            song.add(t0, dsp.bell(mf(tones[0] + 12), 2.5, 1.2, seed=b), 0.05, 0.3)
        # 主旋律（短い動機、後半 4 小節）
    motif = [(0, 74, 1.0), (1.0, 77, 0.5), (1.5, 76, 0.5), (2.0, 74, 1.0), (3.0, 69, 1.0)]
    for rep, base_bar in enumerate([4, 6]):
        for beat, m, ln in motif:
            f = mf(m - (2 if rep == 1 and m == 77 else 0))
            x = S.blip(np.full(n_of(ln * song.beat), f), ln * song.beat, "tri") * adsr(ln * song.beat, 0.01, 0.1, 0.6, 0.15)
            song.add(song.at(base_bar, beat), x, 0.09, 0.15)
    return song.render(0.22, 1.6)


def _rush_like(bpm, bars, prog, hot_lead, choir=False, bells=False, heavy=False, seed=0) -> np.ndarray:
    song = Song(bpm, bars)
    for b in range(bars):
        root, q = prog[b % len(prog)]
        tones = chord_tones(root, q)
        t0 = song.at(b)
        for beat in range(4):
            song.add(t0 + beat * song.beat, kick(hard=True), 0.6 if not heavy else 0.7)
            song.add(t0 + (beat + 0.5) * song.beat, hat(open_=True, seed=seed + b * 4 + beat), 0.13, 0.3)
            if beat in (1, 3):
                song.add(t0 + beat * song.beat, snare(seed=seed + b * 4 + beat), 0.28, -0.1)
            for s in range(4):
                if s != 2:
                    song.add(t0 + (beat + s / 4) * song.beat, hat(seed=seed + b * 16 + beat * 4 + s), 0.06, 0.45)
        # 16 分で走るベース（オクターブ跳躍）
        for s16 in range(16):
            f = mf(root - 12 + (12 if s16 % 4 == 2 else 0))
            song.add(t0 + s16 * song.beat / 4, bass(f, song.beat / 4 * 0.85, hard=True, seed=seed + b * 16 + s16),
                     0.22 if not heavy else 0.28)
        # 和音（スーパーソウ）を 8 分の裏で刻む
        for e in range(8):
            if e % 2 == 1 or e == 0:
                ln = song.beat / 2 * 0.8
                stab = sum(dsp.supersaw(np.full(n_of(ln), mf(m + 12)), ln, 5, 0.2, seed=seed + m + e) for m in tones)
                stab = lp(stab, 5000) * adsr(ln, 0.003, 0.06, 0.5, 0.05)
                song.add(t0 + e * song.beat / 2, stab, 0.06, (-0.3, 0.3)[e % 2])
        if choir and b % 2 == 0:
            song.add(t0, S.choir([mf(m) for m in tones], song.bar * 2, "a", a=0.2, r=0.6, seed=seed + b), 0.3)
        if bells and b % 2 == 0:
            song.add(t0, dsp.bell(mf(tones[0] + 12), 2.0, 1.0, seed=seed + b), 0.07, -0.3)
            song.add(t0 + song.bar, dsp.bell(mf(tones[2] + 12), 2.0, 1.0, seed=seed + b + 1), 0.05, 0.3)
        if heavy:
            song.add(t0, dsp.sub(song.bar, mf(root - 24), 0.8, 0.01), 0.3)
    # リード: 4 小節の動機を後半に（16 分の駆け上がり＋伸ばし）
    lead = hot_lead
    for start_bar in range(bars // 2, bars, 4):
        for i, (beat, m, ln) in enumerate(lead):
            f = mf(m)
            sec = ln * song.beat
            x = S._lead(np.full(n_of(sec), f) if ln < 1.5 else dsp.vibrato(np.full(n_of(sec), f), 7.0, 0.3, 0.2), sec,
                        seed=seed + 100 + i, crush=heavy, drive=2.0) * adsr(sec, 0.003, 0.05, 0.75, min(0.15, sec * 0.4))
            song.add(song.at(start_bar, beat), x, 0.06, 0.1)
    return song.render(0.18, 1.3)


def _rush_raw(bpm, bars, prog, lead, top=0, seed=0) -> np.ndarray:
    """ホール直撃版（2026-12-22 夜「まだ上品すぎる」）。合唱・鐘・長い残響を外し、
    硬い四つ打ち・裏の連打・16 分の歪んだアルペジオ・前に出た歪んだリードで押し切る。
    top: 0 = RUSH、1 = HEAVEN'S GATE（サイレンとシンバルを足す）、2 = GOD'S DOMAIN（さらに重低音と 2 本目のリード）。"""
    song = Song(bpm, bars)
    for b in range(bars):
        root, q = prog[b % len(prog)]
        tones = chord_tones(root, q)
        t0 = song.at(b)
        if b % 4 == 0 and top >= 1:
            song.add(t0, S._crash(1.0, seed + b), 0.22)
        for beat in range(4):
            song.add(t0 + beat * song.beat, S._hot_kick(0.3, 170, 45, 0.1, 3.5), 0.75 if top < 2 else 0.85)
            if beat in (1, 3):
                song.add(t0 + beat * song.beat, S._snare_raw(0.16, seed + b * 4 + beat), 0.42, -0.05)
            for s in range(4):                                  # 16 分の機械の連打（裏を強く）
                g = 0.16 if s == 2 else 0.07
                song.add(t0 + (beat + s / 4) * song.beat, S._tick(0.016, seed + b * 16 + beat * 4 + s, 4200), g, 0.4 * (-1) ** s)
        for s16 in range(16):                                   # 16 分で走る歪んだベース
            f = mf(root - 12 + (12 if s16 % 4 == 2 else 0))
            song.add(t0 + s16 * song.beat / 4, bass(f, song.beat / 4 * 0.8, hard=True, seed=seed + b * 16 + s16),
                     0.3 if top < 2 else 0.36)
        # 16 分の歪んだアルペジオ（和音を上下に駆ける）
        arp = [mf(m + 24) for m in tones] + [mf(tones[0] + 36)] + [mf(m + 24) for m in tones[::-1][1:-1]]
        song.add(t0, S._arp(arp, song.bar, song.beat / 4, seed=seed + 500 + b, gain_decay=0.05), 0.07, 0.3)
        # 裏で刻む歪んだ和音
        for e in range(8):
            if e % 2 == 1:
                ln = song.beat / 2 * 0.6
                song.add(t0 + e * song.beat / 2, S._stab([mf(m + 12) for m in tones], ln, seed=seed + e, drive=2.5), 0.1,
                         (-0.35, 0.35)[(e // 2) % 2])
        if top >= 1 and b % 2 == 1:                             # 2 小節目ごとにサイレンの鳴き
            sec = song.bar
            song.add(t0, S._lead(dsp.siren(sec, mf(tones[0] + 24), mf(tones[0] + 26), 6.0), sec, seed=seed + b, drive=3.0)
                     * adsr(sec, 0.01, 0.05, 0.6, 0.3), 0.04, -0.3)
        if top >= 2:
            song.add(t0, dsp.sub(song.bar, mf(root - 24), 0.8, 0.01), 0.32)
    for start_bar in range(0, bars, 4):                         # リードは最初から鳴らす
        for i, (beat, m, ln) in enumerate(lead):
            sec = ln * song.beat
            f = np.full(n_of(sec), mf(m)) if ln < 1.5 else dsp.vibrato(np.full(n_of(sec), mf(m)), 9.0, 0.45, 0.15)
            x = S._lead(f, sec, seed=seed + 100 + i, crush=True, drive=3.5) * adsr(sec, 0.002, 0.04, 0.85, min(0.1, sec * 0.3))
            song.add(song.at(start_bar, beat), x, 0.1, 0.1)
            if top >= 2:
                song.add(song.at(start_bar, beat), S._lead(f * 0.5, sec, seed=seed + 200 + i, crush=False, drive=3.0)
                         * adsr(sec, 0.002, 0.04, 0.85, min(0.1, sec * 0.3)), 0.06, -0.3)
    return song.render(0.05, 0.5)


RUSH_LEAD = [(0, 74, 0.5), (0.5, 78, 0.5), (1, 81, 0.5), (1.5, 86, 2.5), (4, 85, 0.5), (4.5, 81, 0.5), (5, 78, 1.0),
             (6, 81, 2.0), (8, 83, 0.5), (8.5, 81, 0.5), (9, 78, 0.5), (9.5, 76, 0.5), (10, 78, 2.0), (12, 74, 4.0)]


def rush():
    # D - A - Bm - G（4 小節を 2 周）
    return _rush_raw(140, 8, [(50, "maj"), (45, "maj"), (47, "min"), (43, "maj")], RUSH_LEAD, top=0, seed=1000)


def heavens():
    # D - Bm - G - A、サイレンとシンバル
    return _rush_raw(140, 8, [(50, "maj"), (47, "min"), (43, "maj"), (45, "sus2")], RUSH_LEAD, top=1, seed=2000)


def gods():
    # D(リディア) - E - Bm - A、重低音と 2 本のリード
    lead = [(b, m + 2 if m in (79,) else m, ln) for b, m, ln in RUSH_LEAD]
    return _rush_raw(148, 8, [(50, "lyd"), (52, "maj"), (47, "min"), (45, "maj")], lead, top=2, seed=3000)


def escape():
    s = Song(96, 8)
    prog = [(45, "min7"), (45, "min7"), (41, "maj7"), (40, "min7"), (45, "min7"), (43, "maj"), (41, "maj7"), (40, "min")]
    lead = [(0, 76, 1), (1.5, 72, 0.5), (2, 71, 1), (5, 69, 1), (8, 72, 1), (9.5, 76, 0.5), (10, 77, 1), (12, 74, 0.5), (12.5, 71, 0.5), (13, 67, 2),
            (16, 76, 1), (17.5, 81, 0.5), (18, 79, 1), (20, 74, 1), (21.5, 71, 0.5), (24, 72, 0.5), (24.5, 71, 0.5), (25, 69, 1), (28, 68, 1), (30, 71, 1)]
    for bar, (root, q) in enumerate(prog):
        tones = chord_tones(root + 12, q)
        for beat, m in [(0, root), (1.5, root + 7), (2, root), (3.5, root + 7)]:   # 忍び足の低音
            s.add(s.at(bar, beat), bass(mf(m), 0.28), 0.30)
        for i, beat in enumerate([0.5, 1.0, 2.5, 3.0]):
            s.add(s.at(bar, beat), pluck(mf(tones[i % len(tones)] + 12), 0.4, seed=bar * 7 + i, bright=0.6), 0.16, -0.3 if i % 2 else 0.3)
        for beat in [1, 3]:
            s.add(s.at(bar, beat), hat(seed=bar * 4 + beat), 0.05, 0.2)
    for beat, m, ln in lead:
        s.add(s.at(0, beat), pluck(mf(m), 0.5 * ln + 0.4, seed=m, bright=0.9), 0.26, 0.1)
    return s.render(0.22, 1.4)


SONGS = {"bgm_battle": (battle, -20.0), "bgm_rush": (rush, -15.0), "bgm_heavens": (heavens, -15.0),
         "bgm_gods": (gods, -14.5), "bgm_escape": (escape, -23.0)}


def finish(x: np.ndarray, target_rms: float) -> np.ndarray:
    n = len(x)
    x3 = np.concatenate([x, x, x])                      # 継ぎ目で段差を作らないよう 3 周つないでフィルター
    x3 = dsp.hp(x3, 30.0, 2)
    x3 = dsp.shelf_tame(x3, 9500.0, 0.6)
    x = x3[n: 2 * n]
    x *= 10 ** ((target_rms - db(max_rms(x, 3.0))) / 20)
    tp = true_peak(x)
    lim = 10 ** (-1.5 / 20)
    if tp > lim:
        x = np.tanh(x / lim * 0.9) * lim / np.tanh(0.9) if tp > lim * 1.5 else x * lim / tp
        x *= min(1.0, lim / true_peak(x))
    return x


def main() -> None:
    want = sys.argv[1:] or list(SONGS)
    OUT.mkdir(parents=True, exist_ok=True)
    for sid in want:
        fn, target = SONGS[sid]
        x = finish(fn(), target)
        write_wav(OUT / f"{sid}.wav", x)
        seam = float(np.max(np.abs(x[0] - x[-1])))
        print(f"{sid:<12} {len(x) / SR:5.2f}s  tp {db(true_peak(x)):6.1f}  rms3s {db(max_rms(x, 3.0)):6.1f}  seam {seam:.4f}")


if __name__ == "__main__":
    main()
