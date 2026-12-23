"""開発用：焼き込み前の形と材質を素早く見る。 blender -b --python preview.py -- spec.json out_dir view[,view]"""
import json, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from afengine import assemble, components, core, render  # noqa
spec_path, out, views = sys.argv[sys.argv.index("--") + 1:][:3]
t = time.time()
core.reset_scene()
ctx = core.Ctx(json.load(open(spec_path)))
ctx.build()
assemble.make_materials(ctx, out, 2048)
dg = bpy.context.evaluated_depsgraph_get()
tris = {}
for ob in ctx.objects:
    me = ob.evaluated_get(dg).to_mesh()
    me.calc_loop_triangles()
    tris[ob["af_part"], ob.name.split(".")[0]] = tris.get((ob["af_part"], ob.name.split(".")[0]), 0) + len(me.loop_triangles)
print("TRIS", sum(tris.values()), sorted(tris.items(), key=lambda x: -x[1])[:9], "build", round(time.time() - t, 1))
render.setup_cycles(40)
name = os.path.basename(spec_path)[:-5]
for v in views.split(","):
    mode = "studio"
    if ":" in v:
        v, mode = v.split(":")
    render.studio(mode)
    render.glow_scale({"studio": .4, "game": 1.6, "rush": 4.5}[mode], {"studio": 1.0, "game": 1.6, "rush": 2.2}[mode])
    render.shoot(os.path.join(out, f"{name}_{v}_{mode}.png"), v, (900, 1200) if v != "play" else (1200, 900), 2.7, .95)
print("DONE", round(time.time() - t, 1))
