"""できあがったゲーム用メッシュの検査。壊れた面、自己交差、輪郭、絵との一致、細部の量を数える。"""
import bmesh
import numpy as np
from mathutils.bvhtree import BVHTree

from . import evaluate, score


def health(o):
    """面の壊れと UV。どれも 0 に近いほどよい（uv_fill は大きいほどよい）。"""
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.faces.ensure_lookup_table(); bm.verts.ensure_lookup_table()
    n = len(bm.faces)
    border = sum(e.is_boundary for e in bm.edges)
    tangled = sum(len(e.link_faces) > 2 for e in bm.edges)
    flat = sum(f.calc_area() < 1e-10 for f in bm.faces)
    flipped = sum(1 for e in bm.edges if len(e.link_faces) == 2 and e.link_faces[0].normal.dot(e.link_faces[1].normal) < -.9)
    vs = [set(v.index for v in f.verts) for f in bm.faces]
    tree = BVHTree.FromBMesh(bm)
    cross = {i for i, j in tree.overlap(tree) if i < j and not vs[i] & vs[j]}
    volume = bm.calc_volume(signed=True)
    # つながっているかたまりの数
    left, parts = set(bm.verts), 0
    while left:
        parts += 1; stack = [left.pop()]
        while stack:
            for e in stack.pop().link_edges:
                for w in e.verts:
                    if w in left:
                        left.discard(w); stack.append(w)
    bm.free()
    return dict(triangles=n, open_edges=border, tangled_edges=tangled, zero_faces=flat, folded_edges=flipped,
                self_intersect=round(len(cross) / max(1, n), 5), outward=volume > 0, parts=parts)


def mesh_arrays(o):
    me = o.data
    me.calc_loop_triangles()
    v = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", v)
    n = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("normal", n)
    t = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("vertices", t)
    return v.reshape(-1, 3), n.reshape(-1, 3), t.reshape(-1, 3)


def measure(o, views, depth):
    v, n, t = mesh_arrays(o)
    hits = score.look(views, v, t, n, 4)
    seen = {k: round(len(h[0]) / max(1, int(views.mask[k][::4, ::4].sum())), 4) for k, h in hits.items()}
    return dict(health=health(o), covered=seen, spill=spill(views, v, t), reproject=evaluate.reproject(views, depth, hits))


def spill(views, v, t):
    """輪郭の外へはみ出した頂点の割合（1 画素のゆとり）。"""
    from .arrays import bilinear, edt
    out = {}
    for k in views.mask:
        h = v[:, 0] if k in ("front", "back") else v[:, 1]
        u, w = views.grid(k, h, v[:, 2])
        d = bilinear(edt(~views.mask[k]).astype(np.float32), u, w)
        out[k] = round(float((d > 3).mean()), 4)
    return out
