"""細かい三角形の面を、形・模様の継ぎ目・法線を保ったまま軽くする（Blender の Decimate を使う）。"""
import bpy
import numpy as np
from scipy.spatial import cKDTree


def reduce(P, F, UV, N, target, keep=None):
    """P, F: つながった点と面。UV: 面の角ごと (f,3,2)。N: 点の法線。keep: 点ごとの、残したい強さ 0〜1。
    返り値は 点・法線・UV・面。模様の継ぎ目では点が分かれる"""
    used, inv = np.unique(F, return_inverse=True)
    P, N, F = P[used], N[used], inv.reshape(-1, 3)
    keep = None if keep is None else keep[used]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new('m')
    me.vertices.add(len(P))
    me.vertices.foreach_set('co', P.astype(np.float32).ravel())
    me.loops.add(F.size)
    me.loops.foreach_set('vertex_index', F.ravel().astype(np.int32))
    me.polygons.add(len(F))
    me.polygons.foreach_set('loop_start', np.arange(0, F.size, 3, dtype=np.int32))
    me.uv_layers.new(name='uv').data.foreach_set('uv', UV.astype(np.float32).ravel())
    me.update(calc_edges=True)
    # 模様の継ぎ目: 同じ辺で、両側の面の UV が違う所
    a = np.repeat(np.arange(len(F)), 3)
    i = np.tile([0, 1, 2], len(F))
    j = (i + 1) % 3
    va, vb, ua, ub = F[a, i], F[a, j], UV[a, i], UV[a, j]
    flip = va > vb
    lo, hi = np.where(flip, vb, va), np.where(flip, va, vb)
    u = np.where(flip[:, None], np.c_[ub, ua], np.c_[ua, ub])
    key = lo.astype(np.int64) * len(P) + hi
    o = np.argsort(key, kind='stable')
    same = key[o][1:] == key[o][:-1]
    cut = same & (abs(u[o][1:] - u[o][:-1]).max(1) > 1e-5)
    seams = np.unique(key[o][1:][cut])
    ev = np.empty(len(me.edges) * 2, np.int32)
    me.edges.foreach_get('vertices', ev)
    ev = np.sort(ev.reshape(-1, 2), 1)
    me.edges.foreach_set('use_seam', np.isin(ev[:, 0].astype(np.int64) * len(P) + ev[:, 1], seams))
    ob = bpy.data.objects.new('m', me)
    bpy.context.collection.objects.link(ob)
    d = ob.modifiers.new('d', 'DECIMATE')
    d.ratio = min(1., target / len(F))
    if keep is not None:
        g = ob.vertex_groups.new(name='keep')
        for lvl in np.unique(np.round(keep, 1)):
            g.add(np.nonzero(np.round(keep, 1) == lvl)[0].tolist(), float(1 - lvl), 'REPLACE')
        d.vertex_group, d.vertex_group_factor = 'keep', 1.
    m = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    m.calc_loop_triangles()
    V = np.empty(len(m.vertices) * 3, np.float32); m.vertices.foreach_get('co', V)
    L = np.empty(len(m.loops), np.int32); m.loops.foreach_get('vertex_index', L)
    T = np.empty(len(m.loop_triangles) * 3, np.int32); m.loop_triangles.foreach_get('loops', T)
    U = np.empty(len(m.loops) * 2, np.float32); m.uv_layers[0].data.foreach_get('uv', U)
    V, U = V.reshape(-1, 3), U.reshape(-1, 2)
    tri = L[T].reshape(-1, 3)
    f = np.cross(V[tri[:, 1]] - V[tri[:, 0]], V[tri[:, 2]] - V[tri[:, 0]])
    n = np.stack([np.bincount(tri.ravel(), np.repeat(f[:, k], 3), len(V)) for k in range(3)], 1)
    n /= np.maximum(np.linalg.norm(n, axis=1), 1e-15)[:, None]
    # 法線は、もとの面の近くて同じ側を向いた点から写す
    dist, k = cKDTree(P).query(V, 12, workers=-1)
    s = (N[k] * n[:, None]).sum(2)
    pick = np.argmax(np.where(s > .5, 10., 0) + s * .2 - dist / .002, 1)
    best = N[k[np.arange(len(V)), pick]]
    n = np.where((best * n).sum(1)[:, None] > .2, best, n)
    q = np.round(np.c_[V[L], U[:, :]], 6)
    _, first, inv = np.unique(q, axis=0, return_index=True, return_inverse=True)
    out = inv.ravel()[T].reshape(-1, 3)
    out = out[(np.diff(np.sort(out, 1), axis=1) > 0).all(1)]
    return V[L[first]].astype(float), n[L[first]], U[first], out
