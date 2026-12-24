"""Render the delivered GLB, not the Blender source. Measure alpha masks."""
import bpy, sys, json, math
import numpy as np
from pathlib import Path
from mathutils import Vector

out=Path(sys.argv[sys.argv.index('--')+1])
report=json.loads((out/'quality.json').read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(out/'asset.glb'))
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.render.film_transparent=True
sc.cycles.use_denoising=False
sc.cycles.samples=6
sc.view_settings.view_transform='Standard'
sc.world=bpy.data.worlds.new("World")
sc.world.use_nodes=True
sc.world.node_tree.nodes['Background'].inputs[1].default_value=1.14
bpy.ops.object.light_add(type="SUN")
light=bpy.context.object
light.data.energy=2.05
light.data.angle=.5
bpy.ops.object.camera_add()
cam=bpy.context.object
sc.camera=cam
cam.data.type="ORTHO"
views=[(.07,2.245),(0,2.245),(-.05,2.22),(-.30,2.22)] if report["profile"]=="mol" else [(.05,2.195),(.52,2.195),(-.05,2.12),(-.17,2.12)]
def pixels(path):
    im=bpy.data.images.load(str(path))
    return np.array(im.pixels[:],np.float32).reshape(im.size[1],im.size[0],4)
report["silhouette_iou"]={}
for i,name in enumerate(["front","left","back","right","hero"]):
    angle=i*math.pi/2 if i<4 else .58
    a,z=views[i%4]
    w,h=[(750,475),(550,475),(750,480),(550,480),(880,620)][i]
    sc.render.resolution_x=w
    sc.render.resolution_y=h
    cam.data.ortho_scale=w/100
    cam.location=(20*math.sin(angle)+(a if i%2==0 else 0),-20*math.cos(angle)+(a if i%2 else 0),z)
    cam.rotation_euler=(math.pi/2,0,angle)
    if i==4:
        cam.location.z+=3
        cam.rotation_euler=(Vector((0,0,2.1))-cam.location).to_track_quat('-Z','Y').to_euler()
        cam.data.ortho_scale=8 if report["profile"]=="mol" else 6.8
    light.rotation_euler=(.84,0,angle-.5)
    path=out/("game_"+name+".png")
    sc.render.filepath=str(path)
    bpy.ops.render.render(write_still=True)
    if i<4:
        ref=pixels(out/(name+'.png'))[:,:,3]>.5
        mask=pixels(path)[:,:,3]>.5
        report["silhouette_iou"][name]=round(float((ref&mask).sum()/max(1,(ref|mask).sum())),4)
(out/'quality.json').write_text(json.dumps(report,indent=2))
print(report)
