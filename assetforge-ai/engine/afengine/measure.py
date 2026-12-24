"""Quality Inspector の計測側。数えるだけで、良し悪しは決めない（判定は backend/assetforge/inspector.py）。"""
import hashlib
from collections import Counter

import bmesh
import bpy
import numpy as np
from mathutils import Vector


def part_hashes(ctx):
    """部品ごとの形状の指紋。部分修正で、変えていない部品が本当に同じかを確かめる。"""
    dg = bpy.context.evaluated_depsgraph_get()
    acc = {}
    for ob in ctx.objects:
        me = ob.evaluated_get(dg).to_mesh()
        co = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get("co", co)
        h = acc.setdefault(ob["af_part"], hashlib.sha1())
        h.update(ob["af_slot"].encode())
        h.update(np.round(co, 5).tobytes())
        ob.evaluated_get(dg).to_mesh_clear()
    return {k: v.hexdigest()[:16] for k, v in acc.items()}


def topology(nodes):
    """GLB にする直前のメッシュ。GLB は頂点を分割するので、つながりの検査はここで行う。"""
    out = {}
    for name, ob in nodes.items():
        me = ob.data
        bm = bmesh.new()
        bm.from_mesh(me)
        verts = len(bm.verts)
        boundary = sum(1 for e in bm.edges if len(e.link_faces) == 1)
        multi = sum(1 for e in bm.edges if len(e.link_faces) > 2)
        loose = sum(1 for v in bm.verts if not v.link_faces)
        flipped = sum(1 for e in bm.edges if len(e.link_faces) == 2 and not e.is_contiguous)
        zero = sum(1 for f in bm.faces if f.calc_area() < 1e-12)
        # 同じ島の中の重なりだけを数える（部品どうしの接触は重複ではない）
        dup = len(bmesh.ops.find_doubles(bm, verts=bm.verts, dist=1e-6)["targetmap"])
        bm.free()
        uv = me.uv_layers.active
        rng = None
        collapsed = 0
        me.calc_loop_triangles()
        if uv and len(me.loops):
            a = np.empty(len(me.loops) * 2, np.float32)
            uv.data.foreach_get("uv", a)
            if not np.isfinite(a).all():
                raise ValueError(f"{name}: UV に非有限値があります")
            rng = [round(float(a.min()), 4), round(float(a.max()), 4)]
            idx = np.empty(len(me.loop_triangles) * 3, np.int32)
            me.loop_triangles.foreach_get("loops", idx)
            x, y, z = a.reshape(-1, 2)[idx.reshape(-1, 3)].transpose(1, 0, 2)
            u, v = y - x, z - x
            collapsed = int(np.count_nonzero(np.abs(u[:, 0]*v[:, 1] - u[:, 1]*v[:, 0]) < 1e-14))
        out[name] = dict(vertices=verts, triangles=len(me.loop_triangles), boundary_edges=boundary, multi_face_edges=multi,
                         loose_vertices=loose, flipped_edges=flipped, zero_area_faces=zero, duplicate_vertices=dup, uv_range=rng, collapsed_uv=collapsed,
                         materials=[m.name if m else None for m in me.materials])
    return out


def reimported(expected_nodes):
    """書き出した GLB を読み直した場面の計測。"""
    obs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    tris = verts = 0
    scales = {}
    for o in obs:
        o.data.calc_loop_triangles()
        if "colonly" in o.name:
            continue
        tris += len(o.data.loop_triangles)
        verts += len(o.data.vertices)
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo, hi = Vector(map(min, lo, w)), Vector(map(max, hi, w))
        if max(abs(s - 1) for s in o.matrix_world.to_scale()) > 1e-4:
            scales[o.name] = [round(s, 4) for s in o.matrix_world.to_scale()]
    mats = Counter(s.material.name for o in obs for s in o.material_slots if s.material)
    images = [dict(name=i.name, size=list(i.size)) for i in bpy.data.images if i.size[0] and i.name not in ("Render Result", "Viewer Node")]
    found = {o.name for o in bpy.context.scene.objects}
    meshes = {o.name for o in obs if len(o.data.polygons)}
    return dict(triangles=tris, vertices=verts, dimensions=[round(v, 4) for v in (hi - lo)], min=[round(v, 4) for v in lo], max=[round(v, 4) for v in hi],
                materials=sorted(mats), images=images, unapplied_scale=scales, missing_nodes=sorted(set(expected_nodes) - meshes),
                pivots={o.name: [round(v, 4) for v in o.matrix_world.translation] for o in obs},
                sockets=sorted(n for n in found if n.startswith("Socket_")), animations=sorted(a.name for a in bpy.data.actions))

