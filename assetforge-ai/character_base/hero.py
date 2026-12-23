"""主人公の頭の描画: python hero.py 出力.png [yaw,yaw,...] [size]"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import bpy
import numpy as np
from mathutils import Vector
from PIL import Image

from charbase import heroes, shade as SH
from charbase.build import add_character, rgb
from charbase.surface import CENTER, HeadSurface
from charbase.tuft import tuft_mesh

HAIR = CENTER + [0, .06, .18]


def outward(P, F):
    """面の向きの合計。正なら外向き。"""
    P = np.asarray(P) - np.mean(P, 0)
    q = np.array([f[:3] for f in F])
    return np.einsum('ij,ij->i', np.cross(P[q[:, 1]] - P[q[:, 0]], P[q[:, 2]] - P[q[:, 0]]), P[q[:, 0]]).sum()


def build(c):
    st = SH.Deferred(2)
    look, s = c['look'], HeadSurface(c['params'])
    raw = st.add
    unlit = ('iris', 'glint', 'mouth_line', 'mouth_in', 'blush', 'nose', 'lash', 'inner', 'tail', 'crease', 'brow')

    def add(name, P, F, lit, sh, **k):
        if name in unlit or name.startswith('spike'):
            k['unlit'] = True
        elif name in ('head', 'white'):
            k['normals'] = SH.dome_normals(P, (0, .25, .35), (1, 1, .30))
        elif name == 'cap':
            lit = rgb(look['hair'][0]) * .8
            k['normals'] = SH.dome_normals(P, HAIR, (1, 1, .8))
        if name in ('neck', 'cloth', 'scarf'):
            F = [list(f)[::-1] for f in F] if outward(P, F) < 0 else F
        return raw(name, P, F, lit, sh, **k)
    st.add = add
    add_character(st, c['params'], look, [])
    st.add = raw
    hl, hs, hi, his = (rgb(v) for v in look['hair'])
    for i, L in enumerate(heroes.boy_hair(s)):
        V, F, n = tuft_mesh(s, heroes.WHORL, L)
        lit, sh = np.tile(hl, (len(V), 1)), np.tile(hs, (len(V), 1))
        # 毛先へ向かって少し暗くして、重なりを読めるようにする
        t = np.repeat(np.linspace(0, 1, n // 7), 7)[:, None]
        k = 1 - .20 * np.clip((t - .45) / .55, 0, 1)
        lit[:n] *= k
        sh[:n] *= k
        lit[n:], sh[n:] = hi, his
        o = raw('tuft%d' % i, V, F, lit, sh, line=rgb(look['hair_line']), line_w=.0075)
        v = np.empty(len(V) * 3)
        o.data.vertices.foreach_get('normal', v)
        nn = SH.dome_normals(V, HAIR, (1, 1, .8), own=v.reshape(-1, 3), mix=.5)
        o.data.attributes['nrm'].data.foreach_set('color', np.c_[nn, np.ones(len(V))].astype('f').ravel())
        g = np.where((np.arange(len(V)) < n)[:, None], rgb(look['hair_glow']), hi)
        o.data.attributes['glow'].data.foreach_set('color', np.c_[g, np.ones(len(V))].astype('f').ravel())
    return st


def shot(st, yaw, size=600, center=(0, .06, .80), dist=5.4, pitch=2, light=(38, 34)):
    cam = bpy.data.cameras.new('c')
    cam.lens = 85
    o = bpy.data.objects.new('c', cam)
    st.s.collection.objects.link(o)
    a, e = np.radians([yaw, pitch])
    d = Vector((np.sin(a) * np.cos(e), -np.cos(a) * np.cos(e), np.sin(e)))
    o.location = Vector(center) + d * dist
    o.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
    st.s.camera = o
    B = st.buffers((size, size))
    # 光はカメラから見て同じ側に置く
    rgb_, al = SH.shade(B, SH.light_dir(light[0] + yaw, light[1]), SH.light_dir(light[0] * .7 + yaw, 18), glow_w=(.86, 1.02))
    return SH.finish(rgb_, al, 2, sharp=(3, 30, 3), bloom=.30)


if __name__ == '__main__':
    out = sys.argv[1]
    yaws = [float(v) for v in (sys.argv[2] if len(sys.argv) > 2 else '0,35,90,180').split(',')]
    n = int(sys.argv[3]) if len(sys.argv) > 3 else 600
    st = build(heroes.BOY)
    Image.fromarray(np.concatenate([shot(st, y, n) for y in yaws], 1)).save(out)
