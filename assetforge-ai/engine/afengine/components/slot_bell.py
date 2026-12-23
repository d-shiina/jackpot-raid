"""案 B「託宣の潜鐘」。運命の深みへ潜るための、丸い圧力殻。頂の聖遺物の光が答えを告げる。"""
from math import acos, cos, pi, radians, sin, sqrt

from mathutils import Matrix, Vector

from .. import detail as D
from .. import geo as G
from .. import poly as P
from ..core import component
from . import slot_core as C

CZ, RX, RY, RZ, CY = 1.27, .75, .62, .735, .22   # 圧力殻の楕円体


def surf(u, v, lift=0.0):
    """u: 正面を 0 とする経度（度）、v: 緯度（度）。殻の上の点と法線。"""
    a, b = radians(u), radians(v)
    d = Vector((sin(a) * cos(b), -cos(a) * cos(b), sin(b)))
    p = Vector((d.x * RX, d.y * RY + CY, d.z * RZ + CZ))
    n = Vector((d.x / RX, d.y / RY, d.z / RZ)).normalized()
    return p + n * lift, n


def _band(ctx, name, pts, width, thick, slot):
    """殻に張りつく帯。pts は (点, 法線) の列。"""
    rings = []
    for i, (p, n) in enumerate(pts):
        a, b = pts[max(0, i - 1)][0], pts[min(len(pts) - 1, i + 1)][0]
        s = (b - a).normalized().cross(n).normalized()
        rings.append([p + s * width / 2 - n * .01, p + s * width / 2 + n * thick * .6, p + s * width * .36 + n * thick,
                      p - s * width * .36 + n * thick, p - s * width / 2 + n * thick * .6, p - s * width / 2 - n * .01])
    v, f = G._bridge(rings, False)
    return G.weighted(G.from_pydata(ctx, name, v, f, slot))


@component("shell.abyss_bell", "1.0.2", "shell", ["slot_cabinet"], "託宣の潜鐘：圧力殻と台座",
           {"ribs": (8, 4, 12, "殻の帯の数")})
def shell(ctx, ribs):
    ctx.node("Shell")
    prof = [(cos(b) * 1.0, sin(b)) for b in (radians(-72 + 146 * i / 30) for i in range(31))]
    body = G.lathe(ctx, "bell", [(r * RX, z * RZ) for r, z in prof] + [(r * RX - .02 * RX / .7, z * RZ * .97) for r, z in reversed(prof)] + [(prof[0][0] * RX, prof[0][1] * RZ)],
                   "primary", 96, G.T(0, CY, CZ) @ G.S(1, RY / RX, 1))
    outer = P.rrect(1.13, .75, .16, 10, 0, C.REEL_Z)
    cut = G.prism(ctx, "window_cutter", P.offset(P.ccw(outer), .006), -.85, 0, "void", bev=0, segs=1)
    ctx.objects.remove(cut)
    body.modifiers.clear()
    G.boolean(body, cut)
    G.weighted(body)
    # 窓の鋳物の首。殻から前へ張り出す
    hole = P.rrect(C.WIN_W, C.WIN_H, .06, 6, 0, C.REEL_Z)
    G.prism(ctx, "collar", outer, C.WIN_Y - .02, .16, "secondary", holes=[hole], bev=.022, segs=4)
    G.molding(ctx, "collar_ring", P.rrect(1.01, .625, .10, 8, 0, C.REEL_Z), G.frame_profile(.022, .016, C.WIN_Y - .020, "ogee"), "metal")
    C.window_frame(ctx, "metal", .040, .046, "ogee", .06, C.WIN_Y - .012)
    G.molding(ctx, "collar_skirt", P.offset(P.ccw(outer), -.004), [(0, .09), (0, .02), (.030, .02), (.042, .035), (.042, .09)], "metal")
    # 首と殻の境目をふさぐ、殻に沿った継ぎ手の帯
    seam = []
    for x, z in P.resample(P.offset(P.ccw(outer), .016), .03, True):
        k = 1 - (x / RX) ** 2 - ((z - CZ) / RZ) ** 2
        p = Vector((x, CY - RY * sqrt(max(k, 0)), z))
        seam.append((p, Vector((x / RX ** 2, (p.y - CY) / RY ** 2, (z - CZ) / RZ ** 2)).normalized()))
    _band(ctx, "collar_seam", seam + seam[:1], .052, .020, "metal")
    bolts = P.resample(P.rrect(1.082, .694, .13, 8, 0, C.REEL_Z), .118, True)
    G.studs(ctx, "collar_bolts", [((x, C.WIN_Y - .021, z), (0, -1, 0)) for x, z in bolts], "metal", .0165, .015, kind="hex")
    G.studs(ctx, "collar_washers", [((x, C.WIN_Y - .020, z), (0, -1, 0)) for x, z in bolts], "accent", .023, .004, 12)
    # 経線の帯と、両側に沿う鋲
    for i in range(ribs):
        u = 360 * (i + .5) / ribs
        lo = 34 if min(u, 360 - u) < 48 else -60
        pts = [surf(u, lo + (76 - lo) * k / 26) for k in range(27)]
        _band(ctx, "rib", pts, .050, .013, "metal")
        spots = P.resample([tuple(p) for p, _ in pts], .062 / max(ctx.density, .25))
        heads = []
        for q in spots:
            n = Vector(((q[0]) / RX ** 2, (q[1] - CY) / RY ** 2, (q[2] - CZ) / RZ ** 2)).normalized()
            side = Vector((0, 0, 1)).cross(n).normalized()
            for s in (-1, 1):
                p = Vector(q) + side * s * .038
                d = Vector((p.x / RX, (p.y - CY) / RY, (p.z - CZ) / RZ))
                heads.append((Vector((d.x / d.length * RX, d.y / d.length * RY + CY, d.z / d.length * RZ + CZ)), n))
        G.studs(ctx, "rib_rivets", heads, "metal", .0072, .0065, 7)
    # 赤道の帯（窓を避けて左右と後ろ）
    for v, w in ((0, .070), (-34, .05)):
        a = 64 if v == 0 else 0
        pts = [surf(a + (360 - 2 * a) * k / 72, v) for k in range(73)]
        _band(ctx, "belt", pts, w, .018, "secondary")
        if v == 0:
            G.studs(ctx, "belt_bolts", [surf(a + (360 - 2 * a) * k / 22, 0, .017) for k in range(23)], "metal", .012, .011, kind="hex")
    # 肩の舷窓
    for sx in (-1, 1):
        for u, v, r in ((sx * 31, 46, .070), (sx * 76, 20, .082)):
            p, n = surf(u, v)
            m = Matrix.Translation(p) @ n.to_track_quat("-Y", "Z").to_matrix().to_4x4()
            ctx.node("Shell")
            G.lathe(ctx, "porthole", [(r * .72, -.01), (r * .72, .020), (r * .80, .030), (r * 1.0, .032), (r * 1.14, .024), (r * 1.22, .006), (r * 1.22, -.03)], "metal", 36, m @ G.R("X", 90))
            G.studs(ctx, "porthole_bolts", [(m @ Vector((r * .97 * cos(a), -.031, r * .97 * sin(a))), n) for a in (2 * pi * i / 8 for i in range(8))], "accent", .0085, .007, kind="hex")
            for a in (0, 90):
                G.box(ctx, "porthole_bar", (r * 1.5, .008, .008), (0, 0, 0), "metal", .002, 1, None).data.transform(m @ G.T(0, -.022, 0) @ G.R("Y", a))
            ctx.node("Glow_Portholes", kind="glow")
            G.lathe(ctx, "porthole_glass", [(r * .74, .004), (r * .5, .012), (0, .016)], "glow_main", 28, m @ G.R("X", 90))
    # 台座：鐘を支える爪と、円い基壇
    ctx.node("Shell")
    G.lathe(ctx, "base", [(0, 0), (.62, 0), (.64, .012), (.64, .050), (.60, .066), (.585, .074), (.585, .092), (.555, .104), (.40, .120), (.31, .150), (.27, .20), (.27, .34), (.31, .40), (.40, .455), (.47, .50), (0, .52)],
            "secondary", 72, G.T(0, CY, 0) @ G.S(1, .86, 1))
    G.lathe(ctx, "base_ring", [(.592, .070), (.612, .076), (.612, .088), (.592, .094)], "metal", 72, G.T(0, CY, 0) @ G.S(1, .86, 1))
    G.lathe(ctx, "stem_ring", [(.268, .245), (.292, .252), (.300, .268), (.292, .284), (.268, .291)], "metal", 48, G.T(0, CY, 0) @ G.S(1, .86, 1))
    D.rune_ring(ctx, "base_runes", .505, .042, "metal", G.T(0, CY, .1075) @ G.S(1, .86, 1) @ G.R("X", -90), spacing=1.4)
    for u in (38, 142, 218, 322):
        a = radians(u)
        d = Vector((sin(a), -cos(a) * .86, 0))
        o = Vector((0, CY, 0))
        ctrl = [(.585, .05), (.600, .16), (.545, .32), (.485, .47), (.500, .62), (.580, .76), (.640, .90)]
        if u in (38, 322):
            ctrl = ctrl[:-1] + [(.600, .84)]
        pts = P.spline([tuple(o + d * r + Vector((0, 0, z))) for r, z in ctrl], 7)
        G.tube(ctx, "claw", pts, lambda t: .066 - .034 * t, "secondary", 14)
        G.lathe(ctx, "claw_foot", [(0, 0), (.085, 0), (.095, .020), (.090, .050), (.070, .085), (.045, .100), (0, .105)], "metal", 24, Matrix.Translation(o + d * .585 + Vector((0, 0, .0))))
        i = len(pts) // 2
        for j in (i - 10, i):
            q = (Vector(pts[j + 1]) - Vector(pts[j - 1])).to_track_quat("Z", "Y").to_matrix().to_4x4()
            G.lathe(ctx, "claw_ring", [(.040, -.018), (.063, -.015), (.069, 0), (.063, .015), (.040, .018)], "metal", 24, Matrix.Translation(pts[j]) @ q)
        tip = Vector(pts[-1])
        G.crystal(ctx, "claw_tip", .026, .085, .02, "metal", 6, Matrix.Translation(tip), .02)
    # 下腹の計器：正面の大きな圧力計
    p, n = surf(0, -33, .012)
    m = Matrix.Translation(p) @ n.to_track_quat("-Y", "Z").to_matrix().to_4x4()
    G.lathe(ctx, "gauge_case", [(0, -.02), (.118, -.02), (.128, .006), (.128, .026), (.118, .038), (.100, .038), (.096, .026), (0, .024)], "metal", 48, m @ G.R("X", 90))
    G.lathe(ctx, "gauge_face", [(0, .0255), (.094, .0255), (.094, .020)], "inlay", 40, m @ G.R("X", 90))
    for i in range(21):
        a = radians(225 - 270 * i / 20)
        L = .016 if i % 5 == 0 else .009
        G.box(ctx, "gauge_tick", (L, .003, .0035 if i % 5 == 0 else .002), (0, 0, 0), "void", 0).data.transform(m @ G.R("Y", -(225 - 270 * i / 20)) @ G.T(.082 - L / 2, -.0265, 0))
    D.rune_ring(ctx, "gauge_runes", .056, .016, "void", m @ G.T(0, -.0265, 0), radians(-30), radians(210), 1.9, .16)
    ctx.node("Gauge_Needle", tuple(p + n * .028), kind="moving")
    G.prism(ctx, "needle", [(-.016, -.004), (.074, 0), (-.016, .004)], -.003, 0, "accent", bev=.0008, segs=1, M=m @ G.T(0, -.029, 0) @ G.R("Y", -118))
    G.lathe(ctx, "needle_cap", [(0, 0), (.010, 0), (.008, .006), (0, .008)], "metal", 16, m @ G.T(0, -.029, 0) @ G.R("X", 90))
    C.boss_sockets(ctx, (0, CY, 2.44), (.74, CY, 1.27), (0, -.38, .82))


@component("crown.reliquary", "1.0.0", "crown", ["slot_cabinet"], "託宣の潜鐘：聖遺物の籠と伝声管",
           {"pipes": (3, 0, 4, "片側の伝声管の数"), "crystal": (.115, .07, .15, "結晶の太さ")})
def crown(ctx, pipes, crystal):
    ctx.node("Shell")
    B = G.T(0, CY, 0)
    G.lathe(ctx, "neck", [(.250, 1.945), (.262, 1.950), (.268, 1.972), (.240, 1.990), (.200, 2.000), (.186, 2.020), (.186, 2.038), (.205, 2.046), (.210, 2.062), (.196, 2.074), (0, 2.076)], "secondary", 56, B)
    G.lathe(ctx, "neck_ring", [(.186, 2.022), (.196, 2.024), (.196, 2.034), (.186, 2.036)], "metal", 56, B)
    G.studs(ctx, "neck_bolts", [((.236 * cos(a), CY + .236 * sin(a), 1.989), (cos(a) * .4, sin(a) * .4, 1)) for a in (2 * pi * i / 16 for i in range(16))], "metal", .012, .011, kind="hex")
    top = 2.42
    for i in range(6):
        a = 2 * pi * (i + .5) / 6
        d = Vector((cos(a), sin(a), 0))
        pts = P.spline([tuple(Vector((0, CY, z)) + d * r) for r, z in ((.178, 2.07), (.190, 2.16), (.186, 2.27), (.150, 2.36), (.085, top))], 6)
        G.tube(ctx, "cage", pts, lambda t: .0125 - .003 * t, "metal", 8)
        G.lathe(ctx, "cage_foot", [(0, 0), (.024, 0), (.024, .010), (.016, .020), (0, .022)], "accent", 14, Matrix.Translation(Vector((0, CY, 2.072)) + d * .178))
    for z, r in ((2.18, .196), (2.325, .172)):
        G.tube(ctx, "cage_hoop", [(r * cos(2 * pi * i / 48), CY + r * sin(2 * pi * i / 48), z) for i in range(48)], .0075, "metal", 8, True)
    G.lathe(ctx, "cage_cap", [(0, top - .02), (.095, top - .02), (.108, top - .008), (.100, top + .010), (.066, top + .026), (.040, top + .034), (.030, top + .050), (.040, top + .060), (.022, top + .072), (0, top + .074)], "secondary", 40, B)
    ring = [(.048 * cos(2 * pi * i / 32), CY, top + .112 + .048 * sin(2 * pi * i / 32)) for i in range(32)]
    G.tube(ctx, "lift_ring", ring, .0115, "metal", 10, True)
    # 結晶を抱く爪
    for i in range(4):
        a = 2 * pi * i / 4 + .4
        d = Vector((cos(a), sin(a), 0))
        G.tube(ctx, "crystal_claw", P.spline([tuple(Vector((0, CY, z)) + d * r) for r, z in ((.05, 2.07), (.10, 2.10), (.108, 2.14), (.080, 2.18))], 5), lambda t: .012 - .009 * t, "accent", 7)
    ctx.node("Glow_Crown", kind="glow")
    G.crystal(ctx, "oracle", crystal * .72, .120, .065, "glow_main", 7, G.T(0, CY, 2.21) @ G.R("X", 4), .075, .14)
    for i, (r, z, s, t) in enumerate(((.062, 2.115, .34, 24), (.070, 2.110, .28, -30), (.064, 2.108, .30, 150))):
        G.crystal(ctx, "oracle_shard", crystal * s, .070, .025, "glow_main", 6, G.T(r * cos(i * 2.1), CY + r * sin(i * 2.1), z) @ G.R("Z", i * 120) @ G.R("Y", 20), .025, .1)
    # 背後の伝声管
    ctx.node("Shell")
    for sx in (-1, 1):
        for i in range(pipes):
            x, h, r = .36 + i * .135, 2.36 - i * .20, .044 - i * .003
            y = CY + (.590, .515, .400, .240)[i]
            pts = P.spline([(sx * .16, CY + .10, .42), (sx * x * .72, CY + .22, .47), (sx * x, y - .02, .66), (sx * (x + .02), y, .95), (sx * (x + .02), y, 1.5), (sx * (x + .02), y, h - .20), (sx * (x + .02), y, h - .10)], 7)
            G.tube(ctx, "pipe", pts, r, "accent", 16)
            X = sx * (x + .02)
            G.lathe(ctx, "pipe_bell", [(r * .98, -.02), (r * 1.10, .02), (r * 1.45, .075), (r * 2.05, .120), (r * 2.16, .128), (r * 2.10, .136), (r * 1.35, .082), (r * .85, .02), (0, 0)], "metal", 32, G.T(X, y, h - .12))
            for z in (1.02, 1.62, h - .24):
                G.lathe(ctx, "pipe_flange", [(r * .9, -.020), (r * 1.42, -.020), (r * 1.42, -.004), (r * 1.20, .0), (r * 1.42, .004), (r * 1.42, .020), (r * .9, .020)], "metal", 24, G.T(X, y, z))
                G.studs(ctx, "pipe_bolts", [((X + r * 1.30 * cos(a), y + r * 1.30 * sin(a), z + .020), (0, 0, 1)) for a in (2 * pi * k / 6 for k in range(6))], "accent", .006, .006, kind="hex")
        # 殻から伝声管を支える腕
        for i in range(pipes):
            x, y = sx * (.38 + i * .135), CY + (.590, .515, .400, .240)[i]
            G.tube(ctx, "pipe_arm", [(x * .80, CY + (y - CY) * .72, 1.42), (x, y, 1.42)], .016, "secondary", 10)
            G.lathe(ctx, "pipe_clamp", [(.030, -.018), (.052, -.018), (.056, -.010), (.056, .010), (.052, .018), (.030, .018)], "secondary", 24, G.T(x, y, 1.42))


@component("deck.bell", "1.0.1", "deck", ["slot_cabinet"], "託宣の潜鐘：三日月の操作台", {})
def deck(ctx):
    ctx.node("Shell")
    # 正面から見て弧を描く台。XY の三日月を Z へ押し出す
    def crescent(r0, r1, a0, a1):
        return [(x * 1.0, y) for x, y in P.ring_sector(r0, r1, radians(a0), radians(a1), 36, 0, 0)]
    oy = -.02
    flat = lambda z: G.T(0, oy, z) @ G.R("X", -90)
    # prism は XZ を Y へ押すので、X 軸で起こして水平に寝かせる
    shape = [(x, z) for x, z in crescent(.33, .565, 208, 332)]
    G.prism(ctx, "deck_body", shape, -.985, -.885, "secondary", bev=.016, segs=4, M=flat(0))
    G.prism(ctx, "deck_rim", crescent(.32, .578, 206, 334), -.918, -.898, "metal", bev=.006, segs=3, M=flat(0))
    G.prism(ctx, "deck_top", crescent(.345, .545, 211, 329), -.990, -.980, "leather", bev=.004, M=flat(0))
    G.prism(ctx, "deck_under", crescent(.33, .50, 214, 326), -.890, -.850, "secondary", bev=.018, segs=3, M=flat(0))
    for a in range(214, 330, 8):
        d = Vector((cos(radians(a)), sin(radians(a)), 0))
        G.studs(ctx, "deck_rivets", [(Vector((0, oy, .942)) + d * .5655, d)], "metal", .009, .008)
    def seat(a, r=.462, z=.990):
        return (r * cos(radians(a)), oy + r * sin(radians(a)), z)
    places = [seat(270 - 22), seat(270), seat(270 + 22)]
    tilt = -68
    for x, y, z in places:
        m = G.T(x, y, z)
        G.lathe(ctx, "stop_pedestal", [(0, -.02), (.056, -.02), (.056, .002), (.050, .008), (.047, .016), (.040, .018), (0, .018)], "metal", 32, m @ G.R("X", tilt + 90))
        G.studs(ctx, "stop_pedestal_bolts", [((m @ G.R("X", tilt + 90)) @ Vector((.051 * cos(a), .051 * sin(a), .003)), (0, -.37, .93)) for a in (2 * pi * k / 6 + .5 for k in range(6))], "accent", .005, .005, kind="hex")

    def stop(c, m, key, glow):
        up = m @ G.R("X", 90)
        if glow:
            G.dome(c, "stop_dome", .030, .019, "glow_stop", 28, 5, up @ G.T(0, 0, .026))
        else:
            G.lathe(c, "stop_barrel", [(.0, .0), (.036, .0), (.036, .024), (.034, .029), (.0305, .030), (.0305, .024), (0, .024)], "accent", 28, up)
    C.stop_buttons(ctx, places, tilt, stop)
    u = seat(270 + 41, .470)
    ctx.node("Shell")
    um = G.T(*u) @ G.R("X", tilt)
    G.lathe(ctx, "ult_pedestal", [(0, -.02), (.078, -.02), (.078, .004), (.070, .012), (.062, .014), (0, .014)], "metal", 40, um @ G.R("X", 90))
    for a in (45, 135, 225, 315):
        d = Vector((cos(radians(a)), 0, sin(radians(a))))
        G.tube(ctx, "ult_guard", [tuple(um @ (d * r + Vector((0, y, 0)))) for r, y in ((.070, -.004), (.074, -.030), (.062, -.050), (.046, -.054))], lambda t: .0075 - .003 * t, "accent", 8)

    def ult(c, m, glow):
        up = m @ G.R("X", 90)
        if glow:
            G.crystal(c, "ult_crystal", .034, .018, .004, "glow_ultimate", 8, up @ G.T(0, 0, .028), .006)
        else:
            G.lathe(c, "ult_barrel", [(0, .010), (.050, .010), (.050, .024), (.044, .032), (.037, .033), (.037, .024), (0, .022)], "metal", 32, up)
    C.ultimate_button(ctx, u, tilt, ult)
    ctx.node("Shell")
    c = seat(270 - 41, .470)
    cm = G.T(*c) @ G.R("X", tilt)
    G.lathe(ctx, "coin_pedestal", [(0, -.02), (.066, -.02), (.066, .004), (.058, .012), (0, .013)], "metal", 36, cm @ G.R("X", 90))
    G.box(ctx, "coin_slot", (.064, .004, .009), (0, 0, 0), "void", .001, 1).data.transform(cm @ G.T(0, -.0135, 0))
    # 台と鐘をつなぐ伝動管
    for sx in (-1, 1):
        G.tube(ctx, "deck_hose", P.spline([(sx * .42, -.20, .90), (sx * .47, -.26, .80), (sx * .42, -.24, .68), (sx * .30, -.18, .60)], 8), .022, "accent", 12)


@component("lever.valve", "1.0.0", "lever", ["slot_cabinet"], "圧力弁の形のレバー", {"length": (.44, .30, .60, "長さ")})
def lever(ctx, length):
    pivot = (.80, CY - .16, 1.10)
    ctx.node("Shell")
    G.lathe(ctx, "lever_trunk", [(0, -.18), (.070, -.18), (.066, -.05), (.088, -.045), (.088, -.028), (.070, -.024), (.062, 0), (0, .002)], "secondary", 32, G.T(pivot[0] - .02, pivot[1], pivot[2]) @ G.R("Y", 90))
    G.studs(ctx, "lever_bolts", [((pivot[0] - .047, pivot[1] + .078 * cos(a), pivot[2] + .078 * sin(a)), (1, 0, 0)) for a in (pi / 4 * i for i in range(8))], "metal", .0085, .009, kind="hex")
    C.lever_node(ctx, pivot, "X", 42)
    G.lathe(ctx, "lever_drum", [(0, -.024), (.060, -.024), (.066, -.014), (.066, .020), (.056, .030), (.026, .034), (.026, .048), (.018, .054), (0, .055)], "metal", 32, G.T(*pivot) @ G.R("Y", 90))
    base = Vector(pivot) + Vector((.004, 0, 0))
    tip = base + Vector((.03, -.13, length))
    pts = P.spline([tuple(base), tuple(base + Vector((.02, -.01, length * .4))), tuple(tip)], 12)
    G.tube(ctx, "lever_arm", pts, lambda t: .021 - .006 * t, "accent", 14)
    q = (Vector(pts[-1]) - Vector(pts[-3])).to_track_quat("Z", "Y").to_matrix().to_4x4()
    m = Matrix.Translation(tip) @ q
    G.lathe(ctx, "lever_neck", [(0, -.05), (.020, -.05), (.026, -.040), (.020, -.028), (.020, -.010), (.030, 0), (.030, .010), (0, .012)], "metal", 24, m)
    G.lathe(ctx, "lever_ball", [(.0, .0)] + [(.050 * sin(a), .055 - .050 * cos(a)) for a in (pi * i / 14 for i in range(1, 14))] + [(0, .105)], "leather", 32, m)
    G.lathe(ctx, "lever_ball_band", [(.0495, .049), (.0535, .051), (.0535, .059), (.0495, .061)], "metal", 32, m)
