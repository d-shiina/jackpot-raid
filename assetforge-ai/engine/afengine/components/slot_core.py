"""スロット筐体の共通規格 AF-SLOT-1。

外装（shell / crown / deck など）はこの寸法だけに依存する。寸法を守れば、案をまたいで交換できる。
"""
from math import cos, pi, radians, sin

import bpy
from mathutils import Matrix

from .. import detail as D
from .. import geo as G
from .. import poly as P
from ..core import component

REEL_Z, REEL_Y, REEL_R, REEL_W, REEL_X = 1.30, 0.20, 0.42, 0.262, 0.285
KOMA = 17
WIN_W, WIN_H = 0.90, 0.50          # 窓の開口
WIN_Y = -0.27                      # 窓枠の取り付け面。リールの手前は y = -0.22
BAY_W, BAY_R = 0.94, 0.462         # リール室の外寸。外装はこの円筒を包む
SHIFTS = {"L": 0, "C": 5, "R": 11}


@component("core.slot_reel_bay", "1.0.0", "structure", ["slot_cabinet"], "3 本リールのリール室（規格 AF-SLOT-1）",
           {"divider": (.016, .006, .03, "仕切りの厚さ")})
def reel_bay(ctx, divider):
    ctx.node("Core")
    z0, z1 = REEL_Z - WIN_H / 2, REEL_Z + WIN_H / 2
    # 背と天地。リールの手前だけ開いた箱
    turn = G.R("Z", 90)
    drum = P.ring_sector(BAY_R - .012, BAY_R, radians(-180 + 42), radians(180 - 42), 40, REEL_Y, REEL_Z)
    G.prism(ctx, "bay_drum", drum, -BAY_W / 2, BAY_W / 2, "void", bev=0, M=turn)
    for sx in (-1, 1):
        a, b = sx * (BAY_W / 2 - .018), sx * BAY_W / 2
        disc = [(y, z) for y, z in P.circle(BAY_R, 64, REEL_Y, REEL_Z) if y > WIN_Y + .06]
        G.prism(ctx, "bay_side", disc, -b, -a, "void", bev=0, M=turn)
    # 仕切り。リールの丸みに沿う薄い板と、手前の飾り縁
    M = G.R("Z", 90)
    for x in (-REEL_X / 2, REEL_X / 2):
        G.prism(ctx, "divider", P.circle(REEL_R + .014, 72, REEL_Y, REEL_Z), -x - divider / 2, -x + divider / 2, "metal",
                holes=[P.circle(REEL_R - .05, 48, REEL_Y, REEL_Z)], bev=.004, M=M)
    axle = [(0, -.46), (.030, -.46), (.030, -.44), (.022, -.43), (.022, .43), (.030, .44), (.030, .46), (0, .46)]
    G.lathe(ctx, "axle", axle, "metal", 20, G.T(0, REEL_Y, REEL_Z) @ G.R("Y", 90))
    # 上下のリール照明。リールより手前の窓枠の内側に置き、絵柄をかすめて照らす
    ctx.node("Glow_ReelLight", kind="glow")
    for z in (z0 + .003, z1 - .003):
        G.box(ctx, "reel_light", (WIN_W - .10, .016, .007), (0, WIN_Y - .010, z), "glow_reel", .002)
    # 段の目印
    ctx.node("Glow_PayMarks", kind="glow")
    pitch = 2 * pi * REEL_R / KOMA
    for row in (-1, 0, 1):
        a = row * pitch / REEL_R
        for sx in (-1, 1):
            m = G.T(sx * (WIN_W / 2 - .012), REEL_Y - cos(a) * REEL_R - .016, REEL_Z + sin(a) * REEL_R) @ G.S(-sx, 1, 1)
            G.prism(ctx, "pay_mark", [(-.012, -.014), (.014, 0), (-.012, .014)], -.006, 0, "glow_main", bev=.0015, segs=1, M=m)
    for key, x in (("L", -REEL_X), ("C", 0.0), ("R", REEL_X)):
        ctx.node(f"Reel_{key}", (x, REEL_Y, REEL_Z), kind="reel")
        _drum(ctx, key, x)
        ctx.actions.append(dict(name=f"spin_reel_{key}", node=f"Reel_{key}", kind="rotate_loop", axis="X", angle=360, frames=70))
    ctx.socket("Socket_Reel_Window", (0, WIN_Y, REEL_Z))


def _drum(ctx, key, x):
    seg = KOMA * 4
    me = bpy.data.meshes.new(f"drum_{key}")
    verts, faces, uvs = [], [], []
    # 帯の端が中段の中央に来ないよう半コマずらす
    for i in range(seg + 1):
        a = -2 * pi * i / seg + pi / KOMA
        y, z = REEL_Y - cos(a) * REEL_R, REEL_Z - sin(a) * REEL_R
        verts += [(x - REEL_W / 2, y, z), (x + REEL_W / 2, y, z)]
    for i in range(seg):
        faces.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
        v0, v1 = i / seg, (i + 1) / seg
        uvs += [(0, v0), (1, v0), (1, v1), (0, v1)]
    me.from_pydata(verts, [], faces)
    layer = me.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", [c for uv in uvs for c in uv])
    me.shade_smooth()
    ob = bpy.data.objects.new(f"drum_{key}", me)
    bpy.context.scene.collection.objects.link(ob)
    ctx.add(ob, f"reel_{key}")


def stop_buttons(ctx, places, tilt, builder):
    """places は [(x, y, z)]。builder(ctx, M, key) が台座以外の動く部分を作る。"""
    for key, loc in zip("LCR", places):
        M = G.T(*loc) @ G.R("X", tilt)
        ctx.node(f"Btn_Stop_{key}", loc, kind="moving")
        builder(ctx, M, key, False)
        ctx.node(f"Glow_Btn_Stop_{key}", loc, parent=f"Btn_Stop_{key}", kind="glow")
        builder(ctx, M, key, True)
        ctx.actions.append(dict(name=f"press_stop_{key}", node=f"Btn_Stop_{key}", kind="slide",
                                vector=tuple((G.R("X", tilt) @ __import__("mathutils").Vector((0, .016, 0)))), frames=10))


def ultimate_button(ctx, loc, tilt, builder):
    from mathutils import Vector
    M = G.T(*loc) @ G.R("X", tilt)
    ctx.node("Btn_Ultimate", loc, kind="moving")
    builder(ctx, M, False)
    ctx.node("Glow_Btn_Ultimate", loc, parent="Btn_Ultimate", kind="glow")
    builder(ctx, M, True)
    ctx.actions.append(dict(name="press_ultimate", node="Btn_Ultimate", kind="slide", vector=tuple(G.R("X", tilt) @ Vector((0, .024, 0))), frames=14))


def lever_node(ctx, pivot, axis="X", angle=38):
    ctx.node("Lever", pivot, kind="moving")
    ctx.socket("Socket_Lever", pivot)
    ctx.actions.append(dict(name="pull_lever", node="Lever", kind="rotate", axis=axis, angle=angle, frames=24))


def boss_sockets(ctx, crown, side, front):
    """ボス素材の飾りを付ける位置。どの外装でも名前は同じ。"""
    ctx.socket("Socket_Boss_Crown", crown)
    ctx.socket("Socket_Boss_L", (-side[0], side[1], side[2]))
    ctx.socket("Socket_Boss_R", side)
    ctx.socket("Socket_Boss_Front", front)


def window_frame(ctx, slot, width=.06, depth=.05, style="double", radius=.03, y=WIN_Y):
    path = P.rrect(WIN_W, WIN_H, radius, 5, 0, REEL_Z)
    G.molding(ctx, "window_frame", path, G.frame_profile(width, depth, y, style), slot)
    # 窓の内側の立ち上がり。リールとの隙間を暗く落とす
    G.molding(ctx, "window_reveal", path, [(0, y), (0, y + .055), (.012, y + .055), (.012, y)], "void")
