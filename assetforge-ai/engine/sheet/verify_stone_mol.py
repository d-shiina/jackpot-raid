"""Run with blender -b stone.blend --python-exit-code 1 -P verify_stone_mol.py. Does not save pose changes."""
import bpy,bmesh,math
objects=bpy.context.scene.objects
for name in ('Arm.L','Arm.R','body'):
    assert objects[name].type=='MESH'
for k in range(1,4):
    o=objects['reel%d'%k]
    bm=bmesh.new()
    bm.from_mesh(o.data)
    assert all(e.is_manifold and e.is_contiguous for e in bm.edges)
    assert bm.calc_volume(signed=True)>0
    bm.free()
    assert len(o.data.uv_layers.active.data)==len(o.data.loops)
    assert all(0<=x<=1 for l in o.data.uv_layers.active.data for x in l.uv)
    p=o.matrix_world.translation.copy()
    o.rotation_euler.x+=math.pi/2
    bpy.context.view_layer.update()
    assert (o.matrix_world.translation-p).length<1e-5
assert len([o for o in objects if o.name.startswith('reel')])==3
assert len([o for o in objects if o.name.startswith('claw')])==6
for side in ("L","R"):
    pivot=objects["Shoulder."+side]
    assert len(pivot.children)==7
    pivot.rotation_euler.x=.3
    bpy.context.view_layer.update()
    assert all(abs(o.matrix_world.to_euler().x-.3)<.0001 for o in pivot.children)
print('PASS')
