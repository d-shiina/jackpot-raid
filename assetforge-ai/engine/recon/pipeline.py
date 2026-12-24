"""四面図 1 枚 → GLB。個体専用の定義は受け取らない。

blender -b --factory-startup -P engine/recon/pipeline.py -- <sheet.png> <出力先> [res=360] [tris=40000] [tex=2048] [order=front,left,back,right] [parts=parts.json]

parts.json があれば、そこで点を打った部品を体と別の立体にし、spin の付いた部品は軸で回せる円筒にする。
"""
import hashlib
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
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

from recon import analyze, fusion, arrays, detail, evaluate, io, mesh, parts, quality, relief, render, score, texture, volume


def tri_count(o):
    return len(o.data.loops) - 2 * len(o.data.polygons)


def only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def components(n, q):
    """つながっているかたまり。(頂点ごとの番号, かたまりごとの頂点の数)"""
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
    return lab, cnt


def drop_debris(v, q, keep=.002):
    """つながっていない小さなかけらを捨てる。浮いている大きな部品は残す。"""
    n = len(v)
    lab, cnt = components(n, q)
    ok = cnt[lab] >= max(60, keep * n)
    idx = np.cumsum(ok) - 1
    return v[ok], idx[q[ok[q[:, 0]]]].astype(np.int32), int((cnt < max(60, keep * n)).sum())


CACHE = Path(__file__).resolve().parents[2] / "var/cache/recon"


def helper(module, sheet, extra, order):
    """学習モデルを使う処理を、別の Python（仮想環境）で始める。同じ絵・同じ指定・同じ処理なら前の結果を使う。"""
    here = Path(__file__).resolve().parent
    key = hashlib.sha256()
    for p in (sheet, *extra, here / "analyze.py", here / "arrays.py", here / (module.split(".")[-1] + ".py")):
        key.update(Path(p).read_bytes())
    key.update(order.encode())
    npz = CACHE / f"{module.split('.')[-1]}-{key.hexdigest()[:24]}.npz"
    if npz.exists():
        return None, npz
    py = os.environ.get("ASSETFORGE_PYTHON") or str(here.parents[1] / ".venv/bin/python")
    if not Path(py).exists():
        return "Python の仮想環境がない", npz
    CACHE.mkdir(parents=True, exist_ok=True)
    env = {"PATH": "/usr/bin:/bin", "PYTHONPATH": str(here.parent)}
    env.update({k: os.environ[k] for k in ("ASSETFORGE_DEPTH_MODEL", "ASSETFORGE_SEGMENT_MODEL") if k in os.environ})
    part = npz.with_name(f"{npz.stem}.{os.getpid()}.npz")
    return subprocess.Popen([py, "-m", module, *map(str, (sheet, *extra, part)), f"order={order}"], env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True), npz


def collect(job, limit=300):
    """別の Python の結果を待って読む。使えないときは理由を返す。"""
    run, npz = job
    if isinstance(run, str):
        return None, run
    if run:
        part = npz.with_name(f"{npz.stem}.{os.getpid()}.npz")
        try:
            _, err = run.communicate(timeout=limit)
        except subprocess.TimeoutExpired:
            run.kill(); run.communicate()
            return None, "時間切れ"
        if run.returncode:
            return None, (err.strip().splitlines() or ["失敗"])[-1][:200]
        part.replace(npz)
    d = np.load(npz)
    return {k: d[k] for k in d.files}, None


def choose(views, cand, net):
    """奥行きの候補を選ぶ。色の一致は粗い目安なので、僅差なら奥行きモデルを優先する。"""
    trial = {n: evaluate.agreement(views, d) for n, (d, _) in cand.items()}
    worth = lambda n: trial[n]["color"] + (net is not None and not n.startswith("net")) * .025
    return min((n for n in trial if not n.endswith("+keep")), key=worth), trial


def rivals(cand, used):
    """選んだ候補とは別の推定方式の奥行き。食い違う所の信頼度を下げるのに使う。"""
    return [cand[n][0] for n in ("net", "netfit") if n in cand and n != used and used.startswith("net")]


def solid(views, base, opt, seg, own=None, cut=None, others=()):
    """起伏 → 実寸の奥行き → 彫り → 体積 → 高密度メッシュ。own は彫ってよい画素、cut は体積に穴を空ける処理。"""
    own = own or views
    core = opt["core"] if opt["core"] >= 0 else .06 * (own is not views)
    band = opt["fuse"] if opt["fuse"] >= 0 else .15 * (own is not views)     # 部品を抜いた後の体はひとかたまりなので、大きな形をならす
    if band:
        base = relief.fuse(views, base, band)
    ax, step = volume.grids(views, opt["res"])
    sf, ss = volume.silhouettes(views, ax)
    depth = {}
    for k in views.color:
        d = relief.within(views, k, base[k]) if opt["within"] else base[k]
        h = detail.height(own, k, seg, opt["groove"], opt["form"], opt["bevel"]) * detail.facing(d, views.mask[k], analyze.RES)
        depth[k] = d + h * (-1 if relief.AXIS[k][1] else 1)
    f = fusion.fuse(sf, ss, views, depth, ax, opt["fusion"], others, core=volume.round_field(sf, ss, step, 2.) - core if core else None, ease=opt["ease"])
    if cut:
        f = cut(f, ax)
    v, q = mesh.surface_nets(f, [a[0] for a in ax], step)
    v, q, debris = drop_debris(v, q)
    e, deg = mesh.adjacency(len(v), q)
    return mesh.smooth(v, e, deg, opt["smooth"]), q, depth, dict(debris=debris)


def touch(v, tree, sink=.012, foot=False):
    """部品が親から離れていたら、いちばん近い所へ寄せて付ける。(頂点, 動かした量) を返す。foot なら下の縁だけで測る。"""
    at = v[v[:, 2] < v[:, 2].min() + 1e-4].mean(0, keepdims=True) if foot else v[::max(1, len(v) // 1500)]
    best = None
    for p in at:
        p = Vector(p.tolist())
        q, n, _, d = tree.find_nearest(p)
        out = (p - q).dot(n) > 0
        if not out and not foot:
            return v, np.zeros(3, np.float32)
        if best is None or d < best[0]:
            best = d, q - p, n
    move = np.array(best[1] - best[2] * sink, np.float32)
    return v + move, move


def root_of(v, body):
    """部品の付け根。体に埋まっている頂点の中心、なければ体にいちばん近い頂点。"""
    near, dist = [], []
    for p in v[::max(1, len(v) // 1500)]:
        at, n, _, d = body.find_nearest(Vector(p.tolist()))
        dist.append(d if (Vector(p.tolist()) - at).dot(n) > 0 else -d); near.append(p)
    near, dist = np.array(near), np.array(dist)
    return near[dist <= max(0., np.percentile(dist, 4))].mean(0)


def reduced(name, v, q, tris):
    lo = render.add_mesh(name, v, q)
    only(lo)
    n = tri_count(lo)
    if n > tris:
        m = lo.modifiers.new("d", "DECIMATE"); m.ratio = tris / n; m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier="d")
    return lo


def joined(obs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    obs[0].name = name
    return obs[0]


def budget(areas, tris, body=.62):
    """面の数を、体と部品に分ける。部品は表面積の平方根に応じて配る。"""
    if len(areas) == 1:
        return [tris]
    r = np.sqrt(np.array(areas[1:]))
    return [int(tris * body)] + [int(max(240, x)) for x in tris * (1 - body) * r / r.sum()]


def area(v, q):
    d1, d2 = v[q[:, 2]] - v[q[:, 0]], v[q[:, 3]] - v[q[:, 1]]
    return float(np.linalg.norm(np.cross(d1, d2), axis=1).sum() / 2)


def game_mesh(solids, tris):
    """solids: [(名前, 頂点, 四角形)]。先頭が体。1 枚の UV を共有する 1 つのメッシュにまとめ、材質の番号で部品を見分ける。"""
    his, los = [], []
    for i, ((name, v, q), n) in enumerate(zip(solids, budget([area(v, q) for _, v, q in solids], tris))):
        his.append(render.add_mesh("high_" + name, v, q))
        lo = reduced("low_" + name, v, q, n)
        lo.data.materials.append(bpy.data.materials.new(f"part{i:03d}"))
        los.append(lo)
    hi, lo = joined(his, "high"), joined(los, "Model")
    only(lo)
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
    keep = list(lo.data.materials)
    for i in range(len(keep)):
        lo.data.materials[i] = m
    only(lo); hi.select_set(True); bpy.context.view_layer.objects.active = lo
    sc.cycles.samples = 1 if kind == "NORMAL" else 24
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = .02
    sc.render.bake.max_ray_distance = .05
    sc.render.bake.margin = max(4, px // 256)
    bpy.ops.object.bake(type=kind)
    for i, k in enumerate(keep):
        lo.data.materials[i] = k
    a = np.empty(px * px * 4, np.float32); im.pixels.foreach_get(a)
    return a.reshape(px, px, 4)[..., :3]


def paint(lo, views, depth, seg, kinds, table, px, looks=()):
    """views は体が見えている画素。looks は部品ごとの、位置と向きから色を返す関数（材質の番号 1 から）。"""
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
    slot = np.empty(len(me.polygons), np.int32); me.polygons.foreach_get("material_index", slot)
    face = np.empty(nt, np.int32); me.loop_triangles.foreach_get("polygon_index", face)
    slot = slot[face]
    body = np.zeros(len(v), bool); body[vi[slot == 0]] = True
    maps = {}
    for k in views.color:
        prop = arrays.blur(table[seg[k]], .8)
        maps[k] = np.concatenate([flat[k], prop], 2)
    # どの図からも見えない点は、見える点の色を面に沿って広げて埋める
    w, seen = texture.weights(views, depth, v, n)
    col = texture.sample(views, maps, w, v)
    e = np.empty(len(me.edges) * 2, np.int32); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2)
    seen = np.where(body, seen, 0)
    fill = texture.grow(col, seen, e)
    fill[:, 4:] *= np.clip(seen[:, None] * 2, 0, 1)
    attrs = np.concatenate([v[vi], n[vi], fill[vi], np.repeat(slot[:, None, None], 3, 1).astype(np.float32)], 2)
    a, hit = texture.raster(uv, li, attrs, px)
    p = a[hit]
    nn = p[:, 3:6] / np.maximum(np.linalg.norm(p[:, 3:6], axis=1, keepdims=True), 1e-9)
    w, seen = texture.weights(views, depth, p[:, :3], nn)
    c = texture.sample(views, maps, w, p[:, :3]) + (1 - seen[:, None]) * p[:, 6:12]
    which = np.rint(p[:, 12]).astype(int)
    for i, look in enumerate(looks, 1):
        t = which == i
        if t.any():
            c[t] = look(p[t, :3], nn[t])
    out = np.zeros((px, px, 6), np.float32); out[hit] = c
    out = texture.spread_fill(out, hit, 8)
    return out, dict(materials=kinds, seen=round(float(seen[which == 0].mean()), 3), uv_fill=round(float(hit.mean()), 3))


def build_material(out, base, orm, normal, glow, label="Model", pre=""):
    m = bpy.data.materials.new(label); m.use_nodes = True
    nt = m.node_tree; bs = nt.nodes["Principled BSDF"]

    def tex(name, a, srgb):
        name = pre + name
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
    g = bpy.data.node_groups.get("glTF Material Output")
    if not g:
        g = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        g.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gn = nt.nodes.new("ShaderNodeGroup"); gn.node_tree = g; nt.links.new(s.outputs[0], gn.inputs[0])
    return m


def assemble(lo, solids, made, material, contact):
    """まとめて塗ったメッシュを部品ごとのオブジェクトに戻し、親子と回転の中心を付ける。"""
    names = [n for n, _, _ in solids]
    me = lo.data
    if len(names) > 1:
        only(lo)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.separate(type="MATERIAL")
        bpy.ops.object.mode_set(mode="OBJECT")
    obs = {}
    for o in list(bpy.context.selected_objects) if len(names) > 1 else [lo]:
        i = int(o.data.materials[o.data.polygons[0].material_index].name[4:7])
        o.name = o.data.name = names[i]
        o.data.materials.clear(); o.data.materials.append(material)
        for f in o.data.polygons:
            f.material_index = 0
        obs[names[i]] = o
    for p in made:
        o = obs[p.name]
        c = Vector(contact[p.name].tolist())
        o.data.transform(Matrix.Translation(-c)); o.location = c
    return obs


def spin_material(out, p, c, h, R):
    """回る部品の、絵柄 1 つ分の画像。縦にくり返すので、ゲーム側で絵柄を差し替えられる。"""
    fine = h - arrays.blur(h, 6)
    gv, gu = np.gradient(fine)
    n = np.stack([-gu * c.shape[0] / (2 * np.pi * R / p.stops), -gv * c.shape[0] / (2 * np.pi * R / p.stops), np.ones_like(h)], 2)
    n = n / np.linalg.norm(n, axis=2, keepdims=True) * .5 + .5
    orm = np.stack([np.clip(1 + arrays.blur(fine, 1.5) * 30, .45, 1), c[..., 3], c[..., 4]], 2)
    glow = c[..., :3] * np.clip(c[..., 5:6], 0, 1) if c[..., 5].max() > .05 else None
    return build_material(out, np.clip(c[..., :3], 0, 1), np.clip(orm, 0, 1), n, glow, p.name, p.name + "_")


def card_material(out, p, im):
    """絵で切り抜く板の材質（両面、抜き）。"""
    im = im.copy(); im[..., 3] = im[..., 3] > .5
    io.save(out / f"{p.name}_base.png", im[::-1])
    m = bpy.data.materials.new(p.name); m.use_nodes = True; m.use_backface_culling = False
    nt = m.node_tree; bs = nt.nodes["Principled BSDF"]; bs.inputs["Roughness"].default_value = .9
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(str(out / f"{p.name}_base.png"))
    r = nt.nodes.new("ShaderNodeMath"); r.operation = "ROUND"
    nt.links.new(t.outputs[0], bs.inputs["Base Color"]); nt.links.new(t.outputs[1], r.inputs[0]); nt.links.new(r.outputs[0], bs.inputs["Alpha"])
    return m


def spin_action(obs, frames=48):
    """回る部品すべてに、同じ名前の動き（spin）を付ける。つなぎ目なしで回り続ける。"""
    sc = bpy.context.scene
    sc.render.fps = 24; sc.frame_start, sc.frame_end = 0, frames
    for i, (o, p) in enumerate(obs):
        k = "xyz".index(p.spin)
        ad = o.animation_data_create()
        act = bpy.data.actions.new("spin_" + p.name); ad.action = act
        for f in range(0, frames + 1, 2):
            o.rotation_euler = (0, 0, 0)
            o.rotation_euler[k] = 2 * np.pi * (2 + i) * f / frames
            o.keyframe_insert("rotation_euler", frame=f)
        t = ad.nla_tracks.new(); t.name = "spin"; t.strips.new("spin", 0, act); ad.action = None
        o.rotation_euler = (0, 0, 0)


DEFAULT = dict(res=360, tris=40000, tex=2048, groove=.016, form=.006, bevel=.008, smooth=6, order="", colors=9, relief="auto", net=1, preview=1, parts="", core=-1., fuse=-1., ease=.003, within=1, fusion="veto")


def run(sheet, out, **over):
    opt = {**DEFAULT, **over}
    out = Path(out); out.mkdir(parents=True, exist_ok=True)
    clock, t0 = {}, time.time()

    def lap(name):
        nonlocal t0
        clock[name] = round(time.time() - t0, 2); t0 = time.time()
        print("段階", name, clock[name], flush=True)

    views = analyze.analyze(io.load(sheet), [s for s in opt["order"].split(",") if s] or None)
    spec = json.loads(Path(opt["parts"]).read_text()) if opt["parts"] else None
    jobs = {}
    if opt["net"]:
        jobs["net"] = helper("recon.depthnet", sheet, (), opt["order"])
    if spec:
        ask = {p["name"]: p["points"] for p in spec["parts"]}
        ask.update({n: spec[n] for n in ("opening", "ignore") if spec.get(n)})
        (out / "points.json").write_text(json.dumps(ask))
        jobs["seg"] = helper("recon.segment", sheet, (out / "points.json",), opt["order"])
    seg, centers = detail.clusters(views, opt["colors"])
    kinds = texture.classify(views, seg, centers)
    table = np.array([[k["rough"], k["metal"], k["glow"]] for k in kinds], np.float32)
    lap("解析")
    net, why = collect(jobs["net"]) if "net" in jobs else (None, "使わない設定")
    whole, own, opening, plist, lost = views, views, {}, [], []
    if spec:
        got, bad = collect(jobs["seg"])
        if got is None:
            raise RuntimeError("部品を見分けられません: " + bad)
        lost = json.loads(str(got.pop("lost")))
        plist, whole, own, opening = parts.split(views, {tuple(k.split("|")): m for k, m in got.items()}, spec)
    lap("学習モデル")
    cand = relief.candidates(views, net, opt["relief"].endswith("+keep"))
    used, trial = choose(views, cand, net)
    if opt["relief"] in cand:
        used = opt["relief"]
    rel, calib = cand[used]
    moved = []
    if plist:
        rel, moved = parts.anchor(views, plist, rel)
        whole = parts.widen(views, whole, own, rel)
    lap("起伏")
    turning, cards = [p for p in plist if p.spin], [p for p in plist if p.form == "card"]
    fixed = [p for p in plist if not p.spin and p.form != "card"]
    drums, cuts = parts.rotors(views, seg, table, turning, rel, opt)
    below = parts.under(whole, own, rel) if plist else rel
    v, q, depth, rep = solid(whole, below, opt, seg, own, (lambda f, ax: parts.cavity(f, ax, views, cuts, opening)) if cuts else None)
    solids, looks, contact, slips = [("Body", v, q)], [], {}, {}
    trees = {"": BVHTree.FromPolygons(v.tolist(), q.tolist())}
    # 絵を貼るときの「見える・見えない」は、できあがった形そのもので判定する
    seen = {"": score.visible(views, trees[""], depth)}
    depth = seen[""]

    def face(name, k):
        if name not in seen:
            seen[name] = score.visible(views, trees[name], rel)
        return seen[name][k]

    for p in sorted(fixed, key=lambda p: bool(p.parent)):
        mum = trees.get(p.parent) or trees[""]
        pv, pq, look = parts.solid(views, seg, table, p, rel, lambda k: face(p.parent if p.parent in trees else "", k), opening, opt)
        pv, slip = touch(pv, mum)
        slips[p.name] = [round(float(x), 3) for x in slip]
        trees[p.name] = BVHTree.FromPolygons(pv.tolist(), pq.tolist())
        solids.append((p.name, pv, pq)); looks.append(lambda a, n, f=look, d=slip: f(a - d, n))
        contact[p.name] = root_of(pv, mum)
    lap("立体と彫り")
    render.reset()
    render.studio(64)
    wheels = sum(2 * len(d[2]) for d in drums)      # 回る部品の分は、全体の面数から先に引く
    hi, lo = game_mesh(solids, max(opt["tris"] - wheels, opt["tris"] // 2))
    spun = []
    for p, dv, dq, uv, c, h, R in drums:
        o = render.add_mesh(p.name, dv, dq, spin_material(out, p, c, h, R))
        o.data.uv_layers.new(name="UVMap").data.foreach_set("uv", uv.reshape(-1))
        o.location = Vector(p.pivot.tolist())
        spun.append((o, p))
    flat = []
    for p in cards:
        cv, cq, uv, im = parts.card(views, p, below)
        cv, _ = touch(cv, trees[""], foot=True)
        c = np.array([cv[:, 0].mean(), cv[:, 1].mean(), cv[:, 2].min()], np.float32)
        o = render.add_mesh(p.name, cv - c, cq, card_material(out, p, im))
        o.data.uv_layers.new(name="UVMap").data.foreach_set("uv", uv.reshape(-1))
        o.location = Vector(c.tolist()); o.hide_render = True       # 陰を焼くあいだは隠す
        flat.append((o, p))
    lap("軽量化と展開")
    px = opt["tex"]
    normal, ao = bake(hi, lo, px, "NORMAL"), bake(hi, lo, px, "AO")
    lap("法線と陰")
    col, tex = paint(lo, own, depth, seg, kinds, table, px, looks)
    orm = np.stack([.35 + .65 * np.clip(ao[..., 0], 0, 1), col[..., 3], col[..., 4]], 2)
    glow = col[..., :3] * np.clip(col[..., 5:6], 0, 1) if col[..., 5].max() > .05 else None
    material = build_material(out, np.clip(col[..., :3], 0, 1), np.clip(orm, 0, 1), np.clip(normal, 0, 1), glow)
    bpy.data.objects.remove(hi)
    obs = assemble(lo, solids, fixed, material, contact)
    for o, _ in flat:
        o.hide_render = False
    obs.update({p.name: o for o, p in spun + flat})
    top = obs["Body"]
    bpy.context.view_layer.update()
    for p in plist:
        mum = obs.get(p.parent, top)
        o = obs[p.name]; w = o.matrix_world.copy()
        o.parent = mum; o.matrix_parent_inverse = Matrix.Identity(4); o.location = w.translation - mum.matrix_world.translation
        bpy.context.view_layer.update()
    if spun:
        spin_action(spun)
    lap("材質")
    rep["quality"] = dict(quality.measure(obs["Body"], own, depth), parts={p.name: quality.health(obs[p.name]) for p in fixed})
    lap("検査")
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs.values():
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(out / "asset.glb"), export_format="GLB", use_selection=True, export_animations=bool(spun), export_animation_mode="NLA_TRACKS")
    lap("書き出し")
    if opt["preview"]:
        c, sc = (0, 0, views.size[2] / 2), 2.15
        turn = ((0, 0), (35, 12), (90, 0), (180, 0))
        for kind in ("color", "clay"):
            render.studio(640, 16, kind == "clay")
            ps = []
            for i, (a, b) in enumerate(turn):
                ps.append(out / f"{kind}{i}.png"); render.shot(ps[-1], a, b, c, sc)
            render.tile(ps, out / f"{kind}.png")
        lap("確認の描画")
    rep.update(relief_trials=trial, net=why or "使用", calibration=calib, engine="recon/1", options=opt, relief=used, views=views.report, size=[round(s, 3) for s in views.size], high_vertices=len(v),
               triangles=sum(tri_count(o) for o in obs.values()), parts={n: dict(triangles=tri_count(o), parent=o.parent.name if o.parent else "", pivot=[round(x, 3) for x in o.matrix_world.translation]) for n, o in obs.items()}, points_lost=lost, moved_to_touch={k: s for k, s in slips.items() if any(s)}, anchored=moved, glb_bytes=(out / "asset.glb").stat().st_size, texture=tex, seconds=clock,
               total_seconds=round(sum(clock.values()), 1), peak_memory_mb=round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / (1048576 if sys.platform == "darwin" else 1024)))
    (out / "report.json").write_text(json.dumps(rep, ensure_ascii=False, indent=1))
    if abs(views.report.get("facing_vote", 1)) < .05 and not opt["order"]:
        print("注意 左右の図の向きに確信がない。横が崩れていたら order= で並びを指定する（いまの判断:", ",".join(views.report["order"]) + "）", flush=True)
    print("完了", out, rep["total_seconds"], "秒", rep["triangles"], "面", rep["peak_memory_mb"], "MB", flush=True)
    return rep


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    kw = {}
    for s in a[2:]:
        k, x = s.split("=", 1)
        kw[k] = type(DEFAULT[k])(x)
    run(a[0], a[1], **kw)
