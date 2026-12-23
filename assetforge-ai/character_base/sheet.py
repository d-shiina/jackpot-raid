"""試作の一覧を描く: python sheet.py 出力.jpg

1人ぶんを1プロセスで描き、まとめて1枚にする。
"""
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE))
S = 520


def worker(who, out):
    import numpy as np
    from PIL import Image

    from charbase import looks
    from charbase.build import add_character
    from charbase.toon import Stage
    c = getattr(looks, who)
    p = c['params']
    row = []
    st = Stage()
    add_character(st, p, c['look'], c['locks'])
    row += [st.shot((0, .03, .62), 5.6, y, size=(S, S)) for y in (0, -38, 90, 180)]
    boy = who == 'BOY'
    for e in (dict(smile_eye=1., mouth_open=.75, mouth_smile=1.4, mouth_w=.05),
              dict(mouth_open=.55, mouth_smile=-.4, brow_angle=1.1 if boy else -.5, eye_h=p.eye_h * 1.08, mouth_w=.04)):
        st = Stage()
        add_character(st, p.but(**e), c['look'], c['locks'])
        row.append(st.shot((0, .03, .30), 3.3, 16, size=(S, S)))
    np.save(out, np.concatenate([np.concatenate(row[:3], 1), np.concatenate(row[3:], 1)], 0))


if __name__ == '__main__':
    if sys.argv[1] == '--worker':
        worker(*sys.argv[2:])
        sys.exit()
    import numpy as np
    from PIL import Image
    with tempfile.TemporaryDirectory() as t:
        ps = [subprocess.Popen([sys.executable, __file__, '--worker', w, f'{t}/{w}.npy'], stdout=subprocess.DEVNULL)
              for w in ('GIRL', 'BOY')]
        if any(p.wait() for p in ps):
            sys.exit('描画に失敗しました')
        Image.fromarray(np.concatenate([np.load(f'{t}/{w}.npy') for w in ('GIRL', 'BOY')], 0)).save(sys.argv[1], quality=93)
