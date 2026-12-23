"""案 A「運命の織機」。リールを糸巻きに見立て、天の巻き軸から光の糸が降りて運命を織る。"""
from math import cos, pi, sin

from mathutils import Matrix, Vector

from .. import detail as D
from .. import geo as G
from .. import poly as P
from ..core import component
from . import slot_core as C

FRONT = C.WIN_Y


def _cheek():
    """側板の横顔 (y, z)。頭と足元に渦のある、弓なりの板。"""
    ctrl = [(-.36, .20), (-.40, .34), (-.36, .52), (-.30, .70), (-.36, .84), (-.47, .93), (-.47, 1.00), (-.36, 1.045), (-.315, 1.14),
            (-.315, 1.50), (-.36, 1.62), (-.35, 1.72), (-.26, 1.79), (-.10, 1.82), (.10, 1.86), (.30, 1.83), (.54, 1.72), (.66, 1.52),
            (.70, 1.25), (.66, .95), (.58, .62), (.59, .36), (.60, .20)]
    return P.spline(ctrl, 5)


@component("shell.fate_loom", "1.0.0", "shell", ["slot_cabinet"], "運命の織機：本体",
           {"gears": (5, 0, 7, "正面の歯車の数")})
def shell(ctx, gears):
    ctx.node("Shell")
    # 台座
    for i, (w, d, z0, z1, slot) in enumerate(((1.36, 1.18, .05, .115, "primary"), (1.27, 1.10, .115, .150, "metal"), (1.22, 1.06, .150, .215, "primary"))):
        G.prism(ctx, f"plinth_{i}", P.chamfer_rect(w, d, .07), -z1, -z0, slot, bev=.010, segs=3, M=G.T(0, .12, 0) @ G.R("X", -90))
    for sx in (-1, 1):
        for y in (-.40, .64):
            G.lathe(ctx, "foot", [(0, 0), (.055, 0), (.072, .012), (.076, .030), (.060, .050), (.050, .056), (.066, .064), (0, .066)], "metal", 24, G.T(sx * .58, y, 0))
    # 側板と、縁を走る真鍮
    side = _cheek()
    M = G.R("Z", 90)
    for sx in (-1, 1):
        x0 = sx * .505
        G.prism(ctx, "cheek", side, -(x0 + sx * .062), -x0, "primary", bev=.010, segs=3, M=M)
        out = x0 + sx * .064
        G.tube(ctx, "cheek_trim", [(out, y, z) for y, z in P.offset(P.ccw(side), -.030)], .0085, "metal", 8, True)
        inner = P.offset(P.ccw(side), -.062)
        G.gn_rivets(ctx, "cheek_rivets", [(out - sx * .003, y, z) for y, z in P.resample(inner, .02, True)], "metal", .062, .0062, (sx, 0, 0), True)
        # 横の飾り：リール軸を受ける大歯車
        hub = G.T(out + sx * .012, C.REEL_Y, C.REEL_Z) @ G.R("Z", 90 * sx)
        ctx.node(f"Gear_Side_{'L' if sx < 0 else 'R'}", (out, C.REEL_Y, C.REEL_Z), kind="moving")
        D.gear(ctx, "side_gear", .245, .022, 36, "accent", hub, 6, .20)
        ctx.actions.append(dict(name=f"spin_side_{'L' if sx < 0 else 'R'}", node=f"Gear_Side_{'L' if sx < 0 else 'R'}", kind="rotate_loop", axis="X", angle=360 * sx, frames=240))
        ctx.node("Shell")
        G.molding(ctx, "side_ring", P.circle(.272, 64), G.frame_profile(.026, .018, 0, "ogee"), "metal", M=G.T(out - sx * .001, C.REEL_Y, C.REEL_Z) @ G.R("Z", 90 * sx))
        D.rune_ring(ctx, "side_runes", .330, .034, "inlay", G.T(out, C.REEL_Y, C.REEL_Z) @ G.R("Z", 90 * sx))
        low = G.T(out, .12, .545) @ G.R("Z", 90 * sx)
        frame = [(x * sx, z) for x, z in P.spline([(-.31, -.24), (0, -.24), (.31, -.24), (.335, -.18), (.30, .0), (.27, .16), (.10, .19), (0, .235), (-.10, .19), (-.27, .16), (-.30, 0), (-.335, -.18)], 5, True)]
        G.molding(ctx, "cheek_panel", frame, G.frame_profile(.020, .016, .001, "ogee"), "metal", M=low)
        for m in (1, -1):
            D.scroll(ctx, "cheek_scroll", .27, "accent", low @ G.T(0, 0, -.10) @ G.S(m, 1, 1), .05)
            D.scroll(ctx, "cheek_scroll", .20, "accent", low @ G.T(0, 0, -.10) @ G.S(m, 1, -1) @ G.R("Y", 14), .05)
            D.scroll(ctx, "cheek_scroll", .17, "accent", low @ G.T(0, 0, .02) @ G.S(m, 1, 1) @ G.R("Y", -42), .055)
        G.brilliant(ctx, "cheek_boss", .030, .022, "inlay", 8, low @ G.T(0, -.002, -.10))
        G.molding(ctx, "cheek_boss_ring", P.circle(.030, 28), G.frame_profile(.012, .014, 0, "ogee"), "metal", M=low @ G.T(0, 0, -.10))
    # 背板と天板（樽形）
    back = [(y, z) for y, z in side if y > -.05]
    top = P.spline([(-.33, 1.74), (-.20, 1.80), (.10, 1.845), (.30, 1.815), (.53, 1.70), (.65, 1.52), (.685, 1.25), (.65, .95), (.57, .62), (.575, .36), (.58, .21)], 5)
    skin = top + [(y - .02 if y > .3 else y, z - .02) for y, z in reversed(top)]
    G.prism(ctx, "barrel", skin, -.505, .505, "primary", bev=.003, M=M)
    for x in (-.30, 0, .30):
        G.tube(ctx, "barrel_strap", [(x, y + (.006 if y > .3 else 0), z + .006) for y, z in top], .012, "metal", 6, flat=.6)
    # 正面：下の扉（歯車の見える尖頭窓）
    door = P.rect(1.01, .60, 0, .515)
    win = P.arch(.50, .44, 24, 0, .285, .30)
    G.prism(ctx, "door", door, -.300, -.268, "primary", holes=[win], bev=.005)
    G.molding(ctx, "door_arch", win, G.frame_profile(.034, .030, -.300, "double"), "metal")
    for sx in (-1, 1):
        side_panel = [(sx * x, z) for x, z in ((.315, .255), (.475, .255), (.475, .770), (.315, .770))]
        G.molding(ctx, "door_panel", P.offset(P.ccw(side_panel), -.012), G.frame_profile(.015, .014, -.300, "bevel"), "metal")
        for sz in (1, -1):
            D.scroll(ctx, "door_scroll", .135, "accent", G.T(sx * .385, -.301, .512) @ G.S(sx, 1, sz) @ G.R("Y", -48), .062)
            D.scroll(ctx, "door_scroll", .115, "accent", G.T(sx * .405, -.301, .512 + sz * .08) @ G.S(-sx, 1, sz) @ G.R("Y", -48), .062)
        G.brilliant(ctx, "door_stud", .020, .014, "inlay", 8, G.T(sx * .395, -.301, .512))
    G.prism(ctx, "works_back", P.rect(.66, .56, 0, .50), -.10, -.08, "void", bev=.002)
    layout = [(0, .50, .150, 28, -.215, 5), (-.158, .395, .088, 18, -.205, 4), (.170, .405, .096, 20, -.232, 5), (-.150, .585, .074, 16, -.235, 4),
              (.148, .600, .070, 15, -.205, 4), (0, .345, .062, 14, -.245, 3), (0, .665, .052, 12, -.240, 3)][:gears]
    big = layout[0][3] if layout else 1
    for i, (x, z, r, teeth, y, spokes) in enumerate(layout):
        ctx.node(f"Gear_Works_{i}", (x, y, z), kind="moving")
        D.gear(ctx, "works_gear", r, .018, teeth, "accent" if i % 2 else "metal", G.T(x, y, z), spokes)
        ctx.actions.append(dict(name=f"spin_works_{i}", node=f"Gear_Works_{i}", kind="rotate_loop", axis="Y",
                                angle=360 * (1 if i == 0 else -round(big / teeth)), frames=480))
    ctx.node("Glow_Works", kind="glow")
    G.molding(ctx, "works_glow", P.arch(.52, .46, 24, 0, .275, .30), [(-.02, -.13), (-.02, -.115), (0, -.115), (0, -.13)], "glow_accent")
    # 正面：リール窓
    ctx.node("Shell")
    hole = P.rrect(C.WIN_W, C.WIN_H, .03, 5, 0, C.REEL_Z)
    G.prism(ctx, "fascia", P.rect(1.01, .76, 0, 1.36), FRONT, FRONT + .03, "primary", holes=[hole], bev=.004)
    C.window_frame(ctx, "metal", .046, .042)
    # 窓の上：象牙の銘板
    plate = P.spline([(-.44, 1.622), (0, 1.622), (.44, 1.622), (.455, 1.665), (.40, 1.705), (.20, 1.713), (0, 1.735), (-.20, 1.713), (-.40, 1.705), (-.455, 1.665)], 6, True)
    G.prism(ctx, "name_plate", plate, FRONT - .012, FRONT, "inlay", bev=.004)
    G.molding(ctx, "name_plate_frame", plate, G.frame_profile(.012, .020, FRONT, "bevel"), "metal")
    ctx.node("Glow_Runes", kind="glow")
    for sx in (-1, 1):
        D.rune_line(ctx, "plate_runes", .28, .040, "glow_main", G.T(sx * .24, FRONT - .0125, 1.664), stroke=.15)
    ctx.node("Shell")
    G.brilliant(ctx, "plate_gem_seat", .036, .008, "metal", 16, G.T(0, FRONT - .012, 1.676))
    ctx.node("Glow_Runes")
    G.brilliant(ctx, "plate_gem", .026, .022, "glow_main", 8, G.T(0, FRONT - .018, 1.676))
    C.boss_sockets(ctx, (0, .10, 2.52), (.60, .15, 1.72), (0, -.34, .80))


@component("crown.loom_harp", "1.0.0", "crown", ["slot_cabinet"], "運命の織機：竪琴形の柱と天の巻き軸",
           {"threads": (9, 3, 13, "1 リールぶんの糸の数"), "height": (2.30, 2.05, 2.45, "巻き軸の高さ")})
def harp(ctx, threads, height):
    ctx.node("Shell")
    y0 = .13
    top = height
    for sx in (-1, 1):
        ctrl = [(.535, 1.76), (.60, 1.84), (.70, 1.95), (.735, 2.06), (.68, 2.17), (.585, top - .06), (.545, top + .02)]
        k = (top - 1.76) / (2.30 - 1.76)
        pts = P.spline([(sx * x, y0, 1.76 + (z - 1.76) * k) for x, z in ctrl], 10)
        G.tube(ctx, "harp_post", pts, lambda t: .044 - .016 * sin(pi * t), "primary", 16)
        G.tube(ctx, "harp_spine", [(x + sx * .030, y, z) for x, y, z in pts], .009, "metal", 6)
        for t in (0.02, .24, .5, .76, .97):
            i = int(t * (len(pts) - 1))
            a, b = Vector(pts[max(0, i - 1)]), Vector(pts[min(len(pts) - 1, i + 1)])
            q = (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
            G.lathe(ctx, "harp_ring", [(.034, -.020), (.050, -.018), (.056, -.008), (.050, 0), (.056, .008), (.050, .018), (.034, .020)], "metal", 20, Matrix.Translation(pts[i]) @ q)
        # 柱の根元の渦
        G.tube(ctx, "harp_volute", [(sx * (x + .54), y0, z + 1.80) for x, z in P.spiral(.085, .03, .085, .014, pi, -1.6, 34)], lambda t: .022 - .012 * t, "metal", 8)
        G.lathe(ctx, "harp_foot", [(0, 0), (.085, 0), (.085, .012), (.066, .024), (.058, .050), (.066, .062), (0, .064)], "metal", 28, G.T(sx * .535, y0, 1.745))
        D.gear(ctx, "beam_gear", .125, .030, 22, "accent", G.T(sx * .548, y0, top) @ G.R("Z", 90), 5)
        G.lathe(ctx, "beam_cap", [(0, 0), (.050, 0), (.056, .014), (.040, .030), (.022, .040), (.030, .058), (.020, .078), (0, .084)], "metal", 20, G.T(sx * .572, y0, top) @ G.R("Y", 90 * sx))
    # 天の巻き軸
    prof = [(0, -.53), (.030, -.53), (.030, -.50)]
    for cx in (-.30, 0, .30):
        prof += [(.030, cx - .140), (.074, cx - .138), (.080, cx - .130), (.074, cx - .122), (.052, cx - .116), (.052, cx + .116), (.074, cx + .122), (.080, cx + .130), (.074, cx + .138), (.030, cx + .140)]
    prof += [(.030, .50), (.030, .53), (0, .53)]
    G.lathe(ctx, "warp_beam", prof, "metal", 32, G.T(0, y0, top) @ G.R("Y", 90))
    # 綜絖（糸を分ける櫛）
    comb_z = 1.86 + (top - 1.86) * .40
    for z in (comb_z - .035, comb_z + .035):
        G.tube(ctx, "heddle", [(-.71, y0, z), (.71, y0, z)], .009, "metal", 8)
    for i in range(29):
        x = -.56 + i * .04
        G.tube(ctx, "heddle_tooth", [(x, y0, comb_z - .035), (x, y0, comb_z + .035)], .0032, "accent", 5)
    # 天井の糸口
    for cx in (-C.REEL_X, 0, C.REEL_X):
        G.box(ctx, "thread_slot", (.225, .060, .030), (cx, y0, 1.852), "metal", .008, 3)
    ctx.node("Glow_Threads", kind="glow")
    for k, cx in enumerate((-.30, 0, .30)):
        rx = (-C.REEL_X, 0, C.REEL_X)[k]
        for i in range(threads):
            u = i / (threads - 1) * 2 - 1
            a = Vector((cx + u * .104, y0 - .050, top))
            b = Vector((cx * .98 - u * .045, y0, comb_z))
            c = Vector((rx - u * .095, y0, 1.860))
            G.tube(ctx, "thread", [a, b, c], .0024, "glow_main", 5)
        G.lathe(ctx, "thread_wrap", [(.0535, -.108)] + [(.0535 + (.0035 if i % 2 else 0), -.108 + i * .006) for i in range(1, 36)] + [(.0535, .108)], "glow_main", 24, G.T(cx, y0, top) @ G.R("Y", 90))
    # 紋章：半月と瞳の歯車
    ctx.node("Shell")
    ez = top + .185
    G.prism(ctx, "emblem", P.gear(24, .150, .018, .5, .7), -.012, .012, "metal", holes=[P.circle(.108, 40)], bev=.003, M=G.T(0, y0, ez))
    G.molding(ctx, "emblem_ring", P.circle(.106, 48), G.frame_profile(.018, .012, -.010, "ogee"), "accent", M=G.T(0, y0, ez))
    eye = [(.100 * cos(t), .052 * sin(t) * (1 - .35 * cos(t) ** 2)) for t in (2 * pi * i / 40 for i in range(40))]
    G.prism(ctx, "emblem_eye", eye, -.010, .010, "inlay", holes=[P.circle(.036, 24)], bev=.004, M=G.T(0, y0, ez))
    crescent = P.ring_sector(.176, .200, pi * 1.0, pi * 2.0, 40)
    crescent = [(x, z + (.010 if False else 0)) for x, z in crescent]
    G.prism(ctx, "emblem_cradle", crescent, -.014, .014, "metal", bev=.004, M=G.T(0, y0, ez))
    for sx in (-1, 1):
        G.crystal(ctx, "emblem_tip", .017, .075, .022, "metal", 6, G.T(sx * .188, y0, ez + .012), .01)
        D.scroll(ctx, "emblem_scroll", .21, "metal", G.T(sx * .06, y0, top + .055) @ G.S(sx, 1, 1), .058)
    for a in (50, 70, 90, 110, 130):
        L = .085 if a == 90 else (.055 if a in (70, 110) else .038)
        G.crystal(ctx, "emblem_ray", .010, L, .010, "metal", 4, G.T(0, y0, ez) @ G.R("Y", 90 - a) @ G.T(0, 0, .152))
    G.box(ctx, "emblem_neck", (.05, .036, .05), (0, y0, top + .068), "metal", .008, 3)
    ctx.node("Glow_Crown", kind="glow")
    G.lathe(ctx, "emblem_pupil", [(0, -.016), (.022, -.014), (.032, 0), (.022, .014), (0, .016)], "glow_main", 24, G.T(0, y0, ez) @ G.R("X", 90))


@component("deck.loom", "1.0.0", "deck", ["slot_cabinet"], "運命の織機：操作台", {})
def deck(ctx):
    ctx.node("Shell")
    prof = [(-.275, .845), (-.500, .845), (-.560, .885), (-.560, .925), (-.450, .985), (-.330, 1.030), (-.275, 1.030)]
    M = G.R("Z", 90)
    G.prism(ctx, "deck", prof, -.56, .56, "primary", bev=.008, segs=3, M=M)
    for z, y in ((.846, -.38),):
        G.box(ctx, "deck_sole", (1.14, .34, .022), (0, y - .02, z - .008), "metal", .006, 3)
    for sx in (-1, 1):
        G.prism(ctx, "deck_cheek", P.offset(P.ccw(prof), .012), -.012, .012, "metal", bev=.004, M=G.T(sx * .568, 0, 0) @ M)
        G.brilliant(ctx, "deck_cheek_stud", .026, .012, "accent", 10, G.T(sx * .580, -.42, .925) @ G.R("Z", 90 * sx))
    tilt = -61.4   # 天面の傾き
    n = G.T(0, -.505, .955) @ G.R("X", tilt)
    G.prism(ctx, "deck_plate", P.rrect(.70, .108, .04, 6), -.006, .004, "metal", bev=.003, M=n)
    G.molding(ctx, "deck_plate_rim", P.rrect(.70, .108, .04, 6), G.frame_profile(.010, .012, .0, "bevel"), "accent", M=n)
    for x in (-.20, 0, .20):
        G.molding(ctx, "stop_seat", P.circle(.040, 32), G.frame_profile(.012, .014, -.004, "ogee"), "accent", M=G.T(x, -.505, .955) @ G.R("X", tilt))
    for x in (-.10, .10):
        D.leaf(ctx, "deck_leaf", .055, .026, "inlay", n @ G.T(x - .0275, -.006, 0))

    def stop(c, m, key, glow):
        if glow:
            G.lathe(c, "stop_gem", [(.0265, -.006), (.0265, .010), (.021, .018), (.011, .0225), (0, .0235)], "glow_stop", 24, m @ G.T(0, -.010, 0) @ G.R("X", 90))
        else:
            G.lathe(c, "stop_ring", [(.026, -.020), (.0375, -.020), (.0375, .006), (.034, .011), (.028, .012), (.026, .008)], "metal", 28, m @ G.T(0, -.008, 0) @ G.R("X", 90))
            G.lathe(c, "stop_ring_in", [(0, -.02), (.0275, -.02), (.0275, -.002), (0, -.002)], "void", 20, m @ G.T(0, -.008, 0) @ G.R("X", 90))
    C.stop_buttons(ctx, [(-.20, -.505, .955), (0, -.505, .955), (.20, -.505, .955)], tilt, stop)

    def ult(c, m, glow):
        if glow:
            G.brilliant(c, "ult_gem", .034, .026, "glow_ultimate", 8, m @ G.T(0, -.014, 0))
        else:
            G.prism(c, "ult_body", P.gear(12, .058, .009, .55, .75), -.016, .012, "metal", bev=.003, M=m)
            G.molding(c, "ult_collar", P.circle(.034, 32), G.frame_profile(.012, .010, -.014, "ogee"), "accent", M=m)
    ctx.node("Shell")
    G.molding(ctx, "ult_seat", P.circle(.064, 40), G.frame_profile(.012, .014, .0, "double"), "accent", M=G.T(.455, -.505, .955) @ G.R("X", tilt))
    C.ultimate_button(ctx, (.455, -.505, .955), tilt, ult)
    ctx.node("Shell")
    G.prism(ctx, "coin_plate", P.rrect(.11, .085, .02), -.008, .004, "metal", holes=[P.rrect(.060, .012, .005, 3)], bev=.003, M=G.T(-.455, -.505, .955) @ G.R("X", tilt))
    for sx in (-1, 1):
        for i, s in enumerate((.17, .11)):
            D.scroll(ctx, "deck_bracket", s * 1.5, "metal", G.T(sx * .36, -.44 + i * .10, .832) @ G.S(sx, 1, -1), .07)


@component("lever.shuttle", "1.0.0", "lever", ["slot_cabinet"], "杼（ひ）の形のレバー", {"length": (.52, .35, .70, "長さ")})
def lever(ctx, length):
    pivot = (.665, -.10, 1.02)
    ctx.node("Shell")
    G.lathe(ctx, "lever_mount", [(0, 0), (.085, 0), (.085, .016), (.066, .026), (.060, .060), (.046, .068), (0, .070)], "metal", 32, G.T(.567, pivot[1], pivot[2]) @ G.R("Y", 90))
    G.studs(ctx, "lever_bolts", [((.584, pivot[1] + .073 * cos(a), pivot[2] + .073 * sin(a)), (1, 0, 0)) for a in (pi / 3 * i for i in range(6))], "accent", .0085, .008, kind="hex")
    C.lever_node(ctx, pivot, "X", 42)
    G.lathe(ctx, "lever_hub", [(0, -.030), (.052, -.030), (.058, -.020), (.058, .020), (.052, .030), (.030, .034), (.022, .046), (0, .048)], "accent", 28, G.T(*pivot) @ G.R("Y", 90))
    base = Vector(pivot)
    tip = base + Vector((.055, -.10, length))
    mid = base + Vector((.045, .02, length * .5))
    pts = P.spline([tuple(base), tuple(mid), tuple(tip)], 14)
    G.tube(ctx, "lever_arm", pts, lambda t: .019 - .006 * t, "metal", 12)
    q = (Vector(pts[-1]) - Vector(pts[-3])).to_track_quat("Z", "Y").to_matrix().to_4x4()
    m = Matrix.Translation(tip) @ q
    G.lathe(ctx, "lever_ferrule", [(0, -.030), (.017, -.030), (.024, -.018), (.018, -.006), (.028, .004), (0, .006)], "accent", 20, m)
    G.lathe(ctx, "lever_grip", [(0, 0), (.024, .002), (.037, .030), (.043, .070), (.041, .110), (.030, .150), (.020, .164), (0, .166)], "primary", 28, m, (1, .82, 1))
    for z in (.030, .118):
        r = .0385 if z < .05 else .0405
        G.lathe(ctx, "lever_band", [(r, z - .006), (r + .0045, z - .003), (r + .0045, z + .003), (r, z + .006)], "accent", 28, m, (1, .82, 1))
    G.crystal(ctx, "lever_finial", .015, .038, .010, "accent", 6, m @ G.T(0, 0, .172), .006)
