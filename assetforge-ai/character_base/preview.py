"""試作の描画: python preview.py 出力.png girl|boy [yaw,yaw,...] [size]"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import numpy as np
from PIL import Image

from charbase import looks
from charbase.build import add_character
from charbase.toon import Stage

if __name__ == '__main__':
    out, who = sys.argv[1:3]
    yaws = [float(v) for v in (sys.argv[3] if len(sys.argv) > 3 else '0,35').split(',')]
    n = int(sys.argv[4]) if len(sys.argv) > 4 else 600
    c = getattr(looks, who.upper())
    st = Stage()
    add_character(st, c['params'], c['look'], c['locks'])
    Image.fromarray(np.concatenate([st.shot((0, .03, .62), 5.4, y, size=(n, n)) for y in yaws], 1)).save(out)
