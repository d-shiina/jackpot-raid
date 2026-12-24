"""Tripo Studio で生成した石の祠（筐体）・ボタン・レバーを 1 つの GLB に組み立てる。

使い方: python3 tools/blender/build_cabinet_shrine.py      （pip install bpy）
入力（assets/models/tripo/）:
  stone_shrine_front.glb  「stone shrine 3d model」の 4 つの塊のうち、窓と操作台のある 1 つ（幅 1.0 に正規化済み）
  button_tripo.glb        「mechanical push button」（lighten_glb.py で軽量化済み）
  lever_tripo.glb         「ancient mechanical lever」（同上）
出力: assets/models/slot_cabinet_shrine.glb

- 本体（Body）は Tripo のメッシュとテクスチャをそのまま使う。
- ボタンは台座（Button_Base_n）と水晶（Button_Cap_n）に、レバーは台座（Lever_Base）・軸（Lever_Arm）・玉（Lever_Knob）に
  切り分けて別オブジェクトにする（個別に動かす・光らせるため）。切り口は部品の内側に隠れる位置。
- リールの軸が原点の真上（x=0, y=0）に来るように置く。Godot 側の LAYOUTS[&"shrine"] と数値を合わせること。
座標は Blender 流（Z が上、-Y が手前）。単位はメートル。寸法はレイキャストで測った値（モデル幅 1.0 基準）。
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_cabinet as base  # noqa: E402

TRIPO = os.path.join(HERE, "..", "..", "assets", "models", "tripo")
OUT = os.path.join(HERE, "..", "..", "assets", "models", "slot_cabinet_shrine.glb")

SCALE = 2.2                  # 祠の幅 1.0 → 2.2m
# 以下は祠のモデル基準（幅 1.0）の実測値
WIN_X = 0.285                # 窓の内側の半幅
WIN_Z = (0.345, 0.665)       # 窓の内側の下端・上端
FRAME_FRONT_Y = -0.035       # 窓の左右の柱の正面
DECK_FRONT = (-0.329, 0.22)  # 操作台（木の板）上面の手前（y, z）
DECK_BACK = (0.048, 0.34)    # 操作台上面の奥。窓の中まで続いている
REEL_FRONT_INSET = 0.21      # 柱の正面からリール表面までの引っ込み（操作台の奥の端より後ろ）

WIN_H = (WIN_Z[1] - WIN_Z[0]) * SCALE
DRUM_KOMA = 11
REEL_R = WIN_H / 3.0 * DRUM_KOMA / (2.0 * math.pi)
Y_SHIFT = -(FRAME_FRONT_Y * SCALE + REEL_FRONT_INSET + REEL_R)   # リール軸を y=0 にするための移動量

BUTTON_SIZE = 0.33           # ボタンの直径
BUTTON_Y = -0.17             # ボタンを置く位置（祠のモデル基準の y）
BUTTON_CAP_R = 0.37          # ボタンのモデル（幅 1.0）で、これより内側かつ下の高さより上を水晶とみなす
BUTTON_CAP_Z = 0.10
# レバー（2026-12-21 の人間の指示: 右側面に取り付け、台座は固定、支柱と玉だけが左右方向の軸で回る）
LEVER_MOUNT = (0.10, 0.36)   # 取り付け位置（祠のモデル基準の y, z）。右側面
LEVER_SIDE_X = 0.455         # その位置での右側面の x（祠のモデル基準）。台座を少しめり込ませて密着させる
LEVER_BASE_SIZE = 0.34       # 台座の直径
LEVER_ARM_SCALE = 0.80       # 支柱の大きさ（Tripo のレバーの高さ 1.0 に対する倍率）
LEVER_ARM_GAP = 0.075        # 台座の表面から支柱の中心までの距離（支柱は筐体の外側）
LEVER_KNOB_R = 0.095         # 玉の半径
LEVER_BASE_TOP = 0.235       # レバーのモデル（高さ 1.0）で、台座と軸の境目
LEVER_KNOB_BOTTOM = 0.925    # 軸と元の玉の境目（元の玉は使わず、宝石の球に置き換える）

def to_world(y, z):
    return (y * SCALE + Y_SHIFT, z * SCALE)


def deck_z(y_world):
    (y0, z0), (y1, z1) = to_world(*DECK_FRONT), to_world(*DECK_BACK)
    return z0 + (y_world - y0) / (y1 - y0) * (z1 - z0)


def import_mesh(filename, name, material_name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(os.path.join(TRIPO, filename)))
    new = [o for o in bpy.data.objects if o not in before]
    mesh = [o for o in new if o.type == "MESH"][0]
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = mesh
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=1e-5)
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    mesh.name = name
    mesh.data.name = name
    mesh.data.materials[0].name = material_name
    return mesh


def transform(obj, scale, loc, rot=(0, 0, 0)):
    obj.scale = (scale, scale, scale)
    obj.rotation_euler = rot
    obj.location = loc
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def split(obj, name, pick):
    """pick(面の中心) が真の面を別オブジェクトに切り出して返す。"""
    before = set(bpy.data.objects)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for p in obj.data.polygons:
        p.select = bool(pick(p.center))
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    part = [o for o in bpy.data.objects if o not in before][0]
    part.name = name
    part.data.name = name
    return part


def set_origin(obj, point):
    bpy.context.scene.cursor.location = point
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")


def copy_object(obj, name):
    c = obj.copy()
    c.data = obj.data.copy()
    c.name = name
    c.data.name = name
    bpy.context.scene.collection.objects.link(c)
    return c


def build_body():
    body = import_mesh("stone_shrine_front.glb", "Body", "TripoShrine")
    transform(body, SCALE, (0.0, Y_SHIFT, 0.0))


def build_back_housing():
    """リールの円筒は祠の奥行きより大きく、背面から飛び出す。石の箱で覆う（正面からは見えない）。"""
    y0 = 0.30 * SCALE + Y_SHIFT
    y1 = REEL_R + 0.06
    z0 = 0.20 * SCALE
    z1 = (WIN_Z[0] + WIN_Z[1]) / 2 * SCALE + REEL_R + 0.06
    half_w = WIN_X * SCALE + 0.10
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, (y0 + y1) / 2, (z0 + z1) / 2))
    box = bpy.context.object
    box.scale = (half_w * 2, y1 - y0, z1 - z0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bev = box.modifiers.new("b", "BEVEL")
    bev.width = 0.06
    bev.segments = 2
    bpy.ops.object.modifier_apply(modifier="b")
    base.finish(box, "Back_Housing", base.STONE(), smooth=False)


def build_buttons():
    src = import_mesh("button_tripo.glb", "_button", "TripoButton")
    cap_src = split(src, "_cap", lambda c: math.hypot(c.x, c.y) < BUTTON_CAP_R and c.z > BUTTON_CAP_Z)
    transform(src, BUTTON_SIZE, (0, 0, 0))
    transform(cap_src, BUTTON_SIZE, (0, 0, 0))
    (y0, z0), (y1, z1) = to_world(*DECK_FRONT), to_world(*DECK_BACK)
    tilt = math.atan2(z1 - z0, y1 - y0)
    pitch = WIN_X * 2.0 * SCALE / 3.0
    y = BUTTON_Y * SCALE + Y_SHIFT
    for i, x in enumerate((-pitch, 0.0, pitch)):
        b = copy_object(src, "Button_Base_%d" % i)
        cap = copy_object(cap_src, "Button_Cap_%d" % i)
        b.location = (x, y, deck_z(y) + 0.018)   # 台座の縁が板の上に出る高さ
        b.rotation_euler = (tilt, 0, 0)
        cap.parent = b
        cap.location = (0, 0, 0)
    bpy.data.objects.remove(src)
    bpy.data.objects.remove(cap_src)


def build_lever():
    lever = import_mesh("lever_tripo.glb", "Lever_Base", "TripoLever")
    arm = split(lever, "Lever_Arm", lambda c: c.z > LEVER_BASE_TOP)
    old_knob = split(arm, "_old_knob", lambda c: c.z > LEVER_KNOB_BOTTOM)
    bpy.data.objects.remove(old_knob)
    my, mz = to_world(*LEVER_MOUNT)
    side_x = LEVER_SIDE_X * SCALE
    # 台座: 円形の台座を 90 度倒して右側面に密着させる（上面が +X を向く）
    base_scale = LEVER_BASE_SIZE / 0.71
    thickness = LEVER_BASE_TOP * base_scale
    transform(lever, base_scale, (side_x, my, mz), rot=(0, math.radians(90), 0))
    # 支柱: 根元（境目）が回転中心 = 台座の中心（y, z）に来るように置く
    pivot = Vector((side_x + thickness + LEVER_ARM_GAP, my, mz))
    transform(arm, LEVER_ARM_SCALE, (pivot.x, pivot.y, pivot.z - LEVER_BASE_TOP * LEVER_ARM_SCALE))
    set_origin(arm, pivot)
    # 軸受け: 台座と支柱をつなぐ短い軸（台座側に固定）
    axle = base.cylinder("_axle", 0.05, LEVER_ARM_GAP + 0.07, base.BRASS(),
                         loc=(side_x + thickness + (LEVER_ARM_GAP + 0.07) / 2 - 0.01, my, mz), rot=(0, math.radians(90), 0), verts=24)
    axle.name = "Lever_Axle"
    axle.data.name = "Lever_Axle"
    # 玉: 宝石状の球（面を残した球）
    top = pivot.z + (LEVER_KNOB_BOTTOM - LEVER_BASE_TOP) * LEVER_ARM_SCALE
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=LEVER_KNOB_R, location=(pivot.x, pivot.y, top + LEVER_KNOB_R * 0.6))
    knob = base.finish(bpy.context.object, "Lever_Knob", base.GEM_TEAL(), smooth=False)
    knob.parent = arm
    knob.location = Vector((pivot.x, pivot.y, top + LEVER_KNOB_R * 0.6)) - pivot
    print("lever: pivot=(%.3f, %.3f, %.3f) arm_len=%.3f base_x=%.3f..%.3f" % (
        pivot.x, pivot.y, pivot.z, top - pivot.z, side_x, side_x + thickness))

def main():
    base.reset()
    base._mats.clear()
    build_body()
    build_back_housing()
    build_buttons()
    build_lever()
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", export_apply=True, export_yup=True,
                              export_image_format="JPEG", export_jpeg_quality=88)
    print("exported", os.path.abspath(OUT))
    for o in sorted(bpy.data.objects, key=lambda o: o.name):
        print("  ", o.name, len(o.data.polygons) if o.type == "MESH" else "")
    win_w = WIN_X * 2 * SCALE
    print("layout: reel_r=%.4f reel_y=%.4f win_w=%.4f win_h=%.4f reel_w=%.4f drum_koma=%d label_y=%.4f" % (
        REEL_R, (WIN_Z[0] + WIN_Z[1]) / 2 * SCALE, win_w, WIN_H, (win_w - 0.06) / 3.0, DRUM_KOMA, 0.6 * BUTTON_SIZE + 0.004))


if __name__ == "__main__":
    main()
