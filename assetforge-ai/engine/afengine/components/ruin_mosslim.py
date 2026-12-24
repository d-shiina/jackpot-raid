"""モスリム。石畳の露に命が宿った、しずくの体。水車の軸石をかぶり、上に苔と双葉が生えている。

全高およそ 5 で作り、ゲーム側で縮める。正面は -Y。体（jelly）の頂点の色: R = 高さ（0 下 / 1 上）。
"""
from math import atan, cos, pi, radians, sin

from mathutils import Vector

from .. import geo as G
from .. import poly as P
from ..geo import R, S, T
from . import altar as A
from .ruin_goods import radius_at, swirl_on
from .ruin_wisp import _disc, math_deg

GROUPS = {"mosslim": ("mos_body", "mos_face", "mos_arm_l", "mos_arm_r", "mos_cap", "mos_leaf_l", "mos_leaf_r", "mos_flower")}
BODY = P.spline([(.0, .0), (1.20, .0), (1.70, .10), (1.92, .38), (2.03, .84), (1.94, 1.34), (1.68, 1.84), (1.30, 2.28), (.80, 2.60), (.0, 2.72)], 5)


def _blob(ctx, name, prof, z0, z1, seg=56, wob=0.0, M=None, sc=(1, 1)):
    rings = []
    ph = [ctx.rng.uniform(0, 6.28) for _ in range(3)]
    for r, z in prof:
        ring = []
        for i in range(seg):
            a = 2 * pi * i / seg
            k = 1 + wob * (sin(3 * a + ph[0]) + .8 * sin(5 * a + ph[1]) + .5 * sin(7 * a + ph[2])) * max(0, 1 - z / 1.2)   # すそだけ波打つ
            ring.append((max(r, .002) * k * cos(a) * sc[0], max(r, .002) * k * sin(a) * sc[1], z))
        rings.append(ring)
    v, f = G._bridge(rings, False)
    ob = G.from_pydata(ctx, name, v, f, "jelly", None)
    at = ob.data.color_attributes.new("Shade", "FLOAT_COLOR", "POINT")
    for i, q in enumerate(ob.data.vertices):
        at.data[i].color = (min(1, max(0, (q.co.z - z0) / (z1 - z0))), 0, 0, 1)
    if M is not None:
        ob.data.transform(M)
    return ob


def on_body(x, z, lift=0.0, prof=None):
    prof = prof or BODY
    r = radius_at(prof, z)
    a = x / r
    dz = (radius_at(prof, z + .05) - radius_at(prof, z - .05)) / .1
    return T(r * sin(a), -r * cos(a), z) @ R("Z", math_deg(a)) @ R("X", 90 - math_deg(atan(-dz))) @ T(0, 0, lift)


def mos_body(ctx):
    _blob(ctx, "drop", BODY, 0, 2.7, 64, .022)
    for i, (a, r, z, k) in enumerate(((-34, 1.82, .16, .34), (-52, 1.80, .10, .20), (40, 1.80, .13, .26), (150, 1.80, .18, .36), (205, 1.80, .13, .25))):   # すそに抱えこんだ石畳のかけら
        m = R("Z", a) @ T(0, -r, z) @ R("X", ctx.rng.uniform(-14, 14)) @ R("Z", ctx.rng.uniform(-20, 20))
        o = [(-1, -.7), (.2, -.9), (1, -.4), (.9, .6), (0, .85), (-.95, .5)]
        G.prism(ctx, f"stone{i}", [(x * k, y * k * .8) for x, y in o], -k * .55, k * .55, "face" if i % 2 else "edge", (), .06, 3, m)


def mos_face(ctx):
    for s in (-1, 1):
        m = on_body(s * .66, 1.50)
        _disc(ctx, f"eye{s}", m, .20, .30, "ink", .08)
        _disc(ctx, f"cool{s}", m @ T(0, -.13, .05), .125, .11, "iris", .03, 20)
        _disc(ctx, f"hi{s}", m @ T(-.06, .11, .06), .072, .094, "spark", .03, 18)
        _disc(ctx, f"hj{s}", m @ T(.075, -.06, .065), .03, .036, "spark", .02, 12)
        _disc(ctx, f"blush{s}", on_body(s * 1.12, 1.19), .17, .085, "petal", .025, 20)
    m = on_body(0, 1.36)                                                # ぽかんと開いた口
    for name, k, lift, slot in (("mouth", 1.0, .03, "ink"), ("tongue", .62, .045, "petal")):
        o = [(.20 * k * cos(a), .19 * k * sin(a)) for a in [pi + pi * i / 14 for i in range(15)]]
        if slot == "petal":
            o = [(x, y * .8 - .055) for x, y in o]
        G.prism(ctx, name, o, -lift, .02, slot, (), .012, 2, m @ R("X", -90))
    curl = A.swirl(.29, 1.5, 90, .14, 30)                               # おなかに透ける、ためた力の渦
    G.tube(ctx, "power", [on_body(x, .60 + z, -.005).translation for x, z in curl], lambda t: .046 * (1.1 - .6 * t), "glow", 8)


def _arm(ctx, s):
    """横へちょこんと出た、しずくの手。"""
    prof = P.spline([(.0, -.05), (.26, .0), (.36, .22), (.34, .46), (.20, .70), (.0, .78)], 4)
    _blob(ctx, "nub", prof, -.6, 1.4, 28, 0, T(s * 1.72, -.44, 1.02) @ R("Y", s * 112) @ R("X", 16))


def mos_arm_l(ctx):
    _arm(ctx, 1)


def mos_arm_r(ctx):
    _arm(ctx, -1)


CAP = [(1.50, 2.02), (1.62, 2.10), (1.64, 2.30), (1.50, 2.64), (1.20, 2.98), (.74, 3.22), (.0, 3.32)]


def mos_cap(ctx):
    # 軸石。前に渦の彫り、ふちに緑青の輪
    cap = P.spline(CAP, 4)
    G.lathe(ctx, "cap", [(.0, 2.44), (1.0, 2.30), (1.36, 2.10)] + [(max(r, .0004), z) for r, z in cap], "face", 60, T(0, 0, 0) @ S(1, .96, 1))
    A.ring(ctx, "rim", 1.60, .17, "trim", S(1, .96, 1) @ T(0, 0, 2.14), 0, .95, 60)
    A.ring(ctx, "rim_g", 1.625, .06, "gold", S(1, .96, 1) @ T(0, 0, 2.27), 0, .9, 60)
    swirl_on(ctx, "cs", .235, 2.62, cap, .085, "trim", 0, 1, (1, .96), tail=[(.0, .235), (.40, .14), (.72, -.12)])
    # 苔。上からかぶさり、ふちがしずくの形に垂れる
    n, rings = 72, []
    ph = [ctx.rng.uniform(0, 6.28) for _ in range(3)]
    for j in range(13):
        t = j / 12
        ring = []
        for i in range(n):
            a = 2 * pi * i / n
            front = max(0, cos(a + pi / 2)) ** 3                       # 前の渦は隠さない
            low = 2.60 + .16 * sin(4 * a + ph[0]) + .10 * sin(7 * a + ph[1]) + .06 * sin(11 * a + ph[2]) + .40 * front
            z = 3.36 - (3.36 - low) * t ** 1.25
            r = radius_at(cap, min(z, 3.30)) if j else 0
            up = .11 * (1 - max(0, (t - .82) / .18) ** 2) + .025 * sin(9 * a + 5 * t + ph[1]) * sin(pi * t)
            r = max(r + up * (1.0 if t > .3 else t / .3), .002)
            ring.append((r * cos(a), r * sin(a) * .96, z + up * (1 - t) * .9 - (.05 if j == 12 else 0)))
        rings.append(ring)
    v, f = G._bridge(rings, False, cap=False)
    G.weighted(G.from_pydata(ctx, "moss", v, f, "leaf"))
    for i in range(11):                                                 # 苔のこぶ
        a, k = radians(ctx.rng.uniform(20, 340) - 90), ctx.rng.uniform(.10, .20)
        r = ctx.rng.uniform(.45, 1.30)
        z = 2.0
        for (r0, z0), (r1, z1) in zip(cap, cap[1:]):
            if r1 <= r <= r0:
                z = z0 + (z1 - z0) * (r0 - r) / max(r0 - r1, 1e-6)
        G.lathe(ctx, f"tuft{i}", [(k, -.05), (k * 1.05, k * .3), (k * .7, k * .8), (.0004, k)], "leaf", 14, T(r * cos(a), r * sin(a) * .96, z + .06))


def _leaf(ctx, s, L, w):
    """双葉の 1 枚。軸から横へ弧をえがき、葉の面は正面を向く。"""
    path = [(0, 0, 3.30), (s * .03, 0, 3.62), (s * .16, -.02, 3.95), (s * (.16 + .42 * L), -.06, 3.95 + .52 * L), (s * (.16 + .92 * L), -.12, 3.95 + .60 * L), (s * (.16 + 1.34 * L), -.16, 3.95 + .28 * L)]
    pts = P.spline(path, 6)
    rad = [r for r, _ in P.spline([(.075, 0), (.065, 0), (.09, 0), (w, 0), (w * .82, 0), (.012, 0)], 6)]
    G.tube(ctx, "blade", pts, lambda t: rad[min(int(round(t * (len(rad) - 1))), len(rad) - 1)], "leaf", 16, False, .20)
    G.tube(ctx, "vein", [(x, y - .20 * rad[i] - .004, z) for i, (x, y, z) in enumerate(pts) if i > 9], lambda t: .034 * (1.1 - t), "sprout", 6)


def mos_leaf_l(ctx):
    _leaf(ctx, 1, .92, .36)


def mos_leaf_r(ctx):
    _leaf(ctx, -1, 1.18, .44)


def mos_flower(ctx):
    m = T(.92, -.82, 2.98) @ R("Z", 40) @ R("X", 46)
    for i in range(5):
        A.front(ctx, f"p{i}", A.feather(.30, .24, 0, 6), .05, "bone", m @ R("Z", 72 * i) @ R("X", -78) @ T(0, 0, .05), 0, .018, segs=2)
    G.lathe(ctx, "mid", [(.10, -.02), (.10, .05), (.06, .10), (.0004, .11)], "gold", 14, m)
