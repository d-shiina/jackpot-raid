"""モスリム。止まった水車の石に、苔と露の命が宿ったもの。

全高およそ 5 で作り、ゲーム側で縮める。正面は -Y。画風は石の番人と同じ: 離れて浮く丸い石、すき間から漏れる小さな光、顔は丸く光る目だけ。
"""
from math import cos, pi, radians, sin

from .. import geo as G
from .. import poly as P
from ..geo import R, S, T
from . import altar as A
from .ruin import curl
from .ruin_goods import band, radius_at, swirl_on
from .ruin_guard import _egg
from .ruin_wisp import glow_eye

GROUPS = {"mosslim": ("mos_body", "mos_head", "mos_eye_l", "mos_eye_r", "mos_arm_l", "mos_arm_r", "mos_foot_l", "mos_foot_r", "mos_leaf_l", "mos_leaf_r", "mos_flower")}
HEAD = [(.50, 2.26), (.98, 2.34), (1.30, 2.66), (1.36, 3.04), (1.16, 3.46), (.70, 3.76), (.0004, 3.86)]


def mos_body(ctx):
    sc = (1, .92, 1)
    p = _egg(ctx, "belly", [(.50, .30), (1.02, .38), (1.38, .74), (1.48, 1.18), (1.34, 1.64), (.98, 1.98), (.46, 2.08)], "face", sc, None, 56, (-62, 62, 128, -128, 180))
    band(ctx, "belt", p, .50, .70, .06, "trim", 44, sc)
    A.ring(ctx, "belt_g", radius_at(p, .74) + .03, .055, "gold", S(*sc) @ T(0, 0, .75), 0, .9, 44)
    m = T(0, -1.30, 1.28) @ R("X", 88)                      # 腹の水車の印
    G.lathe(ctx, "seal", [(.56, -.16), (.56, .05), (.48, .10), (.44, .05), (.0004, .05)], "trim", 36, m)
    A.ring(ctx, "seal_g", .52, .08, "gold", m, .07, .8, 36)
    curl(ctx, "seal_c", .29, m @ T(0, 0, .055), .085, "glow")
    for s in (-1, 1):
        swirl_on(ctx, f"bs{s}", .22, 1.34, p, .075, "edge", 66 * s, -s, sc)
    G.lathe(ctx, "core", [(.0004, 1.9), (.44, 1.96), (.50, 2.18), (.44, 2.40), (.0004, 2.46)], "glow", 28)


def _over(head, sc, a, z, up=0.0):
    r = radius_at(head, z) + up
    return r * cos(a) * sc[0], r * sin(a) * sc[1], z


def mos_head(ctx):
    sc = (1, .94, 1)
    head = _egg(ctx, "skull", HEAD, "edge", sc, None, 56, (90, -90, 150))
    # 苔。頭の後ろから前へかぶさり、ふちが垂れる。3 枚を重ねて厚みを出す
    for q, (drop, up, k) in enumerate(((0, .07, 1.0), (.26, .13, .8), (.50, .18, .62))):
        n, rings = 72, []
        ph = [ctx.rng.uniform(0, 6.28) for _ in range(3)]
        for j in range(13):
            t = j / 12
            ring = []
            for i in range(n):
                a = 2 * pi * i / n
                face = max(0, cos(a + pi / 2)) ** 1.5
                low = 2.72 + drop + face * (.62 - .4 * drop) + k * (.13 * sin(5 * a + ph[0]) + .09 * sin(9 * a + ph[1]) + .05 * sin(14 * a + ph[2]))
                z = 3.855 - (3.855 - min(low, 3.75)) * t ** 1.4
                lift = up * (1 - max(0, (t - .80) / .20) ** 2) + .02 * sin(11 * a + 6 * t + ph[1]) * sin(pi * t)
                x, y, zz = _over(head, sc, a, z, lift * min(1, t * 3)) if j else (0.0, 0.0, 3.86)
                ring.append((x + (.0005 * cos(a) if not j else 0), y + (.0005 * sin(a) if not j else 0), zz + lift * (1 - t) * .9 - (.03 if j == 12 else 0)))
            rings.append(ring)
        v, f = G._bridge(rings, False, cap=False)
        G.weighted(G.from_pydata(ctx, f"moss{q}", v, f, "leaf"))
    for i in range(16):                                     # 苔のこぶ
        a, z = radians(ctx.rng.uniform(25, 335) - 90), ctx.rng.uniform(3.05, 3.70)
        k = ctx.rng.uniform(.09, .17)
        G.lathe(ctx, f"tuft{i}", [(k, -.07), (k * 1.05, k * .3), (k * .7, k * .8), (.0004, k)], "leaf", 12, T(*_over(head, sc, a, z, .10)) @ R("Z", a * 180 / pi) @ R("Y", 40 * (3.86 - z)))
    for i, (d, z, k) in enumerate(((62, 3.26, .25), (80, 2.98, .17))):   # きのこ
        x, y, zz = _over(head, sc, radians(d - 90), z, .06)
        M = T(x, y, zz) @ R("Z", d) @ R("X", 38)
        G.lathe(ctx, f"stem{i}", [(k * .34, -.05), (k * .28, k * .8), (.0004, k)], "bone", 12, M)
        G.lathe(ctx, f"cap{i}", [(.0004, k * .74), (k * .8, k * .70), (k, k * .84), (k * .86, k * 1.25), (k * .45, k * 1.55), (.0004, k * 1.62)], "madder", 20, M)
    for s in (-1, 1):                                       # まゆのように張り出した石
        A.front(ctx, f"brow{s}", A.feather(.62, .26, s * -.10, 7), .12, "trim", T(s * .20, -1.17, 3.24) @ R("Y", s * 74) @ R("X", -6), 0, .04, segs=2)


def _eye(ctx, s):
    glow_eye(ctx, "eye", R("Z", s * 25) @ T(0, -1.33, 2.94) @ R("X", 90), .33, "glow")


def mos_eye_l(ctx):
    _eye(ctx, 1)


def mos_eye_r(ctx):
    _eye(ctx, -1)


def _arm(ctx, s):
    """体の横に浮く、丸い石のこぶし。"""
    m = T(s * 1.92, -.22, 1.22) @ R("Y", -s * 12)
    p = _egg(ctx, "fist", [(.14, -.52), (.38, -.46), (.54, -.16), (.50, .20), (.32, .46), (.12, .54)], "face", (1, .95, 1), m, 32, (60, -60, 180))
    A.ring(ctx, "cuff", .45, .11, "trim", m @ S(1, .95, 1) @ T(0, 0, .28), 0, .95, 28)
    A.ring(ctx, "cuff_g", .49, .04, "gold", m @ S(1, .95, 1) @ T(0, 0, .19), 0, .9, 28)
    c = [(p_r, z) for p_r, z in p]
    out = []
    for x, z in A.swirl(.20, 1.35, 90, .16, 24, flip=s):
        r = radius_at(c, z - .10)
        a = radians(s * 34 - 90) + x / max(r, .05)
        out.append((m @ T(r * cos(a), r * sin(a) * .95, z - .10)).translation)
    G.tube(ctx, "sw", out, lambda t: .036 * (1.1 - .55 * t), "trim", 6)
    for i in (-1, 0, 1):
        _egg(ctx, f"claw{i + 1}", [(.01, -.26), (.07, -.16), (.115, .0), (.08, .12), (.02, .15)], "trim", (1, 1, 1), m @ T(i * .24, -.26, -.42) @ R("X", -34) @ R("Y", -i * 14), 12)


def mos_arm_l(ctx):
    _arm(ctx, 1)


def mos_arm_r(ctx):
    _arm(ctx, -1)


def _foot(ctx, s):
    m = T(s * .72, -.20, 0) @ R("Z", s * 14)
    _egg(ctx, "sole", [(.34, .0), (.50, .05), (.52, .18), (.38, .34), (.12, .40)], "edge", (.92, 1.18, 1), m, 28, (180,))
    for i in (-1, 0, 1):
        _egg(ctx, f"toe{i + 1}", [(.02, .0), (.12, .03), (.14, .11), (.08, .20), (.01, .22)], "trim", (1, 1.3, 1), m @ T(i * .24, -.54 + .06 * abs(i), 0), 12)


def mos_foot_l(ctx):
    _foot(ctx, 1)


def mos_foot_r(ctx):
    _foot(ctx, -1)


def _leaf(ctx, s, L, w):
    """双葉の 1 枚。軸から横へ弧をえがき、葉の面は正面を向く。"""
    path = [(0, 0, 3.84), (s * .03, 0, 4.10), (s * .16, -.02, 4.38), (s * (.16 + .42 * L), -.06, 4.38 + .52 * L), (s * (.16 + .92 * L), -.12, 4.38 + .60 * L), (s * (.16 + 1.34 * L), -.16, 4.38 + .28 * L)]
    pts = P.spline(path, 6)
    rad = [r for r, _ in P.spline([(.075, 0), (.065, 0), (.09, 0), (w, 0), (w * .82, 0), (.012, 0)], 6)]
    G.tube(ctx, "blade", pts, lambda t: rad[min(int(round(t * (len(rad) - 1))), len(rad) - 1)], "leaf", 16, False, .20)
    G.tube(ctx, "vein", [(x, y - .20 * rad[i] - .004, z) for i, (x, y, z) in enumerate(pts) if i > 9], lambda t: .034 * (1.1 - t), "sprout", 6)


def mos_leaf_l(ctx):
    _leaf(ctx, 1, .92, .36)


def mos_leaf_r(ctx):
    _leaf(ctx, -1, 1.18, .44)


def mos_flower(ctx):
    for q, (d, z, k) in enumerate(((36, 3.50, 1.0), (-52, 3.20, .8))):
        x, y, zz = _over(P.spline(HEAD, 4), (1, .94), radians(d - 90), z, .20)
        m = T(x, y, zz) @ R("Z", d) @ R("X", 52) @ S(k, k, k)
        for i in range(5):
            A.front(ctx, f"p{q}{i}", A.feather(.28, .23, 0, 6), .05, "broth", m @ R("Z", 72 * i) @ R("X", -78) @ T(0, 0, .05), 0, .018, segs=2)
        G.lathe(ctx, f"mid{q}", [(.10, -.02), (.10, .05), (.06, .10), (.0004, .11)], "madder", 14, m)
