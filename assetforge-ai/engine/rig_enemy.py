"""焼いた部品（part.glb）に骨と動きを付けて、ゲームの敵 1 体にする。

blender -b --factory-startup --python rig_enemy.py -- 敵の名前 part.glb 出力.glb
定義は enemies/<敵の名前>.py。足元が原点、正面は Godot の +Z、全高は約 1。
"""
import importlib
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402


def armature(d, place):
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (at, parent) in d.BONES.items():
        b = arm.data.edit_bones.new(name)
        p = place @ Vector(at)
        if name == "Root":                                # 浮いていても、支点は床に置く
            p.z = 0
        b.head, b.tail = p, p + Vector((0, 0, .08))       # どの骨も真上を向く
        b.parent = arm.data.edit_bones[parent] if parent else None
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def bind(o, rows):
    """rows: [(骨, 頂点ごとの重み)]。1 頂点 4 本まで、合計 1 にする。"""
    M = np.stack([np.asarray(w, float) for _, w in rows], 1)
    if M.shape[1] > 4:
        np.put_along_axis(M, np.argsort(M, 1)[:, :-4], 0.0, 1)
    M[M < .01] = 0
    total = M.sum(1, keepdims=True)
    assert (total > 0).all(), o.name + ": 重みのない頂点"
    M /= total
    for i, (bone, _) in enumerate(rows):
        g = o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)
        for v in np.nonzero(M[:, i])[0]:
            g.add([int(v)], float(M[v, i]), "REPLACE")


def bake(arm, clips):
    bpy.context.scene.render.fps = 30
    arm.animation_data_create()
    rest = {b.name: b.matrix_local.to_3x3() for b in arm.data.bones}
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for name, keys in clips.items():
        act = bpy.data.actions.new(name)
        arm.animation_data.action = act
        used = {b for _, p in keys for b in p}
        assert used <= set(rest), used - set(rest)
        for f, p in keys:
            for n, B in rest.items():
                rot, loc, size = p.get(n, ((0, 0, 0), None, None))
                pb = arm.pose.bones[n]
                pb.rotation_quaternion = (B.inverted() @ Euler([math.radians(v) for v in rot], "XYZ").to_matrix() @ B).to_quaternion()
                pb.location = B.inverted() @ Vector(loc or (0, 0, 0))
                x, y, z = size or (1, 1, 1)
                pb.scale = (x, z, y)                      # 真上を向く骨の軸は (X, Z, Y)
                for path in ("rotation_quaternion", "location", "scale"):
                    pb.keyframe_insert(path, frame=f)
        tr = arm.animation_data.nla_tracks.new()
        tr.name = name
        tr.strips.new(name, 0, act)
        tr.mute = True
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix()


def main(eid, src, dst):
    d = importlib.import_module("enemies." + eid)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    place = Matrix.Scale(d.SIZE, 4) @ Matrix.Translation((0, 0, d.UP))
    parts = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    arm = armature(d, place)
    done = []
    for o in parts:
        o.data.transform(o.matrix_world)
        o.matrix_world = Matrix()
        for bone, at in d.COPIES.get(o.name, [(None, None)]):
            c = o
            if bone:
                c = o.copy()
                c.data = o.data.copy()
                bpy.context.scene.collection.objects.link(c)
                c.data.transform(Matrix.Translation(at))
                bind(c, [(bone, np.ones(len(c.data.vertices)))])
            else:
                bind(c, d.weights(o.name, np.array([v.co[:] for v in c.data.vertices])))
            c.data.transform(place)
            done.append(c)
        if o not in done:
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in done:
        o.select_set(True)
    bpy.context.view_layer.objects.active = done[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = eid
    o.parent = arm
    o.modifiers.new("Armature", "ARMATURE").object = arm
    lo = [min(v.co[i] for v in o.data.vertices) for i in range(3)]
    hi = [max(v.co[i] for v in o.data.vertices) for i in range(3)]
    bake(arm, d.clips())
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_yup=True, export_image_format="NONE", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_tangents=False, export_def_bones=False)
    o.data.calc_loop_triangles()
    print("書き出し", os.path.basename(dst), "三角形", len(o.data.loop_triangles), "範囲", [round(v, 2) for v in lo + hi], "材質", [m.name for m in o.data.materials], "色", [c.name for c in o.data.color_attributes])


main(*sys.argv[sys.argv.index("--") + 1:][:3])
