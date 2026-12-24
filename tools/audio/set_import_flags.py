"""assets/audio/sfx/ と celebration/ の *.wav.import を整える（無圧縮 PCM、ループ音源は前方ループ）。
Godot が .import を作ったあとに実行し、もう一度 --import する。
    python3 tools/audio/set_import_flags.py && $GODOT --headless --path . --import
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SFX = ROOT / "assets/audio/sfx"
loops = {m["id"] for m in json.loads((SFX / "sfx_manifest.json").read_text(encoding="utf-8")) if m["loop"]}
for imp in sorted(SFX.glob("*.wav.import")):
    sid = imp.name[: -len(".wav.import")]
    s = imp.read_text(encoding="utf-8")
    s = re.sub(r"compress/mode=\d+", "compress/mode=0", s)
    s = re.sub(r"edit/loop_mode=\d+", f"edit/loop_mode={2 if sid in loops else 0}", s)
    imp.write_text(s, encoding="utf-8")
# 祝福演出の素材は、実行時に PCM のまま継ぎ合わせる（CelebrationVoices）ので必ず無圧縮にする
for imp in sorted((ROOT / "assets/audio/celebration").glob("*.wav.import")):
    s = imp.read_text(encoding="utf-8")
    imp.write_text(re.sub(r"compress/mode=\d+", "compress/mode=0", s), encoding="utf-8")
# 魔法陣（PerfectSigil）の素材。充填の低音だけをループさせる
for imp in sorted((ROOT / "assets/audio/sigil").glob("*.wav.import")):
    s = imp.read_text(encoding="utf-8")
    s = re.sub(r"compress/mode=\d+", "compress/mode=0", s)
    s = re.sub(r"edit/loop_mode=\d+", f"edit/loop_mode={2 if '_loop' in imp.name else 0}", s)
    imp.write_text(s, encoding="utf-8")
print("ok", len(list(SFX.glob('*.wav.import'))), "loops:", sorted(loops))
