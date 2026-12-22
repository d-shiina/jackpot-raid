"""絵柄マーキングの操作音を合成して audio/sfx/ に書き出す（音 ID: mark_select / mark_clear）。

    python3 tools/audio/marking_sfx.py     # 要 numpy scipy。そのあと --import

効果音の一覧（sounds.py・build_sfx.py・sfx_manifest.json）とは別に持つ。AudioManager は audio/sfx/ も読む。
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_sfx import finish, write_wav  # noqa: E402
from dsp import Mix, click, decay, fit, glass, note, sparkle  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "audio/sfx"


def mark_select():
    """水晶を軽く弾いて、細かい光が散る（0.3 秒）。"""
    m = Mix(0.34)
    m.add(0.0, click(0.004, 7001, 3000, 9000), 0.10)
    m.add(0.0, glass(note("D6"), 0.28, 0.07, seed=7002), 0.30)
    m.add(0.03, glass(note("A6"), 0.26, 0.09, seed=7003), 0.24, 0.15)
    m.add(0.05, sparkle(0.22, 60, 4000, 8000, seed=7004, tau=0.03) * decay(0.22, 0.08)[:, None], 0.10)
    return fit(m.out(), 0.32)


def mark_clear():
    """光が消える（低めの水晶 1 音、0.18 秒）。"""
    m = Mix(0.2)
    m.add(0.0, glass(note("A5"), 0.18, 0.045, seed=7010), 0.3)
    return fit(m.out(), 0.18)


for name, fn in {"mark_select": mark_select, "mark_clear": mark_clear}.items():
    x, _ = finish(fn(), {"id": name, "cat": "UI", "loop": False})
    write_wav(OUT / f"{name}.wav", x)
    print(name, f"{len(x) / 48000:.2f}s", f"peak {abs(x).max():.2f}")
