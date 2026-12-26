#!/usr/bin/env python3
"""戦闘で主人公が手に持つ武器（運命の剣・骸の大槌）を作り、assets/models/weapons/ へ書き出す。要 bpy。

    python3 tools/blender/build_weapons.py     # 数秒。そのあと --import

刃は +Z（Godot では +Y）、握りが原点、刃の向きは -Y（Godot では +Z）。全高 1.0 の人物に合わせた大きさ。
"""
import math
import os

import bpy
import bmesh  # noqa: E402  bpy のあとでないと読めない

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "weapons")


def material(name, color, metal=0.0, rough=0.5, glow=None, power=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if glow:
        b.inputs["Emission Color"].default_value = (*glow, 1)
        b.inputs["Emission Strength"].default_value = power
    return m


def add(name, verts, faces, mat, bevel=0.0):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES", profile=0.6, clamp_overlap=True)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    return o


def loft(name, rings, mat, bevel=0.0):
    """輪（同じ頂点数の点の並び）を下から上へつなぐ。両端はふさぐ。"""
    n = len(rings[0])
    v = [p for r in rings for p in r]
    f = [tuple(range(n))[::-1], tuple(range(len(v) - n, len(v)))]
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            f.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    return add(name, v, f, mat, bevel)


def diamond(z, w, t, y=0.0):
    # 刃: 前後（Y）に広く、左右（X）に薄い。背（+Y）はやや平ら
    return [(0, y - w, z), (t, y - w * .15, z), (t * .8, y + w * .62, z), (0, y + w * .8, z), (-t * .8, y + w * .62, z), (-t, y - w * .15, z)]


def tube(name, z0, z1, r0, r1, mat, n=10, bevel=0.0):
    return loft(name, [[(r * math.cos(i * math.tau / n), r * math.sin(i * math.tau / n), z) for i in range(n)] for z, r in ((z0, r0), (z1, r1))], mat, bevel)


def box(name, c, s, mat, bevel=0.0):
    x, y, z = c
    a, b, d = (v / 2 for v in s)
    v = [(x + i * a, y + j * b, z + k * d) for k in (-1, 1) for j in (-1, 1) for i in (-1, 1)]
    return add(name, v, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], mat, bevel)


def export(name):
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = bpy.context.scene.objects[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=p, export_format="GLB", export_yup=True)
    print(p, len(o.data.polygons), "面")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def sword():
    reset()
    steel = material("steel", (.42, .62, .62), .55, .28)
    core = material("core", (.10, .75, .66), 0, .3, (.15, 1.0, .85), 2.2)
    gold = material("gold", (.78, .52, .18), .75, .34)
    grip = material("grip", (.10, .07, .06), 0, .8)
    # 刃: 根元が太く、中ほどで絞り、先でふくらんで尖る
    prof = [(.075, .036, .0105), (.11, .044, .0115), (.20, .034, .0100), (.38, .036, .0090), (.50, .043, .0080), (.57, .034, .0060), (.655, .004, .0015)]
    loft("blade", [diamond(z, w, t, -.012 * (z / .65) ** 2) for z, w, t in prof], steel)
    for s in (-1, 1):   # 樋に走る光
        loft("vein", [[(s * (t + .0012), y - w, z), (s * (t + .0012), y + w, z), (s * (t - .004), y + w, z), (s * (t - .004), y - w, z)]
                      for z, w, t, y in ((.10, .006, .0108, .004), (.30, .0045, .0092, .002), (.52, .002, .0066, -.004))], core)
        # 翼の形の鍔
        loft("wing", [[(-.013, s * a, z0), (.013, s * a, z0), (.010, s * a, z1), (-.010, s * a, z1)]
                      for a, z0, z1 in ((.012, .040, .088), (.050, .044, .082), (.082, .060, .092), (.104, .088, .104))], gold, .002)
    tube("collar", .036, .080, .021, .017, gold, 12, .002)
    tube("gem", .046, .070, .0235, .0235, core, 12, .003)
    tube("grip", -.060, .040, .0115, .0125, grip, 10)
    for z in (-.045, -.02, .005, .028):
        tube("wrap", z, z + .006, .0135, .0135, gold, 10)
    tube("pommel", -.085, -.058, .012, .019, gold, 10, .003)
    export("fate_sword")


def hammer():
    reset()
    stone = material("stone", (.085, .075, .11), .1, .55)
    gold = material("gold", (.62, .42, .20), .75, .38)
    core = material("core", (.45, .20, .80), 0, .3, (.62, .28, 1.0), 2.6)
    grip = material("grip", (.09, .06, .05), 0, .8)
    tube("shaft", -.16, .50, .013, .014, grip, 10)
    for z in (-.15, -.05, .05, .16, .30):
        tube("ring", z, z + .014, .018, .018, gold, 10, .002)
    tube("cap", -.19, -.155, .010, .021, gold, 10, .003)
    # 頭: 八角の石の塊。打つ面（-Y）が大きい
    def octo(y, r):
        return [(r * math.cos((i + .5) * math.tau / 8), y, .50 + r * math.sin((i + .5) * math.tau / 8)) for i in range(8)]
    loft("head", [octo(y, r) for y, r in ((-.205, .100), (-.185, .118), (-.10, .108), (-.06, .078), (.06, .074), (.10, .092), (.155, .088), (.20, .030))], stone, .004)
    for y, r in ((-.150, .121), (.075, .092)):
        loft("band", [octo(y, r), octo(y + .022, r)], gold, .002)
    for a in range(4):   # 割れ目からのぞく光
        t = a * math.pi / 2 + math.pi / 4
        loft("rift", [[(r * math.cos(t + d), y, .50 + r * math.sin(t + d)) for d, r in ((-w, .0835), (w, .0835), (w, .06), (-w, .06))]
                      for y, w in ((-.05, .10), (0, .22), (.05, .10))], core)
    loft("face", [octo(-.2065, .052), octo(-.2085, .046)], core)
    export("skull_hammer")


def staff():
    """星読みの杖: 細い柄の先に、三日月の金具が星の結晶を抱く。"""
    reset()
    wood = material("wood", (.16, .10, .07), 0, .7)
    gold = material("gold", (.78, .54, .20), .75, .34)
    core = material("core", (.12, .72, .72), 0, .25, (.20, .95, 1.0), 2.8)
    tube("shaft", -.34, .44, .0105, .0125, wood, 10)
    for z in (-.33, -.10, -.06, .06, .10, .34):
        tube("ring", z, z + .012, .0155, .0155, gold, 10, .002)
    tube("foot", -.38, -.335, .004, .014, gold, 10, .002)
    tube("neck", .43, .475, .013, .024, gold, 12, .003)
    # 三日月: 前後（Y）の面に開いた弧。中ほどが太く、両端は尖る
    rings = []
    for i in range(15):
        a = math.radians(-222 + 264 * i / 14)
        w = .003 + .017 * math.sin(math.pi * i / 14) ** .8
        c = (math.cos(a) * .092, .565 + math.sin(a) * .092)
        u = (math.cos(a), math.sin(a))
        rings.append([(-.008, c[0] - u[0] * w, c[1] - u[1] * w), (.008, c[0] - u[0] * w, c[1] - u[1] * w),
                      (.008, c[0] + u[0] * w, c[1] + u[1] * w), (-.008, c[0] + u[0] * w, c[1] + u[1] * w)])
    loft("crescent", rings, gold, .002)
    # 結晶: 縦に長い八面体と、まわりを巡る小さな星
    def octa(name, y, z, r, h):
        v = [(0, y, z - h), (0, y, z + h)] + [(r * math.cos(k * math.pi / 2), y + r * math.sin(k * math.pi / 2), z) for k in range(4)]
        add(name, v, [(0, 2 + (k + 1) % 4, 2 + k) for k in range(4)] + [(1, 2 + k, 2 + (k + 1) % 4) for k in range(4)], core)
    octa("star", 0, .572, .040, .066)
    for a in (28, 152, 90):
        octa("spark", math.cos(math.radians(a)) * .128, .572 + math.sin(math.radians(a)) * .128, .009, .017)
    export("star_staff")


if __name__ == "__main__":
    sword()
    hammer()
    staff()
