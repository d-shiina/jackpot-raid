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
REEL_R = 0.66          # リール半径
REEL_W = 0.27          # リール幅
REEL_GAP = 0.03        # リールの間隔
REEL_Z = 1.00          # リール中心の高さ
WIN_W = REEL_W * 3 + REEL_GAP * 2 + 0.02
WIN_H = 0.58           # 窓の高さ（3コマぶん）
BODY_X = 0.76          # 筐体の半幅
BODY_FRONT = -0.72     # 前面の y
BODY_BACK = 0.76
BODY_Z0, BODY_Z1 = 0.24, 1.74
WALL = 0.045           # 前面の板厚
DECK_FRONT = -1.20
DECK_H_FRONT, DECK_H_BACK = 0.50, 0.70
BUTTON_Y = -0.95
LEVER_X, LEVER_Y, LEVER_Z = 0.90, -0.46, 0.92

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
def BRASS(): return mat("Brass", (0.80, 0.58, 0.22), metallic=1.0, rough=0.35)
def STONE(): return mat("Stone", (0.32, 0.36, 0.34), rough=0.9)
def GEM_TEAL(): return mat("GemTeal", (0.10, 0.85, 0.75), rough=0.1, emission=(0.1, 0.9, 0.8))
def GEM_RED(): return mat("GemRed", (0.85, 0.08, 0.12), rough=0.1, emission=(0.6, 0.05, 0.08))
def BUTTON(): return mat("ButtonCap", (0.15, 0.85, 0.75), rough=0.2, emission=(0.1, 0.9, 0.8))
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


def build_body():
    body = box("Body", (-BODY_X, BODY_FRONT, BODY_Z0), (BODY_X, BODY_BACK, BODY_Z1), WOOD())
    # リールが入る空洞と、前面の窓
    cavity = box("_cavity", (-WIN_W / 2 - 0.03, BODY_FRONT + WALL, REEL_Z - REEL_R - 0.04),
                 (WIN_W / 2 + 0.03, BODY_BACK - 0.04, REEL_Z + REEL_R + 0.04), WOOD())
    cut(body, cavity)
    window = box("_window", (-WIN_W / 2, BODY_FRONT - 0.1, REEL_Z - WIN_H / 2), (WIN_W / 2, BODY_FRONT + WALL + 0.02, REEL_Z + WIN_H / 2), WOOD())
    cut(body, window)
    add_bevel(body, 0.014)
    # 窓の奥の暗がり（リールの隙間から向こうが見えないように）
    box("Inner", (-WIN_W / 2 - 0.02, 0.55, REEL_Z - REEL_R), (WIN_W / 2 + 0.02, 0.60, REEL_Z + REEL_R), INNER())
    # 前面の鏡板（少しへこんだ濃い板）
    for side, sx in (("L", -1), ("R", 1)):
        x0 = sx * (WIN_W / 2 + 0.07)
        x1 = sx * (BODY_X - 0.07)
        box("Panel_" + side, (min(x0, x1), BODY_FRONT - 0.006, 0.78), (max(x0, x1), BODY_FRONT + 0.01, 1.66), WOOD_DARK(), bevel=0.004)
    box("Panel_Top", (-WIN_W / 2, BODY_FRONT - 0.006, REEL_Z + WIN_H / 2 + 0.07), (WIN_W / 2, BODY_FRONT + 0.01, 1.67), WOOD_DARK(), bevel=0.004)


def build_deck():
    """手前に張り出した操作台。上面は手前へ傾いている。"""
    mesh = bpy.data.meshes.new("Deck")
    x = BODY_X
    yb, yf = BODY_FRONT + 0.02, DECK_FRONT
    verts = [(-x, yb, BODY_Z0), (x, yb, BODY_Z0), (x, yf, BODY_Z0), (-x, yf, BODY_Z0),
             (-x, yb, DECK_H_BACK), (x, yb, DECK_H_BACK), (x, yf, DECK_H_FRONT), (-x, yf, DECK_H_FRONT)]
    faces = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (3, 0, 4, 7)]
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("Deck", mesh)
    bpy.context.collection.objects.link(obj)
    finish(obj, "Deck", WOOD())
    activate(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    add_bevel(obj, 0.014)
    # 操作台の縁の真鍮
    h = lambda y: DECK_H_BACK + (y - yb) / (yf - yb) * (DECK_H_FRONT - DECK_H_BACK)
    tube("Deck_Trim", [(-x + 0.03, yf + 0.03, h(yf + 0.03) + 0.006), (x - 0.03, yf + 0.03, h(yf + 0.03) + 0.006),
                       (x - 0.03, yb - 0.05, h(yb - 0.05) + 0.006), (-x + 0.03, yb - 0.05, h(yb - 0.05) + 0.006)], 0.012, BRASS(), closed=True)


def build_deck_ornaments():
    """操作台の上の飾り（ボタンの間の小さな宝石）。"""
    tilt = math.atan2(DECK_H_BACK - DECK_H_FRONT, (BODY_FRONT + 0.02) - DECK_FRONT)
    for i, x in enumerate((-(REEL_W + REEL_GAP) / 2, (REEL_W + REEL_GAP) / 2)):
        g = gem("Gem_Deck_%d" % i, (x, BUTTON_Y, deck_height(BUTTON_Y) + 0.012), (0.030, 0.045, 0.014), GEM_TEAL())
        g.rotation_euler = (tilt, 0, 0)


def deck_height(y):
    yb, yf = BODY_FRONT + 0.02, DECK_FRONT
    return DECK_H_BACK + (y - yb) / (yf - yb) * (DECK_H_FRONT - DECK_H_BACK)


def build_trim():
    box("Plinth", (-BODY_X - 0.07, DECK_FRONT - 0.07, 0.14), (BODY_X + 0.07, BODY_BACK + 0.05, BODY_Z0), STONE(), bevel=0.02)
    box("Cornice", (-BODY_X - 0.06, BODY_FRONT - 0.07, BODY_Z1), (BODY_X + 0.06, BODY_BACK + 0.04, BODY_Z1 + 0.08), WOOD_DARK(), bevel=0.016)
    tube("Cornice_Trim", [(-BODY_X - 0.05, BODY_FRONT - 0.07, BODY_Z1 + 0.005), (BODY_X + 0.05, BODY_FRONT - 0.07, BODY_Z1 + 0.005)], 0.016, BRASS())
    # 窓枠（角の丸い真鍮の枠）と、リール間の仕切り
    y = BODY_FRONT - 0.012
    tube("Frame", rounded_rect(0, REEL_Z, WIN_W + 0.05, WIN_H + 0.05, 0.06, y), 0.030, BRASS(), closed=True)
    tube("Frame_Outer", rounded_rect(0, REEL_Z, WIN_W + 0.17, WIN_H + 0.17, 0.10, y + 0.004), 0.010, BRASS(), closed=True)
    for side, sx in (("L", -1), ("R", 1)):
        dx = sx * (REEL_W / 2 + REEL_GAP / 2)
        tube("Divider_" + side, [(dx, y + 0.02, REEL_Z - WIN_H / 2), (dx, y + 0.02, REEL_Z + WIN_H / 2)], 0.013, BRASS())
        # 四隅の柱
        px = sx * (BODY_X - 0.005)
        cylinder("Post_" + side, 0.040, BODY_Z1 - 0.70, BRASS(), loc=(px, BODY_FRONT - 0.005, (BODY_Z1 + 0.70) / 2))
        for tag, z in (("Top", BODY_Z1 - 0.10), ("Bottom", 0.80)):
            gem("Gem_Post%s_%s" % (side, tag), (px, BODY_FRONT - 0.05, z), (0.035, 0.022, 0.060), GEM_TEAL())
        # 有効ラインを示す宝石（窓の左右）
        gem("LineGem_" + side, (sx * (WIN_W / 2 + 0.035), BODY_FRONT - 0.045, REEL_Z), (0.050, 0.026, 0.034), GEM_TEAL(), rot=(0, 0, 0))
    gem("Gem_Top", (0, BODY_FRONT - 0.05, REEL_Z + WIN_H / 2 + 0.20), (0.060, 0.030, 0.075), GEM_TEAL())
    tube("Gem_Top_Setting", rounded_rect(0, REEL_Z + WIN_H / 2 + 0.20, 0.17, 0.20, 0.07, BODY_FRONT - 0.012), 0.009, BRASS(), closed=True)


def build_vines():
    """前面左右の鏡板を這う真鍮の蔓と葉。"""
    for side, sx in (("L", -1), ("R", 1)):
        parts = []
        y = BODY_FRONT - 0.012
        for strand in range(2):
            pts = []
            for i in range(41):
                t = i / 40
                x = sx * (WIN_W / 2 + 0.07 + (BODY_X - WIN_W / 2 - 0.14) * (0.5 + 0.38 * math.sin(t * math.tau * (1.25 + 0.5 * strand) + strand * 2.0)))
                z = 0.84 + 0.78 * t
                pts.append((x, y, z))
            parts.append(tube("_vine", pts, 0.007 - 0.002 * strand, BRASS()))
            for i in range(4, 40, 5):
                t = i / 40
                x, _, z = pts[i]
                d = sx * (1 if (i // 5 + strand) % 2 == 0 else -1)
                bpy.ops.mesh.primitive_circle_add(vertices=6, radius=1.0, fill_type="NGON", location=(0, 0, 0))
                leaf = bpy.context.object
                leaf.scale = (0.016, 0.034 - 0.012 * t, 1.0)
                leaf.rotation_euler = (math.radians(90), 0, 0)
                bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
                leaf.rotation_euler = (0, d * math.radians(55), 0)
                leaf.location = (x + d * 0.026, y - 0.004, z + 0.018)
                bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
                finish(leaf, "_leaf", BRASS())
                parts.append(leaf)
        join("Vine_" + side, parts)


def build_buttons():
    tilt = math.atan2(DECK_H_BACK - DECK_H_FRONT, (BODY_FRONT + 0.02) - DECK_FRONT)
    for i, x in enumerate((-(REEL_W + REEL_GAP), 0.0, REEL_W + REEL_GAP)):
        loc = (x, BUTTON_Y, deck_height(BUTTON_Y))
        base = cylinder("Button_Base_%d" % i, 0.125, 0.045, BRASS(), apply=False)
        bpy.ops.mesh.primitive_torus_add(major_radius=0.125, minor_radius=0.018, major_segments=40, minor_segments=10, location=(0, 0, 0.022))
        ring = finish(bpy.context.object, "_ring", BRASS(), smooth=True)
        base = join("Button_Base_%d" % i, [base, ring])
        base.location = loc
        base.rotation_euler = (tilt, 0, 0)
        # キャップ（押すと沈む。原点は台座の上面）
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=12, radius=0.102, location=(0, 0, 0))
        cap = bpy.context.object
        cap.scale = (1.0, 1.0, 0.42)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        bm = bmesh.new()
        bm.from_mesh(cap.data)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, -0.012), plane_no=(0, 0, 1), clear_inner=True)
        bm.to_mesh(cap.data)
        bm.free()
        finish(cap, "Button_Cap_%d" % i, BUTTON(), smooth=True)
        cap.parent = base
        cap.location = (0, 0, 0.040)


def build_lever():
    base = cylinder("Lever_Base", 0.15, 0.10, BRASS(), loc=(LEVER_X, LEVER_Y, LEVER_Z), rot=(0, math.radians(90), 0), verts=40)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.15, minor_radius=0.018, major_segments=48, minor_segments=10,
                                     location=(LEVER_X + 0.05, LEVER_Y, LEVER_Z), rotation=(0, math.radians(90), 0))
    ring = finish(bpy.context.object, "_ring", BRASS(), smooth=True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    cap = cylinder("_cap", 0.06, 0.14, BRASS(), loc=(LEVER_X + 0.02, LEVER_Y, LEVER_Z), rot=(0, math.radians(90), 0))
    join("Lever_Base", [base, ring, cap])
    # 腕（原点が回転軸。上へ伸びる）
    arm = cylinder("Lever_Arm", 0.030, 0.52, BRASS(), loc=(0, 0, 0.26), apply=True)
    collar = cylinder("_collar", 0.045, 0.05, BRASS(), loc=(0, 0, 0.50), apply=True)
    arm = join("Lever_Arm", [arm, collar])
    arm.location = (LEVER_X + 0.07, LEVER_Y, LEVER_Z)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.10, location=(0, 0, 0))
    knob = finish(bpy.context.object, "Lever_Knob", GEM_RED())
    knob.parent = arm
    knob.location = (0, 0, 0.61)


def build_coins():
    parts = []
    for sx, n in ((-0.56, 7), (-0.44, 4), (0.52, 6)):
        for i in range(n):
            c = cylinder("_coin", 0.048, 0.013, BRASS(), verts=20,
                         loc=(sx + random.uniform(-0.006, 0.006), -0.30 + random.uniform(-0.006, 0.006), BODY_Z1 + 0.08 + 0.0065 + i * 0.0135))
            parts.append(c)
    join("Coins", parts)


def main():
    reset()
    build_body()
    build_deck()
    build_trim()
    build_vines()
    build_buttons()
    build_deck_ornaments()
    build_lever()
    build_coins()
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", export_apply=True, export_yup=True)
    print("exported", os.path.abspath(OUT))
    for o in sorted(bpy.data.objects, key=lambda o: o.name):
        print("  ", o.name, len(o.data.polygons) if o.type == "MESH" else "")


if __name__ == "__main__":
    main()
