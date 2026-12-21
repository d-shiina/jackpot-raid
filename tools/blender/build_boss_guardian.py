"""Tripo Studio で生成した「ancient stone guardian」を、動かせる部品に切り分けて GLB に書き出す。

使い方: python3 tools/blender/build_boss_guardian.py      （pip install bpy）
入力: assets/models/tripo/boss_guardian_tripo.glb（lighten_glb.py で軽量化したもの。幅 1.0）
出力: assets/models/boss_stone_guardian.glb

Tripo のモデルは全体が 1 つのメッシュなので、骨は入れず、位置で切り分ける。
  Body   胴体と頭
  Arm_L / Arm_R  肩から先（原点は肩。Godot 側で回して攻撃・防御の動きを作る）
  Halo   頭の後ろの光輪（原点は輪の中心。回す）
切り口は開いたままなので、大きく動かすと中の空洞が見える。動きの幅は Godot 側（Boss3D）で抑える。
座標は Blender 流（Z が上、-Y が手前）。
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_cabinet as base  # noqa: E402
import build_cabinet_shrine as sh  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "assets", "models", "boss_stone_guardian.glb")

ARM_X = 0.165            # これより外側で、肩の上端より下が腕
ARM_TOP = 0.63
SHOULDER = (0.27, 0.0, 0.55)    # 腕の回転中心（右。左は x を反転）
HALO_CENTER = (0.0, 0.79)       # 光輪の中心（x, z）
HALO_INNER = 0.125              # 中心からこれより外が光輪（内側は頭）
HALO_MIN_Z = 0.58
HALO_MIN_Y = 0.045              # 光輪は頭の後ろ側


def main():
    base.reset()
    body = sh.import_mesh("boss_guardian_tripo.glb", "Body", "TripoGuardian")
    halo = sh.split(body, "Halo", lambda c: c.z > HALO_MIN_Z and c.y > HALO_MIN_Y
                    and math.hypot(c.x - HALO_CENTER[0], c.z - HALO_CENTER[1]) > HALO_INNER)
    arm_r = sh.split(body, "Arm_R", lambda c: c.x > ARM_X and c.z < ARM_TOP)
    arm_l = sh.split(body, "Arm_L", lambda c: c.x < -ARM_X and c.z < ARM_TOP)
    ys = [v.co.y for v in halo.data.vertices]
    sh.set_origin(halo, Vector((HALO_CENTER[0], (min(ys) + max(ys)) / 2, HALO_CENTER[1])))
    sh.set_origin(arm_r, Vector(SHOULDER))
    sh.set_origin(arm_l, Vector((-SHOULDER[0], SHOULDER[1], SHOULDER[2])))
    for part in (halo, arm_r, arm_l):
        world = part.matrix_world.copy()
        part.parent = body
        part.matrix_world = world
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", export_apply=True, export_yup=True,
                              export_image_format="JPEG", export_jpeg_quality=88)
    print("exported", os.path.abspath(OUT))
    for o in sorted(bpy.data.objects, key=lambda o: o.name):
        print("  ", o.name, len(o.data.polygons), [round(v, 3) for v in o.location])


if __name__ == "__main__":
    main()
