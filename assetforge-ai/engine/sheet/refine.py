"""Produce one constrained candidate from the actual GLB silhouette masks."""
import bpy,sys,json,shutil
import numpy as np
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from afengine.fit import NAMES,fit_fields,adjust

out=Path(sys.argv[sys.argv.index("--")+1])
stage=out/"candidate"
stage.mkdir(exist_ok=True)
report=json.loads((out/"quality.json").read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(out/"asset.glb"))

def mask(path):
    im=bpy.data.images.load(str(path))
    data=np.empty(len(im.pixels),np.float32)
    im.pixels.foreach_get(data)
    return data.reshape(im.size[1],im.size[0],4)[:,:,3]>.5

masks={}
for name in NAMES:
    ref=out/(name+".png")
    shutil.copyfile(ref,stage/ref.name)
    masks[name]=(mask(ref),mask(out/("game_"+name+".png")))
profile=report["profile"]
grid,fields=fit_fields(profile,masks)
for ob in bpy.context.scene.objects:
    if ob.type!="MESH" or ob.name.startswith("reel") or "AgedBrass" in ob.name:
        continue
    me=ob.data
    p=np.empty((len(me.vertices),3),np.float32)
    me.vertices.foreach_get("co",p.ravel())
    matrix=np.array(ob.matrix_world)
    world=p@matrix[:3,:3].T+matrix[:3,3]
    delta=adjust(world,profile,grid,fields)-world
    p+=delta@np.linalg.inv(matrix[:3,:3]).T
    if not np.isfinite(p).all():
        raise ValueError(ob.name)
    me.vertices.foreach_set("co",p.ravel())
    me.update()
path=stage/"asset.glb"
bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",export_animations=False)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(path))
scene=bpy.context.scene
actual=sum(len(o.data.loops)-2*len(o.data.polygons) for o in scene.objects if o.type=="MESH")
if actual!=report["triangles"] or any(n not in scene.objects for n in report["nodes"]):
    raise ValueError("Geometry or rig lost during fit")
report.update(bytes=path.stat().st_size,materials=len(bpy.data.materials))
(stage/"quality.json").write_text(json.dumps(report,indent=2))
