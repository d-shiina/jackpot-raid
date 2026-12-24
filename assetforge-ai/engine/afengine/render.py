"""Rendering Engine：どの案も同じカメラ・同じ照明で撮る。"""
import os
from math import radians

import bpy
from mathutils import Vector

VIEWS = {  # 名前: (方位, 仰角, 距離の倍率, 注視点の高さの割合, 焦点距離)
    "hero": (-32, 9, 1.0, .5, 70), "front": (0, 4, 1.0, .5, 70), "right": (32, 9, 1.0, .5, 70),
    "side": (90, 5, 1.0, .5, 70), "back": (180, 8, 1.0, .5, 70), "top": (-25, 48, 1.0, .5, 70),
    "play": (0, 13, .56, .535, 60), "crown": (-22, 4, .46, .80, 70), "detail": (-38, 20, .36, .42, 75),
}


def devices():
    p = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("METAL", "OPTIX", "CUDA", "HIP", "ONEAPI"):
        try:
            p.compute_device_type = kind
        except TypeError:
            continue
        p.get_devices()
        if any(d.type == kind for d in p.devices):
            for d in p.devices:
                d.use = d.type == kind
            return kind
    return "CPU"


def setup_cycles(samples, force_cpu=False):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    kind = "CPU" if force_cpu else devices()
    sc.cycles.device = "CPU" if kind == "CPU" else "GPU"
    sc.cycles.samples = samples
    sc.cycles.use_adaptive_sampling = True
    import _cycles
    sc.cycles.use_denoising = bool(getattr(_cycles, "with_openimagedenoise", False))
    if sc.cycles.use_denoising:
        sc.cycles.denoiser = "OPENIMAGEDENOISE"
    sc.cycles.max_bounces = 8
    sc.cycles.sample_clamp_indirect = 6
    sc.view_settings.view_transform = "Khronos PBR Neutral"   # three.js の NeutralToneMapping と同じ式
    return kind


def _light(name, loc, target, size, power, color):
    d = bpy.data.lights.new(name, "AREA")
    d.shape, d.size, d.size_y, d.energy, d.color = "RECTANGLE", size[0], size[1], power, color
    ob = bpy.data.objects.new(name, d)
    ob.location = loc
    ob.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(ob)
    return ob


def studio(mode="studio", transparent=False):
    """studio は材質の比較、game は暗い遺跡、rush は発光が主役の明るさ。"""
    for ob in [o for o in bpy.data.objects if o.name.startswith("AFR_")]:
        bpy.data.objects.remove(ob, do_unlink=True)
    sc = bpy.context.scene
    w = bpy.data.worlds.get("AFR") or bpy.data.worlds.new("AFR")
    sc.world = w
    if not w.node_tree:
        w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    path = os.path.join(bpy.utils.resource_path("LOCAL"), "datafiles", "studiolights", "world", "interior.exr" if mode == "studio" else "night.exr")
    out, mix = nt.nodes.new("ShaderNodeOutputWorld"), nt.nodes.new("ShaderNodeMixShader")
    env, back = nt.nodes.new("ShaderNodeBackground"), nt.nodes.new("ShaderNodeBackground")
    if os.path.exists(path):
        tex = nt.nodes.new("ShaderNodeTexEnvironment")
        tex.image = bpy.data.images.load(path, check_existing=True)
        nt.links.new(tex.outputs[0], env.inputs[0])
    env.inputs[1].default_value = .55 if mode == "studio" else .22
    back.inputs[0].default_value = (.030, .032, .038, 1) if mode == "studio" else (.006, .007, .011, 1)
    ray = nt.nodes.new("ShaderNodeLightPath")
    nt.links.new(ray.outputs["Is Camera Ray"], mix.inputs[0])
    nt.links.new(env.outputs[0], mix.inputs[1])
    nt.links.new(back.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs[0])
    t = (0, 0, 1.2)
    if mode == "studio":
        _light("AFR_key", (-2.6, -3.2, 3.4), t, (1.4, 1.8), 210, (1, .93, .84))
        _light("AFR_fill", (3.4, -2.6, 1.6), t, (2.2, 2.6), 55, (.92, .95, 1))
        _light("AFR_rim_l", (-2.4, 2.6, 2.6), t, (.8, 2.4), 170, (.88, .93, 1))
        _light("AFR_rim_r", (2.6, 2.4, 2.8), t, (.8, 2.4), 190, (1, .88, .74))
        _light("AFR_front", (0, -4.2, 1.5), t, (2.6, .8), 34, (1, 1, 1))
        floor_color, floor_rough = (.055, .057, .064, 1), .42
    else:
        k = .55 if mode == "rush" else 1
        _light("AFR_key", (-2.4, -2.6, 3.4), t, (1.0, 1.4), 75 * k, (1, .76, .52))
        _light("AFR_fill", (3.0, -2.6, 1.4), t, (2.0, 2.4), 16 * k, (.55, .68, 1))
        _light("AFR_rim_l", (-2.4, 2.4, 2.4), t, (.6, 2.2), 120 * k, (.50, .66, 1))
        _light("AFR_rim_r", (2.4, 2.4, 2.6), t, (.6, 2.2), 110 * k, (1, .62, .34))
        floor_color, floor_rough = (.022, .022, .026, 1), .25
    me = bpy.data.meshes.new("AFR_floor")
    me.from_pydata([(-14, -14, 0), (14, -14, 0), (14, 14, 0), (-14, 14, 0)], [], [(0, 1, 2, 3)])
    fl = bpy.data.objects.new("AFR_floor", me)
    m = bpy.data.materials.get("AFR_floor") or bpy.data.materials.new("AFR_floor")
    if not m.node_tree:
        m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value, b.inputs["Roughness"].default_value = floor_color, floor_rough
    # 遠くへ行くほど床を消し、背景の色へ溶かす（地平線を出さない）
    fn = m.node_tree
    if "af_fade" not in m:
        m["af_fade"] = 1
        geo, ln = fn.nodes.new("ShaderNodeNewGeometry"), fn.nodes.new("ShaderNodeVectorMath")
        ln.operation = "LENGTH"
        mr = fn.nodes.new("ShaderNodeMapRange")
        mr.interpolation_type = "SMOOTHSTEP"
        mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = 1.0, 4.6
        mr.inputs["To Min"].default_value, mr.inputs["To Max"].default_value = 1.0, 0.0
        fn.links.new(geo.outputs["Position"], ln.inputs[0])
        fn.links.new(ln.outputs["Value"], mr.inputs["Value"])
        fn.links.new(mr.outputs[0], b.inputs["Alpha"])
    me.materials.append(m)
    sc.collection.objects.link(fl)
    fl.is_shadow_catcher = transparent
    sc.render.film_transparent = transparent
    _bloom({"studio": 0, "game": .35, "rush": .8}[mode] if not transparent else 0)


def _bloom(strength):
    """強い光のにじみ。ゲーム側のグローに近い見え方を確かめるためのもので、モデルには影響しない。"""
    sc = bpy.context.scene
    if not strength:
        sc.compositing_node_group = None
        return
    ng = bpy.data.node_groups.get("AFR_bloom")
    if ng is None:
        ng = bpy.data.node_groups.new("AFR_bloom", "CompositorNodeTree")
        ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
        src, glare, out = (ng.nodes.new(k) for k in ("CompositorNodeRLayers", "CompositorNodeGlare", "NodeGroupOutput"))
        glare.name = "Glare"
        glare.inputs["Type"].default_value = "Bloom"
        glare.inputs["Threshold"].default_value = 1.4
        glare.inputs["Size"].default_value = .55
        ng.links.new(src.outputs["Image"], glare.inputs["Image"])
        ng.links.new(glare.outputs["Image"], out.inputs[0])
    ng.nodes["Glare"].inputs["Strength"].default_value = strength
    sc.compositing_node_group = ng


def shoot(path, view, size, height, radius):
    """height・radius は規格の枠（案ごとの寸法ではない）。同じ値で撮るから大きさも比べられる。"""
    sc = bpy.context.scene
    az, el, k, h, lens = VIEWS[view]
    cam = bpy.data.objects.get("AFR_cam_keep")
    if cam is None:
        cam = bpy.data.objects.new("AFR_cam_keep", bpy.data.cameras.new("AFR_cam"))
        sc.collection.objects.link(cam)
    cam.data.lens = lens
    dist = max(height, radius * 2) * 1.0 * lens / 24 * k * max(1, size[1] / size[0]) * (24 / 36 if size[0] <= size[1] else 24 / 36 * size[0] / size[1])
    t = Vector((0, 0, height * h))
    from math import cos, sin
    a, e = radians(az), radians(el)
    cam.location = t + Vector((sin(a) * cos(e), -cos(a) * cos(e), sin(e))) * dist
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def glow_scale(k, reels=1.0):
    for m in bpy.data.materials:
        if not m.node_tree or not (m.name.startswith("Glow_") or m.name.startswith("Reel_")):
            continue
        b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if b is None:
            continue
        s = b.inputs["Emission Strength"]
        if "af_base" not in m:
            m["af_base"] = s.default_value
        s.default_value = m["af_base"] * (k if m.name.startswith("Glow_") else reels)

