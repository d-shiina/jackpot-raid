"""行商人の新しい案。原点と目の位置は merchant_body / head / arm と同じ（取り決め AF-RUIN-1）。

体は足元、頭は首（高さ 2.3）、腕は肩（横 .70・高さ 1.50）が原点。目は頭の (±.27, -.70, .02) にゲームが置く。
owl_* = まるいフクロウの旅商人。腕は手ではなく翼。 spirit_* = 遺跡の石の精。腕は浮いた石の手。
"""
from math import cos, pi, radians, sin

from .. import geo as G
from .. import poly as P
from ..geo import R, T
from . import altar as A
from . import ruin_goods as K
from .ruin import curl, leaves
from .ruin_goods import band, radius_at, sheet, swirl_on
from .ruin_guard import _egg

GROUPS = {
    "merchant_owl": ("owl_body", "owl_head", "owl_arm"),
    "merchant_spirit": ("spirit_body", "spirit_head", "spirit_arm"),
}


def _plume(ctx, name, L, w, slot, M, h=.05, bend=0.0, spine=None):
    """羽根 1 枚。M の +Z が先、-Y が表。"""
    A.front(ctx, name, A.feather(L, w, bend, 7), h, slot, M, 0, h * .4, segs=2)
    if spine:
        A.line(ctx, name + "_l", [(bend * L * t * t, L * t) for t in (.10, .4, .65, .86)], w * .10, spine, M @ T(0, -h, 0) @ R("X", 90), .7, taper=lambda t: 1.1 - .8 * t, seg=5)


def _scarf(ctx, z, r, sc=.93):
    for k, (dz, dr, h) in enumerate(((0, 0, .17), (.17, -.08, .15))):
        G.tube(ctx, f"scarf{k}", [((r + dr) * cos(a), (r + dr) * sc * sin(a) - .02, z + dz + .04 * sin(2 * a + k)) for a in [2 * pi * i / 32 for i in range(32)]], h, "madder", 10, True, .85)


def _pack(ctx, M, w=1.0):
    """背負いの荷。箱かばんに巻いた布と、横から下がる小物。正面からも両脇に見える幅にする。"""
    q = lambda a, b: A.squircle(a * w, b, 4, 28)
    G.loft(ctx, "pack", [(q(1.5, .60), 0), (q(1.84, .84), .10), (q(1.90, .88), .70), (q(1.80, .82), 1.36), (q(1.45, .60), 1.48)], "leather", M=M)
    for z in (.34, 1.06):
        G.loft(ctx, f"strap{z}", [(q(1.95, .93), z - .05), (q(1.98, .96), z), (q(1.95, .93), z + .05)], "wood_l", M=M)
    K._roll(ctx, "roll", .23, 2.10 * w, M @ T(0, .02, 1.70), "dye")
    K._roll(ctx, "roll2", .17, 1.60 * w, M @ T(0, .0, 2.06), "madder")
    # 右に巻物、左に鍋と小さな灯り
    for i, (x, a, L) in enumerate(((.60, 10, .78), (.78, 22, .66))):
        m = M @ T(x * w, .0, 1.40) @ R("Y", a)
        G.lathe(ctx, f"map{i}", [(.0004, 0), (.085, 0), (.085, L), (.05, L), (.04, L - .04), (.0004, L - .04)], "canvas", 14, m)
        A.ring(ctx, f"map_r{i}", .088, .05, "madder", m @ T(0, 0, L * .7), 0, .7, 14)
    m = M @ T(-1.10 * w, -.12, .62)
    G.tube(ctx, "hook", [(.16, 0, .56), (.0, 0, .60), (0, 0, .38)], .025, "gold", 6, M=m)
    G.lathe(ctx, "lamp_c", [(.0004, .40), (.06, .36), (.15, .26), (.155, .22)], "gold", 14, m)
    G.lathe(ctx, "lamp", [(.0004, -.02), (.10, .0), (.14, .11), (.11, .22), (.0004, .23)], "ember", 14, m)
    A.ring(ctx, "lamp_b", .12, .05, "gold", m @ T(0, 0, -.01), 0, .9, 14)


# ---- 案 A: フクロウの旅商人 ----

OWL = [(.40, .10), (.80, .20), (1.02, .55), (1.06, .98), (.96, 1.42), (.76, 1.80), (.52, 2.02), (.36, 2.08)]


def owl_body(ctx):
    sc = (1, .88, 1)
    _egg(ctx, "body", OWL, "canvas", sc, None, 44, (), .008)
    # 胸の羽毛。下の段から重ねる
    for row, (z, n, L) in enumerate(((.52, 9, .36), (.80, 9, .36), (1.08, 8, .36), (1.35, 7, .34))):
        for i in range(n):
            a = (i - (n - 1) / 2) * (13.5 + row)
            r = radius_at(OWL, z) / (sin(radians(a)) ** 2 + (cos(radians(a)) / .88) ** 2) ** .5 + .015 + .014 * (i % 2)    # 体はだ円。隣と同じ面に重ねない
            _plume(ctx, f"chest{row}{i}", L, .29, "bone" if (i + row) % 2 else "canvas", R("Z", a) @ T(0, -r - .01, z + .26) @ R("X", -6 + 5 * row) @ R("Y", 180), .05)
    # 羽織。前を開けて、背中と脇をつつむ
    def coat(u, v):
        a = radians(52 + 256 * u)
        z = 1.92 - 1.62 * v
        r = radius_at(OWL, z) + .07 + .10 * v + .02 * sin(9 * a) * v
        return (sin(a) * r, -cos(a) * r * .90, z - .10 * cos(a) * v)
    sheet(ctx, "coat", coat, 40, 14, "night", .06)
    for k, u in enumerate((0, 1)):
        G.tube(ctx, f"coat_e{k}", [coat(u, i / 14) for i in range(15)], .055, "dye", 8)
    G.tube(ctx, "coat_h", [coat(i / 48, .995) for i in range(49)], .055, "dye", 8)
    G.tube(ctx, "coat_g", [coat(i / 48, .92) for i in range(49)], .038, "gold", 6)
    # 閉じた左の翼
    for i, (a, L, z) in enumerate(((-52, .98, 1.62), (-68, 1.14, 1.60), (-85, 1.05, 1.56))):
        r = radius_at(OWL, 1.3) + .13
        _plume(ctx, f"wing{i}", L, .50, "bone" if i == 1 else "dye", R("Z", a) @ T(0, -r * .95 - .03 * (i == 0), z) @ R("X", -13) @ R("Y", 180), .07, 0, "gold")
    # 斜めがけのかばん
    belt = [(-.62, 1.56), (-.36, 1.36), (-.05, 1.16), (.28, .98), (.56, .84)]
    G.tube(ctx, "belt", [(x, -.93 * (max(.0, (radius_at(OWL, z) + .06) ** 2 - x * x)) ** .5 - .02, z) for x, z in P.spline(belt, 5)], .055, "leather", 8, flat=.6)
    m = T(.60, -.93, .74) @ R("Z", 26)
    q = lambda w, d: A.squircle(w, d, 4, 20)
    G.loft(ctx, "bag", [(q(.34, .18), -.26), (q(.50, .30), -.17), (q(.50, .30), .08), (q(.42, .22), .17)], "leather", M=m)
    A.front(ctx, "bagf", [(-.26, .18), (.26, .18), (.23, -.03), (0, -.13), (-.23, -.03)], .05, "madder", m @ T(0, -.14, 0), 0, .015, segs=1)
    curl(ctx, "bagc", .07, m @ T(0, -.195, .04) @ R("X", 90), .028, "gold")
    # 足
    for s in (-1, 1):
        for i in (-1, 0, 1):
            k = T(s * .36, -.52, .07) @ R("Z", i * 26 + s * 8)
            G.tube(ctx, f"toe{s}{i}", [(0, 0, .02), (0, -.22, .05), (0, -.38, .01), (0, -.46, -.04)], lambda t: .085 * (1.05 - .75 * t), "gold", 8, M=k)
    _scarf(ctx, 1.86, .60)
    sheet(ctx, "tail", lambda u, x: (.10 + (u - .5) * .30 + .08 * x, -.72 - .34 * sin(x * 1.5), 1.84 - .50 * x), 4, 10, "madder", .06)
    _pack(ctx, T(0, .95, .74), .98)


def owl_head(ctx):
    prof = [(.30, -.34), (.62, -.24), (.80, .0), (.80, .26), (.62, .52), (.30, .66), (.0, .68)]
    _egg(ctx, "head", prof, "canvas", (1, .84, 1), None, 40, (), .006)
    F = T(0, -.56, .02)
    for s in (-1, 1):                                    # 顔の羽根。目を囲むハート形
        for i in range(10):
            a = -30 + 230 * i / 9
            L = .34 + .10 * max(0, sin(radians(a))) - (.10 if 40 < a < 175 else 0)    # 上は帽子のつばに当てない
            d = R("Y", 90 - a) if s > 0 else R("Y", -(90 - a))
            _plume(ctx, f"f{s}{i}", L, .23, "bone" if i % 2 else "canvas", F @ T(s * .27, .03 - .014 * (i % 2), 0) @ d @ T(0, 0, .12) @ R("X", 13), .045)
        A.ring(ctx, f"eye{s}", .185, .06, "leather", F @ T(s * .27, -.09, 0) @ R("X", 90), 0, .8, 26)
        G.lathe(ctx, f"cup{s}", [(.17, 0), (.15, .02), (.0004, .02)], "soot", 20, F @ T(s * .27, -.06, 0) @ R("X", 90))
        for i in range(2):                               # 羽角。帽子のつばを突き抜けて横へ
            _plume(ctx, f"ear{s}{i}", .62 - .12 * i, .22, "dye" if i == 0 else "bone", T(s * (.60 + .04 * i), -.30 + .05 * i, .22 - .10 * i) @ R("Y", s * (66 + 18 * i)), .06, .12 * s, "gold" if i == 0 else None)
    G.prism(ctx, "beak", [(-.10, .05), (0, .12), (.10, .05), (.07, -.12), (0, -.27), (-.07, -.12)], -.17, .04, "gold", (), .07, 3, F @ T(0, -.08, -.04))
    # つばの広い旅の帽子
    H = T(.02, .06, .53) @ R("Y", -5) @ R("X", 3)
    rings, n = [], 48
    for r, z in ((.50, .06), (.80, .045), (1.10, -.03), (1.20, -.075), (1.19, -.12), (1.08, -.09), (.78, -.01), (.46, .0)):
        rings.append([(r * cos(a), r * .92 * sin(a), z + .09 * cos(2 * a) * (r / 1.2) ** 2) for a in [2 * pi * i / n for i in range(n)]])
    v, f = G._bridge(rings, False, cap=False)
    G.weighted(G.from_pydata(ctx, "brim", v, f, "wood_l", H))
    crown = [(.62, .0), (.60, .16), (.54, .40), (.44, .54), (.22, .60), (.0, .585)]
    _egg(ctx, "crown", crown, "wood_l", (1, .92, 1), H, 32, (), .012)
    band(ctx, "ribbon", crown, .05, .20, .03, "madder", 32, (1, .92, 1)).data.transform(H)
    _plume(ctx, "hat_f", .92, .24, "dye", H @ T(.50, -.22, .10) @ R("Y", 34) @ R("X", 8), .05, .16, "gold")
    _plume(ctx, "hat_f2", .62, .20, "bone", H @ T(.50, -.27, .08) @ R("Y", 58) @ R("X", 8), .05, .16)
    G.brilliant(ctx, "gem", .085, .06, "glow", 8, H @ T(.50, -.36, .12) @ R("Z", 40))


def owl_arm(ctx):
    """右肩から伸ばした翼。先の 5 枚を指のように開く。"""
    _egg(ctx, "root", [(.12, -.12), (.25, -.04), (.27, .16), (.24, .40), (.17, .60), (.05, .70)], "canvas", (1, .60, 1), None, 24, (), .01)
    G.lathe(ctx, "sleeve", [(.20, -.05), (.27, .10), (.32, .34), (.31, .38), (.26, .34)], "night", 22, None, (1, .72, 1))
    A.ring(ctx, "hem", .315, .07, "dye", G.S(1, .72, 1) @ T(0, 0, .35), 0, .9, 22)
    for i, (a, L) in enumerate(((-40, .66), (-20, .82), (0, .90), (20, .82), (40, .66))):
        _plume(ctx, f"p{i}", L, .25, "dye" if i % 2 == 0 else "bone", T(.0, .015 * i, .40) @ R("Y", a) @ R("X", 7), .055, .05 * (1 if a > 0 else -1), "gold")
    for i, a in enumerate((-24, -4, 16, 32)):
        _plume(ctx, f"c{i}", .34, .21, "canvas" if i % 2 else "bone", T(0, -.07, .34) @ R("Y", a) @ R("X", 6), .05)


# ---- 案 B: 石の精の行商人 ----

def spirit_body(ctx):
    sc = (1, .86, 1)
    prof = [(.34, .72), (.60, .80), (.72, 1.05), (.62, 1.44), (.46, 1.74), (.30, 1.88)]
    _egg(ctx, "trunk", prof, "dry", sc, None, 40, (), .02)
    # 浮いた下の石と、すき間の光
    G.lathe(ctx, "core", [(.0004, .16), (.12, .24), (.20, .80), (.22, 1.9), (.18, 2.0), (.0004, 2.0)], "glow", 16)
    _egg(ctx, "low", [(.20, .36), (.44, .42), (.52, .54), (.42, .68), (.20, .70)], "dry", sc, None, 28)
    _egg(ctx, "low2", [(.04, .06), (.18, .10), (.25, .20), (.17, .30), (.05, .32)], "dry", sc, None, 20)
    # 風をはらんだ肩掛け
    def cape(u, v):
        a = 2 * pi * u
        z = 1.90 - 1.02 * v
        r = .50 + .60 * v ** .55 + .035 * v * cos(9 * a)
        return (sin(a) * r, -cos(a) * r * .90, z - .20 * v * v * (.5 + .5 * cos(a)) + .03 * v * sin(9 * a))
    sheet(ctx, "cape", cape, 54, 12, "night", .06)
    for v, w, slot in ((.99, .06, "dye"), (.88, .035, "gold")):
        G.tube(ctx, f"cape_{slot}", [cape(i / 54, v) for i in range(54)], w, slot, 7, True)
    for s in (-1, 0, 1):
        x = .60 * s
        curl(ctx, f"cape_c{s}", .15, T(x, -.98 + .22 * abs(s), 1.18) @ R("Z", s * 36) @ R("X", 70), .055, "gold", s or 1)
    _scarf(ctx, 1.88, .50)
    A.ring(ctx, "clasp", .15, .07, "gold", T(0, -.66, 1.86) @ R("X", 80), 0, .9, 20)
    G.brilliant(ctx, "clasp_g", .11, .07, "glow", 8, T(0, -.67, 1.86))
    # 閉じた左手。胸の前に浮かべて、巻物を持つ
    H = T(-.86, -.62, 1.02) @ R("Z", -18) @ R("X", 58)
    _egg(ctx, "palm", [(.10, -.20), (.22, -.14), (.27, .02), (.20, .16), (.08, .20)], "dry", (1, .8, 1), H, 20)
    for i in (-1, 0, 1):
        _egg(ctx, f"fi{i}", [(.04, 0), (.085, .05), (.10, .15), (.08, .24), (.03, .27)], "dry", (1, 1, 1), H @ T(i * .155, -.06, .14) @ R("X", 48), 12)
    A.ring(ctx, "lw", .25, .10, "gold", H @ T(0, 0, -.12), 0, .9, 20)
    m = T(-.86, -.86, 1.12) @ R("Y", 78)
    G.lathe(ctx, "scroll", [(.0004, -.44), (.10, -.44), (.10, .44), (.0004, .44)], "canvas", 16, m)
    for z in (-.46, .46):
        G.lathe(ctx, f"sk{z}", [(.0004, -.05), (.06, -.05), (.075, 0), (.06, .05), (.0004, .05)], "wood", 12, m @ T(0, 0, z))
    _pack(ctx, T(0, .92, .66), .98)


def spirit_head(ctx):
    prof = [(.36, -.42), (.74, -.32), (.92, -.02), (.90, .32), (.70, .62), (.36, .78), (.0, .80)]
    _egg(ctx, "head", prof, "dry", (1, .64, 1), None, 48, (70, -70, 150, -150), .02)
    # 顔。くぼんだ暗い面に目が灯る
    q = [(x, z + .0) for x, z in A.squircle(1.06, .56, 3.2, 40)]
    G.prism(ctx, "face", q, -.08, .20, "soot", (), .04, 2, T(0, -.57, .0))
    G.tube(ctx, "face_r", [(x * 1.06, -.64, z * 1.10) for x, z in q], .075, "dry", 8, True)
    for s in (-1, 1):
        # まゆの石と、横に巻いた渦の角
        G.prism(ctx, f"brow{s}", [(s * x, z) for x, z in ((.04, .0), (.30, .06), (.54, -.02), (.56, .14), (.32, .24), (.05, .17))], -.20, .06, "bone", (), .06, 2, T(0, -.60, .31))
        m = T(s * .86, -.20, .10) @ R("Z", s * 48)
        G.lathe(ctx, f"hb{s}", [(.34, -.10), (.36, .0), (.30, .07), (.0004, .08)], "bone", 24, m @ R("X", 90))
        curl(ctx, f"horn{s}", .23, m @ T(0, -.075, 0) @ R("X", 90), .10, "trim", s)
    G.lathe(ctx, "mark", [(.13, -.03), (.13, .03), (.10, .05), (.0004, .05)], "trim", 24, T(0, -.50, .60) @ R("X", 62))
    curl(ctx, "mark_c", .075, T(0, -.55, .625) @ R("X", 62), .03, "glow")
    # 頭の苔と、芽ぶいたイチョウ
    G.tube(ctx, "stem", [(0, .02, .76), (.03, .0, .96), (-.02, -.02, 1.12)], lambda t: .04 * (1.1 - .5 * t), "wood", 8)
    for i, (a, L) in enumerate(((-58, .30), (-4, .38), (52, .32))):
        o = [(x * L * 1.25, z * L * 1.25) for x, z in ((.04, 0), (.30, .30), (.60, .52), (.52, .74), (.30, .88), (.06, .86), (0, .66), (-.06, .86), (-.30, .88), (-.52, .74), (-.60, .52), (-.30, .30), (-.04, 0))]
        A.front(ctx, f"gk{i}", o, .035, "gold", T(-.02, -.04 - .02 * i, 1.08) @ R("Y", a) @ R("X", 12), 0, .012, segs=2)


def spirit_arm(ctx):
    """浮いた前腕の石と、太い指の手。手のひらを手前へ向け、親指は顔の側（-X）。"""
    G.tube(ctx, "core", [(0, 0, -.05), (0, 0, .4), (0, 0, .82)], .07, "glow", 8)
    _egg(ctx, "up", [(.08, .02), (.17, .06), (.21, .16), (.16, .27), (.07, .30)], "dry", (1, .9, 1), None, 20)
    _egg(ctx, "fore", [(.12, .36), (.21, .40), (.27, .56), (.25, .72), (.14, .78)], "dry", (1, .88, 1), None, 26)
    A.ring(ctx, "wrist", .25, .10, "gold", G.S(1, .88, 1) @ T(0, 0, .69), 0, .9, 24)
    _egg(ctx, "palm", [(.12, .80), (.23, .84), (.28, .96), (.24, 1.09), (.10, 1.13)], "dry", (1, .66, 1), None, 24)
    f = [(.04, 0), (.080, .05), (.095, .15), (.080, .25), (.03, .285)]
    for x, a in ((-.155, -13), (.0, 1), (.155, 15)):
        _egg(ctx, f"f{x}", f, "dry", (1, .95, 1), T(x, -.02, 1.06) @ R("Y", a) @ R("X", 12), 14)
    _egg(ctx, "th", [(r * 1.02, z * .92) for r, z in f], "dry", (1, .95, 1), T(-.22, -.05, .90) @ R("Y", -48) @ R("X", 12), 14)
    curl(ctx, "pc", .09, T(0, -.185, .965) @ R("X", 90), .032, "glow")
