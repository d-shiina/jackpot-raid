"""トゥーンの塗り。色・影色・つや色・法線を画像として描き出し、1画素ずつ塗りを決める。

塗りの規則
  - 影は落ち影を使わない。丸くならした法線と光の向きだけで、くっきり2色に分ける。
  - 明るい側にだけ、光の向きに沿った広くやわらかい明るみ(つや色)を重ねる。
  - 瞳や線は光の影響を受けない。
  - 仕上げに、線のきわの明るい縁(輪郭強調)と、明るい所のにじみを足す。
"""
import os
import tempfile

import bpy
import numpy as np
from PIL import Image, ImageFilter

from .toon import Stage


def _step(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def light_dir(az, el):
    """az: 正面(-Y)から +x 側へ回した角度、el: 見上げる角度。度。"""
    a, e = np.radians([az, el])
    return np.array([np.sin(a) * np.cos(e), -np.cos(a) * np.cos(e), np.sin(e)])


def dome_normals(P, center=(0, .05, .50), squash=(1, 1, .8), own=None, mix=0.):
    """髪全体を1つの丸い塊として塗るための法線。own を mix だけ混ぜると房ごとの丸みが出る。"""
    n = (np.asarray(P, float) - center) * squash
    n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-9
    if own is not None and mix:
        n = n * (1 - mix) + own * mix
        n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-9
    return n


class Deferred(Stage):
    KINDS = ('lit', 'shade', 'glow', 'nrm')

    def __init__(self, scale=2):
        super().__init__()
        self.scale = scale
        r = self.s.render
        self.s.cycles.samples = 1
        self.s.cycles.pixel_filter_type = 'BOX'
        self.s.cycles.filter_width = .01
        r.image_settings.file_format = 'OPEN_EXR'
        r.image_settings.color_depth = '32'

    def add(self, name, P, F, lit, shade, normals=None, glow=None, unlit=False, **kw):
        kw.pop('cast', None)
        n0 = set(self.s.collection.objects)
        o = super().add(name, P, F, lit, shade, normals=None, **kw)
        n = len(P)
        if normals is None:
            v = np.empty(n * 3)
            o.data.vertices.foreach_get('normal', v)
            normals = v.reshape(-1, 3)
        # 光を受けない部品は法線を0にして印にする
        nn = np.zeros((n, 3)) if unlit else np.asarray(normals, float)
        gl = lit if glow is None else glow
        for ob in set(self.s.collection.objects) - n0:
            hull = 'line' in kw and ob is not o
            for k, c in (('glow', gl), ('nrm', nn)):
                a = ob.data.attributes.get(k) or ob.data.attributes.new(k, 'FLOAT_COLOR', 'POINT')
                c = np.zeros((n, 3)) if hull and k == 'nrm' else np.broadcast_to(np.asarray(kw['line'] if hull else c, float), (n, 3))
                a.data.foreach_set('color', np.concatenate([c, np.ones((n, 1))], 1).astype('f').ravel())
        return o

    def _buffer(self, kind, path):
        for m in bpy.data.materials:
            if not m.use_nodes or 'src' not in m:
                continue
            t = m.node_tree
            em = next(n for n in t.nodes if n.type == 'EMISSION')
            tx = next((n for n in t.nodes if n.type == 'TEX_IMAGE'), None)
            if tx is None:
                t.nodes['col'].attribute_name = kind
            elif kind == 'nrm':
                for l in list(em.inputs[0].links):
                    t.links.remove(l)
                em.inputs[0].default_value = (0, 0, 0, 1)
            else:
                t.links.new(tx.outputs['Color'], em.inputs[0])
            out = next(n for n in t.nodes if n.type == 'OUTPUT_MATERIAL')
            t.links.new(t.nodes[m['src']].outputs[0], out.inputs[0])
        self.s.render.filepath = path
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(path, check_existing=False)
        im.colorspace_settings.name = 'Non-Color'
        w, h = im.size
        a = np.empty(w * h * 4, 'f')
        im.pixels.foreach_get(a)
        bpy.data.images.remove(im)
        return a.reshape(h, w, 4)[::-1]

    def buffers(self, size):
        r = self.s.render
        r.resolution_x, r.resolution_y = size[0] * self.scale, size[1] * self.scale
        with tempfile.TemporaryDirectory() as t:
            return {k: self._buffer(k, os.path.join(t, k + '.exr')) for k in self.KINDS}


def shade(B, light, glow_dir=None, thr=0., edge=.02, glow_w=(.88, 1.0), tone=(0, 0)):
    """塗りを決める。返り値は (RGB, 不透明度)。"""
    n = B['nrm'][..., :3]
    ln = np.linalg.norm(n, axis=-1)
    on = ln > .3
    n = n / np.maximum(ln, 1e-6)[..., None]
    k = np.where(on, _step((n @ light - thr) / edge + .5), 1.)[..., None]
    h = light if glow_dir is None else glow_dir
    g = np.where(on, _step((n @ h - glow_w[0]) / (glow_w[1] - glow_w[0])), 0.)[..., None]
    lit = B['lit'][..., :3] * (1 - g) + B['glow'][..., :3] * g
    return B['shade'][..., :3] * (1 - k) + lit * k, B['lit'][..., 3:]


def finish(rgb, al, scale, bg=(.149, .145, .137), sharp=(3, 55, 3), bloom=.32, warm=(1, .80, .52)):
    """背景に重ね、縮小し、輪郭強調とにじみを足す。uint8 を返す。"""
    img = rgb * al + np.array(bg) * (1 - al)
    h, w = img.shape[0] // scale, img.shape[1] // scale
    img = img[:h * scale, :w * scale].reshape(h, scale, w, scale, 3).mean((1, 3))
    im = Image.fromarray((np.clip(img, 0, 1) * 255 + .5).astype(np.uint8))
    im = im.filter(ImageFilter.UnsharpMask(*sharp))
    lum = np.asarray(im).astype('f') / 255
    # 明るさ(赤だけでなく全体)が高い所だけをにじませる
    luma = lum @ np.array([.3, .59, .11])
    hi = lum * _step((luma - .70) / .25)[..., None]
    q = Image.fromarray((np.clip(hi, 0, 1) * 255).astype(np.uint8)).resize((w // 4, h // 4), Image.BOX)
    gl = sum(np.asarray(q.filter(ImageFilter.GaussianBlur(r)).resize((w, h), Image.BILINEAR)).astype('f') / 255 * a
             for r, a in ((3, .5), (12, .35), (30, .25)))
    out = lum + gl * np.array(warm) * bloom * (1 - lum)
    return (np.clip(out, 0, 1) * 255 + .5).astype(np.uint8)
