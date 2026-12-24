"""ランプウィスプ。消し忘れられた古いランプに、火が住みついたもの。

全高およそ 5 で作り、ゲーム側で縮める。正面は -Y。画風は石の番人と同じ: 筆むらのある石と緑青、金の縁、光は小さく、顔は丸く光る目だけ。
炎は形を作らず、かがり火と同じゲーム側の炎（PropLib.flame）を、煙突とともしびの皿に立てる。
"""
from math import cos, pi, radians, sin

from .. import geo as G
from .. import poly as P
from ..geo import R, S, T
from . import altar as A
from .ruin_goods import swirl_on
from .ruin_guard import _egg

GROUPS = {"wisp": ("wisp_lamp", "wisp_body", "wisp_eye_l", "wisp_eye_r", "wisp_tail", "wisp_hand_l", "wisp_hand_r", "wisp_orb")}


def glow_eye(ctx, name, M, k, slot, depth=.16):
    """石の番人と同じ作りの目。金の縁の、くぼんだ暗い皿に、丸い光が 1 つ。"""
    G.lathe(ctx, name + "_s", [(1.0 * k, -depth * 1.6), (1.0 * k, .05 * k), (.88 * k, .16 * k), (.76 * k, .06 * k), (.0004, .02 * k)], "dark", 32, M)
    A.ring(ctx, name + "_g", .93 * k, .15 * k, "gold", M, .12 * k, .8, 32)
    G.lathe(ctx, name, [(.46 * k, .02 * k), (.44 * k, .16 * k), (.30 * k, .28 * k), (.0004, .34 * k)], slot, 24, M)
    A.ring(ctx, name + "_i", .60 * k, .07 * k, slot, M, .10 * k, .8, 24)


def wisp_lamp(ctx):
    # 笠。つりがね形の緑青の屋根。上は煙突になっていて、火が抜ける
    cap = [(1.30, 3.02), (1.34, 3.10), (1.22, 3.24), (1.02, 3.50), (.80, 3.78), (.56, 3.98), (.46, 4.06)]
    G.lathe(ctx, "cap", [(1.18, 3.06)] + cap + [(.36, 4.06), (.38, 3.95), (.70, 3.70), (1.00, 3.30), (1.18, 3.06)], "trim", 56)
    A.ring(ctx, "brim", 1.33, .13, "gold", T(0, 0, 3.07), 0, .9, 56)
    A.ring(ctx, "neck", .47, .15, "gold", T(0, 0, 4.08), 0, .9, 40)
    G.lathe(ctx, "chimney", [(.40, 4.06), (.36, 4.20), (.44, 4.34), (.50, 4.38), (.44, 4.40), (.32, 4.34), (.28, 4.10)], "edge", 36)
    cs = P.spline(cap, 4)
    for i, a in enumerate((0, 90, 180, 270)):
        swirl_on(ctx, f"cs{i}", .19, 3.40, cs, .07, "gold", a, 1 if i % 2 else -1, tail=[(.0, .19), (.30, .10), (.46, -.16)])
    for i in range(8):                                    # 軒の羽根。先が少し跳ねる
        a = 22.5 + 45 * i
        k = R("Z", a) @ T(0, -1.16, 3.20) @ R("X", 122)
        A.front(ctx, f"eave{i}", A.feather(.74, .56, 0, 7), .09, "edge" if i % 2 else "trim", k, 0, .035, segs=2)
        A.line(ctx, f"eave_l{i}", [(0, .74 * t) for t in (.12, .4, .65, .85)], .05, "gold", k @ T(0, .0, 0) @ R("X", 90), .7, taper=lambda t: 1.1 - .7 * t, seg=6)
    # 受け皿。火を下から支える、つぼみの形
    bowl = [(.20, .98), (.52, 1.06), (.86, 1.30), (1.04, 1.58)]
    G.lathe(ctx, "bowl", bowl + [(.94, 1.60), (.76, 1.36), (.44, 1.16), (.20, 1.12)], "trim", 48)
    A.ring(ctx, "bowl_g", 1.02, .11, "gold", T(0, 0, 1.60), 0, .9, 48)
    A.ring(ctx, "bowl_b", .27, .13, "gold", T(0, 0, 1.00), 0, .9, 32)
    for i in range(6):
        k = R("Z", 60 * i) @ T(0, -.36, .93) @ R("X", 47)
        A.front(ctx, f"sepal{i}", A.feather(1.0, .62, 0, 8), .08, "edge", k, 0, .035, segs=2)
        A.line(ctx, f"sepal_l{i}", [(0, t) for t in (.15, .4, .65, .85)], .05, "gold", k @ T(0, -.08, 0) @ R("X", 90), .7, taper=lambda t: 1.1 - .7 * t, seg=6)
    # 笠と受け皿をつなぐ細い柱。顔の前は空ける
    for i, a in enumerate((68, 124, 180, 236, 292)):
        c, s = cos(radians(a - 90)), sin(radians(a - 90))
        G.tube(ctx, f"rib{i}", [(r * c, r * s, z) for r, z in P.spline([(1.00, 1.58), (1.26, 1.95), (1.34, 2.40), (1.24, 3.04)], 6)], .048, "gold", 8)


def wisp_body(ctx):
    # 笠の下の暗がり。中の火の色が、下のほうだけに少し見える
    G.lathe(ctx, "dark", P.spline([(.0004, 1.22), (.62, 1.28), (.96, 1.62), (1.04, 2.15), (.98, 2.70), (.74, 3.16), (.0004, 3.3)], 4), "trim", 48)
    for i in range(7):                                    # 受け皿からのぞく熾き火
        a = radians(-90 + 24 * (i - 3))
        G.lathe(ctx, f"coal{i}", [(.0004, -.12), (.13, -.05), (.12, .07), (.0004, .13)], "ember" if i % 2 else "soot", 8, T(.93 * cos(a), .93 * sin(a), 1.60) @ R("X", 20 * (i % 3)))


def _eye(ctx, s):
    glow_eye(ctx, "eye", R("Z", s * 25) @ T(0, -1.00, 2.42) @ R("X", 88), .31, "ember")


def wisp_eye_l(ctx):
    _eye(ctx, 1)


def wisp_eye_r(ctx):
    _eye(ctx, -1)


def wisp_tail(ctx):
    """受け皿の下に連なって浮く、だんだん小さくなる石。"""
    G.lathe(ctx, "core", [(.0004, -.62), (.07, -.55), (.10, .2), (.13, 1.0), (.0004, 1.06)], "ember", 12)
    _egg(ctx, "t0", [(.24, .44), (.38, .50), (.47, .66), (.40, .84), (.26, .88)], "face", (1, .92, 1), None, 28, (60, -120))
    A.ring(ctx, "t0_g", .44, .06, "gold", T(0, 0, .74) @ S(1, .92, 1), 0, .9, 28)
    _egg(ctx, "t1", [(.15, .06), (.25, .10), (.31, .20), (.25, .32), (.15, .35)], "edge", (1, .92, 1), None, 22)
    G.lathe(ctx, "tip", [(.0004, -.72), (.06, -.60), (.17, -.32), (.18, -.22), (.10, -.14), (.0004, -.14)], "trim", 18)


def _hand(ctx, s):
    """柱の外に浮く石の手。緑青の爪が 3 本。"""
    m = T(s * 1.86, -.46, 1.62) @ R("Y", -s * 14) @ R("X", 18)
    _egg(ctx, "palm", [(.12, -.24), (.27, -.18), (.34, .0), (.29, .20), (.14, .28)], "face", (1, .9, 1), m, 24, (90,))
    A.ring(ctx, "cuff", .27, .09, "trim", m @ S(1, .9, 1) @ T(0, 0, .20), 0, .9, 24)
    A.ring(ctx, "cuff_g", .30, .035, "gold", m @ S(1, .9, 1) @ T(0, 0, .13), 0, .9, 24)
    for i in (-1, 0, 1):
        k = m @ T(i * .19, -.08, -.17) @ R("Y", -i * 16) @ R("X", -20)
        _egg(ctx, f"claw{i + 1}", [(.008, -.44), (.055, -.30), (.105, -.12), (.09, .0), (.03, .04)], "trim", (1, 1, 1), k, 12)


def wisp_hand_l(ctx):
    _hand(ctx, 1)


def wisp_hand_r(ctx):
    _hand(ctx, -1)


def wisp_orb(ctx):
    """まわりを漂う小さなともしびの皿。仲間を癒やすたびに 1 つ飛んでいく。原点は皿の中心。"""
    G.lathe(ctx, "cup", [(.0004, -.30), (.07, -.27), (.10, -.20), (.22, -.13), (.27, .0), (.22, .0), (.0004, -.08)], "trim", 24)
    A.ring(ctx, "cup_g", .25, .05, "gold", T(), 0, .9, 24)
    G.lathe(ctx, "knob", [(.0004, -.44), (.05, -.40), (.05, -.33), (.0004, -.28)], "gold", 12)
    G.lathe(ctx, "coal", [(.17, -.05), (.12, .03), (.0004, .06)], "ember", 10)
