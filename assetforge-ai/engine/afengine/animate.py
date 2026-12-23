"""Rigging Engine（機械）：可動部の動きを、部位ごとのアニメーションとして入れる。"""
from math import radians

import bpy
from mathutils import Vector


def apply(ctx, nodes):
    sc = bpy.context.scene
    sc.render.fps = 60
    names = []
    for a in ctx.actions:
        ob = nodes[a["node"]]
        if ob.animation_data is None:
            ob.animation_data_create()
        act = bpy.data.actions.new(a["name"])
        ob.animation_data.action = act
        n = a["frames"]
        base = ob.location.copy()
        if a["kind"] == "slide":
            for f, k in ((0, 0), (n * .35, 1), (n, 0)):
                ob.location = base + Vector(a["vector"]) * k
                ob.keyframe_insert("location", frame=f)
            ob.location = base
        else:
            axis = "XYZ".index(a["axis"])
            keys = ((0, 0), (n, 1)) if a["kind"] == "rotate_loop" else (((0, 0), (n * .42, 1), (n, 0)) if a["node"] == "Lever" else ((0, 0), (n, 1)))
            for f, k in keys:
                ob.rotation_euler[axis] = radians(a["angle"]) * k
                ob.keyframe_insert("rotation_euler", index=axis, frame=f)
            ob.rotation_euler[axis] = 0
            if a["kind"] == "rotate_loop":
                for layer in act.layers:
                    for strip in layer.strips:
                        for bag in strip.channelbags:
                            for fc in bag.fcurves:
                                for kp in fc.keyframe_points:
                                    kp.interpolation = "LINEAR"
        slot = ob.animation_data.action_slot
        ob.animation_data.action = None
        tr = ob.animation_data.nla_tracks.new()
        tr.name = a["name"]
        st = tr.strips.new(a["name"], 0, act)
        if slot is not None and hasattr(st, "action_slot"):
            st.action_slot = slot
        tr.mute = True
        names.append(a["name"])
    return names
