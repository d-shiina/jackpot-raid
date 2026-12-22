"""プレイヤーキャラクターの GLB から、HUD 用の顔（512×512、透過）を撮る。

使い方: python3 tools/blender/render_portrait.py <入力.glb> <出力.png> <中心の高さ> <写す幅>
例: 少年 0.845 0.32 / 魔法使い 0.815 0.38（全高 1.0 のモデルでの値）
"""
import math
import sys

import bpy
from mathutils import Vector

src, dst = sys.argv[1:3]
center, width = float(sys.argv[3]), float(sys.argv[4])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
scene = bpy.context.scene
for o in scene.objects:
    if o.type == "ARMATURE":
        o.data.pose_position = "REST"
scene.render.engine = "CYCLES"
scene.cycles.samples = 48
scene.cycles.use_denoising = True
scene.render.resolution_x = scene.render.resolution_y = 512
scene.render.film_transparent = True
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.85, 0.9, 1.0, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.9


def sun(energy, color, rotation):
    light = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    light.data.energy, light.data.color = energy, color
    light.data.angle = 0.3
    light.rotation_euler = [math.radians(v) for v in rotation]
    scene.collection.objects.link(light)


sun(2.6, (1.0, 0.93, 0.82), (58, 0, 35))
sun(2.0, (0.55, 1.0, 0.92), (-70, 0, -30))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = width
yaw = math.radians(24)
d = Vector((math.sin(yaw), -math.cos(yaw), 0.05))
cam.location = Vector((0, 0, center)) + d * 4
cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.filepath = dst
bpy.ops.render.render(write_still=True)
