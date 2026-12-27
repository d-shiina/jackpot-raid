"""tests/aim_movie.tscn で書き出した動画の音から、予兆音が予定の時刻に鳴っているかを測る（D-136）。

    python3 tools/audio/check_aim_cue.py <動画.avi> <そのときの出力.log> [A|B|C]     # 要 ffmpeg numpy scipy

音源の波形と動画の音を突き合わせ（相互相関）、予定の時刻の前後 80ms でいちばん合う場所を探す。BGM や回転音が混ざっていても測れる。
"""
import re
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, correlate, sosfilt

ROOT = Path(__file__).resolve().parents[2]
CUES = {"A": ["cue_pulse"], "B": ["cue_near_1", "cue_near_2"], "C": ["cue_single"]}
SR, PAD = 48000, 0.20

movie, log, mode = sys.argv[1], sys.argv[2], (sys.argv[3] if len(sys.argv) > 3 else "B")
raw = subprocess.run(["ffmpeg", "-v", "error", "-i", movie, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
band = butter(4, [120, 900] if mode == "A" else [700, 12000], "band", fs=SR, output="sos")
audio = sosfilt(band, np.frombuffer(raw, np.float32))


def load(name: str) -> np.ndarray:
    with wave.open(str(ROOT / f"audio/sfx/{name}.wav")) as w:
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, 2).mean(axis=1) / 32768
    return sosfilt(band, x[round(PAD * SR):])


worst = 0.0
for beat, reel, sec in re.findall(r"cue (\d) reel (\d) sound ([\d.]+)", Path(log).read_text()):
    ref = load(CUES[mode][int(beat)])
    lo = round((float(sec) - 0.08) * SR)
    seg = audio[lo: lo + round(0.16 * SR) + len(ref)]
    c = correlate(seg, ref, "valid")
    e = np.sqrt(np.convolve(seg ** 2, np.ones(len(ref)), "valid") * (ref ** 2).sum()) + 1e-9
    at = int(np.argmax(c))
    off = (at / SR - 0.08) * 1000
    worst = max(worst, abs(off))
    print(f"リール {int(reel) + 1} の {int(beat) + 1} つ目: 予定 {sec} 秒、実際とのずれ {off:+.1f}ms（一致度 {c[at] / e[at]:.2f}）")
print(f"最大のずれ {worst:.1f}ms")
