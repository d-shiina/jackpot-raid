"""確認用の描画。無着色（粘土）、着色、線（ワイヤー）を、決まった向きから撮る。"""
import math

import bpy
import numpy as np
from mathutils import Vector


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def add_mesh(name, v, q, material=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], q.tolist())
    me.update()
    me.shade_smooth()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    if material:
        me.materials.append(material)
    return o


def studio(size, samples=16, clay=True):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    try:
        p = bpy.context.preferences.addons["cycles"].preferences
        p.compute_device_type = "METAL"; p.get_devices()
        for d in p.devices:
            d.use = True
        sc.cycles.device = "GPU"
    except Exception:  # noqa: BLE001  使えなければ CPU のまま
        pass
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    sc.render.resolution_x = sc.render.resolution_y = size
    sc.view_settings.view_transform = "Standard"
    sc.render.film_transparent = True
    if not sc.world:
        sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = .42 if clay else .85
    if "key" not in sc.objects:
        for n, d in (("key", bpy.data.lights.new("key", "SUN")), ("cam", bpy.data.cameras.new("cam"))):
            sc.collection.objects.link(bpy.data.objects.new(n, d))
    sc.objects["key"].data.energy = 2.8 if clay else 2.0
    sc.objects["key"].data.angle = .1 if clay else .4
    sc.camera = sc.objects["cam"]
    sc.camera.data.type = "ORTHO"
    lay = bpy.context.view_layer
    lay.material_override = None
    if clay:
        m = bpy.data.materials.get("clay") or bpy.data.materials.new("clay")
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (.5, .47, .44, 1)
        b.inputs["Roughness"].default_value = .8
        lay.material_override = m


def shot(path, az, el, center, scale):
    sc = bpy.context.scene
    a, e = math.radians(az), math.radians(el)
    d = Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
    cam, key = sc.objects["cam"], sc.objects["key"]
    cam.location = Vector(center) + d * 10
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = scale
    key.rotation_euler = (.9, 0, a - .75)
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def tile(paths, out, bg=(.42, .44, .47)):
    """横に並べた 1 枚にする。"""
    from . import io
    ims = []
    for p in paths:
        a = io.load(p)
        al = a[..., 3:]
        ims.append(np.clip(a[..., :3], 0, 1) * al + np.array(bg) * (1 - al))
    io.save(out, np.concatenate(ims, 1))
