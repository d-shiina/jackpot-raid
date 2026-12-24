"""検証用の四面図を、手元の 3D モデルから作る（正解の形がわかる試験）。

blender -b --factory-startup -P bench/make_sheet.py -- <入力.glb> <出力先> [node=名前] [yaw=度]
出力: sheet.png（正面・左 / 背面・右の 2×2、薄い灰色の地）、truth.npz（頂点と三角形）、truth_clay.png
復元エンジンには sheet.png だけを渡す。truth.* は採点だけに使う。
"""
import sys, math
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:]
src, out = Path(args[0]), Path(args[1])
opt = dict(a.split("=", 1) for a in args[2:])
out.mkdir(parents=True, exist_ok=True)
PX = 640
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(src))
sc = bpy.context.scene
for o in sc.objects:
    if o.animation_data:
        o.animation_data_clear()
    if o.type == "ARMATURE":
        o.data.pose_position = "REST"
bpy.context.view_layer.update()
keep = [o for o in sc.objects if o.type == "MESH" and not o.hide_render and not o.name.startswith("Icosphere")]
if "node" in opt:
    root = sc.objects[opt["node"]]
    keep = [o for o in keep if o == root or o in root.children_recursive]
dg = bpy.context.evaluated_depsgraph_get()
R = Matrix.Rotation(math.radians(float(opt.get("yaw", 0))), 4, "Z")
made = []
for o in keep:
    e = o.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(e, preserve_all_data_layers=True, depsgraph=dg)
    me.transform(R @ e.matrix_world)
    n = bpy.data.objects.new("truth", me)
    made.append(n)
for o in list(sc.objects):
    bpy.data.objects.remove(o, do_unlink=True)
V, T, base = [], [], 0
for o in made:
    sc.collection.objects.link(o)
    me = o.data
    me.calc_loop_triangles()
    v = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", v)
    t = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("vertices", t)
    V.append(v.reshape(-1, 3)); T.append(t.reshape(-1, 3) + base); base += len(me.vertices)
V, T = np.concatenate(V), np.concatenate(T)
used = np.unique(T)
lo, hi = V[used].min(0), V[used].max(0)
k = 2.0 / (hi - lo).max()                      # 一番長い辺を 2 にそろえる
c = np.array([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]])
for o in made:
    o.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation(Vector(-c)))
V = (V - c) * k
np.savez_compressed(out / "truth.npz", v=V, t=T)
height = float((hi - lo)[2] * k)

sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.cycles.use_denoising = False
sc.render.film_transparent = True
sc.view_settings.view_transform = "Standard"
sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs[1].default_value = .9
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sc.collection.objects.link(sun)
sun.data.energy = 2.2; sun.data.angle = .5
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
sc.camera = cam; cam.data.type = "ORTHO"; cam.data.ortho_scale = 2.16
sc.render.resolution_x = sc.render.resolution_y = PX


def shot(name, az, elev=0.0):
    d = Vector((math.sin(az) * math.cos(elev), -math.cos(az) * math.cos(elev), math.sin(elev)))
    cam.location = Vector((0, 0, height / 2)) + d * 10
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sun.rotation_euler = (.85, 0, az - .5)
    p = out / name
    sc.render.filepath = str(p)
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(str(p))
    a = np.empty(len(im.pixels), np.float32); im.pixels.foreach_get(a)
    return a.reshape(PX, PX, 4)


# 図の「左」は、キャラクターが画面の左を向いた図（カメラはキャラクターの右側 = -x）。
views = [shot(f"v_{n}.png", a) for n, a in (("front", 0), ("left", -math.pi / 2), ("back", math.pi), ("right", math.pi / 2))]
bg = np.array([.93, .92, .90])
sheet = np.ones((PX * 2, PX * 2, 4), np.float32)
for i, v in enumerate(views):
    a = v[..., 3:]
    r, col = 1 - i // 2, i % 2
    sheet[r * PX:(r + 1) * PX, col * PX:(col + 1) * PX, :3] = np.clip(v[..., :3], 0, 1) * a + bg * (1 - a)
im = bpy.data.images.new("sheet", PX * 2, PX * 2)
im.pixels.foreach_set(sheet.ravel()); im.filepath_raw = str(out / "sheet.png"); im.file_format = "PNG"; im.save()
clay = bpy.data.materials.new("clay"); clay.use_nodes = True
b = clay.node_tree.nodes["Principled BSDF"]
b.inputs["Base Color"].default_value = (.5, .47, .44, 1); b.inputs["Roughness"].default_value = .8
bpy.context.view_layer.material_override = clay
shot("truth_clay.png", .6, .25)
print("SHEET", src.name, len(V), len(T), "height", round(height, 3))
