"""原画（sky_cabinet.png）を正面から投影して貼る筐体モデルを生成し、GLB に書き出す。

使い方: python3 tools/blender/build_cabinet_sky.py      （pip install bpy）
    または blender --background --python tools/blender/build_cabinet_sky.py
出力: assets/models/slot_cabinet_sky.glb
外形は tools/blender/sky_cabinet_outline.json（extract_outline.py が原画から作る）を使う。

考え方:
- 形は原画の輪郭をそのまま板にして奥へ押し出し、角を丸める。
- UV は「原画のどの画素か」をそのまま使う正面投影。部品ごとに原画上の範囲（px）を決めてある。
- 正面を向いていない面（側面・上面・背面）は、原画の中の無地に近い部分（石・木・真鍮）を引き伸ばして貼る。
- 部品はすべて別オブジェクト。マテリアル名 Painted は Godot 側で原画を貼る専用シェーダーに差し替わる。
座標は Blender 流（Z が上、-Y が手前）。単位はメートル。
"""
import json
import math
import os
import sys

import bpy  # bmesh より先に読み込むこと
import bmesh  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_cabinet as base  # noqa: E402  共通の部品づくり（box / cylinder / finish など）

OUT = os.path.join(HERE, "..", "..", "assets", "models", "slot_cabinet_sky.glb")
OUTLINE = json.load(open(os.path.join(HERE, "sky_cabinet_outline.json")))

IMG_W, IMG_H = OUTLINE["image_size"]
S = 0.0016            # 1px あたりのメートル
BASE_PY = 1073        # 原画で床に当たる高さ
CX = OUTLINE["center_x"]

# ---- 原画上の範囲（px） ----
WIN_IN = (232, 245, 1135, 682)      # 窓の内側（x0, y0, x1, y1）
WIN_OUT = (195, 210, 1170, 710)     # 窓枠の外側
BODY_HOLE = (214, 228, 1152, 697)   # 本体に開ける穴（枠の下に隠れる大きさ）
DECK_BACK = (88, 1232, 712)         # 操作台の上面・奥の辺（x0, x1, y）
DECK_FRONT = (52, 1245, 838)        # 操作台の上面・手前の辺
RIM_BOTTOM = 885                    # 操作台の縁（真鍮の帯）の下端
APRON = (95, 885, 1240, 990)        # 台座の正面
FOOT_L = (83, 890, 215, 1073)
FOOT_R = (1113, 890, 1247, 1073)
GEM = (700, 108, 33)                # 中央の宝石（中心 x, y, 半径）
PATCH_STONE = (1268, 270, 1312, 600)
PATCH_WOOD = (320, 745, 1000, 815)
PATCH_DARK = (300, 300, 1000, 600)
PATCH_BRASS = (203, 300, 224, 620)

# ---- 立体の寸法（Godot 側 Cabinet3D の sky レイアウトと合わせること） ----
REEL_R = 0.445        # リールの見かけの半径（12コマぶんの円筒。slot_stage の drum_koma と対応）
FRONT = -(REEL_R + 0.035)   # 本体正面の y
BODY_DEPTH = 1.02
DECK_DEPTH = 0.62     # 操作台の奥行き
LEVER_POS = (0.99, FRONT + 0.30, 1.06)


def zpx(py):
    return (BASE_PY - py) * S


def xpx(px, cx=CX):
    return (px - cx) * S


def PAINTED():
    return base.mat("Painted", (0.85, 0.78, 0.62))


def rounded_rect_px(rect, r, steps=7):
    x0, y0, x1, y1 = rect
    pts = []
    for ox, oy, a0 in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for i in range(steps + 1):
            a = math.radians(a0 + 90 * i / steps)
            pts.append((ox + r * math.cos(a), oy + r * math.sin(a)))
    return pts


def body_outline_px(bottom_py):
    left = [tuple(p) for p in OUTLINE["left_half"]]
    left[0] = (left[0][0], bottom_py)
    pts = [(left[0][0], bottom_py)] + left[1:]
    right = [(2 * CX - x, y) for x, y in reversed(left[:-1])]
    return pts + right


def plate(name, outline_px, holes_px, y_front, thickness, bevel, side_patch, cx=CX):
    """px の輪郭から、正面が平らな板（厚み付き）を作る。holes_px は開口部の輪郭のリスト。"""
    bm = bmesh.new()
    edges = []
    for loop in [outline_px] + list(holes_px):
        vs = [bm.verts.new((xpx(x, cx), y_front, zpx(y))) for x, y in loop]
        for i in range(len(vs)):
            edges.append(bm.edges.new((vs[i], vs[(i + 1) % len(vs)])))
    bmesh.ops.triangle_fill(bm, edges=edges, use_beauty=True)
    bm.faces.ensure_lookup_table()
    res = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
    moved = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=moved, vec=(0, thickness, 0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    base.finish(obj, name, PAINTED())
    if bevel > 0:
        base.add_bevel(obj, bevel, segments=3)
    project_uv(obj, side_patch, cx)
    smooth_by_angle(obj)
    return obj


def smooth_by_angle(obj):
    for p in obj.data.polygons:
        p.use_smooth = True
    base.activate(obj)
    try:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
    except Exception:
        pass


def project_uv(obj, side_patch, cx=CX, top_map=None):
    """正面を向いた面は原画をそのまま投影。それ以外は side_patch（原画の無地の部分）を貼る。
    top_map を渡すと、上を向いた面にはその関数（(x, y, z) → (px, py)）を使う。"""
    mesh = obj.data
    uv = mesh.uv_layers.new(name="UVMap") if not mesh.uv_layers else mesh.uv_layers[0]
    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    x0, x1, y0, y1, z0, z1 = min(xs), max(xs), min(ys), max(ys), min(zs), max(zs)
    px0, py0, px1, py1 = side_patch
    for poly in mesh.polygons:
        n = poly.normal
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            if top_map and n.z > 0.45:
                px, py = top_map(co.x, co.y, co.z)
            elif n.y < -0.35:
                px, py = cx + co.x / S, BASE_PY - co.z / S
            else:
                # 側面・上面・背面: 奥行き（または横）と高さで無地の部分を引き伸ばす
                u = (co.y - y0) / max(y1 - y0, 1e-6) if abs(n.x) > abs(n.z) else (co.x - x0) / max(x1 - x0, 1e-6)
                v = (z1 - co.z) / max(z1 - z0, 1e-6) if abs(n.z) < 0.7 else (co.y - y0) / max(y1 - y0, 1e-6)
                px, py = px0 + u * (px1 - px0), py0 + v * (py1 - py0)
            uv.data[li].uv = (px / IMG_W, 1.0 - py / IMG_H)


def build_body():
    hole = rounded_rect_px(BODY_HOLE, 60)
    plate("Body", body_outline_px(1000), [hole], FRONT, BODY_DEPTH, 0.055, PATCH_STONE)
    # 窓の奥の暗がり
    x0, y0, x1, y1 = WIN_IN
    inner = base.box("Inner", (xpx(x0) - 0.05, 0.46, zpx(y1) - 0.05), (xpx(x1) + 0.05, 0.50, zpx(y0) + 0.05), base.INNER())
    return inner


def build_frame():
    plate("Reel_Frame", rounded_rect_px(WIN_OUT, 72), [rounded_rect_px(WIN_IN, 50)], FRONT - 0.035, 0.11, 0.014, PATCH_DARK)


def build_ornaments():
    # 上部装飾（太陽の紋）
    cx_o, cy_o = 700, 120
    pts = [(cx_o + 128 * math.cos(math.radians(a)), cy_o - 98 * math.sin(math.radians(a))) for a in range(0, 360, 12)]
    plate("Top_Ornament", pts, [], FRONT - 0.018, 0.03, 0.010, PATCH_STONE)
    # 左右の羽飾り
    wing = [(262, 162), (330, 124), (470, 108), (600, 120), (662, 152), (640, 198), (520, 210), (380, 204), (290, 192)]
    plate("Wing_L", wing, [], FRONT - 0.012, 0.025, 0.008, PATCH_STONE)
    plate("Wing_R", [(1400 - x, y) for x, y in reversed(wing)], [], FRONT - 0.012, 0.025, 0.008, PATCH_STONE)
    # 中央の宝石（半球）
    gx, gy, gr = GEM
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=gr * S, location=(0, 0, 0))
    gem = bpy.context.object
    gem.scale = (1.0, 0.55, 1.0)
    gem.location = (xpx(gx), FRONT - 0.045, zpx(gy))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    base.finish(gem, "Gem_Center", PAINTED(), smooth=True)
    project_uv(gem, PATCH_STONE)


def deck_z(y):
    """操作台の上面の高さ（奥から手前へ下がる）。"""
    t = (FRONT - y) / DECK_DEPTH
    return zpx(DECK_BACK[2]) + t * (zpx(DECK_FRONT[2]) - zpx(DECK_BACK[2]))


def build_deck():
    bx0, bx1, bpy_ = DECK_BACK
    fx0, fx1, fpy = DECK_FRONT
    hw_b = (bx1 - bx0) / 2 * S
    hw_f = (fx1 - fx0) / 2 * S
    yb, yf = FRONT - 0.005, FRONT - DECK_DEPTH
    zb, zf = zpx(bpy_), zpx(fpy)
    zrim = zpx(RIM_BOTTOM)
    verts = [(-hw_b, yb, zrim), (hw_b, yb, zrim), (hw_f, yf, zrim), (-hw_f, yf, zrim),
             (-hw_b, yb, zb), (hw_b, yb, zb), (hw_f, yf, zf), (-hw_f, yf, zf)]
    faces = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (3, 0, 4, 7)]
    mesh = bpy.data.meshes.new("Deck")
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("Deck", mesh)
    bpy.context.collection.objects.link(obj)
    base.finish(obj, "Deck", PAINTED())
    base.activate(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    base.add_bevel(obj, 0.022, segments=3)

    def top_map(x, y, _z):
        t = min(max((yb - y) / (yb - yf), 0.0), 1.0)
        hw = hw_b + (hw_f - hw_b) * t
        cxp = (bx0 + bx1) / 2 + ((fx0 + fx1) / 2 - (bx0 + bx1) / 2) * t
        hwp = (bx1 - bx0) / 2 + ((fx1 - fx0) / 2 - (bx1 - bx0) / 2) * t
        return cxp + (x / hw) * hwp * 0.985, bpy_ + 6 + t * (fpy - bpy_ - 10)

    project_uv(obj, PATCH_WOOD, cx=(fx0 + fx1) / 2, top_map=top_map)
    smooth_by_angle(obj)
    # 台座（操作台の下の正面）
    ax0, ay0, ax1, ay1 = APRON
    hw = (ax1 - ax0) / 2 * S
    apron = base.box("Base_Front", (-hw, yf + 0.07, zpx(ay1)), (hw, FRONT + 0.02, zpx(ay0) + 0.01), PAINTED(), bevel=0.012)
    project_uv(apron, PATCH_WOOD, cx=(ax0 + ax1) / 2)
    # 脚（前2本は原画の脚を投影。後ろ2本は同じ絵を使い回す）
    for name, rect, sx, y in (("Foot_FL", FOOT_L, -1, yf + 0.17), ("Foot_FR", FOOT_R, 1, yf + 0.17),
                              ("Foot_BL", FOOT_L, -1, FRONT + BODY_DEPTH - 0.16), ("Foot_BR", FOOT_R, 1, FRONT + BODY_DEPTH - 0.16)):
        fx0_, fy0, fx1_, fy1 = rect
        r = (fx1_ - fx0_) / 2 * S
        x = sx * (hw - r * 0.75)
        foot = base.cylinder(name, r, zpx(fy0), PAINTED(), loc=(x, y, zpx(fy0) / 2), verts=40)
        # 脚の中心が原画の脚の中心に来るように投影する
        project_uv(foot, PATCH_BRASS, cx=(fx0_ + fx1_) / 2 - x / S)


def build_buttons():
    """停止ボタン。原画に無いので立体で作る（文字は Godot 側）。円周は48分割。"""
    tilt = math.atan2(zpx(DECK_BACK[2]) - zpx(DECK_FRONT[2]), DECK_DEPTH)
    pitch = (WIN_IN[2] - WIN_IN[0]) * S / 3.0
    y = FRONT - DECK_DEPTH * 0.52
    for i, x in enumerate((-pitch, 0.0, pitch)):
        b = base.cylinder("Button_Base_%d" % i, 0.118, 0.036, base.BRASS(), verts=48, loc=(0, 0, 0.012))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.118, minor_radius=0.016, major_segments=48, minor_segments=10, location=(0, 0, 0.030))
        ring = base.finish(bpy.context.object, "_ring", base.BRASS(), smooth=True)
        b = base.join("Button_Base_%d" % i, [b, ring])
        b.location = (x, y, deck_z(y))
        b.rotation_euler = (tilt, 0, 0)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=16, radius=0.098, location=(0, 0, 0))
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
        cap.location = (0, 0, 0.030)


def build_lever():
    """レバー。原画の右側面にある真鍮の円盤の位置に付ける。"""
    lx, ly, lz = LEVER_POS
    disc = base.cylinder("Lever_Base", 0.085, 0.07, base.BRASS(), loc=(lx - 0.03, ly, lz), rot=(0, math.radians(90), 0), verts=40)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.085, minor_radius=0.014, major_segments=40, minor_segments=8,
                                     location=(lx + 0.005, ly, lz), rotation=(0, math.radians(90), 0))
    ring = base.finish(bpy.context.object, "_ring", base.BRASS(), smooth=True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    base.join("Lever_Base", [disc, ring])
    arm = base.cylinder("Lever_Arm", 0.022, 0.46, base.BRASS(), loc=(0, 0, 0.23), verts=20)
    collar = base.cylinder("_collar", 0.036, 0.045, base.BRASS(), loc=(0, 0, 0.44), verts=20)
    arm = base.join("Lever_Arm", [arm, collar])
    arm.location = (lx + 0.045, ly, lz)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.085, location=(0, 0, 0))
    knob = base.finish(bpy.context.object, "Lever_Knob", base.GEM_RED(), smooth=True)
    knob.parent = arm
    knob.location = (0, 0, 0.53)


def main():
    base.reset()
    base._mats.clear()
    build_body()
    build_frame()
    build_ornaments()
    build_deck()
    build_buttons()
    build_lever()
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", export_apply=True, export_yup=True)
    print("exported", os.path.abspath(OUT))
    for o in sorted(bpy.data.objects, key=lambda o: o.name):
        print("  ", o.name, len(o.data.polygons) if o.type == "MESH" else "")
    x0, _, x1, _ = WIN_IN
    print("layout: reel_y=%.4f win_w=%.4f win_h=%.4f front=%.4f" % (zpx((WIN_IN[1] + WIN_IN[3]) / 2), (x1 - x0) * S, (WIN_IN[3] - WIN_IN[1]) * S, FRONT))


if __name__ == "__main__":
    main()
