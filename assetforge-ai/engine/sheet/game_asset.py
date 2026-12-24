"""Compile a generated sheet sculpt to a portable Godot asset in Blender."""
import bpy
import numpy as np
import sys, json, math
from pathlib import Path
from mathutils import Vector, Matrix

out = Path(sys.argv[sys.argv.index("--")+1]).resolve()
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from afengine.carving import carve
scene = bpy.context.scene
profile = "mol" if scene.objects.get("reel1") else "moss"
limit = 80000 if profile=="mol" else 55000
source = [o for o in scene.objects if o.type=="MESH"]


def count(o):
    return len(o.data.loops)-2*len(o.data.polygons)


def select(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]


def simplify(objects, budget):
    # Reserve small parts before distributing the remaining budget.
    weights = [count(o)**.75*(1.35 if o.name in cuts else 1) for o in objects]
    for o,w in zip(objects, weights):
        n=count(o)
        target=max(32,int((budget-32*len(objects))*w/sum(weights)))
        if n>target:
            bpy.context.view_layer.objects.active=o
            mod=o.modifiers.new("Silhouette","DECIMATE")
            mod.ratio=target/n
            mod.use_collapse_triangulate=True
            bpy.ops.object.modifier_apply(modifier=mod.name)
            if not count(o):
                raise ValueError(f"Lost part: {o.name}")


def join(parts):
    select(parts)
    if len(parts)>1:
        bpy.ops.object.join()
    return parts[0]


def bake_projection(parts,px):
    # One UV layout for all rigid parts. Keep shoulder pivots intact.
    select(parts)
    for o in parts:
        o.data.uv_layers.new(name="Atlas")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.24, island_margin=.003, margin_method='ADD',
                             area_weight=.5, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    print("UV complete",flush=True)
    img=bpy.data.images.new("StoneAtlas",px,px)
    mats={o.active_material for o in parts}
    for m in mats:
        nt=m.node_tree
        bs=nt.nodes.get("Principled BSDF")
        em=nt.nodes.new("ShaderNodeEmission")
        nt.links.new(bs.inputs["Base Color"].links[0].from_socket,em.inputs[0])
        nt.links.new(em.outputs[0],next(n for n in nt.nodes if n.type=='OUTPUT_MATERIAL').inputs[0])
        target=nt.nodes.new("ShaderNodeTexImage")
        target.image=img
        nt.nodes.active=target
    scene.render.engine="CYCLES"
    scene.cycles.samples=1
    scene.cycles.use_denoising=False
    scene.render.bake.use_selected_to_active=False
    # Bake a single copy to prevent a later part overwriting a previous one.
    bpy.ops.object.duplicate()
    temp=join(list(bpy.context.selected_objects))
    select([temp])
    bpy.ops.object.bake(type="EMIT",margin=4,margin_type="EXTEND",use_clear=True)
    bpy.data.objects.remove(temp,do_unlink=True)
    img.filepath_raw=str(out/"atlas.png")
    img.file_format="PNG"
    img.save()
    mat=bpy.data.materials.new("CarvedStone")
    mat.use_nodes=True
    nt=mat.node_tree
    tex=nt.nodes.new("ShaderNodeTexImage")
    tex.image=img
    bs=nt.nodes.get("Principled BSDF")
    bs.inputs['Roughness'].default_value=.88
    nt.links.new(tex.outputs[0],bs.inputs["Base Color"])
    for o in parts:
        o.data.materials.clear()
        o.data.materials.append(mat)
        for a in list(o.data.attributes):
            if a.name in ('Col','wf','ws','wb','af_rest'):
                o.data.attributes.remove(a)


before=sum(map(count,source))
cuts=carve(source,profile)
print("Carved",cuts,flush=True)
simplify(source,int(limit*.95))
print("Reduced",before,sum(map(count,source)),flush=True)
bake_projection([o for o in source if o.active_material.name in ("proj","mossp")],2048)

def portable(o):
    mat=o.active_material
    if mat.name=="paint":
        col=o.data.color_attributes["Col"]
        a=np.empty(len(col.data)*4,np.float32)
        col.data.foreach_get("color",a)
        a.reshape(-1,4)[:,:3] **= 2.2
        col.data.foreach_set("color",a)
        o.data.color_attributes.active_color=col
        if not mat.get("portable"):
            nt=mat.node_tree
            vc=nt.nodes.new("ShaderNodeVertexColor")
            vc.layer_name="Col"
            nt.links.new(vc.outputs[0],nt.nodes["Principled BSDF"].inputs["Base Color"])
            mat.diffuse_color=(1,1,1,1)
            mat.roughness=.75
            mat["portable"]=True
    if mat.name.startswith("art_"):
        mat.use_backface_culling=False


def accent_atlas():
    """Recover the turquoise inlays lost when baking only diffuse colour."""
    mat=bpy.data.materials["CarvedStone"]
    nt=mat.node_tree
    bs=nt.nodes["Principled BSDF"]
    img=bs.inputs["Base Color"].links[0].from_node.image
    rgba=np.empty(len(img.pixels),np.float32)
    img.pixels.foreach_get(rgba)
    pixels=rgba.reshape(-1,4)
    r,g,b=pixels[:,:3].T
    strength=np.clip((np.minimum(g,b)-r*1.4-.04)*6,0,1)
    pixels[:,:3]*=strength[:,None]
    pixels[:,3]=1
    glow=bpy.data.images.new("Inlay",*img.size[:])
    glow.pixels.foreach_set(rgba)
    glow.filepath_raw=str(out/"inlay.png")
    glow.file_format="PNG"
    glow.save()
    tex=nt.nodes.new("ShaderNodeTexImage")
    tex.image=glow
    nt.links.new(tex.outputs[0],bs.inputs["Emission Color"])
    bs.inputs["Emission Strength"].default_value=1.6


def add_hubs():
    """Static brass collars cover the exposed ends without joining the drums."""
    metal=bpy.data.materials.new("AgedBrass")
    metal.diffuse_color=(.49,.23,.043,1)
    metal.metallic=.68
    metal.roughness=.37
    for sign in (-1,1):
        for x,r,d in ((1.31,.71,.23),(1.44,.61,.08),(1.5,.42,.08),(1.55,.21,.06)):
            bpy.ops.mesh.primitive_cylinder_add(vertices=32,radius=r,depth=d,
                location=(sign*x,-1.36,1.63),rotation=(0,math.pi/2,0))
            hub=bpy.context.object
            hub.data.materials.append(metal)
            mod=hub.modifiers.new("Rim","BEVEL")
            mod.width=.018
            mod.segments=1
            bpy.ops.object.modifier_apply(modifier=mod.name)
            source.append(hub)


if profile=="mol":
    accent_atlas()
    add_hubs()
for o in source:
    portable(o)
groups={}
for o in source:
    if o.name.startswith("reel"):
        continue
    groups.setdefault((o.parent,o.active_material.name),[]).append(o)
for (parent,mat),objects in groups.items():
    mesh=join(objects)
    mesh.name=(parent.name if parent else profile)+"_"+mat
objects=[o for o in scene.objects if o.type=="MESH"]
for o in objects:
    if o.active_material.name!="paint":
        for a in list(o.data.color_attributes):
            o.data.color_attributes.remove(a)
    if o.active_material.name.startswith("art_"):
        for p in o.data.polygons:
            p.material_index=0
triangles=sum(map(count,objects))
if triangles>limit:
    raise ValueError(f"Over triangle budget: {triangles}/{limit}")
# Use the same origin for every moving part and its collision-free rest pose.
root=bpy.data.objects.new("AF_"+profile,None)
scene.collection.objects.link(root)
for o in list(scene.objects):
    if not o.parent and o!=root and o.type in ('MESH','EMPTY'):
        o.parent=root
select([root,*root.children_recursive])
path=out/"asset.glb"
bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_selection=True,
                          export_animations=False,export_yup=True,export_image_format="AUTO")
print("Exported",triangles,flush=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(path))
scene=bpy.context.scene
actual=sum(count(o) for o in scene.objects if o.type=="MESH")
if not 0<actual<=limit or abs(triangles-actual)>max(2,triangles*.01):
    raise ValueError((triangles,actual))
required=["Shoulder.L","Shoulder.R","reel1","reel2","reel3"] if profile=="mol" else []
for name in required:
    if not scene.objects.get(name):
        raise ValueError(name)
report=dict(profile=profile,carving=cuts,source_triangles=before,triangles=actual,bytes=path.stat().st_size,
            materials=len(bpy.data.materials),nodes=required)
(out/"quality.json").write_text(json.dumps(report,indent=2))
print(report,flush=True)
