"""blender -b --factory-startup --python-exit-code 1 -P tests/blender_quality.py"""
import sys
from pathlib import Path
from types import SimpleNamespace
from tempfile import TemporaryDirectory
import bpy
import bmesh
import numpy as np
from mathutils import Vector

root = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(root / "engine"), str(root / "backend")]
from afengine import bake, measure, projection, render
from assetforge import inspector

bpy.ops.wm.read_factory_settings(use_empty=True)
render.setup_cycles(2, True)
bpy.ops.mesh.primitive_cube_add(location=(3, 0, 1))
src = bpy.context.object
src.scale = (-1, .5, 1)
src["af_node"] = "Shell"
src.data.materials.append(bpy.data.materials.new("M_shell"))
ctx = SimpleNamespace(objects=[src], nodes={"Shell": dict(pivot=Vector((3,0,1)), parent=None)}, sockets={})
nodes, originals = bake.game_meshes(ctx)
originals.hide_viewport = True
game = nodes["Shell"]
me = game.data
assert min(v.co.x for v in me.vertices) == 2
bm = bmesh.new()
bm.from_mesh(me)
assert bm.calc_volume(signed=True) > 0
bm.free()

positions = np.array([v.co[:] for v in me.vertices], np.float32)
ones = np.ones(len(positions), np.float32)
f, s, b = projection.bind_projection(me, positions,
    {"wf": (ones, ones), "ws": (ones, ones), "wb": (ones*0, ones*0)}, lambda m,w,k:w, 1)
assert np.allclose(f, .5) and np.allclose(s, .5) and not b.any()
assert me.attributes['ws'].data[0].value == 1
rest = me.attributes['af_rest'].data[0].vector.copy()
me.vertices[0].co.z += .01
assert me.attributes['af_rest'].data[0].vector == rest
me.vertices[0].co = rest

bake.unwrap([game], 3/512, 512)
uv = me.uv_layers.active.data
for l in uv:
    l.uv.x *= .0001
    l.uv.y *= .6
before = (uv[0].uv - uv[1].uv).length / (uv[1].uv - uv[2].uv).length
assert bake._grow_small_islands([game], 512) > 0
after = (uv[0].uv - uv[1].uv).length / (uv[1].uv - uv[2].uv).length
assert abs(after / before - 1) < .001
bake.unwrap([game], 3/512, 512)
assert measure.topology(nodes)["Shell"]["collapsed_uv"] == 0
for l in me.uv_layers.active.data:
    l.uv = (.5, .5)
topo = measure.topology(nodes)
assert topo["Shell"]["collapsed_uv"] == 12
bake.unwrap([game], 3/512, 512)
parent = bake.set_pivots(ctx, nodes)
bpy.context.view_layer.update()
with TemporaryDirectory() as d:
    path = Path(d) / "test.glb"
    bake._select([parent,game])
    bpy.ops.export_scene.gltf(filepath=str(path),use_selection=True,export_format="GLB")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    result = measure.reimported(["Shell"])
    assert not result["missing_nodes"] and result["triangles"] == 12
    assert result["pivots"]["Shell"] == [3, 0, 1]
    assert measure.reimported(["AF_Root"])["missing_nodes"] == ["AF_Root"]
    checks = inspector.inspect({},dict(topology=topo,reimport=result),path)["checks"]
    assert any(t["id"]=="uv_area" and t["level"]=="warn" for t in checks)
print("AssetForge quality tests PASS")
