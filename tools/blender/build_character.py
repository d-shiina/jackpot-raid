"""Tripo Studio の人型 GLB（A ポーズ）を、骨と動きの付いたゲーム用 GLB にする。

使い方: python3 tools/blender/build_character.py <入力.glb> <出力.glb> <explorer|mage|sakai> [三角形数=80000（髪を離すキャラは 88000）] [テクスチャ幅=2048]

- 髪: 顔とつながっている髪を切り離して少し浮かせる（part_hair.py。少年だけ）。
- 間引き: 頂点をつないでから Decimate。元は約 100 万三角形。
- 骨: Godot の人型プロファイルと同じ名前（Hips, Spine, Chest, Neck, Head, LeftUpperArm …）。
  名前と動きは全キャラ共通なので、ジョブが増えても動きと装備の取り付け位置を使い回せる。
- ウェイト: 部位を位置で分けて付ける（背中の荷と頭は変形させない。裾は脚に少しだけ付いていく）。
- 質感: 金属と艶を抑え、青緑の動力石だけを発光マスクに抜き出す。
- 動き: idle, walk, run, attack, hit, victory, rush（30fps）。
前は Blender で -Y、書き出すと +Z。キャラクターの左が +X。全高は 1.0。
"""
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_hair
import split_pit  # noqa: E402

# 関節の位置（左側だけ。右は x を反転）。arm_sep は「腕と胴を分ける x」を高さごとに並べたもの。
CHARACTERS = {
    "explorer": {
        "hips": .43, "spine": .48, "chest": .56, "neck": .69, "head": .725, "center_y": -.012,
        "shoulder": (.092, -.012, .655), "elbow": (.165, -.012, .56), "wrist": (.222, -.018, .465), "hand": (.265, -.02, .40),
        "leg": (.055, -.008, .42), "knee": (.098, -.008, .208), "ankle": (.112, .0, .085), "toe": (.118, -.12, .02),
        "arm_sep": [(.367, .185), (.465, .155), (.53, .12), (.593, .09), (.66, .088)],
        "arm_top": .69, "skirt": (.43, .30), "pack": (.035, .06, .47, .76), "head_blend": (.705, .74),
        "leg_split": .025, "no_glow": None, "pouch": None,
    },
    "mage": {
        "hips": .42, "spine": .47, "chest": .54, "neck": .665, "head": .69, "center_y": -.012,
        "shoulder": (.075, -.012, .605), "elbow": (.142, -.018, .515), "wrist": (.208, -.022, .435), "hand": (.25, -.025, .385),
        "leg": (.055, .0, .40), "knee": (.092, .008, .21), "ankle": (.108, .01, .08), "toe": (.122, -.11, .02),
        "arm_sep": [(.367, .17), (.41, .134), (.44, .124), (.47, .114), (.50, .088), (.53, .076), (.56, .07), (.60, .065)],
        "arm_top": .635, "skirt": (.44, .25), "pack": None, "head_blend": (.68, .71),
        # 瞳が動力石と同じ色なので、顔（高さの範囲と、それより手前の y）は発光から外す
        "pouch": (.05, .13, -.03, .385, .50),
        "leg_split": .05, "no_glow": (.70, .81, -.03),
    },
    # 隠し脱出ゲームの主人公（docs/ESCAPE_ROOM.md）。胴が太いので腕を開き、白い襟は頭に付いていかせない
    "sakai": {
        "hips": .36, "spine": .44, "chest": .53, "neck": .665, "head": .69, "center_y": .0,
        "shoulder": (.135, .02, .63), "elbow": (.235, .015, .50), "wrist": (.288, -.005, .405), "hand": (.31, -.02, .34),
        "leg": (.085, -.005, .33), "knee": (.12, -.01, .205), "ankle": (.13, .02, .09), "toe": (.15, -.13, .02),
        "arm_sep": [(.29, .21), (.42, .212), (.47, .18), (.50, .165), (.66, .125)],
        "arm_top": .69, "skirt": (.34, .25), "pack": None, "head_blend": (.675, .70),
        "leg_split": .03, "no_glow": None, "pouch": None, "collar": (.60, .74), "arm_open": 15,
        # 腕が短く太いので、真上ではなく斜め上へ開いて上げる（肩がつぶれないように）
        "poses": {"victory": {"RightUpperArm": (-14, 66, 0), "RightLowerArm": (-10, 30, 0), "LeftUpperArm": (-14, -66, 0), "LeftLowerArm": (-10, -30, 0)}},
        "pit": {"line": ((.180, .46), (.137, .580)), "uv": (.62, .785)},
    },
}


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def thin_out(o, tris, detail):
    """detail の範囲は決めた細かさで残し、ほかを tris まで間引く。"""
    me = o.data
    P = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", P)
    done = np.zeros(len(me.vertices), bool)
    groups = []
    for inside, count in detail:
        k = inside(P.reshape(-1, 3)) & ~done
        done |= k
        groups.append((k, count))
    groups.append((~done, tris))
    for i, (k, _) in enumerate(groups):
        o.vertex_groups.new(name="d%d" % i).add(np.nonzero(k)[0].tolist(), 1.0, "REPLACE")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="VERT")
    for i, (_, count) in enumerate(groups):
        bpy.ops.mesh.select_all(action="DESELECT")
        o.vertex_groups.active_index = i
        bpy.ops.object.vertex_group_select()
        faces = o.data.count_selected_items()[2]
        bpy.ops.mesh.decimate(ratio=min(1.0, count / max(faces, 1)))
        print("間引き", i, faces, "→", count)
    bpy.ops.object.mode_set(mode="OBJECT")
    o.vertex_groups.clear()


def load_mesh(src, tris, before=None, after=None, detail=()):
    """before: 間引く前の手直し　after: 間引いたあと、法線を写す前の手直し（どちらもオブジェクトを受け取る）。"""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    o = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=1e-5, use_sharp_edge_from_normals=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth()
    if before:
        before(o)
    # 法線は間引く前の細かい面から写す（間引いた面から作り直すと、陰の境目がギザギザになり、法線マップともずれる）
    fine = o.copy()
    fine.data = o.data.copy()
    bpy.context.scene.collection.objects.link(fine)
    if detail:
        thin_out(o, tris, detail)
    else:
        m = o.modifiers.new("d", "DECIMATE")
        m.ratio = min(1.0, tris / len(o.data.polygons))
        bpy.ops.object.modifier_apply(modifier="d")
    if after:
        after(o)
    m = o.modifiers.new("n", "DATA_TRANSFER")
    m.object = fine
    m.use_loop_data = True
    m.data_types_loops = {"CUSTOM_NORMAL"}
    m.loop_mapping = "POLYINTERP_NEAREST"
    bpy.ops.object.modifier_apply(modifier="n")
    bpy.data.objects.remove(fine)
    o.name = "Body"
    o.data.name = "Body"
    return o


def build_armature(c):
    y = c["center_y"]
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones

    def bone(name, head, tail, parent):
        b = eb.new(name)
        b.head, b.tail = head, tail
        b.parent = eb[parent] if parent else None

    bone("Root", (0, 0, 0), (0, 0, .1), None)
    bone("Hips", (0, y, c["hips"]), (0, y, c["spine"]), "Root")
    bone("Spine", (0, y, c["spine"]), (0, y, c["chest"]), "Hips")
    bone("Chest", (0, y, c["chest"]), (0, y, c["neck"]), "Spine")
    bone("Neck", (0, y, c["neck"]), (0, y, c["head"]), "Chest")
    bone("Head", (0, y, c["head"]), (0, y, 1.0), "Neck")
    for side, s in (("Left", 1), ("Right", -1)):
        p = {k: Vector((c[k][0] * s, c[k][1], c[k][2])) for k in ("shoulder", "elbow", "wrist", "hand", "leg", "knee", "ankle", "toe")}
        bone(side + "UpperArm", p["shoulder"], p["elbow"], "Chest")
        bone(side + "LowerArm", p["elbow"], p["wrist"], side + "UpperArm")
        bone(side + "Hand", p["wrist"], p["hand"], side + "LowerArm")
        bone(side + "UpperLeg", p["leg"], p["knee"], "Hips")
        bone(side + "LowerLeg", p["knee"], p["ankle"], side + "UpperLeg")
        bone(side + "Foot", p["ankle"], p["toe"], side + "LowerLeg")
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def white_cloth(o, z0, z1):
    """高さ z0〜z1 の、白い布（襟）の頂点。"""
    me = o.data
    px = pixels(bpy.data.images["basecolor"])
    h, w = px.shape[:2]
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    vi = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", vi)
    u = (uv.reshape(-1, 2) % 1.0 * (w, h)).astype(int)
    rgb = px[u[:, 1], u[:, 0], :3]
    out = np.zeros(len(me.vertices), bool)
    out[vi[(rgb.min(1) > .5) & (rgb.max(1) - rgb.min(1) < .16)]] = True
    z = np.array([v.co.z for v in me.vertices])
    return out & (z > z0) & (z < z1)


def skin(o, arm, c):
    P = np.array([v.co[:] for v in o.data.vertices])
    x, y, z = P.T
    W = {b.name: np.zeros(len(P)) for b in arm.data.bones}

    # 胴: 高さで Hips → Spine → Chest → Neck → Head
    t1 = smooth(c["spine"] - .03, c["spine"] + .03, z)
    t2 = smooth(c["chest"] - .03, c["chest"] + .03, z)
    h0, h1 = c["head_blend"]
    t3 = smooth(h0 - .02, h0, z)
    t4 = smooth(h0, h1, z)
    torso = {"Hips": 1 - t1, "Spine": t1 * (1 - t2), "Chest": t2 * (1 - t3), "Neck": t3 * (1 - t4), "Head": t3 * t4}

    # 脚: 裾より下。裾の帯では脚へ少しずつ渡す
    top, bottom = c["skirt"]
    leg = 1 - smooth(bottom, top, z)
    left = smooth(-c["leg_split"], c["leg_split"], x)
    k, a = c["knee"][2], c["ankle"][2]
    lower = 1 - smooth(k - .03, k + .03, z)
    foot = 1 - smooth(a - .02, a + .025, z)

    # 腕
    zs, xs = zip(*c["arm_sep"])
    sep = np.interp(z, zs, xs)
    upper_zone = z > c["arm_sep"][-2][0]
    arm_w = np.where(upper_zone, smooth(sep - .012, sep + .04, abs(x)), (abs(x) > sep).astype(float))
    arm_w *= (z > c["arm_sep"][0][0] - .03) & (z < c["arm_top"] + .03)
    arm_w *= 1 - smooth(c["arm_top"] - .02, c["arm_top"] + .03, z)

    # 背中の荷は胸に固定
    pack = np.zeros(len(P))
    if c["pack"]:
        y0, y1, pz0, pz1 = c["pack"]
        pack = smooth(y0, y1, y) * (z > pz0) * (z < pz1)
    arm_w *= 1 - pack
    if c.get("pit"):   # わきの下を切り離してある: 袖の側は腕、胴の側は胸。つながっている肩の所だけ、面に沿ってなじませる
        side = np.zeros(len(P), np.int32)
        o.data.attributes[split_pit.SIDE].data.foreach_get("value", side)
        top = c["pit"]["line"][1][1]
        arm_w = np.where(side == 1, 1.0, np.where(side == 2, 0.0, arm_w))
        near = smooth(.10, .05, abs(abs(x) - sep)) * smooth(top - .085, top - .01, z) * smooth(.72, .68, z)
        e = np.array([q.vertices[:] for q in o.data.edges])
        n = np.maximum(np.bincount(e.ravel(), minlength=len(P)), 1)
        for _ in range(140):
            mean = (np.bincount(e[:, 0], arm_w[e[:, 1]], len(P)) + np.bincount(e[:, 1], arm_w[e[:, 0]], len(P))) / n
            arm_w = arm_w + (mean - arm_w) * near

    for n, w in torso.items():
        W[n] += w * (1 - leg) * (1 - arm_w)
    for side, m in (("Left", left), ("Right", 1 - left)):
        w = leg * m * (1 - arm_w)
        W[side + "UpperLeg"] += w * (1 - lower)
        W[side + "LowerLeg"] += w * lower * (1 - foot)
        W[side + "Foot"] += w * lower * foot
        s = 1 if side == "Left" else -1
        sh, el, wr, ha = (np.array((c[j][0] * s, c[j][1], c[j][2])) for j in ("shoulder", "elbow", "wrist", "hand"))
        d1, d2 = (el - sh), (wr - el)
        l1, l2 = np.linalg.norm(d1), np.linalg.norm(d2)
        along_e = (P - el) @ ((d1 / l1 + d2 / l2) / 2)
        along_w = (P - wr) @ (d2 / l2)
        te, tw = smooth(-.022, .022, along_e), smooth(-.012, .012, along_w)
        w = arm_w * (x * s > 0)
        W[side + "UpperArm"] += w * (1 - te)
        W[side + "LowerArm"] += w * te * (1 - tw)
        W[side + "Hand"] += w * te * tw
    if pack.any():
        for n in W:
            W[n] *= 1 - pack
        W["Chest"] += pack

    # 腰の鞄（x の範囲、それより手前の y、高さの範囲）は腰に固定
    pouch = np.zeros(len(P))
    if c["pouch"]:
        x0, x1, ymax, z0, z1 = c["pouch"]
        pouch = smooth(x0 - .015, x0, x) * (x < x1) * (y < ymax) * (abs(x) < sep) * smooth(z0 - .02, z0, z) * (z < z1)
        for n in W:
            W[n] *= 1 - pouch
        W["Hips"] += pouch

    collar = np.zeros(len(P))
    if c.get("collar"):
        collar = white_cloth(o, *c["collar"]) * (1 - arm_w)
        for n in ("Neck", "Head"):
            W["Chest"] += W[n] * collar
            W[n] *= 1 - collar

    M = np.stack(list(W.values()), 1)
    # 境目の段差をならす（頭と荷は固定のまま）
    E = np.array([e.vertices[:] for e in o.data.edges])
    rigid = np.maximum.reduce([pack, pouch, collar, (z > h1).astype(float)])[:, None]
    base = M.copy()
    for _ in range(4):
        acc, cnt = np.zeros_like(M), np.zeros(len(P))
        np.add.at(acc, E[:, 0], M[E[:, 1]]); np.add.at(acc, E[:, 1], M[E[:, 0]])
        np.add.at(cnt, E.ravel(), 1)
        M = .5 * M + .5 * acc / np.maximum(cnt, 1)[:, None]
        M = M * (1 - rigid) + base * rigid
    # 1 頂点 4 本まで
    order = np.argsort(M, 1)[:, :-4]
    np.put_along_axis(M, order, 0.0, 1)
    M[M < .01] = 0
    M /= M.sum(1, keepdims=True)
    for i, n in enumerate(W):
        if n == "Root":
            continue
        g = o.vertex_groups.new(name=n)
        for v in np.nonzero(M[:, i])[0]:
            g.add([int(v)], float(M[v, i]), "REPLACE")
    o.parent = arm
    o.modifiers.new("Armature", "ARMATURE").object = arm


def pixels(img):
    a = np.empty(img.size[0] * img.size[1] * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(img.size[1], img.size[0], 4)


def new_image(name, arr, tmp, data):
    h, w = arr.shape[:2]
    im = bpy.data.images.new(name, w, h)
    if data:
        im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(arr.astype(np.float32).ravel())
    im.filepath_raw = os.path.join(tmp, name + ".png")
    im.file_format = "PNG"
    im.save()
    return im


def uv_mask(o, box, size):
    """box = (z の下, z の上, y の上限[, 左右の幅の半分]) に入る面を、テクスチャ上で 1 にした画像。"""
    im = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(im)
    uv = o.data.uv_layers.active.data
    for f in o.data.polygons:
        if f.material_index == 0 and box[0] < f.center.z < box[1] and f.center.y < box[2] and (len(box) < 4 or abs(f.center.x) < box[3]):
            pts = [tuple(uv[i].uv * size) for i in f.loop_indices]
            d.polygon(pts, fill=1)
            d.line(pts + pts[:1], fill=1, width=5)
    return np.array(im)


def build_material(o, name, tex, tmp, no_glow):
    by = {}
    for im in bpy.data.images:
        for k in ("basecolor", "normal", "rm"):
            if im.name.split(".")[0].endswith(k):
                by[k] = im
    for im in by.values():
        if im.size[0] > tex:
            im.scale(tex, tex)
    base, rm = pixels(by["basecolor"]), pixels(by["rm"])
    r, g, b = base[..., 0], base[..., 1], base[..., 2]
    mx, mn = base[..., :3].max(-1), base[..., :3].min(-1)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    # 動力石: 明るい青緑（布の深緑は暗く、青が弱いので入らない）
    glow = smooth(.42, .60, mx) * smooth(.35, .5, sat) * smooth(.72, .86, b / np.maximum(g, 1e-4)) * (r < g * .72) * (b > r * 1.3)
    if no_glow:
        glow = glow * (1 - uv_mask(o, no_glow, base.shape[0]))
    emi = np.ones_like(base)
    emi[..., :3] = base[..., :3] * glow[..., None]
    orm = np.ones_like(rm)
    orm[..., 1] = np.clip(rm[..., 1], .62, 1.0)
    orm[..., 2] = np.clip(rm[..., 2] * .45, 0, .45)
    print("発光の割合 %.4f" % (glow > .5).mean())
    i_orm = new_image("orm", orm, tmp, True)
    i_emi = new_image("glow", emi, tmp, False)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]

    def tex_node(im):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = im
        return n

    by["basecolor"].name = "basecolor"
    by["normal"].name = "normal"
    nt.links.new(tex_node(by["basecolor"]).outputs[0], bsdf.inputs["Base Color"])
    sepn = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex_node(i_orm).outputs[0], sepn.inputs[0])
    nt.links.new(sepn.outputs[1], bsdf.inputs["Roughness"])
    nt.links.new(sepn.outputs[2], bsdf.inputs["Metallic"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex_node(by["normal"]).outputs[0], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])
    nt.links.new(tex_node(i_emi).outputs[0], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0
    o.data.materials[0] = mat   # 2 つ目は、髪の下に作り足した額（part_hair）


# 動き。角度は度。X+ = 前へ倒す（脚と腕は X- で前へ振る）、Y = 横へ開閉、Z = ひねり（X+ が左）。
# キー: (時刻フレーム, {骨: (x, y, z)}, 腰の移動 (x, y, z))
def mirror(pose):
    out = {}
    for b, (x, y, z) in pose.items():
        n = b.replace("Left", "\0").replace("Right", "Left").replace("\0", "Right")
        out[n] = (x, -y, -z)
    return out


REST = {"LeftUpperArm": (0, 20, 0), "RightUpperArm": (0, -20, 0), "LeftLowerArm": (-14, 0, 0), "RightLowerArm": (-14, 0, 0)}


def pose(**kw):
    p = dict(REST)
    p.update(kw)
    return p


def animations():
    step = pose(LeftUpperLeg=(-30, 0, 0), LeftLowerLeg=(8, 0, 0), LeftFoot=(-6, 0, 0),
                RightUpperLeg=(24, 0, 0), RightLowerLeg=(22, 0, 0), RightFoot=(12, 0, 0),
                LeftUpperArm=(26, 20, 0), RightUpperArm=(-28, -20, 0), LeftLowerArm=(-18, 0, 0), RightLowerArm=(-34, 0, 0),
                Hips=(3, 0, -5), Chest=(3, 0, 9), Head=(-4, 0, -4))
    passing = pose(LeftUpperLeg=(-2, 0, 0), LeftLowerLeg=(6, 0, 0), RightUpperLeg=(-14, 0, 0), RightLowerLeg=(52, 0, 0), RightFoot=(8, 0, 0),
                   LeftLowerArm=(-22, 0, 0), RightLowerArm=(-22, 0, 0), Hips=(3, 0, 0), Chest=(3, 0, 0), Head=(-4, 0, 0))
    dash = pose(LeftUpperLeg=(-52, 0, 0), LeftLowerLeg=(34, 0, 0), LeftFoot=(-8, 0, 0),
                RightUpperLeg=(38, 0, 0), RightLowerLeg=(44, 0, 0), RightFoot=(20, 0, 0),
                LeftUpperArm=(42, 16, 0), RightUpperArm=(-40, -16, 0), LeftLowerArm=(-78, 0, 0), RightLowerArm=(-84, 0, 0),
                Hips=(8, 0, -8), Spine=(5, 0, 0), Chest=(5, 0, 16), Head=(-14, 0, -8))
    gather = pose(LeftUpperLeg=(-8, 0, 0), LeftLowerLeg=(24, 0, 0), RightUpperLeg=(-20, 0, 0), RightLowerLeg=(88, 0, 0), RightFoot=(14, 0, 0),
                  LeftLowerArm=(-80, 0, 0), RightLowerArm=(-80, 0, 0), Hips=(8, 0, 0), Spine=(5, 0, 0), Chest=(5, 0, 0), Head=(-14, 0, 0))
    ready = pose(LeftUpperLeg=(-16, 0, 0), LeftLowerLeg=(20, 0, 0), RightUpperLeg=(10, 0, 0), RightLowerLeg=(16, 0, 0), RightFoot=(-10, 0, 0),
                 RightUpperArm=(38, -8, 0), RightLowerArm=(-95, 0, 0), LeftUpperArm=(-42, 14, 0), LeftLowerArm=(-40, 0, 0),
                 Chest=(4, 0, -26), Spine=(4, 0, -10), Head=(-4, 0, 24))
    strike = pose(LeftUpperLeg=(-34, 0, 0), LeftLowerLeg=(30, 0, 0), RightUpperLeg=(28, 0, 0), RightLowerLeg=(10, 0, 0), RightFoot=(12, 0, 0),
                  RightUpperArm=(-88, -14, 0), RightLowerArm=(-6, 0, 0), LeftUpperArm=(34, 14, 0), LeftLowerArm=(-60, 0, 0),
                  Chest=(8, 0, 28), Spine=(8, 0, 12), Head=(-10, 0, -26))
    recoil = pose(Spine=(-12, 0, 6), Chest=(-14, 0, 10), Head=(16, 0, -8), LeftUpperArm=(-30, -4, 0), RightUpperArm=(-24, 6, 0),
                  LeftLowerArm=(-50, 0, 0), RightLowerArm=(-56, 0, 0), LeftUpperLeg=(-22, 0, 0), LeftLowerLeg=(18, 0, 0),
                  RightUpperLeg=(12, 0, 0), RightLowerLeg=(14, 0, 0))
    crouch = pose(LeftUpperLeg=(-34, 0, 0), RightUpperLeg=(-34, 0, 0), LeftLowerLeg=(56, 0, 0), RightLowerLeg=(56, 0, 0), LeftFoot=(-22, 0, 0), RightFoot=(-22, 0, 0),
                  Spine=(12, 0, 0), Chest=(8, 0, 0), LeftLowerArm=(-60, 0, 0), RightLowerArm=(-60, 0, 0))
    cheer = pose(RightUpperArm=(-150, -12, 0), RightLowerArm=(-16, 0, 0), LeftUpperArm=(-10, 6, 0), LeftLowerArm=(-88, 0, 0),
                 Spine=(-5, 0, 0), Chest=(-6, 0, 6), Head=(-8, 0, -4), RightUpperLeg=(6, 0, 0), LeftUpperLeg=(-6, 0, 0), LeftLowerLeg=(10, 0, 0))
    power = pose(LeftUpperArm=(14, -14, 0), RightUpperArm=(14, 14, 0), LeftLowerArm=(-46, 0, 0), RightLowerArm=(-46, 0, 0),
                 Spine=(-6, 0, 0), Chest=(-12, 0, 0), Head=(-6, 0, 0), LeftUpperLeg=(-10, -7, 0), RightUpperLeg=(-10, 7, 0), LeftLowerLeg=(16, 0, 0), RightLowerLeg=(16, 0, 0), LeftFoot=(-6, 0, 0), RightFoot=(-6, 0, 0))
    calm = pose()
    breath = pose(Spine=(1.5, 0, 0), Chest=(-3, 0, 1.5), Head=(2, 0, -2), LeftUpperArm=(2, 17, 0), RightUpperArm=(2, -17, 0))
    O = (0, 0, 0)
    return {
        "idle": (True, [(0, calm, O), (30, breath, (0, 0, -.004)), (60, calm, O)]),
        "walk": (True, [(0, step, (0, 0, -.016)), (5, passing, (0, 0, .006)), (10, mirror(step), (0, 0, -.016)), (15, mirror(passing), (0, 0, .006)), (20, step, (0, 0, -.016))]),
        "run": (True, [(0, dash, (0, 0, .012)), (4, gather, (0, 0, -.03)), (8, mirror(dash), (0, 0, .012)), (12, mirror(gather), (0, 0, -.03)), (16, dash, (0, 0, .012))]),
        "attack": (False, [(0, calm, O), (7, ready, (0, .02, -.02)), (10, ready, (0, .025, -.024)), (13, strike, (0, -.07, -.03)), (18, strike, (0, -.075, -.032)), (30, calm, O)]),
        "hit": (False, [(0, calm, O), (3, recoil, (0, .04, -.012)), (8, recoil, (0, .045, -.014)), (18, calm, O)]),
        "victory": (False, [(0, calm, O), (7, crouch, (0, 0, -.06)), (13, cheer, (0, 0, .09)), (19, cheer, (0, 0, -.004)), (26, cheer, (0, 0, .004)), (60, cheer, O)]),
        "rush": (False, [(0, calm, O), (9, crouch, (0, 0, -.06)), (15, crouch, (0, 0, -.064)), (19, power, (0, 0, -.008)), (24, power, (0, 0, -.014)), (30, power, (0, 0, -.008)), (60, power, (0, 0, -.012))]),
    }


def bake(arm, arm_open=0, over=None):
    """arm_open: 上腕を外へ開く角度（胴の太いキャラで、手が体に入らないように）。over: { 動き: { 骨: 角度 } }。決めの姿の腕だけを差し替える。"""
    sc = bpy.context.scene
    sc.render.fps = 30
    arm.animation_data_create()
    rest = {b.name: b.matrix_local.to_3x3() for b in arm.data.bones}
    used = [n for n in rest if n != "Root"]
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for name, (loop, keys) in animations().items():
        act = bpy.data.actions.new(name)
        arm.animation_data.action = act
        for i, (f, p, hip) in enumerate(keys):
            if over and name in over and i >= 2:   # はじめの構えとためは、そのまま
                p = {**p, **over[name]}
            for n in used:
                e = p.get(n, (0, 0, 0))
                if n.endswith("UpperArm"):
                    e = (e[0], e[1] - math.copysign(arm_open, 1 if n[0] == "L" else -1), e[2])
                R = Euler([math.radians(v) for v in e], "XYZ").to_matrix()
                q = (rest[n].inverted() @ R @ rest[n]).to_quaternion()
                pb = arm.pose.bones[n]
                pb.rotation_quaternion = q
                pb.keyframe_insert("rotation_quaternion", frame=f)
            pb = arm.pose.bones["Hips"]
            pb.location = rest["Hips"].inverted() @ Vector(hip)
            pb.keyframe_insert("location", frame=f)
        tr = arm.animation_data.nla_tracks.new()
        tr.name = name
        tr.strips.new(name, 0, act)
        tr.mute = True
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix()


def main():
    a = sys.argv[1:]
    src, dst, kind = a[:3]
    tris = int(a[3]) if len(a) > 3 else 88000 if kind in part_hair.HAIR else 80000   # 髪の裏側と額のぶん。顔は part_hair.DETAIL で別に足す
    tex = int(a[4]) if len(a) > 4 else 2048
    c = CHARACTERS[kind]
    o = load_mesh(src, tris, before=(lambda m: part_hair.part_hair(m, kind)) if kind in part_hair.HAIR else None, detail=part_hair.DETAIL.get(kind, ()),
                  after=(lambda m: split_pit.split(m, c["pit"])) if c.get("pit") else None)
    if c.get("pit"):
        split_pit.fix_normals(o)
    with tempfile.TemporaryDirectory() as tmp:
        build_material(o, "player_" + kind, tex, tmp, c["no_glow"])
        arm = build_armature(c)
        skin(o, arm, c)
        bake(arm, c.get("arm_open", 0), c.get("poses"))
        bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=97, export_image_quality=97,
                                  export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_yup=True,
                                  export_tangents=False, export_def_bones=False)
        if os.environ.get("SAVE_BLEND"):
            bpy.ops.file.pack_all()
            bpy.ops.wm.save_as_mainfile(filepath=os.environ["SAVE_BLEND"])
    print("書き出し", dst, os.path.getsize(dst) // 1024, "KB 三角形", len(o.data.polygons))


if __name__ == "__main__":
    main()
