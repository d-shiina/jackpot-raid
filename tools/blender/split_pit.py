"""袖と胴がつながって出来たモデルのわきの下を切り離し、切り口を布でふさぐ（腕を上げても布が裂けて見えないように）。

生成したモデルは、下ろした腕と胴がわきの下で 1 枚の膜になっている。その膜を斜めの面で切り、胴の側と袖の側に別々のふたを付ける。
どちらの側かは頂点の属性 SIDE（1 = 袖、2 = 胴、0 = ほか）に残し、骨付け（build_character.skin）が使う。
"""
import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt

SIDE = "arm_side"
CAP = "pit_cap"


def _plane(p, s):
    """切る面: 通る点と、袖の側を向く法線。"""
    (x0, z0), (x1, z1) = p["line"]
    n = Vector((s * (z1 - z0), 0, -(x1 - x0))).normalized()
    return Vector((s * x1, 0, z1)), n


def _path(edges):
    """つながった辺を、端から順の頂点に並べる。"""
    link = {}
    for e in edges:
        for v in e.verts:
            link.setdefault(v, []).append(e)
    ends = [v for v, es in link.items() if len(es) == 1]
    assert len(ends) == 2, f"切り口が 1 本の線になっていない（端 {len(ends)}）"
    v, out, used = min(ends, key=lambda q: q.co.y), [], set()
    while True:
        out.append(v)
        e = next((e for e in link[v] if e not in used), None)
        if e is None:
            return out
        used.add(e)
        v = e.other_vert(v)


def _side(face, co, no):
    """面が切り口のどちら側か（1 = 袖、2 = 胴）。切り口に沿った細い三角形は、隣をたどって決める。"""
    seen, line = {face}, [face]
    for f in line:
        d = max(((v.co - co).dot(no) for v in f.verts), key=abs)
        if abs(d) > 5e-4:
            return 1 if d > 0 else 2
        for e in f.edges:
            for q in e.link_faces:
                if q not in seen:
                    seen.add(q)
                    line.append(q)
    raise AssertionError("側が決まらない")


def _ring(edges):
    """輪になった辺を、順に並んだ頂点にする。"""
    link = {}
    for e in edges:
        for v in e.verts:
            link.setdefault(v, []).append(e)
    assert all(len(es) == 2 for es in link.values()), "切り口が輪になっていない"
    first = edges[0].verts[0]
    out, last, v = [first], edges[0], edges[0].other_vert(first)
    while v is not first:
        out.append(v)
        last = next(e for e in link[v] if e is not last)
        v = last.other_vert(v)
    return out


def _fill(bm, loop, co, no, step=.006):
    """輪の内側を、ほぼ等間隔の点を足した三角形で埋める。(面, 足した頂点) を返す。"""
    u = Vector((0, 1, 0))
    w = no.cross(u).normalized()
    flat = [Vector(((v.co - co).dot(u), (v.co - co).dot(w))) for v in loop]
    q = np.array(flat)
    lo, hi = q.min(0), q.max(0)
    near = [Vector((a, b)) for b in np.arange(lo[1], hi[1], step) for a in np.arange(lo[0], hi[0], step)
            if np.sqrt(((q - (a, b)) ** 2).sum(1).min()) > step * .6]
    pts, _, tris, src, _, _ = delaunay_2d_cdt(flat + near, [], [list(range(len(flat)))], 1, 1e-7)
    made, inner = [], []
    for k, at in enumerate(pts):
        rim = [i for i in src[k] if i < len(loop)]
        if rim:
            made.append(loop[rim[0]])
        else:
            v = bm.verts.new(co + u * at.x + w * at.y)
            made.append(v)
            inner.append(v)
    return [bm.faces.new([made[i] for i in t]) for t in tris], [v for v in inner if v.link_faces]


def split(o, p):
    """p: { line: ((x, z) 下, (x, z) 上), uv: (u, v) 白い布の場所 }。"""
    me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    side = bm.verts.layers.int.new(SIDE)
    cap = bm.faces.layers.int.new(CAP)
    uv = bm.loops.layers.uv.active
    top, low = p["line"][1][1], p["line"][0][1]
    for s in (1, -1):
        co, no = _plane(p, s)
        reach = [f for f in bm.faces if all(low - .02 < v.co.z < top + .02 and .09 < v.co.x * s < .22 for v in f.verts)]
        geom = list({x for f in reach for x in (*f.verts, *f.edges)}) + reach
        cut = bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-6, plane_co=co, plane_no=no)["geom_cut"]
        edges = {e for e in cut if isinstance(e, bmesh.types.BMEdge) and max(v.co.z for v in e.verts) < top}
        # 膜を通る 1 本（上まで届いているもの）だけを使う
        chain, best = [], []
        while edges:
            stack, chain = [edges.pop()], []
            while stack:
                e = stack.pop()
                chain.append(e)
                for v in e.verts:
                    for q in v.link_edges:
                        if q in edges:
                            edges.discard(q)
                            stack.append(q)
            if max(v.co.z for e in chain for v in e.verts) > top - .015 and len(chain) > len(best):
                best = chain
        spots = [v.co.copy() for v in _path(best)]
        ends = (spots[0], spots[-1])
        print("わきの下", s, "切り口", len(best), "底", round(min(q.z for q in spots), 3), "端", [tuple(round(k, 3) for k in q) for q in ends])
        bmesh.ops.split_edges(bm, edges=best)
        bm.verts.ensure_lookup_table()
        rim = [e for e in bm.edges if len(e.link_faces) == 1 and all(abs((v.co - co).dot(no)) < 1e-5 for v in e.verts)]
        side_of = {e: _side(e.link_faces[0], co, no) for e in rim}
        # 上のふち: 前と後ろの端を、体の中でつなぐ（両方のふたで共有する）
        a = min((v for e in rim for v in e.verts), key=lambda v: (v.co - ends[0]).length)
        b = min((v for e in rim for v in e.verts), key=lambda v: (v.co - ends[1]).length)
        ridge = [a] + [bm.verts.new(a.co.lerp(b.co, k / 12)) for k in range(1, 12)] + [b]
        bar = [bm.edges.new((ridge[k], ridge[k + 1])) for k in range(12)]
        for which in (1, 2):
            mine = [e for e in rim if side_of[e] == which]
            loop = _ring(mine + bar)
            faces, inner = _fill(bm, loop, co, no)
            line = np.array([v.co[:] for v in loop])
            out = no if which == 2 else -no
            for v in inner:   # 中ほどを、相手の側へふくらませる
                d = np.sqrt(((line - np.array(v.co)) ** 2).sum(1).min())
                v.co += out * float(p.get("bulge", .010) * (1 - np.exp(-d / .012)))
                v[side] = which
            for f in faces:
                f[cap] = 1
                f.smooth = True
                f.normal_update()
                if f.normal.dot(out) < 0:
                    f.normal_flip()
                for l in f.loops:
                    l[uv].uv = (p["uv"][0] + l.vert.co.y * .5, p["uv"][1] + (l.vert.co.z - (top + low) / 2) * .5)
            print("  ふた", "袖" if which == 1 else "胴", len(faces))
        # 切り口より下の、膜だった所の側を記す（面をたどって広げる）
        for e in rim:
            which = side_of[e]
            for v in e.verts:
                if v not in (a, b):
                    v[side] = which
        for v in bm.verts:
            if v[side] == 0 and low < v.co.z < top and .09 < v.co.x * s < .30 and v not in ridge:
                v[side] = 1 if (v.co - co).dot(no) > 0 else 2
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()


def fix_normals(o):
    """法線を細かい面から写したあと、ふたの面だけ、自分の形の法線へ戻す。"""
    me = o.data
    n = np.empty(len(me.loops) * 3, np.float32)
    me.loops.foreach_get("normal", n) if hasattr(me.loops[0], "normal") else me.corner_normals.foreach_get("vector", n)
    n = n.reshape(-1, 3)
    mark = np.zeros(len(me.polygons), np.int32)
    me.attributes[CAP].data.foreach_get("value", mark)
    acc = np.zeros((len(me.vertices), 3))
    polys = [me.polygons[i] for i in np.nonzero(mark)[0]]
    for f in polys:
        for v in f.vertices:
            acc[v] += np.array(f.normal) * f.area
    # 胴と袖のふたが共有する上のふちは、互いに打ち消すので面の法線を使う
    for f in polys:
        for l, v in zip(f.loop_indices, f.vertices):
            k = acc[v] / max(np.linalg.norm(acc[v]), 1e-12)
            n[l] = k if k @ np.array(f.normal) > .3 else f.normal
    me.normals_split_custom_set(n.tolist())
