"""1 件の生成。 blender -b --factory-startup --python run_job.py -- job.json

進み具合は「AF|{json}」の行で標準出力へ流す。書き込みは job.json と同じフォルダの中だけ。
"""
import json
import os
import sys
import time
import traceback

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import bpy  # noqa: E402

from afengine import ENGINE_VERSION, animate, assemble, bake, components, core, materials, measure, render  # noqa: E402,F401

T0 = time.time()


def emit(kind, **kw):
    print("AF|" + json.dumps(dict(kind=kind, t=round(time.time() - T0, 1), **kw), ensure_ascii=False), flush=True)


def stage(name, progress):
    emit("stage", stage=name, progress=progress)


def log(msg):
    emit("log", message=msg)


def generate(job, out):
    spec, quality = job["spec"], job.get("quality", "draft")
    tex = os.path.join(out, "textures")
    views_dir = os.path.join(out, "renders")
    os.makedirs(tex, exist_ok=True)
    os.makedirs(views_dir, exist_ok=True)

    stage("形状を生成", .03)
    core.reset_scene()
    ctx = core.Ctx(spec)
    ctx.build()
    log(f"部品 {len(ctx.objects)} 個、ノード {len(ctx.nodes)} 個")
    stage("材質を作成", .08)
    _, bake_info = assemble.make_materials(ctx, tex, dict(draft=2048, standard=4096, final=8192)[quality])
    hashes = measure.part_hashes(ctx)
    blend = os.path.join(out, "asset.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True, relative_remap=True)
    log("編集用の .blend を保存（修飾と Geometry Nodes はそのまま）")

    stage("テクスチャを焼き込み", .14)
    device = render.setup_cycles(16, job.get("force_cpu", False))
    log(f"計算に使う装置: {device}")
    if bpy.context.scene.world is None:
        bpy.context.scene.world = bpy.data.worlds.new("bake")
    nodes, source = bake.game_meshes(ctx)
    source.hide_render = True
    bpy.context.view_layer.layer_collection.children[source.name].exclude = True
    missing = {n for n in ctx.nodes if n not in nodes}
    if missing - {"Core", "Shell"}:
        raise ValueError(f"空のノードがあります: {sorted(missing)}")
    atlas = bake.bake_all(ctx, nodes, bake_info, quality, tex, log)
    topo = measure.topology(nodes)

    stage("ゲーム用に組み立て", .55)
    root = bake.set_pivots(ctx, nodes)
    root.name = "AF_" + "".join(w.capitalize() for w in spec["id"].split("_"))
    root["af_interface"] = spec.get("interface", "")
    anims = animate.apply(ctx, nodes)
    _collision(nodes, root)
    glb = os.path.join(out, "asset.glb")
    stage("GLB を書き出し", .60)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in [root, *root.children_recursive]:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_animations=True, export_animation_mode="ACTIONS",
                              export_extras=True, export_yup=True, export_apply=False, export_tangents=True, export_image_format="AUTO",
                              export_optimize_animation_size=False)
    node_info = {n: dict(kind=i["kind"], atlas=i["atlas"], parent=i["parent"], pivot=[round(v, 4) for v in i["pivot"]]) for n, i in ctx.nodes.items() if n in nodes}

    stage("書き出した GLB を読み直して検査", .66)
    core.reset_scene()
    bpy.ops.import_scene.gltf(filepath=glb)
    imported = measure.reimported(list(node_info))
    # 読み直したものを、そのまま撮る（見えているのは納品物そのもの）
    for ob in bpy.context.scene.objects:
        if "colonly" in ob.name:
            ob.hide_render = True
        if ob.animation_data:
            ob.animation_data_clear()
    for ob in bpy.context.scene.objects:
        if ob.name in node_info and ob.type == "MESH":
            ob.rotation_mode = "XYZ"
            ob.rotation_euler = (0, 0, 0)
    report = dict(engine=ENGINE_VERSION, blender=bpy.app.version_string, device=device, spec_id=spec["id"], quality=quality,
                  parts=hashes, nodes=node_info, topology=topo, atlas={k: {a: b for a, b in v.items() if a != "files"} for k, v in atlas.items()},
                  exported_animations=anims, reimport=imported, components={k: [p["component"], core.REGISTRY[p["component"]]["version"]] for k, p in spec["parts"].items()},
                  glb_bytes=os.path.getsize(glb), blend_bytes=os.path.getsize(blend))
    _write(out, report)

    shots = job.get("views") or ["hero:studio", "front:studio", "side:studio", "back:studio", "play:game", "hero:rush"]
    size = dict(draft=(720, 960), standard=(1080, 1440), final=(1500, 2000))[quality]
    render.setup_cycles(dict(draft=32, standard=72, final=160)[quality], job.get("force_cpu", False))
    shots.sort(key=lambda s: s.split(":")[1])
    done, mode_now = [], None
    for i, shot in enumerate(shots):
        view, mode = shot.split(":")
        stage(f"撮影 {view}（{mode}）", round(.70 + .29 * i / len(shots), 3))
        if mode != mode_now:
            render.studio(mode)
            render.glow_scale({"studio": .4, "game": 1.6, "rush": 4.5}[mode], {"studio": 1.0, "game": 1.6, "rush": 2.2}[mode])
            mode_now = mode
        path = os.path.join(views_dir, f"{view}_{mode}.png")
        render.shoot(path, view, size if view != "play" else (size[1], size[0]), 2.62, .95)
        done.append(dict(view=view, mode=mode, file=f"renders/{view}_{mode}.png"))
        emit("render", file=f"renders/{view}_{mode}.png")
    report["renders"] = done
    report["seconds"] = round(time.time() - T0, 1)
    _write(out, report)
    stage("完了", 1.0)


def _collision(nodes, root):
    """Godot が当たり判定として読む名前（-colonly）の箱。"""
    from mathutils import Vector
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for n in ("Shell", "Core"):
        if n in nodes:
            for c in nodes[n].bound_box:
                w = Vector(c) + nodes[n].location
                lo, hi = Vector(map(min, lo, w)), Vector(map(max, hi, w))
    x = [(a, b, c) for a in (lo.x, hi.x) for b in (lo.y, hi.y) for c in (lo.z, hi.z)]
    me = bpy.data.meshes.new("Collision_Body-colonly")
    me.from_pydata(x, [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
    ob = bpy.data.objects.new("Collision_Body-colonly", me)
    ob.parent = root
    bpy.context.scene.collection.objects.link(ob)


def _write(out, report):
    with open(os.path.join(out, "report.json"), "w") as f:
        json.dump(report, f, ensure_ascii=False, indent=1)


def catalog(out):
    with open(os.path.join(out, "catalog.json"), "w") as f:
        json.dump(dict(engine=ENGINE_VERSION, blender=bpy.app.version_string, device=render.devices(), components=core.catalog(), materials=materials.catalog()), f, ensure_ascii=False, indent=1)


def validate(out):
    """登録されたコンポーネントを初期値・最小・最大で作り、壊れないかを確かめる。"""
    results = {}
    for cid, entry in core.REGISTRY.items():
        rows = []
        for label in ("default", "min", "max"):
            params = {n: p[{"default": 0, "min": 1, "max": 2}[label]] for n, p in entry["params"].items()}
            core.reset_scene()
            ctx = core.Ctx(dict(id="t", seed=1, parts=dict(x=dict(component=cid, params=params))))
            try:
                ctx.build()
                assemble.make_materials(ctx, out, 1024)
                dg = bpy.context.evaluated_depsgraph_get()
                tris = bad = 0
                for ob in ctx.objects:
                    me = ob.evaluated_get(dg).to_mesh()
                    me.calc_loop_triangles()
                    tris += len(me.loop_triangles)
                    bad += len(me.polygons) == 0
                rows.append(dict(case=label, ok=tris > 0 and not bad, triangles=tris))
            except Exception as e:  # noqa: BLE001
                rows.append(dict(case=label, ok=False, error=str(e)))
            if not entry["params"]:
                break
        results[cid] = dict(version=entry["version"], ok=all(r["ok"] for r in rows), cases=rows)
        emit("log", message=f"{cid}: {'合格' if results[cid]['ok'] else '不合格'}")
    with open(os.path.join(out, "validation.json"), "w") as f:
        json.dump(dict(engine=ENGINE_VERSION, blender=bpy.app.version_string, results=results), f, ensure_ascii=False, indent=1)
    return all(r["ok"] for r in results.values())


if __name__ == "__main__":
    job_path = sys.argv[sys.argv.index("--") + 1]
    out_dir = os.path.dirname(os.path.abspath(job_path))
    try:
        with open(job_path) as fh:
            request = json.load(fh)
        action = request.get("action", "generate")
        if action == "generate":
            generate(request, out_dir)
        elif action == "catalog":
            catalog(out_dir)
        elif action == "validate":
            if not validate(out_dir):
                raise SystemExit(4)
        else:
            raise ValueError(f"未知の処理: {action}")
    except Exception as exc:  # noqa: BLE001
        emit("error", message=str(exc), trace=traceback.format_exc())
        sys.exit(3)
