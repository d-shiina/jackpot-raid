"""Tripo Studio で生成した筐体（人間から受け取った GLB の軽量化版）に、ボタンとレバーを足して GLB に書き出す。

使い方: python3 tools/blender/build_cabinet_tripo.py      （pip install bpy）
入力: assets/models/tripo/sky_cabinet_tripo.glb（tools/blender/lighten_glb.py で軽量化したもの）
出力: assets/models/slot_cabinet_tripo.glb

- 筐体本体（Body）は Tripo のメッシュとテクスチャをそのまま使う。形は直さない。
- 停止ボタン・レバーは Tripo のモデルに無いので、ここで別オブジェクトとして作る。
- リールの軸が原点の真上（x=0, y=0）に来るように本体を置く。Godot 側の LAYOUTS[&"tripo"] と数値を合わせること。
座標は Blender 流（Z が上、-Y が手前）。単位はメートル。寸法は tools/blender の measure で測った値（モデル幅 1.0 基準）。
"""
import math
import os
import sys

import bpy  # bmesh より先に読み込むこと
import bmesh  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_cabinet as base  # noqa: E402

SRC = os.path.join(HERE, "..", "..", "assets", "models", "tripo", "sky_cabinet_tripo.glb")
OUT = os.path.join(HERE, "..", "..", "assets", "models", "slot_cabinet_tripo.glb")

SCALE = 2.2                 # モデル幅 1.0 → 2.2m
# 以下はモデル基準（幅 1.0）の実測値
WIN_X = 0.315               # 窓の内側の半幅
WIN_Z = (0.255, 0.585)      # 窓の内側の下端・上端
FRAME_FRONT_Y = -0.06       # 窓枠の正面
DECK_FRONT = (-0.33, 0.18)  # 操作台上面の手前（y, z）
DECK_BACK = (-0.09, 0.23)   # 操作台上面の奥（y, z）
SIDE_X = 0.472              # 右側面
LEVER_YZ = (0.045, 0.455)   # 右側面の真鍮の円盤の中心（y, z）

# リール（仮想ドラム 11 コマ）。窓の高さに 3 コマ。
WIN_H = (WIN_Z[1] - WIN_Z[0]) * SCALE
DRUM_KOMA = 11
REEL_R = WIN_H / 3.0 * DRUM_KOMA / (2.0 * math.pi)
REEL_FRONT_INSET = 0.035    # 窓枠の正面からリール表面までの引っ込み
Y_SHIFT = -(FRAME_FRONT_Y * SCALE + REEL_FRONT_INSET + REEL_R)   # リール軸を y=0 にするための移動量


def to_world(y, z):
    return (y * SCALE + Y_SHIFT, z * SCALE)


def deck_z(y_world):
    (y0, z0), (y1, z1) = to_world(*DECK_FRONT), to_world(*DECK_BACK)
    return z0 + (y_world - y0) / (y1 - y0) * (z1 - z0)


def import_body():
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(SRC))
    body = [o for o in bpy.context.selected_objects if o.type == "MESH"][0]
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    body.scale = (SCALE, SCALE, SCALE)
    body.location = (0.0, Y_SHIFT, 0.0)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    body.name = "Body"
    body.data.name = "Body"
    body.data.materials[0].name = "TripoBody"
    for o in list(bpy.data.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    return body


def build_buttons():
    (y0, z0), (y1, z1) = to_world(*DECK_FRONT), to_world(*DECK_BACK)
    tilt = math.atan2(z1 - z0, y1 - y0)
    pitch = WIN_X * 2.0 * SCALE / 3.0
    y = y0 + (y1 - y0) * 0.50
    for i, x in enumerate((-pitch, 0.0, pitch)):
        b = base.cylinder("Button_Base_%d" % i, 0.112, 0.030, base.BRASS(), verts=48, loc=(0, 0, 0.010))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.112, minor_radius=0.015, major_segments=48, minor_segments=10, location=(0, 0, 0.025))
        ring = base.finish(bpy.context.object, "_ring", base.BRASS(), smooth=True)
        b = base.join("Button_Base_%d" % i, [b, ring])
        b.location = (x, y, deck_z(y))
        b.rotation_euler = (tilt, 0, 0)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=16, radius=0.094, location=(0, 0, 0))
        cap = bpy.context.object
        cap.scale = (1.0, 1.0, 0.40)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        bm = bmesh.new()
        bm.from_mesh(cap.data)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, 0.0), plane_no=(0, 0, 1), clear_inner=True)
        bm.to_mesh(cap.data)
        bm.free()
        base.finish(cap, "Button_Cap_%d" % i, base.BUTTON(), smooth=True)
        cap.parent = b
        cap.location = (0, 0, 0.025)


def build_lever():
    ly, lz = to_world(*LEVER_YZ)
    lx = SIDE_X * SCALE
    disc = base.cylinder("Lever_Base", 0.060, 0.07, base.BRASS(), loc=(lx, ly, lz), rot=(0, math.radians(90), 0), verts=40)
    disc.name = "Lever_Base"
    arm = base.cylinder("Lever_Arm", 0.022, 0.50, base.BRASS(), loc=(0, 0, 0.25), verts=20)
    collar = base.cylinder("_collar", 0.036, 0.045, base.BRASS(), loc=(0, 0, 0.48), verts=20)
    arm = base.join("Lever_Arm", [arm, collar])
    arm.location = (lx + 0.060, ly, lz)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.085, location=(0, 0, 0))
    knob = base.finish(bpy.context.object, "Lever_Knob", base.GEM_RED(), smooth=True)
    knob.parent = arm
    knob.location = (0, 0, 0.57)


def main():
    base.reset()
    base._mats.clear()
    import_body()
    build_buttons()
    build_lever()
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", export_apply=True, export_yup=True,
                              export_image_format="JPEG", export_jpeg_quality=88)
    print("exported", os.path.abspath(OUT))
    for o in sorted(bpy.data.objects, key=lambda o: o.name):
        print("  ", o.name, len(o.data.polygons) if o.type == "MESH" else "")
    print("layout: reel_r=%.4f reel_y=%.4f win_w=%.4f win_h=%.4f drum_koma=%d" % (
        REEL_R, (WIN_Z[0] + WIN_Z[1]) / 2 * SCALE, WIN_X * 2 * SCALE, WIN_H, DRUM_KOMA))


if __name__ == "__main__":
    main()
