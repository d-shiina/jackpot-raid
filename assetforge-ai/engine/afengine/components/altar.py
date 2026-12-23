"""操作台（祭壇）の部品セット。取り決め AF-ALTAR-1。

ゲームは部品を名前で差し替える。原点・寸法・材質の名前（gem / shell / emblem / rune / circuit）は取り決めで固定で、
形と塗りだけを案ごとに変える。各部品は 1 つのノードで、自分の原点のまわりに作る。
"""
from math import cos, pi, radians, sin

from mathutils import Matrix, Vector

from .. import geo as G
from .. import poly as P
from ..geo import R, T

LAY = R("X", -90)                                   # 輪郭 (x, 奥) を面の上に寝かせる
DECK = T(0, -.605, .6675) @ R("X", 38.5)            # 操作台の面
CORE_X, BTN_X, BOARD_X = -.955, (-.484, 0.0, .484), 1.60
CORE_K = .84                                        # 起動核はゲーム側でこの倍率にして置く（J との間を空ける）
RACK = (-1.040, .842, .400)                         # 欠片。3 本目がリールの枠に重ならない位置
SOCKET_DX = .112
LCD_Z, WIN_X, WIN_HW, WIN_Y0, WIN_Y1, HOUSE = .432, .5134, .232, .832, 1.672, .030


# ---- 小さな道具 ----

def flat(ctx, name, outline, h, slot, M, base=0.0, bev=.004, holes=(), segs=3):
    return G.prism(ctx, name, outline, -(base + h), -base, slot, holes, bev, segs, M @ LAY, back_bevel=False)


def front(ctx, name, outline, h, slot, M, base=0.0, bev=.004, holes=(), segs=3):
    return G.prism(ctx, name, outline, -(base + h), -base, slot, holes, bev, segs, M, back_bevel=False)


def line(ctx, name, pts, w, slot, M, h=.5, base=0.0, closed=False, taper=None, seg=8):
    """面の上に半分埋まった、かまぼこ形の線。"""
    r = (lambda t: w / 2 * taper(t)) if taper else w / 2
    return G.tube(ctx, name, [(x, -base, z) for x, z in pts], r, slot, seg, closed, h, M @ LAY)


def arc(r, a0, a1, n=24, cx=0.0, cz=0.0):
    return [(cx + r * cos(radians(a0 + (a1 - a0) * i / n)), cz + r * sin(radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def sector(r0, r1, a0, a1, n=12):
    return P.ring_sector(r0, r1, radians(a0), radians(a1), n)


def squircle(w, h, k=4.0, n=40, cx=0.0, cz=0.0):
    out = []
    for i in range(n):
        c, s = cos(2 * pi * i / n), sin(2 * pi * i / n)
        out.append((cx + w / 2 * abs(c) ** (2 / k) * (1 if c >= 0 else -1), cz + h / 2 * abs(s) ** (2 / k) * (1 if s >= 0 else -1)))
    return out


def squircle_n(r, sides, n=60, soft=.55):
    """角の丸い正多角形。"""
    out = []
    for i in range(n):
        a = 2 * pi * i / n
        step = 2 * pi / sides
        k = cos(step / 2) / cos((a % step) - step / 2)
        k = k * (1 - soft) + soft
        out.append((cos(a) * r * k, sin(a) * r * k))
    return out


def star(r, k=.30, n=4, rot=90.0, cx=0.0, cz=0.0, curve=3, squash=1.0):
    """内側へ反った n 芒星。"""
    out = []
    for i in range(n):
        a = radians(rot + 360 * i / n)
        b = a + pi / n
        c = a + 2 * pi / n
        tip, mid, nxt = Vector((cos(a), sin(a))) * r, Vector((cos(b), sin(b))) * r * k, Vector((cos(c), sin(c))) * r
        for j in range(curve):
            t = j / curve
            out.append(tuple(tip * (1 - t) ** 2 + mid * 2 * t * (1 - t) + mid * t * t))
        for j in range(curve):
            t = j / curve
            out.append(tuple(mid * (1 - t) ** 2 + mid * 2 * t * (1 - t) + nxt * t * t))
    clean = []
    for q in out:
        if not clean or (Vector(q) - Vector(clean[-1])).length > r * .01:
            clean.append(q)
    return [(cx + x * squash, cz + z) for x, z in clean]


def swirl(r, turns=1.15, a0=0.0, inner=.16, n=34, cx=0.0, cz=0.0, flip=1):
    return [(cx + flip * (x - 0), cz + z) for x, z in P.spiral(0, 0, r, r * inner, radians(a0), turns, n)]


def feather(L, w, bend=.18, n=9):
    """片側に反った羽根の輪郭。根元が原点、+z が先。"""
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        c = bend * L * t * t
        k = w * (sin(pi * min(1, t * .92 + .08)) ** .75)
        left.append((c - k * .5, L * t))
        right.append((c + k * .5, L * t))
    return left + right[::-1][1:]


def gem(ctx, name, r, M, sides=8, slot="gem", h=.75):
    return G.lathe(ctx, name, [(r, 0), (r * .98, r * .18), (r * .62, r * h), (.0004, r * (h + .10))], slot, sides, M)


def ring(ctx, name, r, w, slot, M, z=0.0, h=.8, seg=64):
    return G.tube(ctx, name, [(r * cos(2 * pi * i / seg), r * sin(2 * pi * i / seg), z) for i in range(seg)], w / 2, slot, 10, True, 1.0 if h == 1 else h, M)


def turned(ctx, name, prof, slot, M=None, seg=72):
    return G.lathe(ctx, name, prof, slot, seg, M or Matrix())


def glyph(ctx, g, r, M):
    """古代文字の板。UV はゲームの文字の一覧（8×2）を指す。"""
    ob = G.from_pydata(ctx, f"glyph{g}", [(-r, -r, 0), (r, -r, 0), (r, r, 0), (-r, r, 0)], [(0, 1, 2, 3)], "rune", M, recalc=False)
    u, v = (g % 8) / 8, 1 - (g // 8 + 1) / 2
    uv = ob.data.uv_layers.new(name="UVMap")
    for loop in ob.data.loops:
        x, y = (loop.vertex_index in (1, 2)), (loop.vertex_index in (2, 3))
        uv.data[loop.index].uv = (u + .125 * x, v + .5 * y)
    return ob


def spokes(n, off=0.0):
    return [(off + 360 * i / n, R("Z", off + 360 * i / n)) for i in range(n)]


# ---- 祭壇の本体 ----
# 横長の台は使わない。核・停止結晶・刻印の盤・計器は決まった位置にあり、それを何が支えるかが案ごとに違う。

TRAY = P.rrect(.700, .216, .034, 6, 1.022, 0)


def body(ctx, st):
    ctx.node("body")
    st["body"](ctx, st, DECK)
    flat(ctx, "tray", TRAY, .003, "dark", DECK, bev=.0)          # 刻印の並ぶくぼみ
    flat(ctx, "tray_rim", P.offset(TRAY, .018), .014, "trim", DECK, bev=.006, holes=[TRAY])


def rough(outline, rng, k):
    """輪郭をゆるく崩す。隣どうしを平均して、ぎざぎざにはしない。"""
    n = len(outline)
    d = [rng.uniform(-k, k) for _ in range(n)]
    d = [(d[i - 1] + d[i] * 2 + d[(i + 1) % n]) / 4 for i in range(n)]
    c = Vector((sum(x for x, _ in outline) / n, sum(y for _, y in outline) / n))
    return [tuple(Vector(q) + (Vector(q) - c).normalized() * d[i]) for i, q in enumerate(outline)]


def island(ctx, name, outline, D, top=.0, thick=.060, drop=.34, turf=True):
    """浮き岩 1 つ。丸い石の天面、草の縁、下へ細る岩。"""
    rng = ctx.rng
    n = len(outline)
    flat(ctx, name + "_top", outline, thick, "edge", D, top - thick, .020, segs=5)
    if turf:                                     # 石の下からはみ出す草の層
        flat(ctx, name + "_turf", rough(P.offset(outline, .014), rng, .012), .034, "leaf", D, top - thick - .020, .014, segs=4)
    c = Vector((sum(x for x, _ in outline) / n, sum(y for _, y in outline) / n))
    o = outline[::max(1, n // 18)]
    rings = []
    for j, (k, z) in enumerate(((1.0, 0), (.97, .16), (.80, .36), (.58, .62), (.30, .86), (.06, 1.0))):
        ring_ = []
        for x, y in o:
            q = c + (Vector((x, y)) - c) * k * (1 + (rng.uniform(-.10, .10) if j else 0))
            w = D @ Vector((q.x, q.y, top - thick - .030))
            ring_.append(w + Vector((0, .10 * z, -drop * z * (1 + rng.uniform(-.06, .06)))))
        rings.append(ring_)
    v, f = G._bridge(rings, False)
    ob = G.from_pydata(ctx, name + "_rock", v, f, "face", None)
    ob.data.shade_flat()
    G.bevel(ob, .007, 2, 12)


def tuft(ctx, name, M, h, n=10, spread=.030, flower=False):
    rng = ctx.rng
    for k in range(n):
        a, L = rng.uniform(0, 2 * pi), h * rng.uniform(.5, 1.0)
        bx, by, lean = rng.uniform(-spread, spread), rng.uniform(-spread, spread) * .5, rng.uniform(.10, .5) * L
        G.tube(ctx, f"{name}_{k}", [(bx + cos(a) * lean * t * t, by + sin(a) * lean * t * t * .6, L * t * (1 - .15 * t)) for t in (0, .25, .5, .75, 1)],
               lambda t: .0066 * (1 - t) ** .7 + .0004, "leaf", 4, flat=.35, M=M)
    if flower:
        for k in range(2):
            x, z = rng.uniform(-spread, spread), h * rng.uniform(.8, 1.05)
            G.tube(ctx, f"{name}_s{k}", [(x, 0, 0), (x + .006, -.004, z / 2), (x, -.008, z)], .0016, "leaf", 4, M=M)
            for j in range(5):
                a = 2 * pi * j / 5
                G.dome(ctx, f"{name}_p{k}{j}", .0072, .0035, "petal", 8, 2, M @ T(x + cos(a) * .0088, -.011, z + sin(a) * .0088) @ R("X", 90))


def wind_body(ctx, st, D):
    """案 A。核も停止結晶も、草の生えた浮き岩に 1 つずつ載る。岩のあいだから戦場が見える。"""
    spots = [("core", squircle(.480, .400, 2.8, 48, CORE_X, .0), .0), ("tray", squircle(.800, .310, 5, 56, 1.022, .0), .0), ("dial", squircle(.420, .400, 2.2, 44, BOARD_X + .030, .005), -.010)]
    spots += [(f"btn{i}", squircle(.326, .340, 2.6, 44, x, .0), .0) for i, x in enumerate(BTN_X)]
    for name, o, top in spots:
        island(ctx, name, rough(o, ctx.rng, .010), D, top)
    # 欠片を載せる小さな岩と、左右に浮く石
    x, y, z = RACK
    m = T(x, -z, y - .002)
    island(ctx, "rack", squircle(.420, .150, 3, 40), m, 0, .040, .10)
    for i, (x, y, z, w, tilt) in enumerate(((-1.42, .800, .42, .190, 8), (-1.67, .905, .36, .120, -10), (-1.30, .955, .34, .085, 14), (1.37, .840, .40, .110, -8), (1.76, .905, .36, .150, 10), (1.60, 1.010, .34, .075, -14))):
        m = T(x, -z, y) @ R("Y", tilt)
        island(ctx, f"float{i}", squircle(w, w * .62, 2.6, 36), m, 0, w * .20, w * .62)
        tuft(ctx, f"fg{i}", m @ T(-.25 * w, 0, 0), .34 * w + .02, 7, w * .22, i in (0, 4))
        if i in (0, 4):                          # 渦を彫った石碑
            t = m @ T(w * .16, .0, .052)
            G.box(ctx, f"stele{i}", (.074, .036, .120), (0, 0, 0), "edge", .012, 4, t)
            line(ctx, f"stele_s{i}", swirl(.022, 1.2, 90, .18, 24, 0, .014), .0075, "glow", t @ T(0, -.018, 0) @ R("X", 90), .7)
    for name, x, v, h, fl in (("g0", CORE_X - .215, .130, .085, True), ("g1", CORE_X + .195, .165, .060, False), ("g2", BTN_X[0] - .145, .135, .055, False), ("g3", BTN_X[1] + .145, .138, .060, True),
                              ("g4", BTN_X[2] + .140, .140, .055, False), ("g5", .700, .148, .060, True), ("g6", 1.33, .150, .060, False), ("g7", BOARD_X + .17, .150, .085, True)):
        w = D @ Vector((x, v, -.004))
        tuft(ctx, name, T(*w), h, 11, .032, fl)
    for x in (-.242, .242):                       # 岩をつなぐ、短い石の橋
        G.box(ctx, f"bridge{x}", (.150, .060, .026), (0, 0, 0), "face", .010, 3, D @ T(x, 0, -.022))


def star_body(ctx, st, D):
    """案 B。二本の弧が画面を横切って舟の形になり、核と計器がその両端の星になる。"""
    X = 1.98
    N = 72
    up = lambda x: .178 + .020 * cos(pi * x / X) - .030 * (x / X) ** 2
    lo = lambda x: -.215 - .010 * cos(pi * x / X) + .175 * (abs(x) / X) ** 2.2
    xs = [-X + 2 * X * i / N for i in range(N + 1)]
    hull = [(x, lo(x)) for x in xs] + [(x, up(x)) for x in reversed(xs)]
    flat(ctx, "hull", hull, .050, "enamel", D, -.052, .006)
    for name, f, w, d in (("rim_lo", lo, .040, 0), ("rim_up", up, .028, 0)):
        line(ctx, name, [(x, f(x)) for x in xs], w, "trim", D, .9, -.006)
    line(ctx, "rim_in", [(x, lo(x) + .036) for x in xs], .0065, "trim", D, .8, -.001)
    # 弧の下をくぐる、大理石の二本目の弧
    lo2 = lambda x: lo(x) - .062 + .050 * (abs(x) / X) ** 1.5
    flat(ctx, "keel", [(x, lo2(x)) for x in xs] + [(x, lo(x) + .01) for x in reversed(xs)], .050, "edge", D, -.085, .010, segs=4)
    # 星座: 星と、それを結ぶ細い線
    stars = [(-1.80, .06, .034), (-1.62, -.03, .052), (-1.42, .075, .030), (-1.27, -.075, .036), (-.632, -.135, .026), (-.242, .120, .034), (-.242, -.120, .034), (.242, .120, .034), (.242, -.120, .034), (.630, -.150, .024)]
    for i, (x, v, r) in enumerate(stars):
        flat(ctx, f"star{i}", star(r * 1.25, .30, 4, 90, x, v, 4), .012, "trim", D, -.002, .0012)
    for i, (p, q) in enumerate(((0, 1), (1, 2), (2, 3))):
        line(ctx, f"asterism{i}", [stars[p][:2], stars[q][:2]], .0050, "edge", D, .7, -.001)
    for x, r in ((CORE_X, .232), (BOARD_X, .205)):            # 核と計器を抱く大理石の輪
        turned(ctx, f"seat{x}", [(r, -.05), (r, .002), (r - .008, .010), (r - .030, .012), (r - .036, .004)], "edge", D @ T(x, 0, 0), 96)
        ring(ctx, f"seat_r{x}", r - .004, .010, "trim", D @ T(x, 0, 0), .004, seg=96)
    x, y, z = RACK                                            # 欠片の段: 三日月
    m = T(x, -z, y - .004)
    flat(ctx, "rack_moon", P.rrect(.440, .150, .070, 10), .030, "edge", m, -.030, .010, segs=4)
    ring_o = P.rrect(.440, .150, .070, 10)
    line(ctx, "rack_rim", ring_o, .012, "trim", m, .9, -.012, True)
    for sx, x in ((-1, -1.50), (1, 1.62)):                    # 両端の翼。根元は弧の縁
        w = D @ Vector((x, up(x), 0))
        m = T(*w)
        for i in range(6):
            o = feather(.240 - .026 * i, .054 - .003 * i, .18)
            front(ctx, f"plume{sx}{i}", o, .012, "edge" if i % 2 else "trim", m @ T(0, .007 * i, -.010) @ G.S(sx, 1, 1) @ R("Y", 12 + 15 * i), 0, .005)
        front(ctx, f"plume_star{sx}", star(.060, .26, 4, 90, 0, .010, 4), .014, "trim", m, .016, .005)
        gem(ctx, f"plume_gem{sx}", .014, m @ T(0, -.030, .010) @ R("X", 90), 8)


def ember_body(ctx, st, D):
    """案 C。二本の太い石の根が絡みながら画面を横切り、その輪の中に核と結晶を抱える。"""
    knots = [-2.30, -1.235, -.700, -.242, .242, .640, 1.410, 1.86, 2.4]
    amp = [.12, .238, .150, .150, .150, .222, .205, .12]
    N = 14
    for sgn in (1, -1):
        pts, k0 = [], sgn
        for i in range(len(knots) - 1):
            a, b = knots[i], knots[i + 1]
            side = k0 if i % 2 == 0 else -k0
            for j in range(N):
                t = j / N
                bulge = sin(pi * t) ** (.62 if i != 5 else .15)
                pts.append((a + (b - a) * t, side * amp[i] * bulge, .010 + .030 * side * k0 * cos(pi * t) * (1 if i % 2 == 0 else -1)))
        path = [(x, v, -.020 + h * .6 - (.022 if .66 < x < 1.39 else 0)) for x, v, h in pts]
        G.tube(ctx, f"root{sgn}", path, lambda t: .050 + .010 * sin(t * 21 + sgn), "edge", 8, M=D).data.shade_flat()
        # 根に沿う溝の光。上の面を細く走る
        line3 = [(x, v * .985, h + .0455) for x, v, h in path]
        for i in range(0, len(line3) - N, N):
            seg = line3[i + 3:i + N - 2]
            G.tube(ctx, f"vein{sgn}{i}", seg, lambda t: .0062 * (.35 + .75 * sin(pi * t)), "glow", 8, M=D)
    for i, x in enumerate(knots[1:-1]):                       # 絡み目を締める銅の帯
        turned(ctx, f"band{i}", [(.062, -.026), (.070, -.018), (.070, .018), (.062, .026)], "trim", D @ T(x, 0, -.004) @ R("Y", 90), 40)
        turned(ctx, f"band_g{i}", [(.017, 0), (.014, .006), (.0004, .009)], "glow", D @ T(x, 0, .064), 24)
    for x, r in [(CORE_X, .205), (BOARD_X, .180)] + [(q, .140) for q in BTN_X]:
        turned(ctx, f"plug{x}", [(r, -.060), (r, -.012), (r - .02, -.004), (.0004, -.004)], "face", D @ T(x, 0, 0), 64)
    flat(ctx, "tray_bed", P.offset(TRAY, .040), .030, "face", D, -.030, .014, segs=4)
    x, y, z = RACK
    G.tube(ctx, "rack_root", P.spline([(x - .30, -.44, .74), (x - .21, -.405, y - .035), (x, -z, y - .030), (x + .21, -.405, y - .035), (x + .30, -.44, .74)], 8), lambda t: .030 + .020 * sin(pi * t), "edge", 18)
    for sx, x0 in ((-1, 1.44), (1, 1.50)):                    # 奥から立つ牙
        for k in range(3):
            x = sx * (x0 + .155 * k)
            H = .250 - .060 * k
            pts = P.spline([(x, -.36, .70), (x + sx * .055, -.38, .78 + H * .35), (x + sx * .045, -.40, .78 + H * .78), (x - sx * .030, -.41, .78 + H)], 8)
            G.tube(ctx, f"fang{sx}{k}", pts, lambda t: .050 * (1 - t) ** .70 + .002, "edge", 8, flat=.75).data.shade_flat()
            G.tube(ctx, f"fang_g{sx}{k}", [(a, b - .0385 * (1 - (i + 5) / len(pts)) ** .70, c) for i, (a, b, c) in enumerate(pts[5:-6])], lambda t: .0055 * (.4 + .7 * sin(pi * t)), "glow", 6)
            turned(ctx, f"fang_c{sx}{k}", [(.050, -.014), (.056, -.008), (.056, .008), (.050, .014)], "trim", T(x + sx * .022, -.367, .780) @ R("Y", sx * 22) @ G.S(1, .8, 1), 32)


# ---- リールの枠 ----

def window(hw, grow, r=.012, seg=6, x=0.0):
    w, h = (hw + grow) * 2, WIN_Y1 - WIN_Y0 + grow * 2
    return P.rrect(w, h, max(r + grow, .004), seg, x, (WIN_Y0 + WIN_Y1) / 2)


def reel(ctx, st):
    """窓の位置と大きさは取り決めのまま。外側の枠の形と紋だけを変える。"""
    ctx.node("reel")
    M = T(0, -LCD_Z, 0)
    half = WIN_X + WIN_HW
    mid = (WIN_Y0 + WIN_Y1) / 2
    h = WIN_Y1 - WIN_Y0
    for i in range(3):                       # 奥へ続く側壁
        G.molding(ctx, f"wall{i}", window(WIN_HW, 0, x=(i - 1) * WIN_X), [(0, 0), (0, .330), (.006, .330), (.006, 0)], "dark", True, M)
    gap = WIN_X - WIN_HW * 2
    for sx in (-1, 1):
        G.box(ctx, f"divider{sx}", (gap + .002, .030, h + .010), (sx * WIN_X / 2, -LCD_Z + .011, mid), "frame", .008, 3)
        G.box(ctx, f"divider_t{sx}", (gap * .34, .012, h - .05), (sx * WIN_X / 2, -LCD_Z - .002, mid), "trim", .005, 3)
    outer, inner = window(half, HOUSE), window(half, -.001)
    front(ctx, "house", outer, .036, "frame", M, -.030, .006, [inner])
    cut = window(half, HOUSE - .002)
    front(ctx, "rim", window(half, HOUSE + st["rim"]), .030, "edge" if st["id"] == "wind" else "trim", M, -.018, .010, [cut], 4)
    for x, sides in ((-half - HOUSE * .5, (1,)), (-WIN_X / 2, (-1, 1)), (WIN_X / 2, (-1, 1)), (half + HOUSE * .5, (-1,))):
        for d in sides:                      # 目押しの基準の印（位置は固定）
            w, z = (.0235, .008) if len(sides) == 2 else (.017, .006)
            front(ctx, f"mark{x:.2f}{d}", [(x, mid - .019), (x + d * w, mid), (x, mid + .019)], .005, "mark", M, z, .001, segs=1)
    st["reel"](ctx, st, M, half + HOUSE, WIN_Y0 - HOUSE, WIN_Y1 + HOUSE)


def corners(X, Y0, Y1):
    return [(sx, sy, T(sx * X, 0, Y1 if sy > 0 else Y0) @ G.S(sx, 1, sy)) for sx in (-1, 1) for sy in (-1, 1)]


def wind_reel(ctx, st, M, X, Y0, Y1):
    rng = ctx.rng                            # 枠の上の縁に草が生え、右の角から蔦が垂れる
    for i, x in enumerate((-.70, -.63, -.36, .31, .52, .60, .72)):
        tuft(ctx, f"rg{i}", M @ T(x, -.010, Y1 + .026), rng.uniform(.045, .080), 9, .034, i in (1, 5))
    for k, (sx, L) in enumerate(((-1, .30), (1, .46), (1, .24))):
        x = sx * (X + .022 + .016 * (k == 2))
        pts = [(x + .012 * sin(i * 1.1 + k), -.030, Y1 + .02 - L * i / 12) for i in range(13)]
        G.tube(ctx, f"vine{k}", pts, .0036, "leaf", 5, M=M)
        for i, (a, b, c) in enumerate(pts[1:]):
            for d in (-1, 1):
                front(ctx, f"vl{k}{i}{d}", feather(.034 * (1.15 - i / 20), .022, .1, 5), .003, "leaf", M @ T(a, b - .001, c) @ R("Y", d * rng.uniform(60, 125)) @ R("X", rng.uniform(-18, 18)), 0, .001, segs=1)
    for sx, sy, m in corners(X, Y0, Y1):     # 四隅の角石
        o = [(-.115, -.004), (-.115, .030), (-.040, .044), (.022, .044), (.044, .022), (.044, -.040), (.030, -.115), (-.004, -.115), (-.004, -.020), (-.020, -.004)]
        front(ctx, f"corner{sx}{sy}", o, .040, "edge", M @ m, -.018, .010, segs=4)
        line(ctx, f"corner_s{sx}{sy}", swirl(.017, 1.1, 200, .22, 18, .014, .014), .0075, "trim", M @ m @ R("X", 90), .6, .022)
    for d in (-1, 1):                        # 紋: 風の渦と、左右の石の葉
        for i in range(2):
            o = feather(.150 - .045 * i, .050 - .008 * i, .10)
            front(ctx, f"crest_leaf{d}{i}", o, .018, "edge" if i == 0 else "trim", M @ T(d * .030, -.004 * i, Y1 + .040 + .012 * i) @ G.S(d, 1, 1) @ R("Y", 76 - 20 * i), -.006, .007, segs=4)
    front(ctx, "crest", P.circle(.060, 48, 0, Y1 + .050), .030, "edge", M, -.010, .010, segs=4)
    front(ctx, "crest_ring", P.circle(.044, 48, 0, Y1 + .050), .008, "trim", M, .018, .004, [P.circle(.034, 48, 0, Y1 + .050)])
    gem(ctx, "crest_gem", .030, M @ T(0, -.020, Y1 + .050) @ R("X", 90), 24)


def star_reel(ctx, st, M, X, Y0, Y1):
    # リールを囲む星の輪。左右だけを見せ、敵の名前と操作台には掛けない
    cz = (Y0 + Y1) / 2
    for sx in (-1, 1):
        m = M @ T(0, 0, cz) @ G.S(sx, 1, 1)
        for r, w in ((.930, .020), (.985, .0085)):
            line(ctx, f"orbit{sx}{r}", arc(r, 3, 47, 48), w, "trim", m @ R("X", 90), .8, .004, taper=lambda t: .25 + .85 * sin(pi * t) ** .6)
        front(ctx, f"orbit_b{sx}", sector(.936, .980, 7, 43, 40), .005, "enamel", m, .001, .001)
        for i in range(3, 15):
            a = radians(3 * i)
            big = i % 5 == 0
            q = m @ T(cos(a) * .958, 0, sin(a) * .958) @ R("Y", -3 * i)
            front(ctx, f"tick{sx}{i}", star(.030, .24, 4, 90, 0, 0, 4) if big else P.rrect(.020, .0032, .001, 2), .010 if big else .004, "trim" if big else "edge", q, .006, .002)
        for a, r in ((3, .015), (47, .013), (25, .020)):
            q = m @ T(cos(radians(a)) * (.930 if r < .02 else .958), 0, sin(radians(a)) * (.930 if r < .02 else .958))
            gem(ctx, f"orbit_g{sx}{a}", r, q @ T(0, -.012, 0) @ R("X", 90), 8)
        for i, (z, L) in enumerate(((.33, .150), (.20, .170), (.08, .130))):     # 枠から輪へ伸びる羽根
            front(ctx, f"side_w{sx}{i}", feather(L, .046, -.10), .012, "trim" if i == 1 else "edge", m @ T(X + .004, 0, z) @ R("Y", 74 - 22 * i + 10), .002, .005)
    for sx, sy, m in corners(X, Y0, Y1):
        front(ctx, f"corner{sx}{sy}", star(.056, .26, 4, 45, .004, .004, 4), .012, "trim", M @ m, .010, .004)
        for k, (a, L) in enumerate(((-90, .130), (180, .130))):
            pts = [(-.02, .016), (-.06, .024), (-L, .018), (-L - .012, .006), (-L + .004, .002)] if k else [(.016, -.02), (.024, -.06), (.018, -L), (.006, -L - .012), (.002, -L + .004)]
            line(ctx, f"corner_c{sx}{sy}{k}", P.spline(pts, 6), .012, "trim", M @ m @ R("X", 90), .7, .010, taper=lambda t: 1.1 - .75 * t)
        gem(ctx, f"corner_g{sx}{sy}", .010, M @ m @ T(.004, -.022, .004) @ R("X", 90), 8)
    c = Y1 + .050
    for d in (-1, 1):                        # 紋: 四芒星と翼
        for i in range(4):
            o = feather(.175 - .030 * i, .036 - .003 * i, .16)
            front(ctx, f"crest_w{d}{i}", o, .012, "trim" if i % 2 == 0 else "edge", M @ T(d * .018, .004 * i - .004, c - .024) @ G.S(d, 1, 1) @ R("Y", 80 - 17 * i), -.004, .004)
    front(ctx, "crest_disc", P.circle(.038, 48, 0, c), .014, "enamel", M, .006, .004)
    front(ctx, "crest_ring", P.circle(.044, 48, 0, c), .018, "trim", M, .004, .004, [P.circle(.036, 48, 0, c)])
    front(ctx, "crest_star", star(.088, .20, 4, 90, 0, c, 5), .012, "trim", M, .018, .004)
    gem(ctx, "crest_gem", .019, M @ T(0, -.030, c) @ R("X", 90), 8)


def ember_reel(ctx, st, M, X, Y0, Y1):
    for sx in (-1, 1):                       # 枠を抱く、大きな石の角
        pts = P.spline([(sx * .770, -LCD_Z + .02, 1.115), (sx * .865, -LCD_Z - .03, 1.215), (sx * .925, -LCD_Z - .05, 1.400), (sx * .905, -LCD_Z - .05, 1.610), (sx * .800, -LCD_Z - .05, 1.780), (sx * .610, -LCD_Z - .05, 1.850), (sx * .470, -LCD_Z - .05, 1.835)], 9)
        rad = lambda t: .012 + .062 * sin(pi * min(1, (t * .86 + .10))) ** .8 * (1 - .35 * t)
        G.tube(ctx, f"horn{sx}", pts, rad, "edge", 8, flat=.8).data.shade_flat()
        n = len(pts)
        for i, t in enumerate((.20, .36, .54)):
            k = int(t * (n - 1))
            d = Vector(pts[k + 1]) - Vector(pts[k - 1])
            r = rad(t)
            turned(ctx, f"horn_b{sx}{i}", [(r * .98, -.016), (r + .008, -.010), (r + .008, .010), (r * .98, .016)], "trim", T(*pts[k]) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4() @ G.S(1, 1, 1), 32)
        mid_ = [(x, y - rad(i / (n - 1)) * .80 - .001, z) for i, (x, y, z) in enumerate(pts)]
        for i, (t0, t1) in enumerate(((.24, .33), (.40, .51), (.58, .90))):
            G.tube(ctx, f"horn_g{sx}{i}", mid_[int(t0 * n):int(t1 * n)], lambda t: .0068 * (.35 + .75 * sin(pi * t)), "glow", 8)
    for sx, sy, m in corners(X, Y0, Y1):
        for k, r in enumerate((.052, .030)):
            line(ctx, f"corner{sx}{sy}{k}", [(x - .036, z - .036) for x, z in arc(r + .036, -8 if k else -20, 98 if k else 110, 18)], .020 - .006 * k, "trim", M @ m @ R("X", 90), .8, .006, taper=lambda t: .30 + .85 * sin(pi * t))
        turned(ctx, f"corner_g{sx}{sy}", [(.011, 0), (.009, .005), (.0004, .007)], "glow", M @ m @ T(.006, -.012, .006) @ R("X", 90), 20)
    for sx in (-1, 1):                       # 縦に走る光の溝
        line(ctx, f"side{sx}", [(sx * (X + .007), Y0 + .13), (sx * (X + .007), Y1 - .13)], .0060, "glow", M @ R("X", 90), .8, .012)
    c = Y1 + .040
    for d in (-1, 1):                        # 紋: 火を抱く二本の弧
        for i, (r, w) in enumerate(((.066, .022), (.104, .017))):
            line(ctx, f"crest_arc{d}{i}", [(d * x, z) for x, z in arc(r, -28 + 8 * i, 76 - 16 * i, 22, 0, c)], w, "trim" if i == 0 else "edge", M @ R("X", 90), .8, .004, taper=lambda t: 1.15 - .95 * t)
        line(ctx, f"crest_tail{d}", P.spline([(d * .06, Y1 + .008), (d * .15, Y1 + .016), (d * .25, Y1 + .008), (d * .33, Y1 + .010)], 6), .018, "trim", M @ R("X", 90), .7, .004, taper=lambda t: 1.1 - .9 * t)
    front(ctx, "crest_seat", P.circle(.040, 40, 0, c), .018, "trim", M, 0, .006)
    gem(ctx, "crest_gem", .029, M @ T(0, -.017, c) @ R("X", 90), 24, h=.95)


# ---- 起動核 ----

def core(ctx, st):
    s = st["id"]
    ctx.node("core_base")
    turned(ctx, "well", [(.190, .030), (.176, .040), (.170, .034), (.170, -.015), (.0004, -.022)], "dark")
    st["core"](ctx, st)
    # 外の輪（文字）と内の輪。どちらもゲームが回す
    ctx.node("core_outer")
    turned(ctx, "outer", [(.169, 0), (.169, .012), (.166, .016), (.145, .018), (.142, .014), (.142, 0)], "frame" if s != "wind" else "trim", seg=96)
    for a, m in spokes(12, 15):
        glyph(ctx, int(a / 30) * 5 % 16, .0165, m @ T(0, -.1555, .0192))
    for a, m in spokes(4):
        flat(ctx, f"clamp{a:.0f}", P.rrect(.040, .034, .008, 3), .020, "edge" if s == "wind" else "trim", m @ T(0, -.1555, 0), 0, .005)
    ctx.node("core_inner")
    n = {"wind": 12, "star": 8, "ember": 3, "origin": 4}[s]
    turned(ctx, "inner", [(.138, .003), (.138, .015), (.134, .019), (.126, .019), (.122, .015), (.122, .003)], "trim", seg=96)
    for a, m in spokes(n):
        if s == "ember":
            line(ctx, f"in{a:.0f}", arc(.130, -40, 40, 16), .014, "glow", m, .5, .018, taper=lambda t: .2 + .8 * sin(pi * t))
        else:
            gem(ctx, f"in{a:.0f}", .0065, m @ T(0, -.130, .018), 12)
    ctx.node("core_emblem")
    up = T(0, 0, .022)
    if s == "wind":
        for a, m in spokes(3):
            line(ctx, f"em{a:.0f}", swirl(.052, .95, 200, .16, 26, .030, 0), .017, "emblem", up @ m, .6, taper=lambda t: 1.15 - .75 * t)
        gem(ctx, "em_c", .017, up, 24, "emblem")
    elif s == "star":
        flat(ctx, "em_a", star(.094, .20, 4, 90, 0, 0, 5), .012, "emblem", up, 0, .004)
        flat(ctx, "em_b", star(.060, .24, 4, 45, 0, 0, 4), .009, "emblem", up, -.002, .003)
        ring(ctx, "em_r", .050, .005, "emblem", up, .004)
        gem(ctx, "em_c", .015, up @ T(0, 0, .010), 8, "emblem")
    elif s == "origin":
        ring(ctx, "em_r", .046, .010, "emblem", up, .004)
        gem(ctx, "em_c", .020, up, 24, "emblem")
    else:
        for a, m in spokes(3):
            line(ctx, f"em{a:.0f}", arc(.050, -10, 105, 22, .022, 0), .020, "emblem", up @ m, .6, taper=lambda t: 1.1 - .95 * t)
        gem(ctx, "em_c", .024, up, 24, "emblem")
    ctx.node("core_crystal")
    dome = [(.126, .004), (.128, .020), (.120, .042), (.100, .060), (.068, .074), (.034, .081), (.0004, .083)]
    G.lathe(ctx, "shell", dome, "shell", 64 if s != "star" else 16)
    ctx.node("core_petal")
    st["petal"](ctx, st)
    inside(ctx, st)


def wind_core(ctx, st):
    turned(ctx, "ring", [(.214, -.03), (.214, .010), (.206, .026), (.192, .036), (.180, .036), (.176, .030)], "trim")
    for a, m in spokes(8, 22.5):             # 厚い石の花びら
        flat(ctx, f"stone{a:.0f}", sector(.196, .252, -108.5, -71.5), .034, "edge", m, -.004, .013, segs=4)
        line(ctx, f"cut{a:.0f}", arc(.230, -102, -78, 10), .007, "glow", m, .6, .0295)
    for a, m in spokes(8):
        G.box(ctx, f"wedge{a:.0f}", (.020, .040, .026), (0, 0, 0), "trim", .007, 3, m @ T(0, -.228, .008))


def star_core(ctx, st):
    turned(ctx, "marble", [(.246, -.02), (.246, .006), (.238, .015), (.226, .018), (.222, .014)], "edge")
    turned(ctx, "enamel", [(.224, .010), (.222, .017), (.198, .025), (.194, .022)], "enamel")
    ring(ctx, "gold_a", .225, .0090, "trim", Matrix(), .016)
    turned(ctx, "gold_b", [(.200, .016), (.200, .030), (.194, .040), (.182, .043), (.176, .036)], "trim")
    for a, m in spokes(4):
        o = star(.052, .24, 4, 90, 0, 0, 4)
        flat(ctx, f"pt{a:.0f}", o, .014, "trim", m @ T(0, -.226, .012), 0, .004)
        gem(ctx, f"pg{a:.0f}", .009, m @ T(0, -.226, .024), 8)
    for a, m in spokes(12):
        if a % 90:
            flat(ctx, f"dot{a:.0f}", star(.013, .34, 4, 90, 0, 0, 3), .006, "trim", m @ T(0, -.211, .018), 0, .002)


def ember_core(ctx, st):
    turned(ctx, "torus", [(.246, -.03), (.248, .004), (.240, .022), (.222, .035), (.200, .040), (.184, .038), (.176, .030)], "edge", seg=96)
    for a, m in spokes(3, 30):               # 抱き合う三本の弧
        line(ctx, f"arm{a:.0f}", [((.222 - .026 * t) * cos(radians(-150 + 104 * t)), (.222 - .026 * t) * sin(radians(-150 + 104 * t))) for t in [i / 30 for i in range(31)]],
             .034, "trim", m, .75, .030, taper=lambda t: .28 + .85 * sin(pi * min(1, t * .85 + .10)))
        line(ctx, f"arm_g{a:.0f}", [(.238 * cos(radians(-40 + 44 * t)), .238 * sin(radians(-40 + 44 * t))) for t in [i / 16 for i in range(17)]], .009, "glow", m, .7, .021, taper=lambda t: .3 + .7 * sin(pi * t))
    ring(ctx, "lip", .180, .010, "trim", Matrix(), .038)


def claw(ctx, name, pts, w0, w1, slot, flat_=.85, seg=12):
    return G.tube(ctx, name, P.spline(pts, 6), lambda t: w0 + (w1 - w0) * t ** 1.3, slot, seg, flat=flat_)


def inside(ctx, st):
    """花弁の内側の光る溝。閉じている間は見えず、開くと見える（力の放出に使う）。"""
    pts, r = {"wind": ([(-.018, .026), (-.002, .052), (.030, .060), (.046, .056)], .022), "star": ([(-.022, .026), (-.008, .054), (.026, .066), (.050, .060)], .0125),
              "ember": ([(-.024, .028), (-.006, .060), (.028, .072), (.052, .067)], .018),
              "origin": ([(-.020, .024), (-.004, .050), (.026, .058), (.044, .054)], .014)}[st["id"]]
    mid = Vector((.034, .004))
    path = [Vector(q) + (mid - Vector(q)).normalized() * r * (1 - .10 * i) for i, q in enumerate(pts)]
    G.tube(ctx, "inside", P.spline([(0, q.x, q.y) for q in path], 6), lambda t: .0052 * (.4 + .7 * sin(pi * t)), "glow", 8)


def wind_petal(ctx, st):
    claw(ctx, "hook", [(0, -.012, -.006), (0, -.018, .026), (0, -.002, .052), (0, .030, .060), (0, .050, .054)], .029, .017, "edge", .8, 16)
    turned(ctx, "cap", [(.0195, 0), (.0205, .009), (.015, .019), (.0004, .022)], "trim", T(0, .042, .056) @ R("X", -100), 20)


def star_petal(ctx, st):
    claw(ctx, "arm", [(0, -.010, -.006), (0, -.022, .026), (0, -.008, .054), (0, .026, .066), (0, .060, .058)], .0165, .0030, "trim", .8, 16)
    for d in (-1, 1):                        # 根元を包む小さな白い羽根
        front(ctx, f"plume{d}", feather(.066, .028, .16), .007, "edge", T(d * .006, -.012, -.002) @ R("X", -22) @ G.S(d, 1, 1) @ R("Y", 30), 0, .003)
    gem(ctx, "tip", .0100, T(0, -.030, .026) @ R("X", 72), 8)


def ember_petal(ctx, st):
    pts = [(0, -.014, -.008), (.004, -.024, .028), (.002, -.006, .060), (-.004, .028, .072), (-.006, .062, .064)]
    claw(ctx, "rib", pts, .028, .004, "edge", .8, 16)
    claw(ctx, "vein", [(0, -.042, .010), (.003, -.047, .034), (.001, -.024, .074), (-.004, .012, .089)], .0052, .0028, "glow", 1, 6)


# ---- 停止結晶 ----

def buttons(ctx, st):
    ctx.node("button_base")
    turned(ctx, "cup", [(.0945, .026), (.0945, .001), (.0004, .0)], "dark")
    st["button"](ctx, st)
    ctx.node("button_cap")
    r = .093
    prof = [(r * .98, .002), (r, .013), (r * .985, .021), (r * .90, .0345), (r * .74, .0415), (r * .54, .0455), (r * .30, .0480), (.0004, .0488)]
    if st["id"] == "wind":                   # 角の丸い六角の宝石
        hexa = lambda k: [(x * k, z * k) for x, z in squircle_n(r, 6)]
        G.loft(ctx, "cap", [(hexa(k), z) for k, z in ((.98, .002), (1.0, .014), (.95, .030), (.80, .042), (.50, .047), (.02, .0485))], "shell")
    elif st["id"] == "star":                 # 面を取った八角の宝石
        ob = G.lathe(ctx, "cap", [(r * .98, .002), (r * 1.0, .016), (r * .72, .042), (.0004, .0475)], "shell", 8, R("Z", 22.5))
        ob.data.shade_flat()
    else:
        G.lathe(ctx, "cap", prof, "shell", 64)


def letters(ctx, r, z, size, skip=()):
    for a, m in spokes(12, 15):
        if a not in skip:
            glyph(ctx, int(a / 15) * 3 % 16, size, m @ T(0, -r, z))


def mouth(ctx, slot="trim"):
    turned(ctx, "mouth", [(.106, .020), (.106, .031), (.102, .037), (.097, .036), (.0945, .029), (.0945, .010)], slot)


def wind_button(ctx, st):
    flat(ctx, "stone", squircle(.300, .286, 3.4, 56), .024, "edge", Matrix(), -.008, .010, segs=4)
    turned(ctx, "band", [(.130, .014), (.129, .020), (.124, .023), (.104, .023)], "trim")
    mouth(ctx, "edge")
    letters(ctx, .1165, .0238, .0125)
    for a, m in spokes(4, 45):
        flat(ctx, f"peg{a:.0f}", squircle(.040, .030, 4, 24), .020, "edge", m @ T(0, -.122, .012), 0, .007, segs=4)


def star_button(ctx, st):
    for a, m in spokes(4, 45):
        flat(ctx, f"ray{a:.0f}", star(.060, .22, 4, 90, 0, 0, 4), .010, "trim", m @ T(0, -.122, .0), 0, .004)
    turned(ctx, "marble", [(.138, -.02), (.138, .008), (.133, .015), (.128, .016)], "edge")
    turned(ctx, "enamel", [(.128, .012), (.126, .019), (.108, .024), (.104, .022)], "enamel")
    ring(ctx, "gold", .1285, .0070, "trim", Matrix(), .016)
    mouth(ctx)
    letters(ctx, .1165, .0232, .0125, (45, 135, 225, 315))
    for a, m in spokes(4, 45):
        gem(ctx, f"g{a:.0f}", .0085, m @ T(0, -.121, .018), 8)


def ember_button(ctx, st):
    turned(ctx, "torus", [(.144, -.02), (.145, .004), (.139, .016), (.126, .023), (.108, .024)], "edge")
    mouth(ctx)
    letters(ctx, .1165, .0245, .0115, (75, 105, 255, 285))
    for a, m in spokes(2, 90):
        line(ctx, f"arm{a:.0f}", arc(.130, -142, -38, 26), .024, "trim", m, .75, .017, taper=lambda t: .25 + .85 * sin(pi * t))
        line(ctx, f"glow{a:.0f}", arc(.1385, -24, 24, 14), .0065, "glow", m, .7, .0155, taper=lambda t: .3 + .7 * sin(pi * t))


# ---- 欠片の台、石碑、円盤 ----

def rack(ctx, st):
    s = st["id"]
    ctx.node("socket")
    turned(ctx, "cup", [(.054, -.006), (.054, .008), (.046, .014), (.040, .020), (.047, .032), (.049, .040), (.042, .041), (.037, .030)], "trim" if s != "wind" else "edge", seg=40)
    turned(ctx, "hollow", [(.038, .031), (.0004, .024)], "dark", seg=32)
    for a, m in spokes(4 if s != "ember" else 3, 45):
        if s == "star":
            front(ctx, f"leaf{a:.0f}", feather(.064, .024, 0), .005, "trim", m @ T(0, -.043, .022) @ R("X", -8), 0, .002)
        else:
            claw(ctx, f"claw{a:.0f}", [(0, -.045, .024), (0, -.053, .048), (0, -.046, .070), (0, -.037, .084)], .0085, .0025, "trim" if s == "wind" else "edge", 1, 8)
    ctx.node("shard")
    n = {"wind": 6, "star": 4, "ember": 8, "origin": 6}[s]
    rows = [(.004, .0), (.036, .046), (.040, .118), (.026, .168), (.003, .205)] if s != "star" else [(.004, .0), (.042, .070), (.044, .092), (.022, .150), (.003, .212)]
    ob = G.lathe(ctx, "shard", rows, "shell", n, R("Z", 180 / n))
    ob.data.shade_flat()
    ctx.node("shard_glyph")
    glyph(ctx, {"wind": 0, "star": 3, "ember": 13, "origin": 6}[s], .036, T(0, 0, .098) @ R("X", 90))
    ctx.node("counter")
    G.box(ctx, "slab", (.104, .034, .150), (0, 0, 0), "edge", .014, 4, R("X", -6) @ T(0, 0, .075))
    m = T(0, -.017, .078) @ R("X", -6)
    front(ctx, "plate", squircle(.076, .108, 4, 32), .003, "dark", m, 0, .001)
    front(ctx, "rim", P.offset(squircle(.076, .108, 4, 32), .007), .007, "trim", m, 0, .003, [squircle(.076, .108, 4, 32)])


def dial(ctx, st):
    s = st["id"]
    ctx.node("board")
    turned(ctx, "dish", [(.182, -.01), (.182, .012), (.174, .024), (.164, .026), (.158, .018), (.150, .006), (.0004, .004)], "edge")
    ring(ctx, "rim", .1575, .012, "trim", Matrix(), .020)
    for a, m in spokes(8 if s != "ember" else 6, 0):
        if s == "wind":
            flat(ctx, f"n{a:.0f}", squircle(.040, .016, 4, 24), .008, "trim", m @ T(0, -.170, .021), 0, .004)
        elif s == "star":
            flat(ctx, f"n{a:.0f}", star(.022, .28, 4, 90, 0, 0, 3), .008, "trim", m @ T(0, -.170, .021), 0, .003)
        else:
            line(ctx, f"n{a:.0f}", arc(.170, -106, -74, 10), .011, "trim", m, .8, .025, taper=lambda t: .3 + .8 * sin(pi * t))


# ---- 回路。UV の U は流れの始まりからの距離（m） ----

def ribbon(ctx, name, pts, w, M, base=.0028):
    v, acc, us = [], 0.0, []
    for i, p in enumerate(pts):
        a, b = Vector(pts[max(i - 1, 0)]), Vector(pts[min(i + 1, len(pts) - 1)])
        d = (b - a).normalized()
        n = Vector((-d.y, d.x)) * w / 2
        if i:
            acc += (Vector(p) - Vector(pts[i - 1])).length
        for s in (1, -1):
            v.append((p[0] + n.x * s, p[1] + n.y * s, base))
            us.append((acc, .5 + .5 * s))
    f = [(i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2) for i in range(len(pts) - 1)]
    ob = G.from_pydata(ctx, name, v, f, "circuit", M, recalc=False)
    uv = ob.data.uv_layers.new(name="UVMap")
    for loop in ob.data.loops:
        uv.data[loop.index].uv = us[loop.vertex_index]


def circuits(ctx, st):
    D, C = DECK, CORE_X
    r = lambda pts: P.spline(pts, 6) if st["id"] != "star" else pts
    ctx.node("circuit_shard")
    for d in (-1, 0, 1):
        ribbon(ctx, f"s{d}", r([(C + d * SOCKET_DX, .172), (C + d * SOCKET_DX, .160), (C + d * .100, .148)] if d else [(C, .172), (C, .165)]), .011, D)
    ctx.node("circuit_main")
    ribbon(ctx, "a", [(C + .222, 0), (BTN_X[0] - .150, 0)], .012, D)
    for i in range(2):
        a, b = BTN_X[i] + .150, BTN_X[i + 1] - .150
        ribbon(ctx, f"m{i}", [(a, 0), (b, 0)], .012, D)
    ribbon(ctx, "z", [(BTN_X[2] + .150, 0), (.650, 0)], .012, D)
    for i, x in enumerate(BTN_X):
        ctx.node(f"circuit_reel_{i}")
        ribbon(ctx, "r", [(x, .150), (x, .176)], .012, D)
    ctx.node("circuit_wings")
    ribbon(ctx, "l", [(C - .222, 0), (-1.262, 0)], .012, D)


# ---- 旅立ちの祭壇: 全員共通の初期筐体。木と縄と鉄だけの、素朴な手作り ----

def rope(ctx, name, M, r, turns=4, w=.013, gap=1.0):
    """軸 Z のまわりに巻いた縄。"""
    for i in range(turns):
        z = (i - (turns - 1) / 2) * w * .92 * gap
        ring(ctx, f"{name}{i}", r + w * .30, w, "rope", M @ R("X", (-1) ** i * 1.5), z, 1, 40)


def log(ctx, name, a, b, r, slot="face", sides=10, bow=0.0):
    """手斧で削った丸太。面が立ち、切り口が明るい。"""
    rng = ctx.rng
    a, b = Vector(a), Vector(b)
    d = b - a
    M = Matrix.Translation(a) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    n = max(4, int(d.length / .22))
    prof = [(r * .80, 0)] + [(r * rng.uniform(.94, 1.05), .012 + (d.length - .024) * i / n) for i in range(n + 1)] + [(r * .80, d.length)]
    ob = G.lathe(ctx, name, [(.0004, 0)] + prof + [(.0004, d.length)], slot, sides, M @ R("Z", rng.uniform(0, 36)))
    ob.data.shade_flat()
    G.bevel(ob, .005, 2, 20)
    for z, t in ((-.002, 1), (d.length + .002, -1)):
        turned(ctx, f"{name}_cut{t}", [(r * .74, 0), (.0004, .0006)] if t < 0 else [(.0004, -.0006), (r * .74, 0)], "edge", M @ T(0, 0, z), 20)
    return M


def origin_body(ctx, st, D):
    rng = ctx.rng
    P3 = lambda x, v, h=0.0: tuple(D @ Vector((x, v, h)))
    for k, (v, h, r) in enumerate(((.118, -.060, .050), (-.125, -.066, .056))):     # 画面を横切る 2 本の丸太
        cuts = [-2.35, -.70 - .02 * k, .640 + .02 * k, 2.35]
        for i in range(3):
            log(ctx, f"beam{k}{i}", P3(cuts[i] + .006, v + rng.uniform(-.006, .006), h), P3(cuts[i + 1] - .006, v + rng.uniform(-.006, .006), h), r)
        for i, x in enumerate(cuts[1:3]):                                           # 継ぎ目を縄で縛る
            rope(ctx, f"lash{k}{i}", D @ T(x, v, h) @ R("Y", 90), r, 6)
    for i, (x, w) in enumerate([(CORE_X, .400)] + [(b, .290) for b in BTN_X] + [(BOARD_X, .400)]):     # 部品を載せる厚板。1 枚ずつ傾きが違う
        m = D @ T(x, 0, -.030) @ R("Z", rng.uniform(-2.5, 2.5))
        o = P.chamfer_rect(w, .345, .035) if hasattr(P, "chamfer_rect") else P.rrect(w, .345, .03, 3)
        flat(ctx, f"plank{i}", rough(o, rng, .004), .034, "edge", m, -.006, .008, segs=3)
        for sx in (-1, 1):
            for sz in (-1, 1):
                turned(ctx, f"nail{i}{sx}{sz}", [(.0105, 0), (.0100, .005), (.0004, .009)], "trim", m @ T(sx * (w / 2 - .030), sz * .135, .027), 14)
    for i in range(3):                                                              # 刻印の盤は、3 枚の板をつないだもの
        flat(ctx, f"slat{i}", rough(P.rrect(.800, .098, .012, 3, 1.022, (i - 1) * .101), rng, .003), .036, "edge", D, -.038, .007)
    for sx in (-1, 1):
        rope(ctx, f"tray_lash{sx}", D @ T(1.022 + sx * .392, 0, -.020) @ R("X", 90) @ G.S(.42, 1.0, 1), .050, 3)
    x, y, z = RACK                                                                  # 欠片を載せる台
    log(ctx, "rack", (x - .215, -z, y - .040), (x + .215, -z, y - .040), .042, "face", 10)
    G.box(ctx, "rack_top", (.400, .104, .022), (x, -z, y - .012), "edge", .007, 3)
    for sx in (-1, 1):
        rope(ctx, f"rack_l{sx}", T(x + sx * .168, -z, y - .034) @ R("Y", 90), .047, 3)
    for sx, x0 in ((-1, 1.47), (1, 1.44)):                                          # 左右の杭と、風に鳴る小さな布
        x = sx * x0
        log(ctx, f"post{sx}", (x, -.440, .600), (x + sx * .012, -.440, .985 if sx < 0 else .905), .026, "face", 8)
        rope(ctx, f"post_l{sx}", T(x + sx * .008, -.440, .900 if sx < 0 else .850), .027, 4, .011)


def origin_reel(ctx, st, M, X, Y0, Y1):
    y = -LCD_Z - .022
    for sx in (-1, 1):
        log(ctx, f"side{sx}", (sx * (X + .018), y, Y0 - .050), (sx * (X + .018), y, Y1 + .070), .030, "face", 9)
    for k, z in enumerate((Y0 - .020, Y1 + .020)):
        log(ctx, f"bar{k}", (-X - .085, y - .012, z), (X + .085, y - .012, z), .028, "face", 9)
        for sx in (-1, 1):                                                          # 交差を縄で十字に縛る
            for a in (45, -45):
                rope(ctx, f"x{k}{sx}{a}", T(sx * (X + .018), y - .004, z) @ R("Y", a) @ G.S(1, 1.25, 1), .038, 3, .011)
    front(ctx, "crest", P.circle(.046, 40, 0, Y1 + .034), .026, "edge", M, .030, .008)
    front(ctx, "crest_r", P.circle(.034, 40, 0, Y1 + .034), .008, "trim", M, .054, .003, [P.circle(.026, 40, 0, Y1 + .034)])
    gem(ctx, "crest_gem", .023, M @ T(0, -.056, Y1 + .034) @ R("X", 90), 24)
    for i in range(6):                                                              # 旅の旗。小さな三角の布を横木に下げる
        for sx in (-1, 1):
            x = sx * (.135 + .098 * i)
            if abs(x) < X - .02:
                w, h = .034, .046
                front(ctx, f"flag{sx}{i}", [(x - w, Y1 + .016), (x + w, Y1 + .016), (x + .004, Y1 + .016 - h * .52)], .003, "cloth" if i % 2 else "cloth2", M, .054, .001, segs=1)


def origin_core(ctx, st):
    turned(ctx, "stone", [(.236, -.03), (.236, .012), (.226, .028), (.206, .036), (.186, .036), (.176, .030)], "stone")
    turned(ctx, "band", [(.239, -.008), (.242, -.004), (.242, .008), (.239, .012)], "trim")
    for a, m in spokes(4, 45):
        G.box(ctx, f"cleat{a:.0f}", (.044, .056, .022), (0, 0, 0), "trim", .006, 3, m @ T(0, -.214, .032))
        turned(ctx, f"rivet{a:.0f}", [(.009, 0), (.0004, .008)], "edge", m @ T(0, -.216, .043), 14)


def origin_petal(ctx, st):
    claw(ctx, "hook", [(0, -.010, -.006), (0, -.020, .024), (0, -.004, .050), (0, .026, .058), (0, .050, .052)], .0170, .0075, "trim", .85, 8)


def origin_button(ctx, st):
    turned(ctx, "stone", [(.138, -.02), (.138, .010), (.131, .019), (.106, .023)], "stone")
    turned(ctx, "band", [(.140, -.010), (.1425, -.006), (.1425, .004), (.140, .008)], "trim")
    mouth(ctx)
    letters(ctx, .1165, .0240, .0105, (45, 75, 135, 165, 225, 255, 315, 345))


ORIGIN = dict(id="origin", rim=.004, body=origin_body, reel=origin_reel, core=origin_core, petal=origin_petal, button=origin_button)


# ---- セットの成長。2・3・5 個で足されていく飾り ----
# grow_N は操作台、rise_N はリールの枠（一緒に持ち上がる）、spin_N は起動核のまわりを回る。リールの窓には掛けない

def streak(ctx, name, pts, w, M=None):
    """流れる光の帯。UV の U が流れの向き（0〜1）。"""
    v, us, n = [], [], len(pts)
    for i, p in enumerate(pts):
        a, b = Vector(pts[max(i - 1, 0)]), Vector(pts[min(i + 1, n - 1)])
        d = b - a
        side = Vector((-d.z, 0, d.x)).normalized() * w / 2 * max(.02, sin(pi * i / (n - 1))) ** .7
        for k in (1, -1):
            v.append(Vector(p) + side * k)
            us.append((i / (n - 1), .5 + .5 * k))
    ob = G.from_pydata(ctx, name, v, [(i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2) for i in range(n - 1)], "flow", M, recalc=False)
    uv = ob.data.uv_layers.new(name="UVMap")
    for loop in ob.data.loops:
        uv.data[loop.index].uv = us[loop.vertex_index]


F = T(0, -LCD_Z, 0)
X, Y0, Y1 = WIN_X + WIN_HW + HOUSE, WIN_Y0 - HOUSE, WIN_Y1 + HOUSE


def wind_grow(ctx, st):
    rng = ctx.rng
    ctx.node("grow_2")                           # 2: 草花が増え、浮き石に渦が灯る
    for i, (x, v, h) in enumerate(((CORE_X - .10, .190, .10), (-.70, .150, .10), (-.33, .150, .10), (-.12, .160, .09), (.12, .160, .09), (.33, .150, .10), (.66, .155, .11), (.90, .150, .09), (1.12, .150, .10), (1.40, .165, .11))):
        tuft(ctx, f"t{i}", T(*(DECK @ Vector((x, v, -.004)))), h, 12, .034, True)
    for i, (x, y, z, w, tilt) in enumerate(((-1.52, 1.060, .36, .090, 9), (-1.74, 1.130, .34, .060, -8), (1.50, 1.150, .34, .085, 8), (1.72, 1.180, .34, .060, -10))):
        m = T(x, -z, y) @ R("Y", tilt)
        island(ctx, f"isle{i}", squircle(w, w * .62, 2.6, 36), m, 0, w * .20, w * .62)
        tuft(ctx, f"it{i}", m, .034, 6, w * .22, i == 0)
    for x in BTN_X:                              # 停止結晶の岩に、光る渦
        for d in (-1, 1):
            line(ctx, f"mark{x}{d}", swirl(.020, 1.15, 90, .18, 22, x + d * .142, -.108, d), .0066, "glow", DECK, .7, .001)
    ctx.node("grow_3")                           # 3: 風の流れ
    for k in range(3):                           # 停止結晶の文字に重ねず、奥の縁に沿わせる
        streak(ctx, f"wind{k}", [(-1.95 + 3.9 * i / 80, -.455 - .012 * k, .835 + .016 * k + .024 * sin(i * .17 + k * 1.9)) for i in range(81)], .026 - .004 * k)
    for sx in (-1, 1):
        for k in range(2):                       # 浮き石のまわりを昇る、小さなつむじ風
            streak(ctx, f"coil{sx}{k}", [(sx * 1.56 + (.045 + .0026 * a) * cos(a * .27 + k * pi), -.47, .84 + .0068 * a + .016 * sin(a * .27 + k * pi)) for a in range(48)], .018)
    ctx.node("rise_3")
    for sx in (-1, 1):
        for k in range(3):
            streak(ctx, f"up{sx}{k}", [(sx * (X + .055 + .030 * k + .022 * sin(i * .30 + k * 2)), -LCD_Z - .05, Y0 + .30 + (Y1 - Y0 - .16) * i / 40) for i in range(41)], .020)
    ctx.node("rise_5")                           # 5: 石の翼が開く
    for sx in (-1, 1):
        root = F @ T(sx * (X - .030), -.012, Y1 + .008) @ G.S(sx, 1, 1)
        for i, (a, L, w) in enumerate(((14, .285, .086), (33, .330, .090), (52, .335, .088), (70, .300, .080), (87, .245, .070))):
            m = root @ T(0, .008 * i, 0) @ R("Y", a) @ T(0, 0, .045)
            front(ctx, f"wing{sx}{i}", feather(L, w, .12, 12), .026, "edge", m, 0, .010, segs=4)
            front(ctx, f"wing_t{sx}{i}", feather(L * .60, w * .46, .12, 10), .008, "trim", m @ T(.002, 0, .020), .024, .004)
            G.tube(ctx, f"wing_g{sx}{i}", [(.12 * L * (t * .75 + .12) ** 2, -.034, L * (t * .75 + .12)) for t in [j / 10 for j in range(11)]], lambda t: .0050 * (.35 + .8 * sin(pi * t)), "glow", 8, M=m)
        front(ctx, f"hub{sx}", P.circle(.052, 40), .040, "trim", root, .004, .010)
        gem(ctx, f"hub_g{sx}", .030, root @ T(0, -.044, 0) @ R("X", 90), 24)
    for i, (x, z, w) in enumerate(((-.36, 1.865, .070), (-.20, 1.925, .046), (.20, 1.925, .046), (.36, 1.865, .070))):
        island(ctx, f"high{i}", squircle(w, w * .62, 2.6, 30), T(x, -LCD_Z - .06, z) @ R("Y", 9 if i % 2 else -9), 0, w * .22, w * .70)


def star_grow(ctx, st):
    ctx.node("grow_2")                           # 2: 星座が灯る
    D = DECK
    sky = [(-.632, .110), (-.400, .158), (-.242, .120), (-.100, .165), (.100, .165), (.242, .120), (.400, .158), (.630, .110)]
    low = [(-.632, -.135), (-.420, -.172), (-.242, -.120), (0, -.182), (.242, -.120), (.420, -.172), (.630, -.150)]
    for n, row in (("a", sky), ("b", low), ("c", [(-1.80, .06), (-1.62, -.03), (-1.42, .075), (-1.27, -.075)])):
        for i, (p, q) in enumerate(zip(row, row[1:])):
            line(ctx, f"{n}l{i}", [p, q], .0052, "glow", D, .8, .004)
        for i, (x, v) in enumerate(row):
            flat(ctx, f"{n}s{i}", star(.026 if i % 2 else .020, .28, 4, 90, x, v, 4), .008, "glow", D, .008, .001)
    ctx.node("rise_2")
    for sx in (-1, 1):                           # 枠の角から下がる星の飾り
        for k, (dx, L) in enumerate(((.040, .22), (.075, .13))):
            x = sx * (X + dx)
            G.tube(ctx, f"cord{sx}{k}", [(x, -LCD_Z - .02, Y0 + .30), (x, -LCD_Z - .02, Y0 + .30 - L)], .0022, "trim", 6)
            front(ctx, f"pend{sx}{k}", star(.026, .26, 4, 90, 0, 0, 4), .008, "glow", T(x, -LCD_Z - .02, Y0 + .30 - L), 0, .001)
    ctx.node("spin_3")                           # 3: 惑星の輪が起動核を回る
    for k, (r, tilt, az) in enumerate(((.222, 6, 20), (.250, -5, 140))):
        m = R("Z", az) @ R("X", tilt) @ T(0, 0, .085 + .016 * k)
        ring(ctx, f"orbit{k}", r, .0075, "trim", m, 0, seg=96)
        for j, (a, q) in enumerate(((30, .026), (165, .015), (265, .020))):
            c = m @ T(r * cos(radians(a)), r * sin(radians(a)), 0)
            G.lathe(ctx, f"planet{k}{j}", [(.0004, -q), (q * .7, -q * .7), (q, 0), (q * .7, q * .7), (.0004, q)], "gem" if (j + k) % 2 else "edge", 20, c)
            if j == 0:
                ring(ctx, f"belt{k}", q * 1.6, .0046, "trim", c @ R("X", 24), 0, seg=32)
    ctx.node("grow_3")
    for k in range(2):
        streak(ctx, f"trail{k}", [(-1.95 + 3.9 * i / 80, -.455 - .012 * k, .830 + .018 * k + .020 * sin(i * .12 + k * 2.4)) for i in range(81)], .020)
    ctx.node("rise_5")                           # 5: 天球の輪がリールの上に架かる
    m = F @ T(0, -.004, 0)
    dome_ = lambda rx, rz, n=60: [(rx * cos(radians(180 - 180 * i / n)), 1.800 + rz * sin(radians(180 - 180 * i / n))) for i in range(n + 1)]
    for rx, rz, w in ((.735, .215, .020), (.700, .165, .009)):
        line(ctx, f"vault{rx}", dome_(rx, rz), w, "trim", m @ R("X", 90), .8, .006, taper=lambda t: .35 + .75 * sin(pi * t) ** .5)
    a, b = dome_(.722, .200), dome_(.708, .177)
    flat_ = a + b[::-1]
    front(ctx, "vault_in", flat_, .004, "enamel", m, .002, .0)
    for i in range(1, 12):
        t = radians(180 - 15 * i)
        big = i % 3 == 0
        front(ctx, f"vs{i}", star(.044 if big else .022, .22, 4, 90, .718 * cos(t), 1.800 + .190 * sin(t), 4), .010, "glow" if not big else "trim", m, .012, .001)
        if big:
            gem(ctx, f"vg{i}", .012, m @ T(.718 * cos(t), -.022, 1.800 + .190 * sin(t)) @ R("X", 90), 8)
    for sx in (-1, 1):                           # 角から大きく開く翼
        root = m @ T(sx * (X - .010), .004, Y1 - .02) @ G.S(sx, 1, 1)
        for i, (an, L, w) in enumerate(((28, .270, .058), (44, .300, .060), (60, .290, .058), (76, .250, .052), (92, .200, .046))):
            front(ctx, f"wing{sx}{i}", feather(L, w, .16, 12), .014, "edge" if i % 2 else "trim", root @ T(0, .006 * i, 0) @ R("Y", an) @ T(0, 0, .03), 0, .005)
            streak(ctx, f"wing_f{sx}{i}", [tuple(root @ T(0, .006 * i - .020, 0) @ R("Y", an) @ Vector((.16 * L * t * t, 0, .05 + L * t))) for t in [j / 12 for j in range(13)]], .014)


GROW = {"wind": wind_grow, "star": star_grow}


def grow(ctx, st):
    GROW[st["id"]](ctx, st)


WIND = dict(id="wind", rim=.030, body=wind_body, reel=wind_reel, core=wind_core, petal=wind_petal, button=wind_button)
STAR = dict(id="star", rim=.014, body=star_body, reel=star_reel, core=star_core, petal=star_petal, button=star_button)
EMBER = dict(id="ember", rim=.020, body=ember_body, reel=ember_reel, core=ember_core, petal=ember_petal, button=ember_button)
STYLES = {s["id"]: s for s in (ORIGIN, WIND, STAR, EMBER)}


# 交換できる単位。1 つずつ別に作れて、案をまたいで組み合わせられる
PARTS = {"deck": (body, circuits), "frame": (reel,), "core": (core,), "button": (buttons,), "shard": (rack,), "dial": (dial,), "set": (grow,)}


def build(ctx, style, part):
    ctx.begin_part(part)
    for fn in PARTS[part]:
        fn(ctx, STYLES[style])
