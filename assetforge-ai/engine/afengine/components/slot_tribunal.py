"""案 C「黒曜の裁定座」。黒曜石の一枚岩が割れ、翼のような刃と光輪が裁定の瞬間に開く。"""
from math import atan2, cos, degrees, pi, radians, sin

from mathutils import Matrix, Vector

from .. import detail as D
from .. import geo as G
from .. import poly as P
from ..core import component
from . import slot_core as C

CY = .20


def _oct(w, d, c, cy=CY):
    return [(x, y + cy) for x, y in P.chamfer_rect(w, d, c)]


def _levels(waist):
    """本体の (幅, 奥行き, 角落とし, 高さ)。"""
    return [(1.04, .90, .14, .185), (1.00, .86, .14, .26), (waist, .70, .12, .60), (waist + .06, .72, .12, .74), (1.13, .96, .13, 1.0),
            (1.16, .98, .13, 1.10), (1.16, .98, .13, 1.52), (1.08, .92, .13, 1.70), (.80, .62, .12, 1.86)]


@component("shell.obsidian_tribunal", "1.0.0", "shell", ["slot_cabinet"], "黒曜の裁定座：本体",
           {"waist": (.80, .66, 1.0, "腰の絞り")})
def shell(ctx, waist):
    ctx.node("Shell")
    # 白大理石の三段の基壇
    for i, (w, d, z0, z1) in enumerate(((1.44, 1.30, 0, .070), (1.28, 1.16, .070, .130), (1.12, 1.01, .130, .185))):
        G.loft(ctx, f"step_{i}", [(_oct(w, d, .16), z0), (_oct(w, d, .16), z1)], "secondary", .010, segs=3)
        if i < 2:
            G.loft(ctx, "step_inlay", [(_oct(w + .006, d + .006, .16), z1 - .028), (_oct(w + .006, d + .006, .16), z1 - .020)], "metal", .002, segs=1)
    # 黒曜石の本体：腰で絞り、リールの高さで張り、頂で割れる
    body = G.loft(ctx, "monolith", [(_oct(*s[:3]), s[3]) for s in _levels(waist)], "primary")
    cut = G.box(ctx, "window_cutter", (.99, .90, .62), (0, -.44, C.REEL_Z), "void", 0)
    ctx.objects.remove(cut)
    body.modifiers.clear()
    G.boolean(body, cut)
    G.bevel(body, .006, 2, 20)
    # 面の合わせ目を走る金の筋
    def ridge(w, d, c, z):
        return [(x, y, z) for x, y in _oct(w, d, c)]
    levels = _levels(waist)
    rings = [ridge(*l) for l in levels]
    for k in range(8):
        G.tube(ctx, "ridge_inlay", [r[k] for r in rings], .0075, "metal", 6)
    for r, rad in ((rings[1], .010), (rings[3], .012), (rings[8], .012)):
        G.tube(ctx, "belt_inlay", r, rad, "metal", 8, True)
    # 窓：角を落とした額と、上へ尖る破風
    frame = P.chamfer_rect(C.WIN_W + .10, C.WIN_H + .10, .06, 0, C.REEL_Z)
    hole = P.rrect(C.WIN_W, C.WIN_H, .012, 3, 0, C.REEL_Z)
    G.prism(ctx, "fascia", P.chamfer_rect(1.06, .68, .10, 0, C.REEL_Z), -.300, -.240, "primary", holes=[hole], bev=.008, segs=2)
    G.molding(ctx, "fascia_edge", P.chamfer_rect(1.06, .68, .10, 0, C.REEL_Z), [(-.006, -.296), (-.006, -.306), (.010, -.306), (.014, -.298), (.014, -.27), (0, -.27)], "metal")
    C.window_frame(ctx, "metal", .034, .034, "bevel", .012, -.300)
    ctx.node("Glow_Runes", kind="glow")
    for sx in (-1, 1):
        D.rune_line(ctx, "side_runes", .40, .026, "glow_main", G.T(sx * .507, -.3005, C.REEL_Z) @ G.R("Y", 90), .5, .16)
    ctx.node("Shell")
    pediment = [(-.47, 1.655), (.47, 1.655), (.40, 1.72), (.17, 1.775), (0, 1.94), (-.17, 1.775), (-.40, 1.72)]
    inner = [(-.075, 1.70), (.075, 1.70), (.085, 1.745), (0, 1.845), (-.085, 1.745)]
    G.prism(ctx, "pediment", pediment, -.318, -.170, "secondary", holes=[inner], bev=.008, segs=3)
    G.box(ctx, "pediment_root", (.60, .22, .10), (0, -.19, 1.70), "primary", .01)
    G.molding(ctx, "pediment_edge", pediment, [(-.010, -.314), (-.010, -.326), (.006, -.328), (.010, -.318), (.010, -.27), (0, -.27)], "metal")
    G.molding(ctx, "pediment_eye", inner, G.frame_profile(.012, .014, -.318, "bevel"), "metal")
    for sx in (-1, 1):
        D.scroll(ctx, "pediment_scroll", .20, "metal", G.T(sx * .125, -.319, 1.690) @ G.S(sx, 1, .55), .05)
    ctx.node("Glow_Eye", kind="glow")
    G.brilliant(ctx, "judge_eye", .058, .040, "glow_accent", 6, G.T(0, -.285, 1.762) @ G.S(.85, 1, 1.2))
    # 腰の正面：天秤の浮き彫り
    ctx.node("Shell")
    fy = CY - .375
    shield = [(0, .375), (.15, .455), (.195, .62), (.12, .735), (-.12, .735), (-.195, .62), (-.15, .455)]
    G.prism(ctx, "crest_plate", shield, fy - .040, fy + .05, "secondary", bev=.010, segs=3)
    G.molding(ctx, "crest_edge", shield, G.frame_profile(.018, .020, fy - .036, "ogee"), "metal")
    y = fy - .041
    G.crystal(ctx, "crest_sword", .012, .075, .075, "metal", 4, G.T(0, y, .52) @ G.S(1, .8, 1), .10)
    G.tube(ctx, "crest_beam", P.spline([(-.112, y, .600), (-.05, y, .622), (0, y, .612), (.05, y, .622), (.112, y, .600)], 6), .0065, "metal", 8)
    for sx in (-1, 1):
        for dx in (-.030, .030):
            G.tube(ctx, "crest_chain", [(sx * .108, y, .598), (sx * .108 + dx, y, .510)], .0020, "metal", 5)
        G.lathe(ctx, "crest_pan", [(0, -.020), (.020, -.016), (.035, 0), (.031, .001), (0, -.010)], "metal", 20, G.T(sx * .108, y + .004, .510) @ G.S(1, .6, 1))
    ctx.node("Glow_Eye")
    G.brilliant(ctx, "crest_gem", .016, .014, "glow_accent", 6, G.T(0, y - .010, .612))
    # 一枚岩の亀裂から漏れる光。面の傾きに沿わせる
    lv = _levels(waist)

    def front(z):
        for a, b in zip(lv, lv[1:]):
            if a[3] <= z <= b[3]:
                k = (z - a[3]) / (b[3] - a[3])
                return CY - (a[1] + (b[1] - a[1]) * k) / 2, (a[0] + (b[0] - a[0]) * k) / 2 - (a[2] + (b[2] - a[2]) * k)
        raise ValueError(z)
    ctx.node("Glow_Cracks", kind="glow")
    for sx in (-1, 1):
        for start, z, steps, lean in ((.215, .30, 7, .010), (.12, .275, 4, -.022), (.245, .50, 5, .008)):
            x, line = start, []
            for i in range(steps):
                y, half = front(z)
                line.append((sx * min(max(x, .02), half - .012), y - .0015, z))
                x += lean + ctx.rng.uniform(-.026, .026)
                z += ctx.rng.uniform(.028, .052)
            G.tube(ctx, "crack", line, lambda t: .0052 * (1 - .85 * abs(2 * t - .7) / 1.4), "glow_main", 5, flat=.6)
            y, x, z = line[len(line) // 2][1], line[len(line) // 2][0], line[len(line) // 2][2]
            tip = (x + sx * ctx.rng.uniform(.025, .045), front(z + .03)[0] - .0015, z + .03)
            G.tube(ctx, "crack", [(x, y, z), tip], lambda t: .0036 * (1 - .8 * t), "glow_main", 5, flat=.6)
    ctx.node("Shell")
    # 腰の両脇に立つ細い柱
    ctx.node("Shell")
    for sx in (-1, 1):
        x, py = sx * .475, -.13
        G.lathe(ctx, "column", [(0, .185), (.062, .185), (.062, .205), (.050, .215), (.054, .232), (.036, .246), (.031, .27), (.028, .56), (.032, .83), (.044, .850), (.036, .864), (.056, .885), (.060, .915), (0, .915)], "secondary", 28, G.T(x, py, 0))
        for z in (.255, .842):
            G.lathe(ctx, "column_ring", [(.034, -.008), (.043, -.005), (.043, .005), (.034, .008)], "metal", 28, G.T(x, py, z))
    for sx in (-1, 1):
        m = G.T(sx * .581, CY, 1.31) @ G.R("Z", 90 * sx)
        G.prism(ctx, "side_plate", P.chamfer_rect(.52, .40, .08), -.014, 0, "secondary", bev=.006, segs=2, M=m)
        G.molding(ctx, "side_plate_edge", P.chamfer_rect(.52, .40, .08), G.frame_profile(.014, .018, -.004, "bevel"), "metal", M=m)
        D.scroll_pair(ctx, "side_scroll", .40, "metal", m @ G.T(0, -.015, 0), .045)
    # 背面：裁定の円盤と金の枠
    by = CY + .49
    bm = G.T(0, by, 1.31) @ G.R("Z", 180)
    G.molding(ctx, "back_panel", P.chamfer_rect(.74, .44, .08), G.frame_profile(.016, .016, .001, "bevel"), "metal", M=bm)
    G.prism(ctx, "back_disc", P.circle(.165, 64), -.012, .004, "secondary", bev=.005, M=bm)
    G.molding(ctx, "back_disc_rim", P.circle(.165, 64), G.frame_profile(.020, .022, .0, "double"), "metal", M=bm)
    D.rune_ring(ctx, "back_runes", .132, .026, "metal", bm @ G.T(0, -.0125, 0))
    for i in range(8):
        G.crystal(ctx, "back_star", .012, .075 if i % 2 == 0 else .045, .01, "metal", 4, bm @ G.T(0, -.013, 0) @ G.R("Y", 45 * i) @ G.S(1, .5, 1) @ G.T(0, 0, .018))
    for sx in (-1, 1):
        D.scroll_pair(ctx, "back_scroll", .20, "metal", bm @ G.T(sx * .275, -.001, 0), .06)
    C.boss_sockets(ctx, (0, .16, 2.30), (.62, CY, 1.62), (0, -.36, .52))


def _feather(length, width):
    """根元から上へ伸びる刃。片側が反り、もう片側に刻みがある。"""
    L, w = length, width
    outer = P.spline([(.0, 0), (w * .55, L * .12), (w * .72, L * .42), (w * .50, L * .74), (0, L)], 7)
    inner = [(-w * .10, L * .80), (-w * .30, L * .62), (-w * .20, L * .585), (-w * .42, L * .36), (-w * .30, L * .325), (-w * .38, L * .12)]
    return outer + inner


@component("crown.blade_halo", "1.0.0", "crown", ["slot_cabinet"], "黒曜の裁定座：刃の翼と光輪",
           {"blades": (5, 3, 7, "片側の刃の数"), "spread": (68.0, 40.0, 84.0, "翼の開き（度）")})
def crown(ctx, blades, spread):
    for sx, side in ((-1, "L"), (1, "R")):
        hub = Vector((sx * .36, .44, 1.50))
        for i in range(blades):
            t = i / (blades - 1)
            a = 14 + spread * t
            L = .98 - .36 * t
            m = G.T(hub.x, hub.y + i * .024, hub.z) @ G.S(sx, 1, 1) @ G.R("Y", a) @ G.T(0, 0, .10)
            f = _feather(L, .150 - .025 * t)
            node = f"Wing_{side}_{i}"
            ctx.node(node, tuple(hub), kind="moving")
            G.prism(ctx, "blade", f, -.011, .011, "primary", bev=.0075, segs=2, M=m)
            G.molding(ctx, "blade_edge", f, [(-.004, -.0085), (.0055, -.005), (.0085, 0), (.0055, .005), (-.004, .0085)], "metal", M=m)
            G.prism(ctx, "blade_root", [(-.030, -.06), (.040, -.06), (.062, .075), (.012, .15), (-.045, .075)], -.020, .020, "metal", bev=.006, M=m)
            ctx.node(f"Glow_Wing_{side}_{i}", tuple(hub), parent=node, kind="glow")
            w = .150 - .025 * t
            vein = P.spline([(w * .06, L * .17), (w * .20, L * .40), (w * .14, L * .66), (0, L * .86)], 6)
            G.tube(ctx, "blade_vein", [(x, -.0125, z) for x, z in vein], lambda u: .0050 * (1 - .75 * u), "glow_main", 6, M=m)
            ctx.actions.append(dict(name=f"open_wing_{side}_{i}", node=node, kind="rotate", axis="Y", angle=sx * (4 + 7 * t), frames=40))
        ctx.node("Shell")
        G.lathe(ctx, "wing_hub", [(0, -.02), (.115, -.02), (.128, 0), (.128, .110), (.110, .130), (.070, .138), (.060, .150), (0, .152)], "metal", 40, G.T(hub.x, hub.y + .11, hub.z) @ G.R("X", 90))
        G.box(ctx, "wing_arm", (.20, .12, .16), (sx * .32, .46, 1.46), "primary", .02, 3)
    # 光輪
    c = Vector((0, .40, 2.00))
    m = Matrix.Translation(c)
    ctx.node("Halo", tuple(c), kind="moving")
    r0, r1 = .300, .352
    G.prism(ctx, "halo", P.circle(r1, 96), -.012, .012, "metal", holes=[P.circle(r0, 96)], bev=.006, segs=2, M=m)
    G.molding(ctx, "halo_inner", P.circle(r0 - .018, 72), G.frame_profile(.012, .014, .004, "bevel"), "metal", M=m)
    for i in range(24):
        a = 2 * pi * i / 24
        L = .125 if i % 6 == 0 else (.070 if i % 2 == 0 else .036)
        G.crystal(ctx, "halo_ray", .0125 if i % 2 == 0 else .009, L, .012, "metal", 4, m @ G.R("Y", degrees(a)) @ G.T(0, 0, r1 + .004) @ G.S(1, .6, 1))
    ctx.actions.append(dict(name="spin_halo", node="Halo", kind="rotate_loop", axis="Y", angle=360, frames=720))
    ctx.node("Glow_Halo", tuple(c), parent="Halo", kind="glow")
    D.rune_ring(ctx, "halo_runes", (r0 + r1) / 2, .030, "glow_main", m @ G.T(0, -.0125, 0), spacing=1.35, stroke=.15)
    # 割れた頂と、宙に浮く裁定の結晶
    ctx.node("Shell")
    for sx in (-1, 1):
        # 内側へ反る角。5 枚の断面で細らせ、稜を金でなぞる
        horn = [(.225, .30, .36, 1.835), (.262, .235, .30, 1.915), (.262, .165, .215, 2.03), (.222, .098, .13, 2.16), (.150, .014, .018, 2.335)]
        rings = [[(sx * cx + x, y) for x, y in _oct(w, d, w * .28)] for cx, w, d, _ in horn]
        G.loft(ctx, "horn", [(r, s[3]) for r, s in zip(rings, horn)], "primary", .004, segs=2)
        for k in (0, 3, 4, 7):
            G.tube(ctx, "horn_inlay", P.spline([(*r[k], s[3]) for r, s in zip(rings, horn)], 4), lambda t: .0055 - .003 * t, "metal", 6)
    G.lathe(ctx, "float_dish", [(0, 1.862), (.090, 1.862), (.100, 1.876), (.080, 1.890), (.050, 1.880), (0, 1.876)], "metal", 36, G.T(0, CY, 0))
    ctx.node("Glow_Crown", (0, CY, 2.06), kind="glow")
    G.crystal(ctx, "verdict", .060, .165, .125, "glow_main", 6, G.T(0, CY, 2.055), .050, .06)


@component("deck.tribunal", "1.0.0", "deck", ["slot_cabinet"], "黒曜の裁定座：楔形の操作台", {})
def deck(ctx):
    ctx.node("Shell")
    prof = [(-.22, .82), (-.42, .855), (-.570, .930), (-.560, .962), (-.33, 1.025), (-.22, 1.025)]
    M = G.R("Z", 90)
    G.prism(ctx, "deck", prof, -.50, .50, "primary", bev=.007, segs=2, M=M)
    for sx in (-1, 1):
        wing = P.offset(P.ccw(prof), .018)
        G.prism(ctx, "deck_end", wing, -.026, .026, "secondary", bev=.008, segs=3, M=G.T(sx * .515, 0, 0) @ M)
        G.prism(ctx, "deck_end_trim", P.offset(P.ccw(prof), .026), -.006, .006, "metal", bev=.002, segs=1, M=G.T(sx * .515, 0, 0) @ M)
    tilt = -74.7
    slope = Matrix.Translation((0, -.450, .9925)) @ G.R("X", tilt)
    plate = [(-.40, -.070), (.40, -.070), (.43, 0), (.40, .070), (-.40, .070), (-.43, 0)]
    G.prism(ctx, "deck_plate", plate, -.007, .006, "metal", bev=.003, M=slope)
    G.prism(ctx, "deck_plate_in", P.offset(P.ccw(plate), -.010), -.010, .0, "primary", bev=.003, M=slope)
    G.tube(ctx, "deck_lip", [(-.49, -.571, .945), (.49, -.571, .945)], .009, "metal", 8)
    xs = (-.17, 0, .17)
    for x in xs:
        G.prism(ctx, "stop_seat", P.ngon(.052, 6, rot=pi / 6), -.018, .0, "metal", holes=[P.ngon(.040, 6, rot=pi / 6)], bev=.003, M=slope @ G.T(x, 0, 0))
    for x in (-.085, .085):
        G.crystal(ctx, "stop_divider", .006, .030, .030, "metal", 4, slope @ G.T(x, -.010, 0), .03)

    def stop(c, m, key, glow):
        if glow:
            G.brilliant(c, "stop_crystal", .0295, .020, "glow_stop", 6, m @ G.T(0, -.020, 0) @ G.R("Y", 30))
        else:
            G.prism(c, "stop_key", P.ngon(.0375, 6, rot=pi / 6), -.022, .0, "accent", bev=.004, M=m)
    p = lambda x: tuple(slope @ Vector((x, 0, 0)))
    C.stop_buttons(ctx, [p(x) for x in xs], tilt, stop)
    ctx.node("Shell")
    G.prism(ctx, "ult_seat", P.ngon(.072, 4, rot=0), -.018, 0, "metal", holes=[P.ngon(.056, 4, rot=0)], bev=.004, M=slope @ G.T(.335, 0, 0))

    def ult(c, m, glow):
        if glow:
            G.brilliant(c, "ult_diamond", .040, .030, "glow_ultimate", 4, m @ G.T(0, -.022, 0))
        else:
            G.prism(c, "ult_key", P.ngon(.052, 4, rot=0), -.024, 0, "accent", bev=.004, M=m)
    C.ultimate_button(ctx, p(.335), tilt, ult)
    ctx.node("Shell")
    G.prism(ctx, "coin_plate", P.chamfer_rect(.10, .066, .015), -.014, 0, "metal", holes=[P.rect(.060, .010)], bev=.003, M=slope @ G.T(-.335, 0, 0))


@component("lever.verdict_blade", "1.0.0", "lever", ["slot_cabinet"], "裁きの剣の柄のレバー", {"length": (.40, .28, .55, "長さ")})
def lever(ctx, length):
    pivot = (.655, -.12, 1.06)
    ctx.node("Shell")
    G.prism(ctx, "lever_mount", P.ngon(.098, 6, rot=pi / 6), 0, .10, "secondary", bev=.008, segs=3, M=G.T(.640, pivot[1], pivot[2]) @ G.R("Z", 90))
    G.molding(ctx, "lever_mount_edge", P.ngon(.090, 6, rot=pi / 6), G.frame_profile(.012, .012, .002, "bevel"), "metal", M=G.T(.640, pivot[1], pivot[2]) @ G.R("Z", 90))
    C.lever_node(ctx, pivot, "X", 40)
    G.lathe(ctx, "lever_hub", [(0, -.016), (.048, -.016), (.054, -.006), (.054, .018), (.044, .028), (.020, .032), (0, .034)], "metal", 6, G.T(*pivot) @ G.R("Y", 90))
    m = G.T(pivot[0] + .012, pivot[1], pivot[2]) @ G.R("X", 14)
    blade = [(-.020, 0), (.020, 0), (.026, length * .5), (.018, length * .72), (-.018, length * .72), (-.026, length * .5)]
    G.prism(ctx, "lever_blade", blade, -.008, .008, "accent", bev=.0065, segs=1, M=m @ G.R("Z", 90))
    g = m @ G.T(0, 0, length * .72)
    guard = P.spline([(-.085, .028), (-.04, .006), (0, 0), (.04, .006), (.085, .028), (.078, .040), (.036, .026), (0, .024), (-.036, .026), (-.078, .040)], 4, True)
    G.prism(ctx, "lever_guard", guard, -.013, .013, "metal", bev=.005, M=g @ G.R("Z", 90))
    grip = [(0, .02), (.016, .02)] + [(.0175 + .0025 * (i % 2), .030 + i * .0085) for i in range(16)] + [(.016, .170), (0, .170)]
    G.lathe(ctx, "lever_grip", grip, "leather", 20, g, (1, 1.25, 1))
    G.lathe(ctx, "lever_pommel", [(0, .164), (.018, .166), (.027, .178), (.027, .190), (.018, .202), (0, .204)], "metal", 8, g)
    G.crystal(ctx, "lever_spike", .012, .034, .008, "metal", 4, g @ G.T(0, 0, .206), .004)
