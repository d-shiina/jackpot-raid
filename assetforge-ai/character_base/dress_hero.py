"""服の UV を開き直し、色・質感・細かい凹凸を焼く: python dress_hero.py 元.glb 作業フォルダ [画像の大きさ]

make_hero.py の後に使う。作業フォルダに cloth.png / cloth_m.png / cloth_n.png と dressed.pkl ができる。"""
import pickle
import sys

import numpy as np
from PIL import Image

from charbase import dress, project
from charbase.glb import Glb
from charbase.meshkit import Part

CLOTH = ('scarf', 'top', 'belt', 'arms', 'legs', 'boots', 'pack')


def main(src, work, size=4096):
    parts = pickle.load(open(work + '/parts.pkl', 'rb'))
    raw = dict(np.load(work + '/raw.npz'))
    g = Glb(src)
    p = Part(g, g.prims()[0])
    names = [i['name'] for i in g.doc['images']]
    im = lambda k: np.asarray(g.image(next(n for n in names if k in n)))
    source = project.Source(*(p.a[k].astype(float) for k in ('POSITION', 'NORMAL', 'TEXCOORD_0')), p.F, im('basecolor'), im('rm'), im('normal'))
    flat = dress.unwrap({k: (parts[k][0]['POSITION'], parts[k][1]) for k in CLOTH}, int(size))
    new = {}
    for k in CLOTH:
        i, uv, F = flat[k]
        a = parts[k][0]
        P, N = a['POSITION'][i], a['NORMAL'][i]
        new[k] = dict(POSITION=P, NORMAL=N, TEXCOORD_0=uv, TANGENT=project.tangents(P, N, uv.astype(float), F), MADE=a['MADE'][i], DYE=a['DYE'][i]), F
    for n, a in zip(('cloth', 'cloth_m', 'cloth_n'), dress.paint(new, raw, source, int(size))):
        Image.fromarray(a).save(f'{work}/{n}.png', compress_level=1)
    pickle.dump({**parts, **new}, open(work + '/dressed.pkl', 'wb'))


if __name__ == '__main__':
    main(*sys.argv[1:])
