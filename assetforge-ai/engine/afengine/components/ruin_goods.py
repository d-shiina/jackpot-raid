"""遺跡の持ち物: 宝物庫・野営地・工房。取り決めは ruin.py と同じ（AF-RUIN-1）。

形の決まり: 角を丸くし、細い板や鋲を並べない。飾りは渦と羽根だけにする。
"""
from math import cos, pi, radians, sin

from mathutils import Vector

from .. import geo as G
from .. import poly as P
from ..geo import R, T
from . import altar as A
from .ruin import boulder, curl, moss, petals, slab, soft, stone

GROUPS = {
    "treasure": ("chest_base", "chest_lid", "coin_pile", "coins_scatter", "vase_a", "vase_b", "goblet"),
    "camp": ("tent", "campfire", "pot_tripod", "log_seat", "backpack", "bedroll", "crate", "barrel", "lantern"),
    "forge": ("furnace", "anvil", "hammer", "workbench", "tools_set", "tool_rack"),
}


# ---- 共通の形 ----

def block(ctx, name, size, loc, slot, bev=.03, M=None):
    """角の丸い塊。loc は中心、M は向きだけ。"""
    return G.box(ctx, name, size, loc, slot, bev, 2, M)


def sheet(ctx, name, fn, nu, nv, slot, thick=.03):
    """fn(u, v) の布。u, v は 0〜1。両面から見えるよう厚みを付ける。"""
    v = [fn(i / nu, j / nv) for j in range(nv + 1) for i in range(nu + 1)]
    w = nu + 1
    f = [(a, a + 1, a + w + 1, a + w) for j in range(nv) for a in range(j * w, j * w + nu)]
    ob = G.from_pydata(ctx, name, v, f, slot)
    if thick:
        m = ob.modifiers.new("AF Solidify", "SOLIDIFY")
        m.thickness, m.offset = thick, 0
    return ob


def radius_at(prof, z):
    for (r0, z0), (r1, z1) in zip(prof, prof[1:]):
        if z0 <= z <= z1 and z1 > z0:
            return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
    return prof[0][0] if z < prof[0][1] else prof[-1][0]


def wrap(ctx, name, pts, prof, w, slot, deg=0.0, scale=(1, 1), taper=None, closed=False, lift=.0):
    """回した形の表面に沿わせて線を描く。pts は (横の長さ, 高さ)、deg は正面からの角度。"""
    out = []
    for x, z in pts:
        r = radius_at(prof, z) + lift
        a = radians(deg - 90) + x / max(r, .05)
        out.append((r * cos(a) * scale[0], r * sin(a) * scale[1], z))
    return G.tube(ctx, name, out, (lambda t: w / 2 * taper(t)) if taper else w / 2, slot, 6, closed)


def swirl_on(ctx, name, r, z, prof, w, slot, deg=0.0, flip=1, scale=(1, 1), turns=1.35, tail=None):
    pts = [(x, z + y) for x, y in A.swirl(r, turns, 90, .16, 24, flip=flip)]
    wrap(ctx, name, pts, prof, w, slot, deg, scale, lambda t: 1.1 - .55 * t)
    if tail:
        wrap(ctx, name + "_t", P.spline([(flip * x, z + y) for x, y in tail], 6), prof, w, slot, deg, scale, lambda t: 1.1 - .8 * t)


def band(ctx, name, prof, z0, z1, h, slot, seg=32, scale=(1, 1, 1)):
    """胴に巻いた、ふくらんだ帯。"""
    n = 4
    q = [(radius_at(prof, z0 + (z1 - z0) * i / n) + h * sin(pi * i / n) ** .6, z0 + (z1 - z0) * i / n) for i in range(n + 1)]
    q = [(q[0][0] - .02, z0)] + q + [(q[-1][0] - .02, z1)]
    rings = [[(r * cos(2 * pi * i / seg) * scale[0], r * sin(2 * pi * i / seg) * scale[1], z) for i in range(seg)] for r, z in q]
    v, f = G._bridge(rings, False, cap=False)
    return G.weighted(G.from_pydata(ctx, name, v, f, slot))


def coins(ctx, name, places, r=.085, seg=10):
    """金貨を 1 つのメッシュに。places は (行列, 大きさ)。縁を高くして、1 枚ずつ読めるようにする。"""
    v, f = [], []
    prof = [(.80, -.014), (1.0, -.008), (1.0, .010), (.86, .015), (.74, .006)]
    for m, k in places:
        b = len(v)
        for q, z in prof:
            v += [m @ Vector((r * k * q * cos(2 * pi * i / seg), r * k * q * sin(2 * pi * i / seg), z * k)) for i in range(seg)]
        for j in range(len(prof) - 1):
            f += [(b + j * seg + i, b + j * seg + (i + 1) % seg, b + (j + 1) * seg + (i + 1) % seg, b + (j + 1) * seg + i) for i in range(seg)]
        f.append(tuple(b + (len(prof) - 1) * seg + i for i in range(seg)))
    return G.from_pydata(ctx, name, v, f, "gold", recalc=False)


def heap(ctx, name, rx, ry, h, n, M=None):
    M = M or T()
    rng = ctx.rng
    prof = [(1.0, 0), (.86, h * .32), (.60, h * .70), (.30, h * .93), (.0004, h)]
    G.lathe(ctx, name + "_m", prof, "gold", 20, M, (rx, ry, 1))
    out = []
    for i in range(n):
        q, a = ((i + .5) / n) ** .5, i * 2.39996 + rng.uniform(-.3, .3)
        z = radius_h(prof, q) + .012
        tilt = 26 * q + rng.uniform(-14, 14)
        out.append((M @ T(cos(a) * q * rx, sin(a) * q * ry, z) @ R("Z", a * 57.3) @ R("Y", tilt), rng.uniform(.85, 1.15)))
    coins(ctx, name, out)


def radius_h(prof, q):
    for (r0, z0), (r1, z1) in zip(prof, prof[1:]):
        if r1 <= q <= r0:
            return z0 + (z1 - z0) * (r0 - q) / max(r0 - r1, 1e-6)
    return 0


def wood_log(ctx, name, L, r, M, seg=16, slot="bark", rings_=True):
    """丸太。M の X 軸に沿う。切り口は明るい木肌と渦の年輪。"""
    k = [1 + ctx.rng.uniform(-.05, .05) for _ in range(seg)]
    rings = [[(x, r * s * k[i] * cos(2 * pi * i / seg), r * s * k[i] * sin(2 * pi * i / seg)) for i in range(seg)]
             for x, s in ((-L / 2, .90), (-L / 2 + .04, 1.0), (-L * .2, .95), (L * .18, 1.0), (L / 2 - .04, .97), (L / 2, .88))]
    v, f = G._bridge(rings, False)
    G.weighted(G.from_pydata(ctx, name, v, f, slot, M))
    for s in (-1, 1) if rings_ else (-1,):
        m = M @ T(s * (L / 2 + .004), 0, 0) @ R("Z", 90 * s)
        A.front(ctx, f"{name}_e{s}", P.circle(r * .78, 18 if rings_ else 9), .012, "wood_l", m, 0, .006, segs=1)
        if not rings_:
            continue
        A.line(ctx, f"{name}_r{s}", A.swirl(r * .56, 2.0, 90, .12, 30), r * .055, "bark", m @ T(0, -.012, 0) @ R("X", 90), .4, seg=4)


# ---- 宝物庫 ----

CHEST = lambda k=1.0, n=32: A.squircle(1.56 * k, .96 * (k if k < 1 else 1 + (k - 1) * 1.6), 7, n)


def chest_base(ctx):
    """風の宝箱の箱。青銅の胴を金の縁がくるみ、正面に大きな渦。"""
    G.loft(ctx, "body", [(CHEST(.90), .08), (CHEST(.95), .20), (CHEST(.99), .50), (CHEST(1.0), .70)], "trim")
    G.loft(ctx, "foot", [(CHEST(.93), .0), (CHEST(1.00), .05), (CHEST(1.00), .15), (CHEST(.95), .20)], "gold")
    # 上の縁は輪にして、中の金貨を見せる
    rim = [(CHEST(1.02), .66), (CHEST(1.09), .69), (CHEST(1.09), .77), (CHEST(1.05), .80), (CHEST(.92), .80), (CHEST(.90), .70)]
    v, f = G._bridge([[(x, y, z) for x, y in o] for o, z in rim], False, cap=False)
    G.weighted(G.from_pydata(ctx, "rim", v, f, "gold"))
    for s in (-1, 1):
        for t in (-1, 1):                          # 四隅の羽根。根元が足になる
            m = T(s * .70, t * .40, 0) @ R("Z", -s * t * 0 + (45 if s * t < 0 else -45) + (0 if t < 0 else 180))
            A.front(ctx, f"wing{s}{t}", A.feather(.60, .27, .0, 7), .05, "gold", m @ T(0, -.055, .06) @ R("X", -3), 0, .022, segs=2)
        f = T(0, -.492, 0) @ R("X", -2.5)
        curl(ctx, f"c{s}", .17, f @ T(s * .36, 0, .45) @ R("X", 90), .060, "gold", -s)
        A.line(ctx, f"t{s}", P.spline([(s * .36, .62), (s * .56, .50), (s * .60, .32), (s * .50, .22)], 6), .055, "gold", f @ R("X", 90), .7, taper=lambda t: 1.1 - .8 * t, seg=6)
        G.tube(ctx, f"grip{s}", [(s * (.80 + .10 * sin(pi * i / 10)), -.20 + .40 * i / 10, .46 - .13 * sin(pi * i / 10)) for i in range(11)], .032, "gold", 8)
    stone(ctx, "lock", [(-.15, .40), (.15, .40), (.17, .74), (-.17, .74)], -.60, -.46, "gold", .05, .03, wob=0)
    heap(ctx, "coin", .68, .39, .20, 46, T(0, 0, .68))


def chest_lid(ctx):
    """宝箱のふた。原点は後ろの蝶番、閉じた姿勢。"""
    C = T(0, -.50, 0)
    def shell(name, r, th, x0, x1, slot, k=.86, bev=.02):
        o = [(r * cos(pi * i / 16), r * k * sin(pi * i / 16)) for i in range(17)]
        q = [((r - th) * cos(pi * i / 16), (r - th) * k * sin(pi * i / 16)) for i in range(17)]
        G.prism(ctx, name, o + q[::-1], x0, x1, slot, (), bev, 2, C @ R("Z", 90))
    shell("dome", .49, .05, -.76, .76, "trim")
    for x in (-.74, 0, .74):
        shell(f"rib{x}", .54, .08, x - (.09 if x else .11), x + (.09 if x else .11), "gold", bev=.035)
    for s in (-1, 1):
        o = [(.45 * cos(pi * i / 14), .45 * .86 * sin(pi * i / 14)) for i in range(15)]
        G.prism(ctx, f"end{s}", o, s * .70, s * .74, "trim", (), .01, 1, C @ R("Z", 90))
        curl(ctx, f"end_c{s}", .15, C @ T(s * .745, 0, .20) @ R("Z", 90 * s) @ R("X", 90), .05, "gold")
        for y in (-1, 1):
            block(ctx, f"side{s}{y}", (.72, .10, .10), (s * .40, -.50 + y * .49, .04), "gold", .03)
        # ふたの面を流れる渦
        for k in (-1, 1):
            pts = [(s * .38 + x, .52 + z) for x, z in A.swirl(.15, 1.3, 90, .16, 22, flip=k)]
            G.tube(ctx, f"top_c{s}{k}", [(x, -.50 - k * .495 * cos(a), .495 * .86 * sin(a)) for x, a in [(p, q / .49) for p, q in pts]], lambda t: .027 * (1.1 - .5 * t), "gold", 6)
    stone(ctx, "hasp", [(-.15, -.14), (.15, -.14), (.17, .20), (0, .30), (-.17, .20)], -1.10, -1.00, "gold", .06, .03, wob=0)
    G.brilliant(ctx, "gem", .085, .05, "glow", 8, T(0, -1.10, .05))


def coin_pile(ctx):
    heap(ctx, "pile", .66, .56, .30, 74)
    coins(ctx, "loose", [(T(cos(a) * .74, sin(a) * .63, .014) @ R("X", 5 * sin(a * 3)), 1.0) for a in [i * 2.4 + .4 for i in range(9)]])


def coins_scatter(ctx):
    rng = ctx.rng
    out = [(T(rng.uniform(-.75, .75), rng.uniform(-.55, .55), .014) @ R("X", rng.uniform(-5, 5)), 1.0) for _ in range(14)]
    for x, n in ((-.35, 6), (.20, 4), (.52, 7)):
        out += [(T(x + rng.uniform(-.012, .012), .12 * x + rng.uniform(-.012, .012), .014 + .025 * i), 1.0) for i in range(n)]
    coins(ctx, "coins", out)


def vase_a(ctx):
    """ふっくらした壺。肩に大きな渦が 3 つ。"""
    prof = [(.17, 0), (.22, .04), (.33, .20), (.42, .38), (.435, .50), (.40, .64), (.30, .76), (.21, .83), (.185, .89)]
    G.lathe(ctx, "body", prof + [(.24, .95), (.25, .98), (.21, .985), (.16, .90), (.0004, .86)], "clay", 36)
    band(ctx, "low", prof, .10, .24, .012, "dye", 36)
    band(ctx, "neck", prof, .80, .87, .022, "gold", 36)
    for i in range(3):
        swirl_on(ctx, f"c{i}", .135, .50, prof, .045, "dye", 120 * i, 1, tail=[(0, .135), (.22, .06), (.34, -.10), (.44, -.02)])


def vase_b(ctx):
    """首の長い水差し。取っ手は羽根の弧。"""
    prof = [(.16, 0), (.18, .04), (.15, .10), (.22, .24), (.32, .44), (.345, .58), (.31, .74), (.21, .88), (.135, .98), (.125, 1.10)]
    G.lathe(ctx, "body", prof + [(.19, 1.20), (.195, 1.24), (.15, 1.235), (.10, 1.12), (.0004, 1.08)], "dye", 32)
    band(ctx, "belt", prof, .30, .40, .014, "clay", 32)
    band(ctx, "neck", prof, .98, 1.05, .022, "gold", 32)
    for i in range(4):
        swirl_on(ctx, f"c{i}", .095, .60, prof, .034, "clay", 90 * i + 45, 1, tail=[(0, .095), (.16, .03), (.24, -.08)])
    for s in (-1, 1):
        G.tube(ctx, f"ear{s}", P.spline([(s * .12, 0, 1.12), (s * .29, 0, 1.13), (s * .35, 0, .96), (s * .27, 0, .78)], 6), lambda t: .036 - .012 * abs(2 * t - 1), "gold", 8)


def goblet(ctx):
    G.lathe(ctx, "cup", [(.135, 0), (.14, .015), (.06, .045), (.03, .09), (.03, .15), (.052, .175), (.035, .20), (.10, .25), (.135, .32), (.14, .395), (.125, .40), (.115, .33), (.0004, .27)], "gold", 24)
    for i in range(4):
        G.brilliant(ctx, f"gem{i}", .026, .014, "glow", 6, R("Z", 90 * i + 45) @ T(0, -.136, .335))
    petals(ctx, "leaf", 5, .12, .075, .20, .035, 34, "trim", .014)


# ---- 野営地 ----

def tent(ctx):
    """帆布の天幕。間口は手前。棟木が羽根のように反り、裾に青い帯と渦。"""
    def side(s, off=0.0):
        def fn(u, v):
            y = -1.36 + 2.62 * u
            top = 1.98 + .16 * (2 * u - 1) ** 2
            z = top * (1 - v) + .20 * sin(pi * v) * -1 + .02
            x = .04 + 1.30 * v + .20 * v * v + .05 * sin(u * 13 + 1) * v * (1 - v * .4)
            return (s * (x + off), y * (1 + .12 * v) - (.24 * (1 - v) if u < .5 else -.14 * (1 - v)) * abs(2 * u - 1), max(z + off * .6, .02))
        return fn
    for s in (-1, 1):
        f = side(s)
        sheet(ctx, f"cloth{s}", f, 18, 16, "canvas", .045)
        g = side(s, .034)
        sheet(ctx, f"hem{s}", lambda u, v: g(u, .80 + .13 * v), 18, 2, "dye", .025)
        sheet(ctx, f"edge{s}", lambda u, v: g(.005 + .065 * v, u), 16, 1, "dye", .03)
        m = [(.52 + x, .46 + z) for x, z in A.swirl(.17, 1.4, 90, .14, 28)]
        g2 = side(s, .044)
        G.tube(ctx, f"mark{s}", [g2(u, v) for u, v in m], lambda t: .034 * (1.1 - .5 * t), "dye", 6)
    sheet(ctx, "back", lambda u, v: ((u - .5) * 2 * 1.42 * v, 1.24 + .16 * v, 2.02 * (1 - v) + .02), 8, 8, "canvas", .03)
    G.tube(ctx, "ridge", P.spline([(0, -1.62, 2.30), (0, -1.15, 2.09), (0, 0, 1.98), (0, 1.1, 2.08), (0, 1.42, 2.20)], 5), .050, "wood", 8)
    for s in (-1, 1):
        G.tube(ctx, f"pole{s}", [(s * .82, -1.44, 0), (-s * .10, -1.44, 2.34)], .046, "wood", 8)
        curl_roll = P.spline([(s * .16, -1.50, 1.70), (s * .58, -1.54, 1.10), (s * .96, -1.56, .55), (s * 1.34, -1.56, .08)], 5)
        G.tube(ctx, f"flap{s}", curl_roll, lambda t: .05 + .085 * sin(pi * min(1, t * .8 + .14)), "canvas", 10)
        band_p = curl_roll[6]
        G.tube(ctx, f"tie{s}", [(band_p[0] + .135 * cos(2 * pi * i / 14) * .9, band_p[1] + .135 * sin(2 * pi * i / 14), band_p[2] + .06 * cos(2 * pi * i / 14) * s) for i in range(14)], .026, "dye", 6, True)
        for y in (-1.05, 1.0):
            G.tube(ctx, f"rope{s}{y}", [(s * 1.05, y, .72), (s * 1.94, y * 1.25, .10)], .014, "canvas", 5)
            G.tube(ctx, f"peg{s}{y}", [(s * 1.92, y * 1.25, .20), (s * 2.02, y * 1.27, -.04)], .036, "wood", 6)
    A.front(ctx, "finial", A.feather(.42, .20, .3, 6), .05, "gold", T(0, -1.60, 2.10) @ R("X", 24), 0, .015, segs=2)
    block(ctx, "mat", (1.7, 2.2, .07), (0, -.05, .04), "madder", .03)
    block(ctx, "mat_b", (1.4, 1.9, .02), (0, -.05, .08), "dye", .008)
    G.tube(ctx, "pillow", [(-.45, .70, .20), (-.40, .70, .20), (.40, .70, .20), (.45, .70, .20)], lambda t: .10 if t in (0, 1) else .15, "canvas", 10)


def campfire(ctx):
    for i in range(9):
        a = 2 * pi * i / 9 + ctx.rng.uniform(-.06, .06)
        r = ctx.rng.uniform(.185, .235)
        boulder(ctx, f"st{i}", r, T(cos(a) * .74, sin(a) * .74, r * .34) @ R("Z", a * 57.3), "dry", .8, 7)
    G.lathe(ctx, "ash", [(.62, .0), (.50, .05), (.25, .09), (.0004, .10)], "soot", 18)
    for i in range(6):
        a = 60 * i + 14
        m = R("Z", a) @ T(.30, 0, .30) @ R("Y", 48)
        wood_log(ctx, f"log{i}", .78, .072, m, 9, "wood", False)
    for i in range(9):
        a, q = i * 2.4, .06 + .30 * (i / 9)
        G.dome(ctx, f"em{i}", .062, .05, "ember", 7, 2, T(cos(a) * q, sin(a) * q, .10))


def pot_tripod(ctx):
    for i in range(3):
        a = radians(120 * i + 30)
        G.tube(ctx, f"leg{i}", P.spline([(cos(a) * .76, sin(a) * .70, 0), (cos(a) * .34, sin(a) * .32, 1.02), (-cos(a) * .10, -sin(a) * .10, 1.92)], 5), lambda t: .050 - .014 * t, "wood", 8)
    A.ring(ctx, "tie", .092, .06, "madder", T(0, 0, 1.70), 0, .9, 16)
    A.ring(ctx, "tie2", .082, .05, "madder", T(0, 0, 1.76), 0, .9, 16)
    G.tube(ctx, "hook", P.spline([(0, 0, 1.70), (0, 0, 1.42), (.05, 0, 1.33), (0, 0, 1.27), (-.05, 0, 1.33)], 5), .015, "iron", 6)
    prof = [(.0004, .58), (.16, .60), (.29, .70), (.345, .85), (.315, .99), (.30, 1.02)]
    G.lathe(ctx, "pot", prof + [(.355, 1.05), (.355, 1.08), (.30, 1.085), (.27, 1.00), (.0004, .995)], "iron", 28)
    G.lathe(ctx, "stew", [(.272, 1.03), (.15, 1.045), (.0004, 1.05)], "broth", 18)
    for i, (x, y) in enumerate(((-.10, -.06), (.08, .05), (.02, -.14))):
        G.dome(ctx, f"bit{i}", .05, .035, "madder" if i % 2 else "leaf", 8, 2, T(x, y, 1.035))
    for i in range(2):
        swirl_on(ctx, f"c{i}", .095, .85, prof, .030, "gold", 180 * i + 20, tail=[(0, .095), (.18, .02), (.30, -.06)])
    G.tube(ctx, "bail", [(.335 * cos(pi * i / 12), 0, 1.05 + .24 * sin(pi * i / 12)) for i in range(13)], .016, "iron", 6)
    G.tube(ctx, "ladle", [(.08, -.06, 1.04), (.34, -.16, 1.40)], .019, "wood_l", 6)


def log_seat(ctx):
    wood_log(ctx, "log", 1.88, .28, T(0, 0, .32), 20)
    G.tube(ctx, "twig", P.spline([(.36, .06, .52), (.44, .12, .66), (.40, .16, .76)], 4), lambda t: .07 * (1 - t) + .035, "bark", 7)
    for i, x in enumerate((-.60, .62)):
        boulder(ctx, f"b{i}", .22, T(x, -.12, .06), "edge", .7, 8)
    moss(ctx, "g", T(-.25, -.30, 0), .28, 7)
    sheet(ctx, "cover", lambda u, v: (-.42 + .62 * u, -.30 * cos(pi * (.08 + .84 * v)), .32 + .30 * sin(pi * (.08 + .84 * v))), 4, 12, "madder", .03)
    for k in (.06, .56):
        sheet(ctx, f"cover{k}", lambda u, v, k=k: (-.42 + k + .05 * u, -.316 * cos(pi * (.08 + .84 * v)), .32 + .316 * sin(pi * (.08 + .84 * v))), 1, 12, "canvas", .012)


def _roll(ctx, name, r, L, M, slot):
    prof = [(r * .80, -L / 2), (r * .97, -L / 2 + .04), (r, -L * .3), (r * .92, -L * .2), (r * 1.02, 0), (r * .92, L * .2), (r, L * .3), (r * .97, L / 2 - .04), (r * .80, L / 2)]
    m = M @ R("Y", 90)
    G.lathe(ctx, name, prof, slot, 20, m)
    for s in (-1, 1):
        A.ring(ctx, f"{name}_b{s}", r * .96, .045, "leather", m, s * L * .2, .9, 20)
        A.line(ctx, f"{name}_s{s}", A.swirl(r * .72, 2.1, 90, .10, 34), r * .13, "canvas", M @ T(s * (L / 2 + .003), 0, 0) @ R("Z", 90 * s) @ R("X", 90), .5, seg=5)


def bedroll(ctx):
    _roll(ctx, "roll", .20, 1.0, T(0, 0, .20), "madder")


def backpack(ctx):
    sq = lambda w, d, k=3.4: A.squircle(w, d, k, 28)
    G.loft(ctx, "bag", [(sq(.52, .38), .0), (sq(.72, .52), .06), (sq(.78, .58), .26), (sq(.72, .54), .52), (sq(.54, .42), .66), (sq(.30, .22), .70)], "leather")
    sheet(ctx, "flap", lambda u, v: ((u - .5) * (.74 - .10 * v * v), .10 - .42 * min(1, v / .5) + .02 * v, .72 - .02 * v - .36 * max(0, v - .42) ** 1.1 - .04 * (2 * u - 1) ** 2), 8, 10, "canvas", .05)
    curl(ctx, "mark", .085, T(0, -.345, .585) @ R("X", 90), .030, "dye")
    for s in (-1, 1):
        block(ctx, f"strap{s}", (.075, .04, .40), (s * .20, -.325, .40), "madder", .015)
        A.ring(ctx, f"buckle{s}", .055, .024, "gold", T(s * .20, -.352, .36) @ R("X", 90), 0, .9, 14)
        G.loft(ctx, f"pocket{s}", [(sq(.18, .30), .06), (sq(.22, .34), .14), (sq(.20, .32), .32), (sq(.10, .20), .38)], "leather", M=T(s * .39, 0, .02))
    _roll(ctx, "roll", .145, .94, T(0, .02, .83), "madder")


def crate(ctx):
    """旅の木箱。厚い板 3 枚ずつと、丸い角木。"""
    block(ctx, "core", (.68, .68, .62), (0, 0, .37), "bark", .01)
    for a, m in A.spokes(4):
        for i in range(3):
            stone(ctx, f"p{a}{i}", P.rect(.66, .205, 0, .165 + .212 * i), -.372, -.32, "wood", .03, .018, m, .004)
        curl(ctx, f"c{a}", .13, m @ T(0, -.374, .37) @ R("X", 90), .040, "dye")
    for s in (-1, 1):
        for t in (-1, 1):
            G.tube(ctx, f"post{s}{t}", [(s * .345, t * .345, 0), (s * .345, t * .345, .74)], .058, "wood_l", 8)
    for i in range(3):
        block(ctx, f"lid{i}", (.262, .80, .055), (-.27 + .27 * i, 0, .735), "wood", .02)
    block(ctx, "bar", (.80, .11, .035), (0, 0, .77), "wood_l", .012)


def barrel(ctx):
    prof = [(.29, 0), (.355, .16), (.395, .36), (.405, .48), (.395, .60), (.355, .80), (.30, .94)]
    n, rings = 48, []
    for r, z in P.spline(prof, 3):
        rings.append([(r * (1 - .045 * (abs(sin(6 * a)) < .14)) * cos(a), r * (1 - .045 * (abs(sin(6 * a)) < .14)) * sin(a), z) for a in [2 * pi * i / n for i in range(n)]])
    v, f = G._bridge(rings, False)
    G.weighted(G.from_pydata(ctx, "body", v, f, "wood"))
    for z in (.16, .80):
        band(ctx, f"hoop{z}", prof, z - .05, z + .05, .020, "trim", 32)
    G.lathe(ctx, "lid", [(.262, .935), (.255, .95), (.0004, .95)], "wood_l", 24)
    curl(ctx, "lid_c", .13, T(0, 0, .95), .035, "bark")
    swirl_on(ctx, "mark", .12, .48, prof, .042, "gold", 0, tail=[(0, .12), (.18, .03), (.26, -.10)])


def lantern(ctx):
    """花のつぼみの灯り。"""
    G.lathe(ctx, "foot", [(.19, 0), (.21, .03), (.17, .07), (.12, .10), (.0004, .10)], "gold", 20)
    G.lathe(ctx, "light", [(.09, .09), (.145, .18), (.155, .28), (.12, .40), (.07, .47), (.0004, .48)], "ember", 16)
    for a, m in A.spokes(4, 45):
        pts = P.spline([(0, -.12, .06), (0, -.195, .20), (0, -.185, .34), (0, -.10, .50)], 5)
        G.tube(ctx, f"rib{a}", pts, lambda t: .026 - .008 * t, "gold", 6, False, .7, m)
    petals(ctx, "leaf", 4, .17, .13, .08, .135, 14, "trim", .022)
    G.lathe(ctx, "cap", [(.0004, .46), (.16, .47), (.175, .50), (.10, .57), (.045, .63), (.0004, .65)], "trim", 20)
    G.tube(ctx, "ring", [(.075 * cos(2 * pi * i / 16), 0, .71 + .075 * sin(2 * pi * i / 16)) for i in range(16)], .014, "gold", 6, True)


# ---- 工房 ----

def furnace(ctx):
    """風を吸って燃える炉。丸い肩の石の胴に、渦の吹き出し口と煙突。火口は手前。"""
    q = lambda w, d, k=5: A.squircle(w, d, k, 36)
    for s in (-1, 1):
        stone(ctx, f"leg{s}", [(s * .66, 0), (s * 1.48, 0), (s * 1.44, 1.10), (s * .70, 1.10)], -.86, .80, "face", .14, .08)
        stone(ctx, f"foot{s}", [(s * .60, 0), (s * 1.55, 0), (s * 1.55, .26), (s * .60, .26)], -.95, .86, "edge", .10, .07)
        edge = [(s * .74 * cos(radians(a)), 1.04 + .74 * sin(radians(a))) for a in range(0, 91, 10)]
        G.prism(ctx, f"sh{s}", edge + [(0, 2.62), (s * 1.0, 2.62), (s * 1.38, 2.30), (s * 1.44, 1.06)], -.80, .78, "face", (), .06, 2)
        curl(ctx, f"c{s}", .24, T(s * .98, -.805, 1.98) @ R("X", 90), .085, "trim", -s)
        A.line(ctx, f"ct{s}", P.spline([(s * .98, 2.22), (s * 1.24, 2.04), (s * 1.28, 1.60), (s * 1.22, 1.14)], 6), .080, "trim", T(0, -.805, 0) @ R("X", 90), .7, taper=lambda t: 1.1 - .7 * t, seg=6)
    n = 7
    for i in range(n):
        a0, a1 = 180 * i / n, 180 * (i + 1) / n
        G.prism(ctx, f"w{i}", A.sector(.60, .92 + (.07 if i % 2 else 0), a0 + .8, a1 - .8, 4), -1.00 if i % 2 else -.95, -.60, "dry", (), .05, 2, T(0, 0, 1.04))
    for s in (-1, 1):
        stone(ctx, f"jamb{s}", [(s * .60, .20), (s * .92, .20), (s * .92, 1.04), (s * .60, 1.04)], -.96, -.60, "dry", .06, .05)
    slab(ctx, "hearth", 1.60, .62, .17, T(0, -.90, 0), "dry", .10, .05)
    block(ctx, "dark", (1.50, .10, 1.80), (0, .10, .90), "soot", .01)
    block(ctx, "bed", (1.30, .90, .14), (0, -.30, .16), "soot", .04)
    for i in range(12):
        a = i * 2.4
        G.dome(ctx, f"em{i}", .10, .085, "ember" if i % 3 else "soot", 7, 2, T(cos(a) * .44 * (i / 12) ** .5, -.45 + sin(a) * .28 * (i / 12) ** .5, .21))
    slab(ctx, "mantle", 3.0, 1.84, .26, T(0, 0, 2.60), "dry", .16, .08)
    G.loft(ctx, "hood", [(q(2.2, 1.5), 2.84), (q(1.9, 1.3), 3.02), (q(1.26, 1.02), 3.34), (q(1.12, .92), 3.60), (q(1.06, .88), 4.30)], "face")
    for z, w in ((3.44, 1.22), (4.22, 1.13)):
        G.loft(ctx, f"belt{z}", [(q(w, w * .82), z - .06), (q(w + .06, w * .82 + .06), z - .02), (q(w + .06, w * .82 + .06), z + .05), (q(w, w * .82), z + .09)], "trim")
    petals(ctx, "crown", 4, .44, .52, 4.26, .40, 14, "edge", .08)
    petals(ctx, "crown2", 4, .40, .36, 4.24, .50, 14, "edge", .08, 45)
    curl(ctx, "vent", .22, T(0, -.50, 3.84) @ R("X", 88), .070, "glow_w")


def anvil(ctx):
    prof = [(.42, 0), (.39, .10), (.365, .34), (.375, .56)]
    G.lathe(ctx, "stump", prof + [(.36, .575), (.0004, .575)], "bark", 18)
    G.lathe(ctx, "cut", [(.33, .572), (.325, .582), (.0004, .582)], "wood_l", 18)
    band(ctx, "hoop", prof, .36, .45, .02, "trim", 24)
    for i in range(4):
        a = i * 1.57 + .5
        G.tube(ctx, f"root{i}", P.spline([(cos(a) * .34, sin(a) * .34, .24), (cos(a) * .46, sin(a) * .42, .05), (cos(a) * .60, sin(a) * .41, -.03)], 4), lambda t: .08 * (1 - t) + .02, "bark", 6)
    q = lambda w, d: A.squircle(w, d, 5, 24)
    G.loft(ctx, "waist", [(q(.58, .38), .58), (q(.60, .40), .64), (q(.34, .24), .74), (q(.36, .26), .80), (q(.62, .34), .86)], "iron")
    o = [(-.43, .90), (-.40, 1.03), (.36, 1.04), (.60, 1.035), (.82, .985), (.62, .90), (.36, .83), (-.34, .83)]
    G.prism(ctx, "top", o, -.17, .17, "iron", (), .035, 2)
    curl(ctx, "c", .075, T(-.05, -.172, .93) @ R("X", 90), .025, "gold")
    block(ctx, "hot", (.34, .10, .045), (-.05, .0, 1.055), "ember", .015, R("Z", 14))


def hammer(ctx):
    G.tube(ctx, "haft", [(0, 0, 0), (0, 0, .3), (0, 0, .7), (0, 0, .97)], lambda t: .036 + .006 * cos(t * 6), "wood", 8)
    G.lathe(ctx, "grip", [(.040, .02), (.050, .05), (.046, .20), (.040, .25)], "madder", 10)
    G.dome(ctx, "pommel", .05, .03, "gold", 10, 2, T(0, 0, 0) @ R("X", 180))
    q = lambda w: A.squircle(w, w, 5, 20)
    G.loft(ctx, "head", [(q(.20), -.235), (q(.24), -.21), (q(.24), -.14), (q(.18), -.09), (q(.18), .09), (q(.24), .14), (q(.24), .21), (q(.20), .235)], "iron", M=T(0, 0, .85) @ R("Y", 90))
    G.loft(ctx, "belt", [(q(.19), -.05), (q(.225), -.035), (q(.225), .035), (q(.19), .05)], "gold", M=T(0, 0, .85) @ R("Y", 90))
    curl(ctx, "c", .05, T(0, -.114, .85) @ R("X", 90), .018, "glow")


def workbench(ctx):
    """整備台。厚い 1 枚板 3 枚の天板を、羽根の脚が支える。"""
    for i in range(3):
        w = 4.2 + (-.05, .04, -.02)[i]
        slab(ctx, f"top{i}", w, .625, .14, T(0, -.635 + .635 * i, .955), "wood", .07, .035)
    for s in (-1, 1):
        for t in (-1, 1):
            G.loft(ctx, f"leg{s}{t}", [(A.squircle(.24, .24, 4, 20), 0), (A.squircle(.30, .30, 4, 20), .10), (A.squircle(.20, .20, 4, 20), .30), (A.squircle(.22, .22, 4, 20), .70), (A.squircle(.34, .34, 4, 20), .96)], "wood_l", M=T(s * 1.80, t * .70, 0))
            band(ctx, f"cuff{s}{t}", [(.12, .04), (.15, .10), (.135, .16)], .05, .15, .02, "trim", 16)
            ctx.objects[-1].matrix_world = T(s * 1.80, t * .70, 0)
        block(ctx, f"tie{s}", (.13, 1.3, .13), (s * 1.80, 0, .36), "wood", .03)
    block(ctx, "shelf", (3.5, 1.2, .08), (0, 0, .38), "wood", .03)
    stone(ctx, "apron", [(-1.72, .74), (1.72, .74), (1.72, .96), (-1.72, .96)], -.80, -.70, "wood_l", .05, .03, wob=0)
    for s in (-1, 1):
        stone(ctx, f"dr{s}", P.rect(1.15, .20, s * .72, .85), -.86, -.78, "wood", .05, .025, wob=0)
        curl(ctx, f"dr_c{s}", .055, T(s * .72, -.865, .85) @ R("X", 90), .025, "gold", s)
    for i, x in enumerate((-1.2, -.7)):
        G.tube(ctx, f"cloth{i}", [(x, -.40, .50), (x, .40, .50)], .10, "madder" if i else "dye", 12)


def tools_set(ctx):
    m = T(-.30, -.10, .035) @ R("Z", 24)
    G.tube(ctx, "wr", [(-.26, 0, 0), (.26, 0, 0)], .032, "iron", 8, False, .7, m)
    for s in (-1, 1):
        pts = [(s * .33 + .075 * cos(radians(a)) * s, .075 * sin(radians(a)), 0) for a in range(40, 321, 28)]
        G.tube(ctx, f"wr_c{s}", pts, .028, "iron", 8, False, .8, m)
    m = T(.12, .24, .05) @ R("Z", -28) @ R("Y", 90)
    G.lathe(ctx, "dr_h", [(.028, -.02), (.048, .02), (.042, .14), (.050, .20), (.024, .24)], "madder", 12, m)
    G.tube(ctx, "dr_s", [(0, 0, 0), (0, 0, -.33)], .014, "iron", 6, M=m)
    for i, (x, y, r) in enumerate(((.44, -.13, .16), (.62, .06, .10))):
        w = T(x, y, .03)
        A.ring(ctx, f"wh{i}", r, .045, "gold" if i else "trim", w, 0, .9, 24)
        for a, k in A.spokes(6):
            A.front(ctx, f"wh{i}{a}", A.feather(r * .92, r * .42, .25, 5), .03, "gold", w @ k @ R("X", -90) @ T(0, .015, .01), 0, .008, segs=1)
    G.lathe(ctx, "bottle", [(.06, 0), (.095, .03), (.10, .09), (.07, .15), (.035, .18), (.035, .22), (.048, .23), (.0004, .23)], "jade", 16, T(.36, .24, 0))
    G.lathe(ctx, "cork", [(.03, .22), (.036, .28), (.0004, .285)], "wood_l", 10, T(.36, .24, 0))


def tool_rack(ctx):
    """壁の工具掛け。背面が y=0。"""
    for i in range(2):
        stone(ctx, f"b{i}", P.rect(2.16, .54, 0, .32 + .56 * i), -.07, 0, "wood", .10, .03, wob=.01)
    for s in (-1, 1):
        A.front(ctx, f"end{s}", A.feather(1.20, .20, .06 * s, 8), .06, "trim", T(s * .96, -.06, 0), 0, .02, segs=2)
    G.tube(ctx, "rail", [(-.94, -.12, 1.02), (.94, -.12, 1.02)], .025, "gold", 8)
    m = T(-.55, -.13, .98) @ R("X", 180) @ R("Y", 5)
    G.tube(ctx, "ham", [(0, 0, 0), (0, 0, .76)], .028, "wood_l", 8, M=m)
    block(ctx, "ham_h", (.34, .13, .16), (-.55 - .06, -.13, .24), "iron", .035)
    for s in (-1, 1):                              # やっとこ
        G.tube(ctx, f"tong{s}", P.spline([(-.08 + s * .09, -.12, 1.0), (-.08 + s * .06, -.12, .60), (-.08 - s * .02, -.12, .42), (-.08 + s * .07, -.12, .28), (-.08, -.12, .14)], 5), .018, "iron", 7)
    w = T(.42, -.10, .62) @ R("X", 90)
    A.ring(ctx, "wh", .24, .06, "trim", w, 0, .9, 28)
    for a, k in A.spokes(6):
        A.front(ctx, f"wh{a}", A.feather(.22, .10, .25, 6), .035, "gold", w @ k @ R("X", -90) @ T(0, .02, .02), 0, .01, segs=1)
    G.tube(ctx, "chis", [(.84, -.11, 1.0), (.84, -.11, .56)], .030, "madder", 8)
    G.tube(ctx, "chis_s", [(.84, -.11, .58), (.84, -.11, .18)], lambda t: .020 - .008 * t, "iron", 6)
