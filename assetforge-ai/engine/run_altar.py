"""祭壇の交換パーツを 1 つ作る。 blender -b --factory-startup --python run_altar.py -- spec.json パーツ名 出力フォルダ 解像度

パーツ名は deck / frame / core / button / shard / dial / set（セットの成長）/ weapon。遺跡の小物は ruin.py の GROUPS の名前。ほかのパーツには触れず、それだけで完結する。
出力: part.glb と paint.png（そのパーツ専用の塗り）。
"""
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import bpy  # noqa: E402
import numpy as np  # noqa: E402

from afengine import bake, core, paint, render  # noqa: E402
from afengine.components import altar, ruin  # noqa: E402

GAME = {"gem", "shell", "emblem", "mark", "rune", "circuit", "glow", "flow", "crystal", "crystal_v", "rune_v", "ember", "glow_w", "link", "floor", "leaf_gold", "leaf_green", "leaf_grass", "flame", "pupil", "amber", "spark", "rouge", "jelly", "ink", "iris", "petal"}   # 塗りを焼かず、ゲームが光らせる材質


def main(spec_path, part, out, px):
    t0 = time.time()
    say = lambda *a: print(f"[{time.time() - t0:5.1f}s]", *a, flush=True)
    spec = json.load(open(spec_path))
    os.makedirs(out, exist_ok=True)
    core.reset_scene()
    ctx = core.Ctx(spec)
    ctx.add = lambda ob, slot: _add(ctx, ob, slot)
    {"ruin": ruin}.get(spec.get("module"), altar).build(ctx, spec["style"], part)
    say("形状", len(ctx.objects))
    paints = {k: paint.build("af_" + k, seed=i + spec.get("seed", 0), **v) for i, (k, v) in enumerate(spec["paint"].items())}
    dg = bpy.context.evaluated_depsgraph_get()
    groups = {}
    for ob in ctx.objects:
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        me.transform(ob.matrix_world)      # 焼くあいだは位置をずらすので、向きと大きさは頂点に入れておく
        new = bpy.data.objects.new(ob.name, me)
        slot = ob["af_slot"]
        me.materials.clear()
        if slot in GAME:
            key = {"mark": "gem", "glow": "af_glow", "flow": "af_flow", "rune_v": "af_glow", "ember": "af_glow", "link": "map_link", "floor": "af_floor", "glow_w": "af_glow", "crystal": "af_crystal", "crystal_v": "af_crystal", "leaf_gold": "af_foliage", "leaf_green": "af_foliage", "leaf_grass": "af_foliage", "flame": "af_flame", "pupil": "af_glow", "amber": "af_glow", "spark": "af_glow", "rouge": "af_glow", "jelly": "af_jelly", "ink": "af_glow", "iris": "af_glow", "petal": "af_glow"}.get(slot, slot)
            me.materials.append(bpy.data.materials.get(key) or bpy.data.materials.new(key))
            col = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
            c = spec["colors"].get("glow" if slot == "flow" else slot, (1, 1, 1))
            c = paint.srgb(c)
            if slot == "shell" and "shard" in ob["af_node"]:   # 欠片は面ごとに濃さを変える
                for p in me.polygons:
                    k = ctx.rng.uniform(.72, 1.25)
                    for li in p.loop_indices:
                        col.data[li].color = (*(min(1, x * k) for x in c), 1)
            elif key in ("af_flame", "af_jelly"):              # 熱さ・揺れ・高さは、形を作るときに頂点へ入れてある
                shade = me.color_attributes["Shade"]
                for li, lo in enumerate(me.loops):
                    col.data[li].color = shade.data[lo.vertex_index].color
                me.color_attributes.remove(shade)
                col = me.color_attributes["Color"]
            elif key == "af_foliage":                         # 葉 1 枚ごとの明るさ（Shade）で、陰の色から日なたの色へ
                dark, mid, lit = (np.array(paint.srgb(q)) for q in spec["foliage"][slot])
                shade = me.color_attributes["Shade"]
                for li, lo in enumerate(me.loops):
                    k = shade.data[lo.vertex_index].color[0]
                    q = dark + (mid - dark) * min(1, k * 2) + (lit - mid) * max(0, k * 2 - 1)
                    col.data[li].color = (*q, 1)
                me.color_attributes.remove(shade)
                col = me.color_attributes["Color"]
            elif key == "af_crystal":                          # 根元は暗く、先ほど明るい。面ごとにも濃さを変える
                zs = [v.co.z for v in me.vertices]
                lo, hi = min(zs), max(zs)
                for p in me.polygons:
                    k = ctx.rng.uniform(.74, 1.22)
                    for li in p.loop_indices:
                        t = (me.vertices[me.loops[li].vertex_index].co.z - lo) / (hi - lo)
                        col.data[li].color = (*(min(1, x * k * (.45 + .75 * t) + .22 * t ** 3) for x in c), 1)
            else:
                col.data.foreach_set("color", np.tile((*c, 1), len(me.loops)).astype(np.float32))
            me.color_attributes.render_color_index = me.color_attributes.active_color_index = 0
        else:
            me.materials.append(paints[slot])
        if not me.uv_layers:
            me.uv_layers.new(name="UVMap")
        bpy.context.scene.collection.objects.link(new)
        groups.setdefault((ob["af_node"], slot not in GAME), []).append(new)
    for ob in ctx.objects:
        bpy.data.objects.remove(ob, do_unlink=True)
    joined = {}
    for key, obs in groups.items():
        bake._select(obs)
        if len(obs) > 1:
            bpy.ops.object.join()
        joined[key] = bpy.context.view_layer.objects.active
    say("結合", len(joined))
    # 部品は原点を共有しているので、焼くあいだだけ離して置く（陰が隣の部品から付かないように）
    solid = [ob for (n, p), ob in joined.items() if p]
    for i, ob in enumerate(solid):
        ob.location = (0, 0, 20 * i)
    for (n, p), ob in joined.items():
        ob.hide_render = not p
    bpy.context.view_layer.update()
    # 画面で大きく見える部品ほど、画素を多く配る
    bake.unwrap(solid, 3.0 / px, px)
    say("UV", round(sum(bake.uv_area(o.data) for o in solid), 3))
    sc = bpy.context.scene
    if sc.world is None:
        sc.world = bpy.data.worlds.new("bake")
    render.setup_cycles(16)
    sc.cycles.samples = 24
    sc.render.bake.margin = 8
    sc.render.bake.margin_type = "EXTEND"
    img = bpy.data.images.new("paint", px, px, float_buffer=False)
    copies = []
    for ob in solid:
        c = ob.copy()
        c.data = ob.data.copy()
        sc.collection.objects.link(c)
        copies.append(c)
        ob.hide_render = True
    bake._select(copies)
    bpy.ops.object.join()
    target = bpy.context.view_layer.objects.active
    bake._select([target])
    for m in paints.values():
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        n.image = img
        m.node_tree.nodes.active = n
    bpy.ops.object.bake(type="EMIT")
    say("塗りを焼いた")
    img.filepath_raw, img.file_format = os.path.join(out, "paint.png"), "PNG"
    img.save()
    bpy.data.objects.remove(target, do_unlink=True)
    # ゲームの部品名で 1 つのメッシュにまとめる。塗りの材質は種類（石・金属・七宝・葉）ごと
    kinds = {}
    for k in spec["paint"]:
        kind = "af_" + spec["kinds"].get(k, "stone")
        kinds[k] = bpy.data.materials.get(kind) or bpy.data.materials.new(kind)
    for ob in solid:
        ob.location = (0, 0, 0)
        for s in ob.material_slots:
            s.material = kinds[s.material.name.removeprefix("af_").split(".")[0]]
    tris = {}
    final = []
    for node in {n for n, _ in joined}:
        obs = [joined[k] for k in ((node, True), (node, False)) if k in joined]
        for ob in obs:
            ob.hide_render = False
            if not ob.data.color_attributes:
                col = ob.data.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
                col.data.foreach_set("color", np.ones(len(ob.data.loops) * 4, np.float32))
        bake._select(obs)
        if len(obs) > 1:
            bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = ob.data.name = node
        ob.data.calc_loop_triangles()
        tris[node] = len(ob.data.loop_triangles)
        final.append(ob)
    bake._select(final)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, "part.glb"), export_format="GLB", use_selection=True, export_yup=True, export_apply=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False, export_materials="EXPORT", export_image_format="NONE")
    say("三角形", sum(tris.values()), dict(sorted(tris.items(), key=lambda x: -x[1])))


def _add(ctx, ob, slot):
    ob["af_part"], ob["af_node"], ob["af_slot"] = ctx.part, ctx.current, slot
    ctx.objects.append(ob)
    return ob


a = sys.argv[sys.argv.index("--") + 1:]
main(a[0], a[1], a[2], int(a[3]))
