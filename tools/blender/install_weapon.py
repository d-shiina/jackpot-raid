"""AssetForge で作った武器（part.glb と paint.png）を、ゲームで持つ形にする。

    python3 tools/blender/install_weapon.py <part.glb> <paint.png> <assets/models/weapons/名前.glb> <握りの下端> <上端>

元の形はブランチ assetforge-ai の engine/specs/gear/*.json と engine/run_altar.py（パーツ名 weapon、1024）で作る。
どこからも見えない内側の面を捨て、塗りの材質を 1 つ（paint）にまとめ、金属の所を頂点の色の赤に書く。
握りは、主人公の手で握れる太さ（半径 GRIP）まで細くする。光る所（glow）と結晶（crystal）は頂点の色のまま。原点は握り、刃先が +Y、刃の向きが +Z（build_weapons.py と同じ）。
"""
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

KIND = {"af_glow": "glow", "gem": "crystal"}
GRIP = 0.0105          # HeroRig3D.GRIP_RADIUS に合わせる
SHINE = {"af_metal": 1.0, "af_enamel": 0.35}


def hidden(me: bpy.types.Mesh) -> list[int]:
    """外へ抜ける向きが 1 つもない面。"""
    tree = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons])
    k = np.arange(96) + 0.5
    a, z = np.pi * (1 + 5 ** 0.5) * k, 1 - 2 * k / 96
    rays = [Vector(r) for r in np.stack([np.cos(a) * np.sqrt(1 - z * z), np.sin(a) * np.sqrt(1 - z * z), z], 1)]
    out = []
    for p in me.polygons:
        spots = [p.center] + [p.center.lerp(me.vertices[i].co, 0.85) for i in p.vertices]
        if not any(r.dot(p.normal) > 0.05 and tree.ray_cast(s + p.normal * 2e-5, r)[0] is None for s in spots for r in rays):
            out.append(p.index)
    return out


def slim(me: bpy.types.Mesh, low: float, high: float) -> None:
    """握りの範囲（Blender の Z）にある、軸のまわりの面を細くする。"""
    near = [v for v in me.vertices if low <= v.co.z <= high and v.co.xy.length < 0.024]
    k = GRIP / max(v.co.xy.length for v in near)
    for v in near:
        v.co.xy *= k


def main(part: str, paint: str, dst: str, low: str, high: str) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=part)
    ob = next(o for o in bpy.data.objects if o.type == "MESH")
    ob.name = ob.data.name = Path(dst).stem
    me = ob.data
    slim(me, float(low), float(high))
    names = [m.name.split(".")[0] for m in me.materials]
    col = me.color_attributes[0]
    for p in me.polygons:
        n = names[p.material_index]
        if n not in KIND:
            for li in p.loop_indices:
                i = li if col.domain == "CORNER" else me.loops[li].vertex_index
                col.data[i].color = (SHINE.get(n, 0.0), 0.0, 0.0, 1.0)
    order = ["paint"] + sorted({KIND[n] for n in names if n in KIND})
    slot = [order.index(KIND.get(n, "paint")) for n in names]
    index = [slot[p.material_index] for p in me.polygons]
    me.materials.clear()
    for n in order:
        me.materials.append(bpy.data.materials.new(n))
    me.polygons.foreach_set("material_index", index)
    m = me.materials[0]
    m.use_nodes = True
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(Path(paint).resolve()))
    tex.image.name = "paint"
    m.node_tree.links.new(tex.outputs["Color"], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    before = len(me.polygons)
    drop = set(hidden(me))
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    for p in me.polygons:
        p.select = p.index in drop
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.object.mode_set(mode="OBJECT")
    for p in me.polygons:
        p.select = p.index in drop
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="FACE")
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", use_selection=True, export_yup=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_image_format="AUTO")
    print(dst, "面", before, "→", len(me.polygons))


main(*sys.argv[1:6])
