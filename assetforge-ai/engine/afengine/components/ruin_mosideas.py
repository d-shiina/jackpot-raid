"""モスリムのデザイン案。選ばれるまでの下書きで、ゲームには入れない。正面は -Y、足元が原点。

mosa = 壊れた水車を背負う苔の獣。 mosb = 水車の石を笠にした、葉の外套の小鬼。 mosc = 割れた壺に住む苔の主。
"""
from math import atan2, cos, degrees, pi, radians, sin

from .. import geo as G
from .. import poly as P
from ..geo import R, S, T
from . import altar as A
from .ruin import curl
from .ruin_goods import band, radius_at, swirl_on
from .ruin_guard import _egg
from .ruin_merchant import _plume

GROUPS = {"mosa": ("mosa_all",), "mosb": ("mosb_all",), "mosc": ("mosc_all",)}


def shingle(ctx, name, prof, z, n, L, w, slots, a0=-180, a1=180, sc=(1, 1), flare=8, spine=None, lift=.03, h=.06):
    """輪郭に沿って葉を 1 段ふく。下の段から順に呼ぶ。先は面の傾きに沿って下がり、flare だけ外へ開く。"""
    full = a1 - a0 >= 359
    for i in range(n):
        a = a0 + (a1 - a0) * (i / n if full else i / max(1, n - 1)) + ctx.rng.uniform(-3, 3)
        k = L * ctx.rng.uniform(.88, 1.14)
        r = radius_at(prof, z)
        low = max(prof[0][1], z - k * .8)
        out = degrees(atan2(radius_at(prof, low) - r, max(.05, z - low)))
        e = 1 / ((sin(radians(a)) / sc[0]) ** 2 + (cos(radians(a)) / sc[1]) ** 2) ** .5
        _plume(ctx, f"{name}{i}", k, w, slots[i % len(slots)], R("Z", a) @ T(0, -(r * e + lift + .02 * (i % 2)), z) @ R("X", -(out + flare + ctx.rng.uniform(-4, 4))) @ R("Y", 180 + ctx.rng.uniform(-7, 7)), h, ctx.rng.uniform(-.12, .12), spine if i % 2 == 0 else None)


def slit_eye(ctx, name, M, s, w=.34, h=.20, slot="glow"):
    """つり上がった、葉の形の光る目。s は外側の向き。"""
    o = [(-w * .55, -h * .18), (-w * .15, -h * .50), (w * .30, -h * .34), (w * .62, h * .42), (w * .20, h * .30), (-w * .25, h * .12)]
    o = P.spline([(s * x, z) for x, z in o], 4, True)
    A.front(ctx, name + "_d", P.offset(P.ccw(o), .055), .03, "soot", M, 0, .01, segs=1)
    A.front(ctx, name, o, .05, slot, M, .02, .015, segs=2)


def paw(ctx, name, M, k=1.0, slot="face"):
    _egg(ctx, name, [(.30 * k, .0), (.46 * k, .05 * k), (.48 * k, .20 * k), (.34 * k, .40 * k), (.10 * k, .46 * k)], slot, (1, 1.15, 1), M, 24)
    for i in (-1, 0, 1):
        A.claw(ctx, f"{name}c{i}", [tuple(M @ T(i * .22 * k, -.42 * k + .05 * abs(i), .16 * k) @ v) for v in _vec(((0, 0, 0), (0, -.20 * k, .03 * k), (0, -.36 * k, -.12 * k)))], .11 * k, .012, "trim")


def _vec(ps):
    from mathutils import Vector
    return [Vector(p) for p in ps]


def sprout(ctx, name, M, k=1.0):
    """頭や背の双葉。力をためると大きくなる所。"""
    G.tube(ctx, name + "_st", [(0, 0, -.1), (.03 * k, 0, .25 * k), (-.02 * k, 0, .55 * k)], .06 * k, "sprout", 8, M=M)
    for s, L, a in ((1, 1.05, 48), (-1, .84, 56)):
        _plume(ctx, f"{name}{s}", L * k, .50 * k, "sprout", M @ T(-.02 * k, 0, .50 * k) @ R("Y", s * a) @ R("X", -14), .06, -.22 * s, "gold")


def mosa_all(ctx):
    sc = (1, 1.28)
    B = [(.40, .62), (1.18, .80), (1.46, 1.40), (1.34, 2.05), (.86, 2.55), (.30, 2.78), (.0004, 2.82)]
    p = _egg(ctx, "body", B, "edge", (*sc, 1), None, 48)
    # 背中をおおう葉の毛並み。先は後ろへ流れる
    for j, (z, n, L, w, sl) in enumerate(((1.10, 21, .80, .62, ("trim", "leaf")), (1.45, 21, .84, .62, ("leaf", "trim", "leaf")), (1.80, 20, .84, .62, ("leaf", "leaf", "sprout")), (2.12, 17, .82, .62, ("leaf", "sprout", "trim")), (2.40, 14, .78, .60, ("sprout", "leaf")), (2.62, 11, .72, .56, ("leaf", "sprout")), (2.76, 8, .66, .50, ("sprout",)))):
        shingle(ctx, f"coat{j}", p, z, n, L, w, sl, -180, 180, sc, 9, "gold" if j == 3 else None, .05)
    # 背に食い込んだ、壊れた水車。斜めに立ち、正面からも輪が見える
    W = T(.10, .55, 2.35) @ R("Z", 24) @ R("Y", -14) @ R("X", -10)
    for i, (a, b) in enumerate(((-4, 28), (32, 64), (68, 100), (104, 132), (142, 166))):
        G.prism(ctx, f"rim{i}", A.sector(1.45, 1.86, a, b, 7), -.17, .17, "bone" if i % 2 == 0 else "face", (), .05, 2, W)
        m = W @ R("Y", 90 - (a + b) / 2)
        if i != 3:
            G.box(ctx, f"vane{i}", (.56, .60, .13), (0, 0, 2.02), "trim", .035, 2, m)
            G.box(ctx, f"vane_g{i}", (.60, .64, .06), (0, 0, 1.93), "gold", .02, 1, m)
        if i not in (0, 3):
            G.box(ctx, f"spoke{i}", (.14, .14, 1.3), (0, 0, .90), "trim", .03, 1, m)
    A.ring(ctx, "rim_g", 1.42, .06, "gold", W @ R("X", 90), 0, .8, 48)
    sprout(ctx, "sp", T(-.05, -.95, 2.50) @ R("X", 16), .95)
    # 頭。低くかまえた石の面
    H = T(0, -1.98, 1.42) @ R("X", -13)
    _egg(ctx, "skull", [(.35, -.55), (.68, -.35), (.82, .05), (.70, .42), (.30, .62), (.0004, .64)], "edge", (1, .95, 1), H @ T(0, .30, .05), 32)
    # 面は額・ほお・鼻先の 3 段で、厚みを出す
    def plate(name, half, y0, y1, slot, bev):
        o = P.spline(half + [(-x, z) for x, z in half[-2:0:-1]], 4, True)
        G.prism(ctx, name, o, y0, y1, slot, (), bev, 4, H)
    plate("mask", [(0, .62), (.40, .78), (.92, .70), (1.12, .36), (.98, -.05), (.72, -.34), (.40, -.52), (0, -.56)], -.46, -.05, "bone", .16)
    plate("snout", [(0, .10), (.20, .05), (.34, -.25), (.46, -.55), (.38, -.80), (0, -.90)], -.86, -.20, "bone", .17)
    plate("nosep", [(0, -.42), (.24, -.44), (.27, -.58), (.12, -.72), (0, -.74)], -.93, -.60, "trim", .06)
    for s in (-1, 1):
        slit_eye(ctx, f"eye{s}", H @ T(s * .60, -.45, .14) @ R("Z", s * 14), s, .46, .26)
        A.front(ctx, f"brow{s}", [(s * x, z) for x, z in ((.10, .10), (.45, .24), (1.06, .52), (1.22, .92), (.70, .80), (.12, .50))], .30, "trim", H @ T(0, -.30, .04) @ R("Z", s * 10), 0, .08, segs=3)
        A.line(ctx, f"brow_g{s}", [(s * .18, .36), (s * .62, .56), (s * 1.02, .74)], .05, "gold", H @ T(0, -.62, .04) @ R("Z", s * 10) @ R("X", 90), .7, seg=6)
        horn = []
        for i in range(25):                              # 巻き角
            t = i / 24
            a, q = radians(120 - 420 * t), .52 * (1 - .62 * t)
            horn.append((s * (1.30 + q * cos(a) * 1.0), .10 - .55 * t, .42 + q * sin(a)))
        G.tube(ctx, f"horn{s}", [tuple(H @ v) for v in _vec(horn)], lambda t: .25 * (1 - .82 * t), "clay", 12)
        A.claw(ctx, f"tusk{s}", [tuple(H @ v) for v in _vec(((s * .40, -.60, -.66), (s * .58, -.86, -.62), (s * .62, -.96, -.34)))], .10, .015, "gold")
        for i in range(4):                               # ほおの葉
            _plume(ctx, f"ruff{s}{i}", .86 - .08 * i, .42, ("leaf", "trim", "sprout", "leaf")[i], H @ T(s * (.80 - .14 * i), -.04, -.10 - .16 * i) @ R("Y", s * (108 + 18 * i)) @ R("X", 8), .07, 0, "gold" if i == 1 else None)
    curl(ctx, "mark", .15, H @ T(0, -.50, .50) @ R("X", 90), .055, "glow")
    for s in (-1, 1):
        for q, y in ((0, -1.15), (1, 1.05)):
            _egg(ctx, f"leg{s}{q}", [(.30, .22), (.40, .35), (.46, .75), (.40, 1.05), (.2, 1.2)], "edge", (1, 1.1, 1), T(s * 1.02, y, 0), 24)
            A.ring(ctx, f"cuff{s}{q}", .42, .12, "trim", T(s * 1.02, y, .44) @ S(1, 1.1, 1), 0, .9, 26)
            paw(ctx, f"paw{s}{q}", T(s * 1.04, y - .08, 0) @ R("Z", s * 10), 1.0)


def mosb_all(ctx):
    C = [(1.42, .30), (1.36, .85), (1.16, 1.55), (.90, 2.20), (.66, 2.75), (.50, 3.0)]
    p = _egg(ctx, "in", C, "trim", (1, .92, 1), None, 36)
    for j, (z, n, L, w, sl) in enumerate(((.98, 15, .88, .56, ("trim", "leaf")), (1.45, 14, .86, .54, ("leaf", "leaf", "trim")), (1.92, 12, .82, .52, ("leaf", "sprout", "leaf")), (2.35, 10, .76, .48, ("sprout", "leaf")))):
        shingle(ctx, f"cloak{j}", p, z, int(n * 1.4), L, w * 1.12, sl, -180, 180, (1, .92), 9, "gold" if j == 2 else None)
    for i in range(9):                                   # 枯れ葉の襟
        _plume(ctx, f"col{i}", .62, .40, "dry" if i % 2 else "madder", R("Z", -112 + 28 * i) @ T(0, -.50, 2.70) @ R("X", 112), .06)
    # 笠の下の暗がりと目
    F = T(0, -.16, 3.02)
    _egg(ctx, "hood", [(.40, -.42), (.74, -.22), (.86, .12), (.78, .46), (.4, .66)], "soot", (1, .92, 1), F, 32)
    for s in (-1, 1):
        slit_eye(ctx, f"eye{s}", F @ R("Z", s * 24) @ T(0, -.83, -.02), s, .54, .34)
    # 笠。外れた水車の石。縁が欠けて、前へ傾く
    H = T(.04, .10, 3.66) @ R("Y", -9) @ R("X", -3)
    G.lathe(ctx, "hat", P.spline([(.70, -.08), (1.25, -.10), (1.50, -.04), (1.42, .14), (.95, .42), (.50, .74), (.0004, .84)], 3), "bone", 48, H)
    for i in range(11):
        if i in (3, 8):
            continue
        a, w = 360 * i / 11, 360 / 11 / 2 - 1.8
        k = 1.0 if i != 4 else .90
        G.prism(ctx, f"rim{i}", A.sector(1.36 * k, 1.98 * k, 90 - w, 90 + w, 5), -.13, .13, "edge" if i % 2 else "face", (), .05, 2, H @ R("Z", a) @ T(0, 0, .02) @ R("X", 90 if i != 4 else 104))
    A.ring(ctx, "hat_g", 1.36, .08, "gold", H @ T(0, 0, .165), 0, .8, 44)
    hp = [(1.42, .14), (.95, .42), (.50, .74), (.02, .84)]
    for i in range(6):
        a = 360 * i / 6 + 12
        A.line(ctx, f"sp{i}", [(0, .52), (0, 1.22)], .10, "trim", H @ R("Z", a) @ T(0, 0, .22) @ R("X", 0), .5, seg=6) if False else G.tube(ctx, f"sp{i}", [tuple(H @ R("Z", a) @ v) for v in _vec(((0, -1.28, .24), (0, -.92, .46), (0, -.52, .75)))], .07, "trim", 8)
    for j, (z, n, L) in enumerate(((.50, 11, .84), (.70, 9, .72), (.82, 7, .58))):   # 笠の上の苔
        for i in range(n):
            a = 360 * i / n + 20 * j
            _plume(ctx, f"hm{j}{i}", L * ctx.rng.uniform(.8, 1.2), .42, ("leaf", "sprout")[(i + j) % 2], H @ R("Z", a) @ T(0, -.16 + .06 * j, z + .12) @ R("X", 122 - 4 * j), .06)
    sprout(ctx, "sprout", H @ T(0, 0, .86), .95)
    for s in (-1, 1):                                    # 縁から下がる飾り
        m = H @ T(s * 1.52, -.50, -.12)
        G.tube(ctx, f"cord{s}", [(0, 0, .05), (0, 0, -.42)], .022, "gold", 6, M=m)
        _plume(ctx, f"tag{s}", .52, .24, "madder", m @ T(0, 0, -.40) @ R("Y", 180), .05, 0, "gold")
    # 杖。先のつぼみに力がたまる
    K = T(-1.72, -.62, 0) @ R("Y", -5)
    G.tube(ctx, "staff", [tuple(K @ v) for v in _vec(P3((0, 0, .02), (.04, 0, 1.0), (-.05, 0, 2.0), (.02, 0, 3.0), (.10, 0, 3.7), (.42, 0, 4.14), (.80, 0, 3.98), (.84, 0, 3.62)))], lambda t: .115 * (1.15 - .55 * t), "bark", 10)
    m = K @ T(.84, 0, 3.56)
    G.lathe(ctx, "bud", [(.0004, -.72), (.17, -.62), (.31, -.32), (.24, -.04), (.0004, .08)], "glow", 20, m)
    for i in range(5):
        _plume(ctx, f"sep{i}", .42, .26, "trim" if i % 2 else "sprout", m @ R("Z", 72 * i) @ T(0, -.12, .10) @ R("X", -42) @ R("Y", 180), .05)
    A.ring(ctx, "bud_g", .13, .06, "gold", m @ T(0, 0, .07), 0, .9, 18)
    h = K @ T(.04, -.02, 1.70)
    _egg(ctx, "hand", [(.12, -.20), (.24, -.14), (.27, .02), (.18, .18), (.06, .22)], "face", (1, 1, 1), h @ T(.05, .10, 0), 18)
    for i in range(3):
        z = -.12 + .13 * i
        A.claw(ctx, f"fg{i}", [tuple(h @ v) for v in _vec(((.20, .02, z), (.08, -.19, z), (-.13, -.15, z - .02), (-.17, .02, z - .04)))], .075, .02, "trim")
    G.tube(ctx, "sleeve", [(-.80, -.30, 1.98), (-1.20, -.50, 1.78), (-1.60, -.54, 1.68)], lambda t: .24 - .08 * t, "leaf", 12)
    for i in range(3):
        _plume(ctx, f"slv{i}", .66, .36, ("leaf", "trim", "sprout")[i], T(-1.02 - .10 * i, -.62 + .10 * i, 1.94) @ R("Y", 200 + 8 * i) @ R("X", -14), .06)
    for s in (-1, 1):
        paw(ctx, f"foot{s}", T(s * .56, -.86, 0) @ R("Z", s * 14), 1.05)


def P3(*pts):
    """3 次元の点を、なめらかにつなぐ。"""
    xz = P.spline([(x, z) for x, _, z in pts], 5)
    ys = P.spline([(y, z) for _, y, z in pts], 5)
    return [(x, y, z) for (x, z), (y, _) in zip(xz, ys)]


def mosc_all(ctx):
    J = [(.55, .12), (.66, .16), (.70, .26), (1.12, .62), (1.50, 1.22), (1.52, 1.72), (1.22, 2.14), (1.02, 2.30)]
    M = R("Y", 5)
    p = _egg(ctx, "jar", J, "bone", (1, 1, 1), M, 56, (24, 200), .010)
    G.lathe(ctx, "lip", [(1.0, 2.20), (1.18, 2.26), (1.24, 2.38), (1.16, 2.48), (.98, 2.46), (.92, 2.3)], "trim", 48, M)
    A.ring(ctx, "lip_g", 1.225, .06, "gold", M @ T(0, 0, 2.37), 0, .9, 48)
    band(ctx, "belt", p, .52, .70, .05, "trim", 48).data.transform(M)
    A.ring(ctx, "belt_g", radius_at(p, .74) + .03, .05, "gold", M @ T(0, 0, .75), 0, .9, 48)
    A.ring(ctx, "foot_g", .74, .07, "trim", M @ T(0, 0, .22), 0, .9, 40)
    for i, a in enumerate((0, 118, 242)):                # 腹の大きな風の印
        ob = [swirl_on(ctx, f"sw{i}", .44, 1.36, p, .13, "trim", a, 1 if i % 2 == 0 else -1)]
        for o in ob:
            if o:
                o.data.transform(M)
    for s in (-1, 1):                                    # 割れ目から漏れる光
        pts = [(s * .95, .92), (s * .74, 1.16), (s * .86, 1.36), (s * .66, 1.62), (s * .78, 1.88)] if s > 0 else [(-1.02, 1.7), (-.86, 1.5), (-.96, 1.3), (-.80, 1.08)]
        out = []
        for x, z in pts:
            r = radius_at(p, z) + .005
            out.append(tuple(M @ _vec([(x, -(max(0, r * r - x * x)) ** .5, z)])[0]))
        G.tube(ctx, f"crack{s}", out, lambda t: .045 * (1.2 - t), "glow", 6)
    # 壺の口からあふれる苔。葉が縁を越えて垂れる
    q = [(1.26, 1.2), (1.32, 1.9), (1.26, 2.3), (1.10, 2.62), (.92, 2.9)]
    for j, (z, n, L, w, sl) in enumerate(((2.46, 19, .92, .52, ("leaf", "trim", "leaf")), (2.60, 17, .74, .50, ("sprout", "leaf", "leaf")))):
        shingle(ctx, f"moss{j}", q, z, n, L, w, sl, -180, 180, (1, 1), 10, None, .07)
    # 中の主。暗がりに光る目
    F = M @ T(0, -.02, 2.92)
    _egg(ctx, "dark", [(.70, -.50), (.96, -.20), (.98, .16), (.80, .46), (.4, .60)], "soot", (1, 1, 1), F, 36)
    for s in (-1, 1):
        slit_eye(ctx, f"eye{s}", F @ R("Z", s * 25) @ T(0, -.98, .06), s, .54, .34)
    # ずれたふた。頭にかぶっている
    H = M @ T(.06, .10, 3.34) @ R("Y", -13) @ R("X", 8)
    G.lathe(ctx, "lid", P.spline([(.80, -.10), (1.30, -.10), (1.40, .02), (1.26, .18), (.80, .46), (.34, .62), (.0004, .64)], 3), "bone", 48, H)
    A.ring(ctx, "lid_t", 1.33, .13, "trim", H @ T(0, 0, .02), 0, 1, 48)
    A.ring(ctx, "lid_g", 1.12, .06, "gold", H @ T(0, 0, .27), 0, .9, 48)
    for j, (z, n, L) in enumerate(((.36, 12, .92), (.52, 10, .78), (.64, 7, .60))):
        for i in range(n):
            _plume(ctx, f"lm{j}{i}", L * ctx.rng.uniform(.75, 1.25), .46, ("leaf", "sprout")[(i + j) % 2], H @ R("Z", 360 * i / n + 24 * j) @ T(0, -.18 + .06 * j, z + .10) @ R("X", 116 - 4 * j), .06)
    sprout(ctx, "sp", H @ T(0, 0, .66), 1.05)
    # 根の腕。片方は壺の縁をつかみ、もう片方は前へ伸びる
    arm = P3((1.0, -.35, 2.60), (1.45, -.75, 2.66), (1.86, -1.0, 2.25), (1.90, -1.15, 1.62), (1.72, -1.30, 1.20))
    G.tube(ctx, "arm1", arm, lambda t: .24 - .10 * t + .02 * sin(26 * t), "bark", 12)
    arm2 = P3((-1.0, -.30, 2.62), (-1.42, -.62, 2.80), (-1.72, -.92, 2.62), (-1.66, -1.10, 2.28))
    G.tube(ctx, "arm2", arm2, lambda t: .23 - .09 * t + .02 * sin(24 * t), "bark", 12)
    for k, (c, d) in enumerate(((arm[-1], (-.3, -.25, -.55)), (arm2[-1], (.35, -.35, -.35)))):
        m = T(*c)
        _egg(ctx, f"palm{k}", [(.14, -.26), (.29, -.18), (.34, .0), (.26, .20), (.10, .28)], "face", (1, 1, 1), m, 20)
        A.ring(ctx, f"cuff{k}", .27, .10, "trim", m @ T(0, 0, .17), 0, .9, 22)
        for i in (-1, 0, 1):
            A.claw(ctx, f"cl{k}{i}", [tuple(m @ v) for v in _vec(((i * .18, -.16, -.12), (i * .24 + d[0] * .4, -.36, -.20 + d[2] * .4), (i * .20 + d[0] * .8, -.34, -.34 + d[2] * .8)))], .12, .015, "trim")
    for q, (path, w0) in enumerate(((arm, .17), (arm2, .16))):   # 腕に巻きつく葉とつる
        for i, t in enumerate((.22, .45, .68)):
            c, d = _vec([path[int(t * (len(path) - 1))], path[int(t * (len(path) - 1)) + 1]])
            for e in (-1, 1):
                _plume(ctx, f"al{q}{i}{e}", .56 - .06 * i, .32, ("leaf", "sprout", "trim")[(i + (e > 0)) % 3], T(*c) @ T(0, -.14, .06) @ R("Y", (100 if q == 0 else -100) + e * 38 + 20 * i) @ R("X", 16), .05)
            G.dome(ctx, f"kn{q}{i}", .13, .12, "bark", 10, 3, T(c.x, c.y - .12, c.z - .05) @ R("X", 70))
    for s in (-1, 1):                                    # 壺に生えた短い足
        paw(ctx, f"foot{s}", T(s * .62, -.62, 0) @ R("Z", s * 18), .95)
