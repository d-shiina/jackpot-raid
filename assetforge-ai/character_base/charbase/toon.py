"""2段塗りの描画(Cycles)。明るい色、影の色、影の範囲を別々に描いて合成する。

ゲーム側のトゥーンシェーダーと同じ考え方なので、見た目の確認に使える。
"""
import math
import os
import tempfile

import bpy
import numpy as np
from mathutils import Vector


def _material(name, image=None, hull=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    out = t.nodes.new('ShaderNodeOutputMaterial')
    em = t.nodes.new('ShaderNodeEmission')
    if image is not None:
        tx = t.nodes.new('ShaderNodeTexImage')
        tx.image = image
        tr = t.nodes.new('ShaderNodeBsdfTransparent')
        mx = t.nodes.new('ShaderNodeMixShader')
        t.links.new(tx.outputs['Color'], em.inputs[0])
        t.links.new(tx.outputs['Alpha'], mx.inputs[0])
        t.links.new(tr.outputs[0], mx.inputs[1])
        t.links.new(em.outputs[0], mx.inputs[2])
        sh = mx.outputs[0]
    else:
        at = t.nodes.new('ShaderNodeAttribute')
        at.attribute_name = 'lit'
        at.name = 'col'
        t.links.new(at.outputs['Color'], em.inputs[0])
        sh = em.outputs[0]
    if hull:
        g = t.nodes.new('ShaderNodeNewGeometry')
        tr = t.nodes.new('ShaderNodeBsdfTransparent')
        mx = t.nodes.new('ShaderNodeMixShader')
        t.links.new(g.outputs['Backfacing'], mx.inputs[0])
        t.links.new(sh, mx.inputs[1])
        t.links.new(tr.outputs[0], mx.inputs[2])
        sh = mx.outputs[0]
    df = t.nodes.new('ShaderNodeBsdfDiffuse')
    df.name = 'mask'
    df.inputs[0].default_value = (1, 1, 1, 1)
    t.links.new(sh, out.inputs[0])
    m['src'] = sh.node.name
    m['hull'] = hull
    return m


class Stage:
    def __init__(self, sun=(-.36, -.90, .62)):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        s = self.s = bpy.context.scene
        s.render.engine = 'CYCLES'
        s.cycles.samples = 12
        s.cycles.use_denoising = False
        s.cycles.max_bounces = 0
        s.cycles.transparent_max_bounces = 16
        s.view_settings.view_transform = 'Raw'
        s.render.film_transparent = True
        s.render.image_settings.color_mode = 'RGBA'
        s.render.use_persistent_data = True
        w = bpy.data.worlds.new('w')
        s.world = w
        w.use_nodes = True
        w.node_tree.nodes['Background'].inputs[1].default_value = 0
        l = bpy.data.lights.new('sun', 'SUN')
        l.energy = math.pi
        l.angle = 0
        o = bpy.data.objects.new('sun', l)
        o.rotation_euler = Vector(sun).to_track_quat('Z', 'Y').to_euler()
        s.collection.objects.link(o)
        self.mat = _material('toon')
        self.hull = _material('line', hull=True)

    def add(self, name, P, F, lit, shade, line=None, line_w=.0035, normals=None, image=None, uv=None, cast=True):
        """lit / shade は (3,) か頂点ごとの (N,3)。見た目どおりの色(0-1)で渡す。"""
        me = bpy.data.meshes.new(name)
        me.from_pydata(np.asarray(P).tolist(), [], F)
        for p in me.polygons:
            p.use_smooth = True
        n = len(P)
        for k, c in (('lit', lit), ('shade', shade)):
            a = me.attributes.new(k, 'FLOAT_COLOR', 'POINT')
            c = np.broadcast_to(np.asarray(c, float), (n, 3))
            a.data.foreach_set('color', np.concatenate([c, np.ones((n, 1))], 1).astype('f').ravel())
        if image is not None:
            me.materials.append(_material(name, image))
            ul = me.uv_layers.new()
            for l in me.loops:
                ul.data[l.index].uv = uv[l.vertex_index]
        else:
            me.materials.append(self.mat)
        if normals is not None:
            me.normals_split_custom_set_from_vertices(np.asarray(normals).tolist())
        o = bpy.data.objects.new(name, me)
        o.visible_shadow = cast
        o.cycles.shadow_terminator_geometry_offset = .3
        o.cycles.shadow_terminator_offset = .2
        self.s.collection.objects.link(o)
        if line is not None:
            nn = np.empty(n * 3)
            me.vertices.foreach_get('normal', nn)
            lw = np.broadcast_to(np.asarray(line_w, float), (n,))[:, None]
            h = bpy.data.meshes.new(name + '_line')
            # 線を引かない所の面は作らない(重なった面がちらつくため)
            h.from_pydata((np.asarray(P) + nn.reshape(-1, 3) * lw).tolist(), [], [list(f)[::-1] for f in F if lw[list(f)].max() > .001])
            for k in ('lit', 'shade'):
                a = h.attributes.new(k, 'FLOAT_COLOR', 'POINT')
                a.data.foreach_set('color', np.tile([*line, 1.], n).astype('f'))
            h.materials.append(self.hull)
            ho = bpy.data.objects.new(name + '_line', h)
            ho.visible_shadow = False
            self.s.collection.objects.link(ho)
        return o

    def _pass(self, kind, path):
        for m in bpy.data.materials:
            if not m.use_nodes or 'src' not in m:
                continue
            t = m.node_tree
            out = next(n for n in t.nodes if n.type == 'OUTPUT_MATERIAL')
            if 'col' in t.nodes:
                t.nodes['col'].attribute_name = 'shade' if kind == 'shade' else 'lit'
            src = t.nodes['mask' if kind == 'mask' and not m['hull'] else m['src']]
            t.links.new(src.outputs[0], out.inputs[0])
        for o in self.s.collection.objects:  # 輪郭線は光源にもなるので、影の計算からは外す
            if o.name.split('.')[0].endswith('_line'):
                o.hide_render = kind == 'mask'
        self.s.render.filepath = path
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(path, check_existing=False)
        im.colorspace_settings.name = 'Non-Color'
        w, h = im.size
        a = np.empty(w * h * 4, 'f')
        im.pixels.foreach_get(a)
        bpy.data.images.remove(im)
        return a.reshape(h, w, 4)[::-1]

    def shot(self, center, dist, yaw, pitch=3, size=(700, 700), lens=85, bg=(.17, .165, .16), thr=.34):
        """uint8 の画像を返す。"""
        s = self.s
        c = bpy.data.cameras.new('c')
        c.lens = lens
        o = bpy.data.objects.new('c', c)
        s.collection.objects.link(o)
        a, b = math.radians(yaw), math.radians(pitch)
        d = Vector((math.sin(a) * math.cos(b), -math.cos(a) * math.cos(b), math.sin(b)))
        o.location = Vector(center) + d * dist
        o.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
        s.camera = o
        s.render.resolution_x, s.render.resolution_y = size
        with tempfile.TemporaryDirectory() as t:
            lit, sh, mk = (self._pass(k, os.path.join(t, k + '.png')) for k in ('lit', 'shade', 'mask'))
        k = np.clip((mk[..., :1] - thr) / .05 + .5, 0, 1)
        rgb = lit[..., :3] * k + sh[..., :3] * (1 - k)
        al = lit[..., 3:]
        img = rgb + np.array(bg) * (1 - al)
        return (np.clip(img, 0, 1) * 255 + .5).astype(np.uint8)
