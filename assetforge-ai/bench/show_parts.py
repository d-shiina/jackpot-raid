"""できた GLB の部品を離して並べた画像と、回る部品を回した連番を描く（目で確かめるため）。

python bench/show_parts.py -- <asset.glb> <出力先> [frames=16] [size=720] [spread=.55]
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "engine"))
import bpy
import numpy as np
from mathutils import Vector

from recon import render

a = sys.argv[sys.argv.index("--") + 1:]
opt = dict(frames="16", size="720", spread=".55"); opt.update(x.split("=", 1) for x in a[2:])
out = Path(a[1]); out.mkdir(parents=True, exist_ok=True)
render.reset()
bpy.ops.import_scene.gltf(filepath=a[0])
sc = bpy.context.scene
obs = [o for o in sc.objects if o.type == "MESH"]
body = next(o for o in obs if not o.parent or o.parent.type != "MESH")
spin = [o for o in obs if o.animation_data and (o.animation_data.action or o.animation_data.nla_tracks)]
corner = np.array([o.matrix_world @ Vector(c) for o in obs for c in o.bound_box])
c = (corner.min(0) + corner.max(0)) / 2
size, n, s = int(opt["size"]), int(opt["frames"]), float(np.ptp(corner, 0).max())
render.studio(size, 12, False)
sc.world.node_tree.nodes["Background"].inputs[1].default_value = 1.3
sc.objects["key"].data.energy = 2.6
base = {o: o.matrix_world.copy() for o in obs}
mid = {o: np.mean([base[o] @ Vector(p) for p in o.bound_box], 0) for o in obs}
if spin and n:
    for i in range(n):
        sc.frame_set(round(i * 48 / n))
        render.shot(out / f"spin{i:02d}.png", 18, 6, c, s * 1.08)
    sc.frame_set(0)
for o in obs:
    o.animation_data_clear()
for o in sorted(obs, key=lambda o: len(o.children_recursive), reverse=True):
    m = base[o].copy()
    if o is not body:
        d = mid[o] - c
        d[1] = d[1] * 1.6 - .25 * s * (d[1] < 0)
        m.translation = m.translation + Vector((d * float(opt["spread"]) * np.array([1.5, 1, 1.2])).tolist())
    o.matrix_world = m
    bpy.context.view_layer.update()
render.shot(out / "explode_front.png", 28, 10, c, s * 1.75)
render.shot(out / "explode_back.png", 205, 12, c, s * 1.75)
