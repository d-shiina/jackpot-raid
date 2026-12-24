"""スロット筐体の3Dモデルを生成して GLB に書き出す。

使い方（Blender 本体がある場合）:
    blender --background --python tools/blender/build_cabinet.py
使い方（pip install bpy の場合）:
    python3 tools/blender/build_cabinet.py

出力: assets/models/slot_cabinet.glb
寸法は下の定数を変えて再生成できる。リールの円筒そのものは Godot 側で生成する
（コマ数が実行時に変わるため）。ここで作るのは筐体・枠・ボタン・レバー・装飾。

部品はすべて独立したオブジェクト（変形演出や個別の発光のため）。
マテリアルは名前だけが意味を持ち、Godot 側（Cabinet3D）がトゥーン調のものに差し替える。
座標は Blender 流（Z が上、-Y が手前）。単位はメートル。
"""
import math
import os
import random

import bpy  # bmesh / mathutils より先に読み込むこと（pip 版 bpy の制約）
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

# ---- 寸法（Godot 側の Cabinet3D の定数と合わせること） ----
REEL_R = 0.86          # リール半径
REEL_W = 0.34          # リール幅
REEL_GAP = 0.05        # リールの間隔（真鍮の帯が入る）
REEL_Z = 1.12          # リール中心の高さ
WIN_W = REEL_W * 3 + REEL_GAP * 2 + 0.05
WIN_H = 0.80           # 窓の高さ（3コマぶん）
BODY_X = 0.86          # 筐体の半幅
BODY_FRONT = -0.90     # 前面の y
BODY_BACK = 0.96
BODY_Z0, BODY_Z1 = 0.22, 1.74
WALL = 0.06            # 前面の石の厚み
DECK_FRONT = -1.44
DECK_H_FRONT, DECK_H_BACK = 0.50, 0.66
BUTTON_Y = -1.17
LEVER_X, LEVER_Y, LEVER_Z = 1.10, -1.06, 0.74

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "models", "slot_cabinet.glb")

random.seed(7)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


_mats = {}


def mat(name, color, metallic=0.0, rough=0.6, emission=None):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 1.0
    _mats[name] = m
    return m


def WOOD(): return mat("Wood", (0.23, 0.12, 0.07))
def WOOD_DARK(): return mat("WoodDark", (0.12, 0.06, 0.04))
def BRASS(): return mat("Brass", (0.70, 0.58, 0.30), metallic=1.0, rough=0.45)
def STONE(): return mat("Stone", (0.80, 0.76, 0.66), rough=0.9)
def MOSS(): return mat("Moss", (0.42, 0.55, 0.25), rough=1.0)
def CLOTH(): return mat("Cloth", (0.50, 0.48, 0.62), rough=1.0)
def GEM_TEAL(): return mat("GemTeal", (0.55, 0.90, 0.78), rough=0.1, emission=(0.3, 0.9, 0.75))
def GEM_RED(): return mat("GemRed", (0.80, 0.28, 0.16), rough=0.2)
def BUTTON(): return mat("ButtonCap", (0.62, 0.92, 0.84), rough=0.2, emission=(0.3, 0.9, 0.75))
def INNER(): return mat("Inner", (0.02, 0.03, 0.03))


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def finish(obj, name, material, smooth=False):
    obj.name = name
    obj.data.name = name
    obj.data.materials.clear()
    obj.data.materials.append(material)
    for p in obj.data.polygons:
        p.use_smooth = smooth
    return obj


def box(name, lo, hi, material, bevel=0.0):
    lo, hi = Vector(lo), Vector(hi)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(lo + hi) / 2)
    obj = bpy.context.object
    obj.scale = hi - lo
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    finish(obj, name, material)
    if bevel > 0:
        add_bevel(obj, bevel)
    return obj


def add_bevel(obj, width, segments=2):
    activate(obj)
    mod = obj.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(40)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def cut(obj, cutter):
    activate(obj)
    mod = obj.modifiers.new("cut", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.object = cutter
    mod.solver = "EXACT"
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter, do_unlink=True)


def cylinder(name, radius, depth, material, loc=(0, 0, 0), rot=(0, 0, 0), verts=32, smooth=True, apply=True):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.object
    if apply:
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    finish(obj, name, material, smooth)
    if smooth:
        # 側面はなめらか、ふたとの境目は角を立てる
        for p in obj.data.polygons:
            p.use_smooth = len(p.vertices) == 4
    return obj


def tube(name, points, radius, material, closed=False, resolution=6):
    """点列をつないだ丸パイプ。"""
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = resolution
    sp = curve.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for p, co in zip(sp.points, points):
        p.co = (*co, 1.0)
    sp.use_cyclic_u = closed
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    activate(obj)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.object
    return finish(obj, name, material, smooth=True)


def rounded_rect(cx, cz, w, h, r, y, steps=6):
    pts = []
    corners = [(cx + w / 2 - r, cz + h / 2 - r, 0), (cx - w / 2 + r, cz + h / 2 - r, 90),
               (cx - w / 2 + r, cz - h / 2 + r, 180), (cx + w / 2 - r, cz - h / 2 + r, 270)]
    for ox, oz, a0 in corners:
        for i in range(steps + 1):
            a = math.radians(a0 + 90 * i / steps)
            pts.append((ox + r * math.cos(a), y, oz + r * math.sin(a)))
    return pts


def gem(name, loc, size, material, rot=(0, 0, 0)):
    """面取りされた宝石（上下に尖った八面体）。原点は中心。"""
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=1.0, radius2=0.0, depth=1.0, location=(0, 0, 0.5))
    top = bpy.context.object
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=1.0, radius2=0.0, depth=1.0, location=(0, 0, -0.5), rotation=(math.pi, 0, 0))
    bottom = bpy.context.object
    activate(top)
    bottom.select_set(True)
    bpy.ops.object.join()
    obj = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.001)
    bpy.ops.mesh.delete_loose()
    bpy.ops.object.mode_set(mode="OBJECT")
    # 向かい合うふたの面（円錐の底）を消す
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if len(f.verts) > 4], context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    obj.scale = Vector(size)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.location = loc
    obj.rotation_euler = rot
    return finish(obj, name, material)


def join(name, objs, material=None):
    activate(objs[0])
    for o in objs[1:]:
        o.select_set(True)
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    obj.data.name = name
    return obj


def blob(name, loc, size, material, seed=0):
    """ごつごつした塊（苔・石のかけら用）。"""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.0, location=(0, 0, 0))
    obj = bpy.context.object
    rnd = random.Random(seed)
    for v in obj.data.vertices:
        v.co *= 0.82 + 0.36 * rnd.random()
    obj.scale = Vector(size)
    obj.location = loc
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return finish(obj, name, material, smooth=True)


def build_body():
    """石造りの本体。前面に窓、上にゆるいアーチ、左右に太い石柱。"""
    body = box("Body", (-BODY_X, BODY_FRONT, BODY_Z0), (BODY_X, BODY_BACK, BODY_Z1), STONE())
    cavity = box("_cavity", (-WIN_W / 2 - 0.03, BODY_FRONT + WALL, REEL_Z - REEL_R - 0.05),
                 (WIN_W / 2 + 0.03, BODY_BACK - 0.04, BODY_Z1 + 0.5), STONE())
    cut(body, cavity)
    window = box("_window", (-WIN_W / 2, BODY_FRONT - 0.3, REEL_Z - WIN_H / 2), (WIN_W / 2, BODY_FRONT + WALL + 0.02, REEL_Z + WIN_H / 2), STONE())
    cut(body, window)
    add_bevel(body, 0.02)
    box("Inner", (-WIN_W / 2 - 0.02, 0.55, REEL_Z - REEL_R), (WIN_W / 2 + 0.02, 0.60, REEL_Z + REEL_R), INNER())
    # アーチ形の上部（つぶした円柱の上半分が本体の上にのぞく）
    arch = cylinder("Arch", 1.0, BODY_BACK - BODY_FRONT + 0.10, STONE(), loc=(0, 0, 0), rot=(math.radians(90), 0, 0), verts=40)
    arch.scale = (BODY_X + 0.07, 1.0, 0.30)
    arch.location = (0, (BODY_FRONT + BODY_BACK) / 2 - 0.03, BODY_Z1 - 0.04)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bm = bmesh.new()
    bm.from_mesh(arch.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, BODY_Z1 - 0.06), plane_no=(0, 0, 1), clear_inner=True)
    bmesh.ops.holes_fill(bm, edges=bm.edges[:])
    bm.to_mesh(arch.data)
    bm.free()
    for p in arch.data.polygons:
        p.use_smooth = False
    # 窓の上のまぐさ石（アーチの下の帯）
    box("Lintel", (-WIN_W / 2 - 0.10, BODY_FRONT - 0.05, REEL_Z + WIN_H / 2 + 0.01), (WIN_W / 2 + 0.10, BODY_FRONT + 0.02, REEL_Z + WIN_H / 2 + 0.13), STONE(), bevel=0.015)
    # 左右の石柱（少し前へ出る。上下に段）
    for side, sx in (("L", -1), ("R", 1)):
        x0 = sx * (WIN_W / 2 + 0.015)
        x1 = sx * (BODY_X + 0.07)
        lo, hi = min(x0, x1), max(x0, x1)
        box("Pillar_" + side, (lo, BODY_FRONT - 0.09, 0.62), (hi, BODY_FRONT + 0.03, BODY_Z1 - 0.02), STONE(), bevel=0.025)
        box("Pillar_Cap_" + side, (lo - 0.02, BODY_FRONT - 0.11, BODY_Z1 - 0.10), (hi + 0.02, BODY_FRONT + 0.03, BODY_Z1 - 0.01), STONE(), bevel=0.02)
        box("Pillar_Foot_" + side, (lo - 0.02, BODY_FRONT - 0.11, 0.62), (hi + 0.02, BODY_FRONT + 0.03, 0.74), STONE(), bevel=0.02)
        # 柱の飾り: 葉の形の真鍮象嵌と、羽の形のガラス
        cx = (lo + hi) / 2
        parts = []
        for k, (dz, ang) in enumerate(((0.0, 0), (0.07, 35), (0.07, -35), (0.15, 0))):
            bpy.ops.mesh.primitive_circle_add(vertices=6, radius=1.0, fill_type="NGON", location=(0, 0, 0))
            leaf = bpy.context.object
            leaf.scale = (0.014, 0.040, 1.0)
            leaf.rotation_euler = (math.radians(90), 0, 0)
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
            leaf.rotation_euler = (0, math.radians(ang), 0)
            leaf.location = (cx + 0.030 * math.sin(math.radians(ang)), BODY_FRONT - 0.093, 0.86 + dz)
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            parts.append(finish(leaf, "_leaf", BRASS()))
        join("Inlay_" + side, parts)
        gem("LineGem_" + side, (cx, BODY_FRONT - 0.10, REEL_Z + 0.16), (0.060, 0.022, 0.085), GEM_TEAL())
    # 苔
    spots = [(-BODY_X + 0.12, BODY_FRONT + 0.06, BODY_Z1 + 0.09, 0.17, 0.15, 0.07), (-0.48, BODY_FRONT + 0.03, BODY_Z1 + 0.19, 0.13, 0.11, 0.055),
             (BODY_X - 0.16, BODY_FRONT + 0.05, BODY_Z1 + 0.10, 0.14, 0.13, 0.06), (0.52, BODY_FRONT + 0.02, BODY_Z1 + 0.18, 0.09, 0.09, 0.045),
             (-BODY_X - 0.03, BODY_FRONT - 0.06, 0.76, 0.10, 0.08, 0.035), (BODY_X + 0.02, BODY_FRONT - 0.05, 0.75, 0.08, 0.08, 0.03)]
    parts = [blob("_moss", (x, y, z), (sx, sy, sz), MOSS(), seed=i) for i, (x, y, z, sx, sy, sz) in enumerate(spots)]
    join("Moss", parts)


def build_sun():
    """アーチ正面の真鍮の象嵌（半円の太陽と放射線）。"""
    y = BODY_FRONT - 0.10
    z0 = REEL_Z + WIN_H / 2 + 0.145
    parts = []
    pts = [(0.11 * math.cos(math.radians(a)), y, z0 + 0.11 * math.sin(math.radians(a))) for a in range(0, 181, 12)]
    parts.append(tube("_sun", pts, 0.012, BRASS()))
    for a in range(15, 180, 25):
        r0, r1 = 0.14, 0.20 if a % 50 == 15 else 0.24
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        parts.append(tube("_ray", [(r0 * ca, y, z0 + r0 * sa * 0.8), (r1 * ca, y, z0 + r1 * sa * 0.8)], 0.009, BRASS()))
    join("Sun_Inlay", parts)


def build_bands():
    """リールの間と両端を巻く真鍮の帯（リールと同心の輪）。"""
    xs = [-(REEL_W * 1.5 + REEL_GAP + 0.02), -(REEL_W + REEL_GAP) / 2, (REEL_W + REEL_GAP) / 2, REEL_W * 1.5 + REEL_GAP + 0.02]
    for i, x in enumerate(xs):
        ring = cylinder("Band_%d" % i, REEL_R + 0.018, REEL_GAP - 0.012, BRASS(), loc=(x, 0, REEL_Z), rot=(0, math.radians(90), 0), verts=56)
        bpy.ops.mesh.primitive_torus_add(major_radius=REEL_R + 0.018, minor_radius=0.012, major_segments=56, minor_segments=8,
                                         location=(x, 0, REEL_Z), rotation=(0, math.radians(90), 0))
        rim = finish(bpy.context.object, "_rim", BRASS(), smooth=True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        join("Band_%d" % i, [ring, rim])
    # 窓の下の真鍮の敷居
    box("Sill", (-WIN_W / 2 - 0.02, BODY_FRONT - 0.075, REEL_Z - WIN_H / 2 - 0.035), (WIN_W / 2 + 0.02, BODY_FRONT + 0.02, REEL_Z - WIN_H / 2 + 0.005), BRASS(), bevel=0.01)


def deck_height(y):
    yb, yf = BODY_FRONT + 0.02, DECK_FRONT
    return DECK_H_BACK + (y - yb) / (yf - yb) * (DECK_H_FRONT - DECK_H_BACK)


def build_deck():
    """手前に張り出した濃い木の操作台。上面は手前へ傾いている。左右は石の袖。"""
    mesh = bpy.data.meshes.new("Deck")
    x = WIN_W / 2 + 0.10
    yb, yf = BODY_FRONT + 0.02, DECK_FRONT
    verts = [(-x, yb, BODY_Z0), (x, yb, BODY_Z0), (x, yf, BODY_Z0), (-x, yf, BODY_Z0),
             (-x, yb, DECK_H_BACK), (x, yb, DECK_H_BACK), (x, yf, DECK_H_FRONT), (-x, yf, DECK_H_FRONT)]
    faces = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (3, 0, 4, 7)]
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("Deck", mesh)
    bpy.context.collection.objects.link(obj)
    finish(obj, "Deck", WOOD_DARK())
    activate(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    add_bevel(obj, 0.012)
    tube("Deck_Trim", [(-x + 0.02, yf + 0.02, deck_height(yf + 0.02) + 0.004), (x - 0.02, yf + 0.02, deck_height(yf + 0.02) + 0.004),
                       (x - 0.02, yb - 0.06, deck_height(yb - 0.06) + 0.004), (-x + 0.02, yb - 0.06, deck_height(yb - 0.06) + 0.004)], 0.014, BRASS(), closed=True, resolution=2)
    for side, sx in (("L", -1), ("R", 1)):
        x0, x1 = sx * x, sx * (BODY_X + 0.09)
        box("Deck_Side_" + side, (min(x0, x1), yf + 0.05, 0.14), (max(x0, x1), yb, 0.64), STONE(), bevel=0.03)
        # 操作台の前に垂れる布
        cx = sx * 0.36
        box("Cloth_" + side, (cx - 0.13, yf - 0.012, 0.16), (cx + 0.13, yf + 0.004, DECK_H_FRONT - 0.03), CLOTH())
    box("Plinth", (-BODY_X - 0.12, DECK_FRONT - 0.02, 0.10), (BODY_X + 0.12, BODY_BACK + 0.05, BODY_Z0), STONE(), bevel=0.02)
    # ボタンの間の真鍮の葉飾り
    tilt = math.atan2(DECK_H_BACK - DECK_H_FRONT, (BODY_FRONT + 0.02) - DECK_FRONT)
    for i, bx in enumerate((-(REEL_W + REEL_GAP) / 2, (REEL_W + REEL_GAP) / 2)):
        parts = []
        for ang in (-40, 0, 40):
            bpy.ops.mesh.primitive_circle_add(vertices=6, radius=1.0, fill_type="NGON", location=(0, 0, 0))
            leaf = bpy.context.object
            leaf.scale = (0.010, 0.030, 1.0)
            leaf.rotation_euler = (0, 0, math.radians(ang))
            leaf.location = (-0.022 * math.sin(math.radians(ang)), 0.02 * math.cos(math.radians(ang)), 0)
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            parts.append(finish(leaf, "_leaf", BRASS()))
        o = join("Deck_Leaf_%d" % i, parts)
        o.location = (bx, BUTTON_Y, deck_height(BUTTON_Y) + 0.004)
        o.rotation_euler = (tilt, 0, 0)


def build_buttons():
    """八角形の水晶ボタン。台座は真鍮。文字（J / K / L）は Godot 側で載せる。"""
    tilt = math.atan2(DECK_H_BACK - DECK_H_FRONT, (BODY_FRONT + 0.02) - DECK_FRONT)
    turn = math.radians(22.5)
    for i, x in enumerate((-(REEL_W + REEL_GAP), 0.0, REEL_W + REEL_GAP)):
        loc = (x, BUTTON_Y, deck_height(BUTTON_Y))
        base = cylinder("Button_Base_%d" % i, 0.150, 0.05, BRASS(), verts=8, smooth=False, rot=(0, 0, turn), loc=(0, 0, 0.010))
        add_bevel(base, 0.012, segments=1)
        base.location = loc
        base.rotation_euler = (tilt, 0, 0)
        # キャップ（押すと沈む。原点は底面）
        cap = cylinder("Button_Cap_%d" % i, 0.122, 0.055, BUTTON(), verts=8, smooth=False, rot=(0, 0, turn), loc=(0, 0, 0.0275))
        add_bevel(cap, 0.022, segments=1)
        cap.parent = base
        cap.location = (0, 0, 0.030)


def build_lever():
    """右側のレバー。真鍮の箱形の軸受けから腕が伸び、先に赤い玉。"""
    box("Lever_Mount", (BODY_X + 0.05, LEVER_Y - 0.16, 0.14), (LEVER_X + 0.14, LEVER_Y + 0.16, LEVER_Z - 0.10), STONE(), bevel=0.03)
    base = box("Lever_Base", (LEVER_X - 0.10, LEVER_Y - 0.13, LEVER_Z - 0.13), (LEVER_X + 0.10, LEVER_Y + 0.13, LEVER_Z + 0.10), BRASS(), bevel=0.04)
    hub = cylinder("_hub", 0.085, 0.24, BRASS(), loc=(LEVER_X, LEVER_Y, LEVER_Z), rot=(0, math.radians(90), 0), verts=24)
    join("Lever_Base", [base, hub])
    arm = cylinder("Lever_Arm", 0.026, 0.50, BRASS(), loc=(0, 0, 0.25), apply=True, verts=12)
    collar = cylinder("_collar", 0.042, 0.05, BRASS(), loc=(0, 0, 0.48), apply=True, verts=12)
    arm = join("Lever_Arm", [arm, collar])
    arm.location = (LEVER_X, LEVER_Y, LEVER_Z)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=0.105, location=(0, 0, 0))
    knob = finish(bpy.context.object, "Lever_Knob", GEM_RED(), smooth=True)
    knob.parent = arm
    knob.location = (0, 0, 0.60)


def main():
    reset()
    build_body()
    build_sun()
    build_bands()
    build_deck()
    build_buttons()
    build_lever()
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", export_apply=True, export_yup=True)
    print("exported", os.path.abspath(OUT))
    for o in sorted(bpy.data.objects, key=lambda o: o.name):
        print("  ", o.name, len(o.data.polygons) if o.type == "MESH" else "")


if __name__ == "__main__":
    main()
