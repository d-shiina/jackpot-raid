"""Inspect actual exported relief under raking light, with all maps disabled."""
import bpy,sys,json,math
from pathlib import Path
from mathutils import Vector

out=Path(sys.argv[sys.argv.index("--")+1])
mol=json.loads((out/"quality.json").read_text())["profile"]=="mol"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(out/"asset.glb"))
scene=bpy.context.scene
scene.render.engine="CYCLES"
scene.render.film_transparent=True
scene.cycles.samples=8
scene.cycles.use_denoising=False
scene.render.resolution_x=900
scene.render.resolution_y=650
scene.world=bpy.data.worlds.new("Soft fill")
scene.world.use_nodes=True
scene.world.node_tree.nodes["Background"].inputs[1].default_value=.75
mat=bpy.data.materials.new("Clay")
mat.use_nodes=True
bs=mat.node_tree.nodes["Principled BSDF"]
bs.inputs["Base Color"].default_value=(.47,.43,.38,1)
bs.inputs["Roughness"].default_value=.8
bpy.context.view_layer.material_override=mat
bpy.ops.object.camera_add()
cam=bpy.context.object
scene.camera=cam
cam.data.type="ORTHO"
bpy.ops.object.light_add(type="SUN")
light=bpy.context.object
light.data.energy=3
light.data.angle=.18
for name,az,center,width in [
    ("clay",.72 if mol else .39,(0,0,2.15),7.65 if mol else 6.6),
    ("detail",1.58 if mol else -.34,(2.65,0,2.70) if mol else (.1,-1.25,1.18),3.2 if mol else 2.4)]:
    direction=Vector((math.sin(az),-math.cos(az),.24)).normalized()
    cam.location=Vector(center)+direction*12
    cam.rotation_euler=(-direction).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=width
    light.rotation_euler=(1.02,0,az-.67)
    scene.render.filepath=str(out/(name+".png"))
    bpy.ops.render.render(write_still=True)
