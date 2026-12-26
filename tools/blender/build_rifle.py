#!/usr/bin/env python3
"""隠しキャラが持つ銃（M4A1）を作り、assets/models/weapons/m4a1.glb へ書き出す。要 bpy。刻印やロゴは入れない。

    python3 tools/blender/build_rifle.py     # 数秒。そのあと --import

寸法は実物に近いメートルで書き、最後に SCALE で全高 1.0 の人物に合わせる。座標は (左, 上, 前)、原点は握り（ピストルグリップ）の芯。
書き出すと、ほかの武器と同じ「Godot の +Y が銃口、+Z が銃の下」になる。
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
from build_weapons import add, material  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "models", "weapons", "m4a1.glb")
SCALE = 0.66
BORE = 0.098      # 銃身の高さ


def prism(name, outline, half, mat, bevel=0.0015, x=0.0):
    """横から見た輪郭 [(前, 上), …] を、左右へ half ずつの厚みにする。"""
    n = len(outline)
    v = [(x + s * half, u, f) for s in (-1, 1) for f, u in outline]
    faces = [tuple(range(n)), tuple(range(n, 2 * n))[::-1]] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return add(name, v, faces, mat, bevel)


def block(name, f0, f1, u0, u1, half, mat, bevel=0.0015, x=0.0):
    return prism(name, [(f0, u0), (f1, u0), (f1, u1), (f0, u1)], half, mat, bevel, x)


def rod(name, f0, f1, r0, r1, mat, u=BORE, x=0.0, n=20, bevel=0.0008):
    v = [(x + r * math.cos(i * math.tau / n), u + r * math.sin(i * math.tau / n), f) for f, r in ((f0, r0), (f1, r1)) for i in range(n)]
    faces = [tuple(range(n)), tuple(range(n, 2 * n))[::-1]] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return add(name, v, faces, mat, bevel)


def rail(name, f0, f1, mat, side):
    """ピカティニーレール。side: 0 上、1 左、2 下、3 右。"""
    a = side * math.pi / 2
    out = []
    for i in range(int((f1 - f0) / 0.0105)):
        f = f0 + 0.0105 * i
        o = block(f"{name}{i}", f, f + 0.0062, 0.0215, 0.0318, 0.0105, mat, 0.0008)
        for v in o.data.vertices:
            x, u = v.co.x, v.co.y
            v.co.x, v.co.y = x * math.cos(a) + u * math.sin(a), BORE - x * math.sin(a) + u * math.cos(a)
        out.append(o)
    return out


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    metal = material("gunmetal", (0.125, 0.132, 0.145), 0.55, 0.40)
    dark = material("polymer", (0.066, 0.069, 0.078), 0.0, 0.55)
    steel = material("steel", (0.30, 0.31, 0.33), 0.9, 0.34)
    brass = material("brass", (0.62, 0.40, 0.13), 0.9, 0.32)
    lens = material("lens", (0.10, 0.02, 0.03), 0.2, 0.08, (1.0, 0.10, 0.06), 1.6)
    # 上下の機関部
    prism("upper", [(-0.070, 0.074), (0.150, 0.074), (0.150, 0.119), (-0.058, 0.119), (-0.070, 0.108)], 0.0175, metal, 0.003)
    prism("lower", [(-0.070, 0.074), (-0.070, 0.052), (-0.026, 0.040), (0.052, 0.040), (0.052, 0.018), (0.128, 0.018), (0.128, 0.040), (0.146, 0.058), (0.146, 0.074)], 0.0155, metal, 0.002)
    block("port", 0.046, 0.108, 0.086, 0.106, 0.0008, steel, 0.0004, -0.0176)     # 右の排莢口と、開いたふた
    prism("cover", [(0.046, 0.085), (0.108, 0.085), (0.108, 0.069), (0.046, 0.069)], 0.0012, dark, 0.0005, -0.0195)
    rod("forward_assist", 0.004, 0.022, 0.0075, 0.0075, metal, 0.103, -0.022, 12)
    block("charging", -0.088, -0.060, 0.1155, 0.1235, 0.020, metal, 0.0015)
    for x, f in ((0.0165, -0.014), (-0.0165, -0.014)):
        prism("selector", [(f - 0.006, 0.050), (f + 0.022, 0.054), (f + 0.022, 0.060), (f - 0.006, 0.062)], 0.0018, steel, 0.0005, x)
    for f in (-0.056, 0.136):
        block("pin", f - 0.0045, f + 0.0045, 0.0565, 0.0655, 0.0172, steel, 0.001)
    # 引き金と用心金
    prism("guard", [(-0.020, 0.040), (-0.016, 0.040), (-0.004, 0.006), (0.046, 0.006), (0.052, 0.018), (0.056, 0.018), (0.050, 0.001), (-0.007, 0.001)], 0.0055, metal, 0.0008)
    prism("trigger", [(0.012, 0.042), (0.020, 0.042), (0.019, 0.026), (0.024, 0.012), (0.019, 0.011), (0.012, 0.025)], 0.0035, steel, 0.0008)
    # 握り
    prism("grip", [(-0.026, 0.046), (0.012, 0.046), (0.009, 0.020), (0.001, 0.012), (-0.002, -0.006), (-0.012, -0.050), (-0.046, -0.044), (-0.032, 0.012)], 0.0125, dark, 0.005)
    # 弾倉（前へゆるく曲がる）と、見えている弾
    front, back = [], []
    for i in range(7):
        t = i / 6
        u, lean = 0.030 - 0.150 * t, 0.030 * t * t
        front.append((0.124 + lean, u + 0.010 * t))
        back.append((0.060 + lean, u))
    prism("magazine", back + front[::-1], 0.0112, metal, 0.0016)
    prism("mag_foot", [(0.086, -0.122), (0.158, -0.111), (0.158, -0.119), (0.086, -0.130)], 0.0135, dark, 0.0015)
    for k in range(3):
        prism("mag_rib", [(0.074 + 0.018 * k + 0.004, 0.006), (0.078 + 0.018 * k + 0.004, 0.006), (0.078 + 0.018 * k + 0.024, -0.106), (0.074 + 0.018 * k + 0.024, -0.106)], 0.0122, metal, 0.0004)
    # 銃床（伸縮式）
    rod("buffer", -0.225, -0.068, 0.0145, 0.0145, metal, BORE - 0.004)
    prism("stock", [(-0.150, 0.114), (-0.262, 0.114), (-0.272, 0.104), (-0.280, -0.016), (-0.262, -0.022), (-0.246, 0.010), (-0.168, 0.052), (-0.146, 0.066)], 0.0165, dark, 0.004)
    prism("butt", [(-0.270, 0.110), (-0.280, 0.108), (-0.289, -0.018), (-0.279, -0.020)], 0.0175, dark, 0.002)
    prism("stock_lever", [(-0.215, 0.030), (-0.160, 0.058), (-0.160, 0.050), (-0.215, 0.020)], 0.008, metal, 0.001)
    # 銃身まわり
    rod("handguard", 0.152, 0.338, 0.0255, 0.0255, dark, n=8, bevel=0.002)
    rod("ring", 0.147, 0.160, 0.0290, 0.0275, metal, n=24)
    rod("cap", 0.334, 0.344, 0.0275, 0.0275, metal, n=24)
    for side in range(4):
        rail(f"rail{side}_", 0.164, 0.330, metal, side)
    rail("top_rail", -0.052, 0.146, metal, 0)
    for o in [o for o in bpy.context.scene.objects if o.name.startswith("top_rail")]:
        for v in o.data.vertices:
            v.co.y -= 0.0055
    rod("barrel", 0.335, 0.470, 0.0098, 0.0088, metal)
    rod("barrel_step", 0.396, 0.420, 0.0112, 0.0112, metal)
    prism("front_sight", [(0.348, 0.104), (0.392, 0.104), (0.378, 0.150), (0.366, 0.150)], 0.0050, metal, 0.0010)
    for x in (-0.0068, 0.0068):
        block("sight_ear", 0.364, 0.380, 0.146, 0.163, 0.0015, metal, 0.0005, x)
    block("gas_block", 0.350, 0.392, 0.082, 0.110, 0.0120, metal, 0.002)
    rod("hider", 0.468, 0.512, 0.0125, 0.0125, metal)
    for k in range(5):
        a = math.tau * k / 5 + math.pi / 2
        rod("hider_slot", 0.476, 0.503, 0.0024, 0.0024, dark, BORE + 0.0118 * math.sin(a), 0.0118 * math.cos(a), 8, 0.0)
    rod("bore", 0.5115, 0.5125, 0.0062, 0.0062, dark)
    # 照準器（ドットサイト）
    block("sight_base", 0.014, 0.076, 0.126, 0.138, 0.0125, metal, 0.0015)
    rod("sight_tube", 0.006, 0.084, 0.0205, 0.0205, dark, 0.158, n=24, bevel=0.002)
    rod("sight_front", 0.0838, 0.0850, 0.0165, 0.0165, lens, 0.158, n=24, bevel=0.0)
    rod("sight_back", 0.0050, 0.0062, 0.0165, 0.0165, lens, 0.158, n=24, bevel=0.0)
    rod("sight_knob", 0.030, 0.050, 0.0080, 0.0080, metal, 0.158, -0.0235, 12)
    # 排莢口からのぞく薬莢
    rod("round", 0.056, 0.098, 0.0042, 0.0042, brass, 0.096, -0.0160, 10)

    objs = list(bpy.context.scene.objects)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
        for v in o.data.vertices:
            v.co *= SCALE
        for p in o.data.polygons:
            p.use_smooth = True
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = "m4a1"
    m = o.modifiers.new("normal", "WEIGHTED_NORMAL")
    m.keep_sharp = True
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
    print("書き出し", os.path.normpath(OUT), os.path.getsize(OUT) // 1024, "KB 三角形", sum(len(p.vertices) - 2 for p in o.data.polygons))


if __name__ == "__main__":
    main()
