import bpy, sys
src, dst, ratio, tex = sys.argv[-4], sys.argv[-3], float(sys.argv[-2]), int(sys.argv[-1])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
obs=[o for o in bpy.context.scene.objects if o.type=='MESH']
for o in obs:
    bpy.context.view_layer.objects.active=o
    m=o.modifiers.new('d','DECIMATE'); m.ratio=ratio
    bpy.ops.object.modifier_apply(modifier='d')
    print(o.name, len(o.data.polygons), [tuple(round(v,3) for v in c) for c in (o.bound_box[0], o.bound_box[6])], o.dimensions[:])
for im in bpy.data.images:
    if im.size[0]>tex:
        print('img',im.name,im.size[:]); im.scale(tex,tex)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', export_image_format='JPEG', export_jpeg_quality=88)
