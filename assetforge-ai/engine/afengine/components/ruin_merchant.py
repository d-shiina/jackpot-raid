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
            L = .30 + .10 * max(0, sin(radians(a))) - (.10 if 40 < a < 175 else 0)    # 上は帽子のつばに当てない
            d = R("Y", 90 - a) if s > 0 else R("Y", -(90 - a))
            _plume(ctx, f"f{s}{i}", L, .23, "bone" if i % 2 else "canvas", F @ T(s * .27, .03 - .014 * (i % 2), 0) @ d @ T(0, 0, .165) @ R("X", 13), .045)
        A.ring(ctx, f"eye{s}", .185, .06, "leather", F @ T(s * .27, -.09, 0) @ R("X", 90), 0, .8, 26)
        G.lathe(ctx, f"cup{s}", [(.17, 0), (.15, .02), (.0004, .02)], "soot", 20, F @ T(s * .27, -.085, 0) @ R("X", 90))    # まばたきで見える目の奥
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
    _egg(ctx, "root", [(.06, .02), (.15, .08), (.21, .20), (.23, .40), (.17, .60), (.05, .70)], "canvas", (1, .60, 1), None, 24, (), .01)
    G.lathe(ctx, "sleeve", [(.20, -.05), (.27, .10), (.32, .34), (.31, .38), (.26, .34)], "night", 22, None, (1, .72, 1))
    A.ring(ctx, "hem", .315, .07, "dye", G.S(1, .72, 1) @ T(0, 0, .35), 0, .9, 22)
    for i, (a, L) in enumerate(((-40, .66), (-20, .82), (0, .90), (20, .82), (40, .66))):
        _plume(ctx, f"p{i}", L, .25, "dye" if i % 2 == 0 else "bone", T(.0, .015 * i, .40) @ R("Y", a) @ R("X", 7), .055, .05 * (1 if a > 0 else -1), "gold")
    for i, a in enumerate((-24, -4, 16, 32)):
        _plume(ctx, f"c{i}", .34, .21, "canvas" if i % 2 else "bone", T(0, -.07, .34) @ R("Y", a) @ R("X", 6), .05)


# ---- 案 B: 石の精の行商人 ----

def _mitt(ctx, name, M, s, k=1.0):
    """ころんとした石の手。+Z が指先、-Y が手のひら。s は親指の側。"""
    _egg(ctx, name, [(.10, -.20), (.23, -.15), (.29, .0), (.25, .15), (.10, .21)], "dry", (k, .78 * k, k), M, 24, (), .01)
    f = [(.05, 0), (.105, .05), (.120, .13), (.095, .21), (.03, .245)]
    for i, a in ((-1, -20), (0, 0), (1, 20)):
        _egg(ctx, f"{name}{i}", [(r * k, z * k) for r, z in f], "dry", (1, .95, 1), M @ T(i * .165 * k, -.02, .12 * k) @ R("Y", a) @ R("X", 10), 14, (), .006)
    _egg(ctx, name + "t", [(r * k, z * k) for r, z in f], "dry", (1, .95, 1), M @ T(s * .20 * k, -.05, -.05 * k) @ R("Y", s * 58) @ R("X", 10), 14, (), .006)


def spirit_body(ctx):
    """小さなしずく形の体。頭より細くして、頭でっかちに見せる。"""
    sc = (1, .88, 1)
    G.lathe(ctx, "core", [(.0004, .20), (.10, .26), (.16, .70), (.20, 1.9), (.16, 2.0), (.0004, 2.0)], "glow", 16)
    _egg(ctx, "trunk", [(.30, .66), (.54, .74), (.62, .95), (.54, 1.40), (.40, 1.74), (.26, 1.88)], "dry", sc, None, 36)
    _egg(ctx, "low", [(.14, .34), (.32, .38), (.38, .47), (.30, .58), (.14, .61)], "dry", sc, None, 26)
    _egg(ctx, "low2", [(.03, .09), (.13, .12), (.18, .19), (.12, .26), (.04, .28)], "dry", sc, None, 18)

    def cape(u, v):
        a = 2 * pi * u
        z = 1.90 - 1.00 * v
        r = .40 + .46 * v ** .62 + .030 * v * v * cos(8 * a)
        return (sin(a) * r, -cos(a) * r * .92, z - .10 * v * v * (.5 + .5 * cos(a)) + .035 * v * v * sin(8 * a))
    sheet(ctx, "cape", cape, 56, 12, "night", .06)
    G.tube(ctx, "cape_h", [cape(i / 56, .99) for i in range(56)], .065, "dye", 8, True)
    # すその上に、小さな金の丸を並べる
    for i in range(16):
        x, y, z = cape(i / 16, .84)
        a = 2 * pi * i / 16
        G.lathe(ctx, f"dot{i}", [(.052, -.02), (.052, .02), (.03, .035), (.0004, .038)], "gold", 14, T(x + sin(a) * .035, y - cos(a) * .035, z) @ R("Z", 360 * i / 16) @ R("X", 78))
    # ふっくらした襟巻きと、胸の大きな結び目
    _scarf(ctx, 1.84, .46)
    for s in (-1, 1):
        o = P.spline([(0, .04), (.16, .17), (.36, .17), (.42, 0), (.36, -.17), (.16, -.17), (0, -.04)], 4)
        G.prism(ctx, f"bow{s}", [(s * x, z) for x, z in o], -.07, .07, "madder", (), .05, 3, T(0, -.62, 1.72) @ R("Y", s * 12))
        sheet(ctx, f"bowt{s}", lambda u, x, s=s: (s * (.05 + .20 * x) + (u - .5) * (.13 + .07 * x), -.64 - .16 * x, 1.68 - .40 * x), 3, 8, "madder", .05)
    A.ring(ctx, "clasp", .115, .06, "gold", T(0, -.70, 1.72) @ R("X", 88), 0, .9, 20)
    G.brilliant(ctx, "clasp_g", .09, .06, "glow", 8, T(0, -.71, 1.72))
    # 右手は、小さな灯りを下げる
    H = T(-.90, -.46, 1.12) @ R("Z", -16) @ R("Y", -164) @ R("X", -22)
    _mitt(ctx, "hand", H, -1, .92)
    A.ring(ctx, "hand_r", .21, .08, "gold", T(-.85, -.42, 1.32) @ R("Y", 14), 0, .9, 20)
    m = T(-.95, -.56, .34)
    A.ring(ctx, "lp_h", .13, .035, "gold", m @ T(0, 0, .56) @ R("X", 90), 0, 1, 20)
    G.lathe(ctx, "lp_c", [(.0004, .45), (.06, .43), (.17, .33), (.20, .27), (.17, .24)], "trim", 18, m)
    G.lathe(ctx, "lp", [(.0004, -.03), (.11, .0), (.165, .11), (.14, .24), (.0004, .25)], "glow_w", 18, m)
    A.ring(ctx, "lp_b", .125, .055, "gold", m @ T(0, 0, -.01), 0, .9, 18)
    for i in range(4):
        a = pi / 4 + pi / 2 * i
        G.tube(ctx, f"lp_{i}", [(r * cos(a), r * sin(a), z) for r, z in ((.125, .0), (.185, .11), (.165, .26))], .018, "gold", 6, M=m)
    _pack(ctx, T(0, .86, .66), .92)


def spirit_head(ctx):
    """まるい大きな頭。目を下のほうに見せるため、おでこを高くする。"""
    prof = [(.34, -.52), (.70, -.44), (.92, -.16), (.97, .14), (.90, .46), (.70, .73), (.38, .89), (.0, .94)]
    sc = (1, .66, 1)
    _egg(ctx, "head", prof, "dry", sc, None, 56, (), .008)
    # 顔のくぼみ。角のない横長のまる
    q = A.squircle(1.12, .64, 2.5, 48)
    G.prism(ctx, "face", q, -.08, .22, "soot", (), .04, 2, T(0, -.625, -.02))
    G.tube(ctx, "face_r", [(x * 1.05, -.675, z * 1.08 - .02) for x, z in q], .085, "dry", 10, True)
    # 小さな笑った口と、ほっぺの赤み
    G.tube(ctx, "smile", [(.085 * t, -.715, -.135 - .045 * (1 - t * t)) for t in [i / 6 - 1 for i in range(13)]], .021, "ember", 8)
    for s in (-1, 1):
        G.lathe(ctx, f"blush{s}", [(.135, -.03), (.135, .012), (.10, .028), (.0004, .032)], "blush", 24, T(s * .735, -.47, -.20) @ R("Z", s * 42) @ G.S(1, 1, .72) @ R("X", 90))
        # ちょこんと上がった、まるいまゆ
        _egg(ctx, f"brow{s}", [(.02, -.14), (.055, -.09), (.066, 0), (.055, .09), (.02, .14)], "trim", (1, .7, 1), T(s * .30, -.655, .435) @ R("Y", 90 + s * 14), 12, (), .003)
        # 渦の耳。前を向けて丸く
        m = T(s * .95, -.24, .10) @ R("Z", s * 34)
        G.lathe(ctx, f"ear{s}", [(.17, .10), (.23, .06), (.24, -.02), (.20, -.09), (.0004, -.10)], "bone", 26, m @ R("X", 90) @ G.S(1, 1, -1))
        curl(ctx, f"earc{s}", .135, m @ T(0, -.115, 0) @ R("X", 90), .058, "trim", s)
    # 苔のぼうし。ふちを波打たせて、頭にかぶせる
    n, rings = 56, []
    for t in (0, .02, .2, .4, .6, .76, .88, .96, .995):
        ring = []
        for i in range(n):
            a = 2 * pi * i / n
            z = .47 + .05 * cos(7 * a) + .02 * cos(3 * a + 1)
            z = z + (.93 - z) * t
            r = radius_at(prof, z) + (.0 if t == 0 else .055 * (1 - t ** 4) + .02 * sin(pi * t))
            ring.append((r * cos(a), r * sc[1] * sin(a) * 1.02, z + (.0 if t == 0 else .03)))
        rings.append(ring)
    v, f = G._bridge(rings, False, cap=True)
    G.weighted(G.from_pydata(ctx, "moss", v, f, "leaf"))
    # ふたばのように開いたイチョウ
    G.tube(ctx, "stem", [(0, .0, .90), (.02, -.01, 1.02), (-.01, -.02, 1.10)], lambda t: .045 * (1.1 - .5 * t), "wood", 8)
    for s, L in ((-1, .36), (1, .42)):
        o = P.spline([(x * L * 1.2, z * L * 1.2) for x, z in ((.05, 0), (.34, .34), (.62, .60), (.50, .82), (.28, .92), (.07, .86), (0, .70), (-.07, .86), (-.28, .92), (-.50, .82), (-.62, .60), (-.34, .34), (-.05, 0))], 3)
        A.front(ctx, f"gk{s}", o, .045, "gold", T(-.01, -.03, 1.08) @ R("Y", s * 62) @ R("X", 14), 0, .015, segs=2)


def spirit_arm(ctx):
    """浮いた石の腕と、ころんとした手。手のひらを手前へ向け、親指は顔の側（-X）。"""
    G.tube(ctx, "core", [(0, 0, .10), (0, 0, .4), (0, 0, .72)], .06, "glow", 8)
    _egg(ctx, "up", [(.06, .04), (.14, .08), (.17, .17), (.13, .26), (.06, .29)], "dry", (1, .9, 1), None, 20, (), .008)
    _egg(ctx, "fore", [(.10, .34), (.19, .38), (.23, .50), (.20, .62), (.10, .66)], "dry", (1, .9, 1), None, 24, (), .008)
    A.ring(ctx, "wrist", .205, .085, "gold", T(0, 0, .60), 0, .9, 24)
    M = T(0, 0, .93)
    _mitt(ctx, "hand", M, -1, 1.12)
    curl(ctx, "pc", .10, M @ T(0, -.265, -.01) @ R("X", 90), .036, "glow")
