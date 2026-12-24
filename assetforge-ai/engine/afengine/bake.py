"""Texture Engine：修飾を適用した複製を作り、UV を開き、プロシージャル材質を PBR テクスチャへ焼く。"""
import math
import os
import time

import bpy
import numpy as np
from bpy_extras.mesh_utils import mesh_linked_uv_islands
from mathutils import Matrix

ATLAS_PIXELS = dict(draft=2048, standard=4096, final=4096)
BAKE_SAMPLES = dict(draft=6, standard=12, final=32)


def game_meshes(ctx):
    """ノードと材質の種類ごとに 1 つのメッシュへまとめる。元のオブジェクトは .blend 用に残す。"""
    dg = bpy.context.evaluated_depsgraph_get()
    groups = {}
    for ob in ctx.objects:
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        # new_from_object returns local space. Pivots and joined meshes
        # use world coordinates, including evaluated parent transforms.
        world = ob.evaluated_get(dg).matrix_world
        me.transform(world)
        if world.to_3x3().determinant() < 0:
            me.flip_normals()
        if not me.polygons:
            raise ValueError(f"{ob.name}: 面がありません")
        # 1 つの形状は 1 つの材質。ブーリアンなどが足した空のスロットを消す
        me.materials.clear()
        me.materials.append(ob.data.materials[0])
        me.polygons.foreach_set("material_index", [0] * len(me.polygons))
        copy = bpy.data.objects.new("G_" + ob.name, me)
        bpy.context.scene.collection.objects.link(copy)
        groups.setdefault(ob["af_node"], []).append(copy)
    out = {}
    for node, obs in groups.items():
        _select(obs)
        if len(obs) > 1:
            bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        for m in list(ob.modifiers):
            ob.modifiers.remove(m)
        out[node] = ob
    src = bpy.data.collections.new("AF_Source")
    bpy.context.scene.collection.children.link(src)
    for ob in list(bpy.context.scene.collection.objects):
        if ob not in out.values():
            bpy.context.scene.collection.objects.unlink(ob)
            src.objects.link(ob)
    return out, src


def _select(obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]


def _grow_small_islands(obs, px, least=5.0):
    """鋲や刻文のように小さい島は、テクスチャの 1 画素に届かず黒く抜ける。最低の画素数まで広げておく。"""
    total = sum(uv_area(o.data) for o in obs)
    least_uv = least / px / math.sqrt(.55 / max(total, 1e-9))
    grown = 0
    for ob in obs:
        me = ob.data
        layer = me.uv_layers.active.data
        uv = np.empty(len(me.loops) * 2, np.float32)
        layer.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2)
        for island in mesh_linked_uv_islands(me):
            loops = [i for p in island for i in me.polygons[p].loop_indices]
            pts = uv[loops]
            lo, hi = pts.min(0), pts.max(0)
            size = np.maximum(hi - lo, 1e-9)
            if size.min() < least_uv:
                # Preserve aspect ratio. Cap long slivers to avoid starving the atlas.
                k = min(least_uv / size.min(), 60, max(1, .125 / size.max()))
                uv[loops] = (pts - (lo + hi) / 2) * k + (lo + hi) / 2
                grown += 1
        layer.foreach_set("uv", uv.ravel())
    return grown


def unwrap(obs, margin, px):
    for ob in obs:
        while ob.data.uv_layers:
            ob.data.uv_layers.remove(ob.data.uv_layers[0])
        ob.data.uv_layers.new(name="UVMap")
    _select(obs)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0, area_weight=.4, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    _grow_small_islands(obs, px)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, rotate_method="CARDINAL", margin_method="FRACTION", margin=margin, shape_method="AABB")
    bpy.ops.object.mode_set(mode="OBJECT")


def uv_area(me):
    """UV の面積の合計（0〜1）。アトラスをどれだけ使えているかの目安。"""
    me.calc_loop_triangles()
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    tri = np.empty(len(me.loop_triangles) * 3, np.int32)
    me.loop_triangles.foreach_get("loops", tri)
    a, b, c = uv.reshape(-1, 2)[tri.reshape(-1, 3)].transpose(1, 0, 2)
    return float(np.abs((b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (c[:, 0] - a[:, 0]) * (b[:, 1] - a[:, 1])).sum() / 2)


def bake_atlas(name, obs, bakes, quality, out_dir, log, px=None):
    """obs を 1 枚のアトラスへ焼く。ゲーム用の材質を返す。"""
    px = px or ATLAS_PIXELS[quality]
    t = time.time()
    padding = max(2, px // 512)
    unwrap(obs, (padding + 1) / px, px)
    log(f"{name}: UV 展開 {time.time() - t:.1f}s")
    # まとめた 1 つのメッシュで焼く（別々に焼くと、余白が隣の島を上書きするため）
    copies = []
    for ob in obs:
        c = ob.copy()
        c.data = ob.data.copy()
        bpy.context.scene.collection.objects.link(c)
        copies.append(c)
        ob.hide_render = True
    _select(copies)
    if len(copies) > 1:
        bpy.ops.object.join()
    target = bpy.context.view_layer.objects.active
    _select([target])
    sc = bpy.context.scene
    sc.cycles.samples = BAKE_SAMPLES[quality]
    sc.render.bake.margin = padding
    sc.render.bake.margin_type = "EXTEND"
    sc.render.bake.use_clear = True
    used = [m for m in {s.material for s in target.material_slots}]
    info = [b for b in bakes if b["out"].id_data in [m.node_tree for m in used]]
    nodes = []
    for b in info:
        n = b["out"].id_data.nodes.new("ShaderNodeTexImage")
        b["out"].id_data.nodes.active = n
        nodes.append(n)
    result = {}

    def run(kind, image, **kw):
        for n in nodes:
            n.image = image
        s = time.time()
        bpy.ops.object.bake(type=kind, **kw)
        buf = np.empty(px * px * 4, np.float32)
        image.pixels.foreach_get(buf)
        log(f"{name}: {image.name.split('_')[-1]} を焼き込み {time.time() - s:.1f}s")
        return buf.reshape(px, px, 4)

    for key in ("base", "rough", "metal"):
        img = bpy.data.images.new(f"{name}_{key}", px, px, float_buffer=True, is_data=True)
        for b in info:
            sock = b["emit"].inputs["Color"]
            nt = b["out"].id_data
            for link in list(sock.links):
                nt.links.remove(link)
            v = b["channels"][key]
            if hasattr(v, "node"):
                nt.links.new(v, sock)
            else:
                sock.default_value = (v, v, v, 1)
            nt.links.new(b["emit"].outputs[0], b["out"])
        result[key] = run("EMIT", img)
    for b in info:
        b["out"].id_data.links.new(b["bsdf"], b["out"])
    result["normal"] = run("NORMAL", bpy.data.images.new(f"{name}_normal", px, px, float_buffer=True, is_data=True), normal_space="TANGENT")
    sc.world.light_settings.distance = .30
    result["ao"] = run("AO", bpy.data.images.new(f"{name}_ao", px, px, float_buffer=True, is_data=True))
    for b, n in zip(info, nodes):
        b["out"].id_data.nodes.remove(n)

    one = np.ones((px, px), np.float32)
    base = np.clip(result["base"][..., :3], 0, 1)
    srgb = np.where(base <= .0031308, base * 12.92, 1.055 * np.power(np.maximum(base, 1e-8), 1 / 2.4) - .055)
    ao = np.clip(result["ao"][..., 0], 0, 1) ** .8
    maps = {
        "basecolor": np.dstack([srgb, one]),
        "orm": np.dstack([ao, np.clip(result["rough"][..., 0], .04, 1), np.clip(result["metal"][..., 0], 0, 1), one]),
        "normal": np.dstack([np.clip(result["normal"][..., :3], 0, 1), one]),
    }
    files = {}
    for key, arr in maps.items():
        path = os.path.join(out_dir, f"{name}_{key}.png")
        img = bpy.data.images.new(f"{name}_{key}_final", px, px, is_data=key != "basecolor")
        img.pixels.foreach_set(arr.astype(np.float32).ravel())
        img.filepath_raw, img.file_format = path, "PNG"
        img.save()
        files[key] = path
        bpy.data.images.remove(img)
    for key in ("base", "rough", "metal", "normal", "ao"):
        bpy.data.images.remove(bpy.data.images[f"{name}_{key}"])
    bpy.data.objects.remove(target, do_unlink=True)
    for ob in obs:
        ob.hide_render = False
    return pbr_material(f"M_{name}", files), dict(pixels=px, padding_px=padding, uv_fill=round(sum(uv_area(o.data) for o in obs), 3), files=files)


def pbr_material(name, files):
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:
        mat.use_nodes = True
    nt = mat.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    def tex(key, data):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(files[key])
        n.image.colorspace_settings.name = "Non-Color" if data else "sRGB"
        return n
    base, orm, nor = tex("basecolor", False), tex("orm", True), tex("normal", True)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(base.outputs[0], b.inputs["Base Color"])
    nt.links.new(orm.outputs[0], sep.inputs[0])
    nt.links.new(sep.outputs[1], b.inputs["Roughness"])
    nt.links.new(sep.outputs[2], b.inputs["Metallic"])
    nt.links.new(nor.outputs[0], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], b.inputs["Normal"])
    # glTF の書き出しは、この名前のグループの Occlusion を AO として拾う
    ng = bpy.data.node_groups.get("glTF Material Output")
    if ng is None:
        ng = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        ng.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
        ng.nodes.new("NodeGroupInput")
    g = nt.nodes.new("ShaderNodeGroup")
    g.node_tree = ng
    nt.links.new(sep.outputs[0], g.inputs["Occlusion"])
    return mat


def bake_all(ctx, nodes, bake_info, quality, out_dir, log):
    """core と shell を別のアトラスにする。外装を交換しても core のテクスチャは使い回せる。"""
    report = {}
    groups = {}
    for name, ob in nodes.items():
        kind = ctx.nodes[name]["kind"]
        if kind in ("static", "moving"):
            groups.setdefault(ctx.nodes[name]["atlas"], []).append(ob)
    for atlas, obs in sorted(groups.items()):
        px = ATLAS_PIXELS[quality] // (2 if atlas == "core" else 1)
        mat, report[atlas] = bake_atlas(atlas, obs, list(bake_info.values()), quality, out_dir, log, px)
        for ob in obs:
            ob.data.materials.clear()
            ob.data.materials.append(mat)
            ob.data.polygons.foreach_set("material_index", [0] * len(ob.data.polygons))
    return report


def set_pivots(ctx, nodes):
    """ノードの原点を可動軸へ移し、親子をつなぐ。"""
    root = bpy.data.objects.new("AF_Root", None)
    bpy.context.scene.collection.objects.link(root)
    for name, ob in nodes.items():
        p = ctx.nodes[name]["pivot"]
        ob.data.transform(Matrix.Translation(-p))
        ob.name = ob.data.name = name
    for name, ob in nodes.items():
        parent = ctx.nodes[name]["parent"]
        p = ctx.nodes[name]["pivot"]
        if parent and parent not in nodes:
            raise ValueError(f"{name}: 親ノード {parent} がありません")
        if parent:
            ob.parent = nodes[parent]
            ob.location = p - ctx.nodes[parent]["pivot"]
        else:
            ob.parent = root
            ob.location = p
    for name, (loc, rot) in ctx.sockets.items():
        e = bpy.data.objects.new(name, None)
        e.empty_display_size = .05
        e.location, e.rotation_euler, e.parent = loc, rot, root
        bpy.context.scene.collection.objects.link(e)
    return root

