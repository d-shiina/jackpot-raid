"""魔力ゲージ・運命解放の効果音と、解放中の BGM レイヤーを合成する。

    python3 tools/audio/release_sfx.py     # 要 numpy scipy。そのあと --import

効果音（audio/sfx/）: mana_absorb / mana_full / release_start / release_end
BGM レイヤー（audio/bgm/）: layer_release_<曲 ID> … 元の曲と同じ速さ・長さ・和音で作り、同じ再生位置から重ねる
既存の曲・音源は使っていない。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bgm  # noqa: E402
import dsp  # noqa: E402
import sounds as S  # noqa: E402
from build_sfx import finish, write_wav  # noqa: E402
from dsp import Mix, adsr, decay, fit, glass, n_of, note, sparkle  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SFX = ROOT / "audio/sfx"
BGM = ROOT / "audio/bgm"


def mana_absorb():
    """粒が吸い込まれる: 上へ駆け上がる短い連打 → 水晶が 1 つ灯る（0.62 秒で到着）。"""
    m = Mix(1.1)
    for i in range(12):
        t = 0.62 * (i / 12) ** 0.75
        m.add(t, S._tick(0.018, 8100 + i, 2600 + 260 * i), 0.10 + 0.012 * i, -0.5 + i / 11)
    m.add(0.05, sparkle(0.6, 90, 3000, 8000, seed=8120, tau=0.03), 0.10)
    m.add(0.62, glass(note("D6"), 0.45, 0.10, seed=8121), 0.34, 0.3)
    m.add(0.62, glass(note("A6"), 0.40, 0.09, seed=8122), 0.22, 0.4)
    return fit(m.out(), 1.05)


def mana_full():
    """ゲージ最大: 硬い一打 → 4 音で駆け上がり → 高い和音が鳴り続ける。"""
    m = Mix(1.7)
    m.add(0.0, S._hot_kick(0.3, 170, 48, 0.1, 3.0), 0.5)
    for i, n in enumerate(["D5", "A5", "D6", "F#6"]):
        m.add(0.05 + i * 0.06, S._stab([note(n)], 0.09, seed=8200 + i, drive=2.5), 0.26, -0.3 + 0.2 * i)
    m.add(0.30, S._stab([note("D5"), note("A5"), note("D6"), note("F#6")], 0.55, seed=8210, drive=2.2), 0.34)
    m.add(0.30, glass(note("D7"), 1.2, 0.35, seed=8211), 0.22, 0.2)
    m.add(0.34, sparkle(1.0, 70, 4000, 9000, seed=8212, tau=0.05) * decay(1.0, 0.4)[:, None], 0.12)
    return fit(m.out(), 1.6)


def release_start():
    """発動: 歯車が噛む連打 → 0.12 秒の無音 → 重低音と和音が開く。"""
    m = Mix(2.4)
    m.add(0.0, S._ticks(10, 0.036, 8300, 2800, accel=1.0), 0.32)
    t = 0.50
    m.add(t, S._hot_kick(0.5, 190, 40, 0.2, 4.0), 0.85)
    m.add(t, dsp.sub(1.2, note("D2"), 0.6, 0.004), 0.45)
    m.add(t, S._crash(1.2, 8301), 0.26)
    m.add(t, S._stab([note("D4"), note("A4"), note("D5"), note("E5"), note("A5")], 0.9, seed=8302, drive=2.8), 0.42)
    for i, n in enumerate(["A5", "D6", "E6", "A6"]):
        m.add(t + 0.10 + i * 0.07, glass(note(n), 0.9, 0.22, seed=8310 + i), 0.18, -0.4 + 0.27 * i)
    return fit(m.out(), 2.2)


def release_end():
    """終了: 水晶が下り、静かに消える（失敗の音に聞かせない）。"""
    m = Mix(1.3)
    for i, n in enumerate(["A5", "E5", "D5"]):
        m.add(i * 0.11, glass(note(n), 0.8, 0.16, seed=8400 + i), 0.24, 0.3 - 0.3 * i)
    return fit(m.out(), 1.2)


def layer(bpm, bars, prog, seed):
    """元の曲に重ねる追加レイヤー: 16 分で刻む時計の歯車、和音を駆ける水晶のアルペジオ、うねる低い持続音。"""
    song = bgm.Song(bpm, bars)
    for b in range(bars):
        root, q = prog[b % len(prog)]
        tones = bgm.chord_tones(root, q)
        t0 = song.at(b)
        for s in range(16):
            song.add(t0 + s * song.beat / 4, S._tick(0.014, seed + b * 16 + s, 5200 if s % 2 else 3000),
                     0.20 if s % 4 == 0 else 0.09, 0.5 * (-1) ** s)
        arp = [tones[0], tones[1], tones[2], tones[0] + 12, tones[2], tones[1]]
        for s in range(8):
            f = note(arp[(s + b) % len(arp)] + 24)
            song.add(t0 + s * song.beat / 2, glass(f, 0.5, 0.12, seed=seed + 300 + b * 8 + s), 0.16, -0.5 + s / 7)
        sec = song.bar
        x = S._lead(dsp.vibrato(np.full(n_of(sec), note(tones[0])), 5.0, 0.2, 0.1), sec, seed=seed + 600 + b, drive=2.0)
        song.add(t0, dsp.lp(x, 1400) * adsr(sec, 0.08, 0.2, 0.7, 0.2), 0.09)
    return song.render(0.10, 0.8)


# 元の曲（bgm.py）と同じ速さ・小節数・和音
LAYERS = {
    "layer_release_bgm_battle": (116, 8, [(50, "min"), (50, "min"), (48, "maj"), (48, "maj"), (46, "maj"), (46, "maj"), (48, "sus2"), (48, "sus2")]),
    "layer_release_bgm_rush": (140, 8, [(50, "maj"), (45, "maj"), (47, "min"), (43, "maj")]),
    "layer_release_bgm_heavens": (140, 8, [(50, "maj"), (47, "min"), (43, "maj"), (45, "sus2")]),
    "layer_release_bgm_gods": (148, 8, [(50, "lyd"), (52, "maj"), (47, "min"), (45, "maj")]),
}

if __name__ == "__main__":
    for fn, cat in [(mana_absorb, "ストック"), (mana_full, "役成立"), (release_start, "装備"), (release_end, "UI")]:
        x, _ = finish(fn(), {"id": fn.__name__, "cat": cat, "loop": False, "hot": fn is not release_end})
        write_wav(SFX / f"{fn.__name__}.wav", x)
        print(fn.__name__, f"{len(x) / 48000:.2f}s", f"peak {abs(x).max():.2f}")
    for i, (sid, (bpm, bars, prog)) in enumerate(LAYERS.items()):
        x = bgm.finish(layer(bpm, bars, prog, 9000 + i * 1000), -22.0 if "battle" in sid else -19.0)
        write_wav(BGM / f"{sid}.wav", x)
        print(sid, f"{len(x) / 48000:.3f}s", f"peak {abs(x).max():.2f}")
