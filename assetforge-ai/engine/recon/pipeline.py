"""四面図 1 枚 → GLB。個体専用の定義は受け取らない。

blender -b --factory-startup -P engine/recon/pipeline.py -- <sheet.png> <出力先> [res=360] [tris=40000] [tex=2048] [order=front,left,back,right]
"""
import json
import os
import resource
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import bpy
import numpy as np

from recon import analyze, arrays, detail, evaluate, io, mesh, quality, relief, render, texture, volume


def tri_count(o):
    return len(o.data.loops) - 2 * len(o.data.polygons)


def only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def drop_debris(v, q, keep=.002):
    """つながっていない小さなかけらを捨てる。浮いている大きな部品は残す。"""
    n = len(v)
    lab = np.arange(n)
    e, _ = mesh.adjacency(n, q)
    while True:
        m = np.minimum(lab[e[:, 0]], lab[e[:, 1]])
        new = lab.copy()
        np.minimum.at(new, e[:, 0], m); np.minimum.at(new, e[:, 1], m)
        new = new[new]
        if (new == lab).all():
            break
        lab = new
    _, lab, cnt = np.unique(lab, return_inverse=True, return_counts=True)
    ok = cnt[lab] >= max(60, keep * n)
    idx = np.cumsum(ok) - 1
    return v[ok], idx[q[ok[q[:, 0]]]].astype(np.int32), int((cnt < max(60, keep * n)).sum())


def net_relief(sheet, out, order):
    """奥行きモデルを別の Python（仮想環境）で動かす。使えないときは理由を返し、モデルなしで続ける。"""
    py = os.environ.get("ASSETFORGE_PYTHON") or str(Path(__file__).resolve().parents[2] / ".venv/bin/python")
    if not Path(py).exists():
        return None, "Python の仮想環境がない"
    env = {"PATH": "/usr/bin:/bin", "PYTHONPATH": str(Path(__file__).resolve().parents[1])}
    if "ASSETFORGE_DEPTH_MODEL" in os.environ:
        env["ASSETFORGE_DEPTH_MODEL"] = os.environ["ASSETFORGE_DEPTH_MODEL"]
    npz = Path(out) / "net.npz"
    try:
        r = subprocess.run([py, "-m", "recon.depthnet", str(sheet), str(npz), f"order={order}"], env=env, capture_output=True, text=True, timeout=300)
    except subprocess.TimeoutExpired:
        return None, "時間切れ"
    if r.returncode:
        return None, (r.stderr.strip().splitlines() or ["失敗"])[-1][:200]
    d = np.load(npz)
    return {k: d[k] for k in d.files}, None


def solid(views, base, opt, seg):
    """起伏 → 実寸の奥行き → 彫り → 体積 → 高密度メッシュ。"""
    ax, step = volume.grids(views, opt["res"])
    sf, ss = volume.silhouettes(views, ax)
    depth = {}
    for k in views.color:
        d = base[k]
        h = detail.height(views, k, seg, opt["groove"], opt["form"], opt["bevel"]) * detail.facing(d, views.mask[k], analyze.RES)
        depth[k] = d + h * (-1 if relief.AXIS[k][1] else 1)
    f = volume.carve(sf, ss, views, depth, ax)
    v, q = mesh.surface_nets(f, [a[0] for a in ax], step)
    v, q, debris = drop_debris(v, q)
    e, deg = mesh.adjacency(len(v), q)
    return mesh.smooth(v, e, deg, opt["smooth"]), q, depth, dict(debris=debris)


def game_mesh(v, q, tris):
    hi = render.add_mesh("high", v, q)
    lo = render.add_mesh("Model", v, q)
    only(lo)
    n = tri_count(lo)
    if n > tris:
        m = lo.modifiers.new("d", "DECIMATE"); m.ratio = tris / n; m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier="d")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.delete_loose()
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=.002, area_weight=.3)
    bpy.ops.object.mode_set(mode="OBJECT")
    lo.data.shade_smooth()
    return hi, lo


def bake(hi, lo, px, kind):
    """高密度の形から、法線と隙間の陰を焼く。"""
    sc = bpy.context.scene
    im = bpy.data.images.new(kind, px, px, float_buffer=True)
    im.colorspace_settings.name = "Non-Color"
    m = bpy.data.materials.new("bake"); m.use_nodes = True
    t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = im; m.node_tree.nodes.active = t
    lo.data.materials.clear(); lo.data.materials.append(m)
    only(lo); hi.select_set(True); bpy.context.view_layer.objects.active = lo
    sc.cycles.samples = 1 if kind == "NORMAL" else 24
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = .02
    sc.render.bake.max_ray_distance = .05
    sc.render.bake.margin = max(4, px // 256)
    bpy.ops.object.bake(type=kind)
    a = np.empty(px * px * 4, np.float32); im.pixels.foreach_get(a)
    return a.reshape(px, px, 4)[..., :3]


def paint(lo, views, depth, seg, centers, px):
    me = lo.data
    me.calc_loop_triangles()
    nt = len(me.loop_triangles)
    vi, li = np.empty(nt * 3, np.int32), np.empty(nt * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", vi); me.loop_triangles.foreach_get("loops", li)
    v = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", v); v = v.reshape(-1, 3)
    n = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("normal", n); n = n.reshape(-1, 3)
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    vi, li = vi.reshape(-1, 3), li.reshape(-1, 3)

    flat = texture.flatten_light(views, seg)
    kinds = texture.classify(views, seg, centers)
    table = np.array([[k["rough"], k["metal"], k["glow"]] for k in kinds], np.float32)
    maps = {}
    for k in views.color:
        prop = arrays.blur(table[seg[k]], .8)
        maps[k] = np.concatenate([flat[k], prop], 2)
    # どの図からも見えない点は、見える点の色を面に沿って広げて埋める
    w, seen = texture.weights(views, depth, v, n)
    col = texture.sample(views, maps, w, v)
    e = np.empty(len(me.edges) * 2, np.int32); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2)
    fill = texture.grow(col, seen, e)
    fill[:, 4:] *= np.clip(seen[:, None] * 2, 0, 1)
    attrs = np.concatenate([v[vi], n[vi], fill[vi]], 2)
    a, hit = texture.raster(uv, li, attrs, px)
    p = a[hit]
    nn = p[:, 3:6] / np.maximum(np.linalg.norm(p[:, 3:6], axis=1, keepdims=True), 1e-9)
    w, seen = texture.weights(views, depth, p[:, :3], nn)
    c = texture.sample(views, maps, w, p[:, :3]) + (1 - seen[:, None]) * p[:, 6:]
    out = np.zeros((px, px, 6), np.float32); out[hit] = c
    out = texture.spread_fill(out, hit, 8)
    return out, dict(materials=kinds, seen=round(float(seen.mean()), 3), uv_fill=round(float(hit.mean()), 3))


def build_material(lo, out, base, orm, normal, glow):
    m = bpy.data.materials.new("Model"); m.use_nodes = True
    nt = m.node_tree; bs = nt.nodes["Principled BSDF"]

    def tex(name, a, srgb):
        io.save(out / name, a[::-1])
        im = bpy.data.images.load(str(out / name)); im.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = im
        return t.outputs[0]

    nt.links.new(tex("base.png", base, True), bs.inputs["Base Color"])
    s = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(tex("orm.png", orm, False), s.inputs[0])
    nt.links.new(s.outputs[1], bs.inputs["Roughness"]); nt.links.new(s.outputs[2], bs.inputs["Metallic"])
    nm = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(tex("normal.png", normal, False), nm.inputs["Color"])
    nt.links.new(nm.outputs[0], bs.inputs["Normal"])
    if glow is not None:
        nt.links.new(tex("glow.png", glow, True), bs.inputs["Emission Color"]); bs.inputs["Emission Strength"].default_value = 1
    # 隙間の陰は glTF の決まった名前のグループで渡す
    g = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    g.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gn = nt.nodes.new("ShaderNodeGroup"); gn.node_tree = g; nt.links.new(s.outputs[0], gn.inputs[0])
    lo.data.materials.clear(); lo.data.materials.append(m)


DEFAULT = dict(res=360, tris=40000, tex=2048, groove=.016, form=.006, bevel=.008, smooth=6, order="", colors=9, relief="auto", net=1, preview=1)


def run(sheet, out, **over):
    opt = {**DEFAULT, **over}
    out = Path(out); out.mkdir(parents=True, exist_ok=True)
    clock, t0 = {}, time.time()

    def lap(name):
        nonlocal t0
        clock[name] = round(time.time() - t0, 2); t0 = time.time()
        print("段階", name, clock[name], flush=True)

    views = analyze.analyze(io.load(sheet), [s for s in opt["order"].split(",") if s] or None)
    seg, centers = detail.clusters(views, opt["colors"])
    lap("解析")
    net, why = net_relief(sheet, out, opt["order"]) if opt["net"] else (None, "使わない設定")
    lap("奥行きモデル")
    cand = relief.candidates(views, net)
    trial = {n: evaluate.agreement(views, d) for n, (d, _) in cand.items()}
    used = opt["relief"] if opt["relief"] in cand else min((n for n in trial if not n.endswith("+keep")), key=lambda n: trial[n]["color"] + (net is not None and not n.startswith("net")) * .025)  # 色の一致は粗い目安なので、僅差なら奥行きモデルを優先
    rel, calib = cand[used]
    lap("起伏")
    v, q, depth, rep = solid(views, rel, opt, seg)
    lap("立体と彫り")
    render.reset()
    render.studio(64)
    hi, lo = game_mesh(v, q, opt["tris"])
    lap("軽量化と展開")
    px = opt["tex"]
    normal, ao = bake(hi, lo, px, "NORMAL"), bake(hi, lo, px, "AO")
    lap("法線と陰")
    col, tex = paint(lo, views, depth, seg, centers, px)
    orm = np.stack([.35 + .65 * np.clip(ao[..., 0], 0, 1), col[..., 3], col[..., 4]], 2)
    glow = col[..., :3] * np.clip(col[..., 5:6], 0, 1) if col[..., 5].max() > .05 else None
    build_material(lo, out, np.clip(col[..., :3], 0, 1), np.clip(orm, 0, 1), np.clip(normal, 0, 1), glow)
    lap("材質")
    rep["quality"] = quality.measure(lo, views, depth)
    lap("検査")
    only(lo)
    bpy.ops.export_scene.gltf(filepath=str(out / "asset.glb"), export_format="GLB", use_selection=True, export_animations=False)
    lap("書き出し")
    if opt["preview"]:
        c, sc = (0, 0, views.size[2] / 2), 2.15
        hi.hide_render = True
        turn = ((0, 0), (35, 12), (90, 0), (180, 0))
        for kind in ("color", "clay"):
            render.studio(640, 16, kind == "clay")
            ps = []
            for i, (a, b) in enumerate(turn):
                ps.append(out / f"{kind}{i}.png"); render.shot(ps[-1], a, b, c, sc)
            render.tile(ps, out / f"{kind}.png")
        lap("確認の描画")
    rep.update(relief_trials=trial, net=why or "使用", calibration=calib, engine="recon/1", options=opt, relief=used, views=views.report, size=[round(s, 3) for s in views.size], high_vertices=len(v),
               triangles=tri_count(lo), glb_bytes=(out / "asset.glb").stat().st_size, texture=tex, seconds=clock,
               total_seconds=round(sum(clock.values()), 1), peak_memory_mb=round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1048576))
    (out / "report.json").write_text(json.dumps(rep, ensure_ascii=False, indent=1))
    print("完了", out, rep["total_seconds"], "秒", rep["triangles"], "面", rep["peak_memory_mb"], "MB", flush=True)
    return rep


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    kw = {}
    for s in a[2:]:
        k, x = s.split("=", 1)
        kw[k] = type(DEFAULT[k])(x)
    run(a[0], a[1], **kw)
