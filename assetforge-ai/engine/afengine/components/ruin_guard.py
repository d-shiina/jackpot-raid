"""石の番人（敵の見本）。胴・左右の腕・背中の羽根の輪を、ゲームの Boss3D と同じ 4 つの部品に分ける。

全高 5m で作り、ゲーム側で 1/5 にして使う。原点は、胴 = 足元の中心、腕 = 肩、輪 = 中心（取り決め AF-RUIN-1 と同じ向き）。
形の決まり: 風で浮く丸い石。石どうしは離れていて、すき間から風の光が漏れる。
"""
from math import cos, pi, radians, sin

from mathutils import Vector

from .. import geo as G
from .. import poly as P
from ..geo import R, T
from . import altar as A
from .ruin import curl, soft
from .ruin_goods import band, radius_at, swirl_on

GROUPS = {"guard": ("guard_body", "guard_arm_l", "guard_arm_r", "guard_halo")}


def _egg(ctx, name, prof, slot, sc=(1, 1, 1), M=None, seg=40, seams=(), rough=.022):
    """丸い石。わずかにゆがませ、seams の角度に石の継ぎ目を彫る。使った輪郭を返す（表面に線を沿わせるため）。"""
    p = [(max(r, .0004), z) for r, z in P.spline(prof, 4)]
    f = [ctx.rng.uniform(0, 6.28) for _ in range(4)]
    rings = []
    for j, (r, z) in enumerate(p):
        ring = []
        for i in range(seg):
            a = 2 * pi * i / seg
            k = 1 + rough * (sin(3 * a + f[0] + z * 2.1) + sin(5 * a + f[1] - z * 3.3) * .7)
            for q in seams:                              # 継ぎ目は 1 点だけへこませる
                if abs((a - radians(q - 90) + pi) % (2 * pi) - pi) < pi / seg:
                    k -= .055
            ring.append((r * k * cos(a) * sc[0], r * k * sin(a) * sc[1], z * sc[2]))
        rings.append(ring)
    v, fa = G._bridge(rings, False)
    G.weighted(G.from_pydata(ctx, name, v, fa, slot, M))
    return p


def guard_body(ctx):
    # 胸。大きな 1 つの石
    sc = (1, .80, 1)
    chest = _egg(ctx, "chest", [(.62, 1.98), (.92, 2.10), (1.10, 2.42), (1.24, 2.84), (1.06, 3.16), (.62, 3.32), (.30, 3.36)], "face", sc, None, 60, (-72, 72, 130, -130, 180))
    band(ctx, "belt", chest, 2.03, 2.24, .07, "trim", 40, sc)
    A.ring(ctx, "belt_g", 1.03, .055, "gold", G.S(*sc) @ T(0, 0, 2.27), 0, .9, 40)
    for s in (-1, 1):
        swirl_on(ctx, f"cs{s}", .27, 2.86, chest, .085, "edge", 40 * s, -s, sc, tail=[(.0, .27), (.42, .16), (.60, -.22)])
    # 胸の真ん中の、風の印
    m = T(0, -1.03, 2.72) @ R("X", 88)
    G.lathe(ctx, "seal", [(.40, -.12), (.40, .05), (.34, .09), (.31, .05), (.0004, .05)], "trim", 32, m)
    A.ring(ctx, "seal_g", .37, .07, "gold", m, .06, .8, 32)
    curl(ctx, "seal_c", .20, m @ T(0, 0, .055), .07, "glow")
    # 首のまわりに開く石の羽根
    for i in range(9):
        a = -100 + 25 * i
        A.front(ctx, f"col{i}", A.feather(.62, .40, 0, 6), .09, "edge" if i % 2 else "trim", R("Z", a) @ T(0, -.52, 3.16) @ R("X", 74), 0, .03, segs=2)
    # 頭。浮いた丸い石に、一つ目の面
    hs = (1, .92, 1)
    head = _egg(ctx, "head", [(.28, 3.42), (.50, 3.48), (.62, 3.74), (.68, 4.10), (.54, 4.40), (.24, 4.54), (.0, 4.56)], "face", hs, None, 48, (60, -60, 140, -140))
    m = T(0, -.55, 3.86) @ R("X", 90) @ G.S(.88, .88, 1)
    G.lathe(ctx, "mask", [(.47, -.20), (.47, .04), (.41, .09), (.36, .05), (.0004, .03)], "dark", 36, m)
    A.ring(ctx, "mask_g", .43, .075, "gold", m, .06, .8, 36)
    G.lathe(ctx, "eye", [(.21, .0), (.20, .08), (.14, .14), (.0004, .17)], "glow", 28, m)
    A.ring(ctx, "iris", .27, .035, "glow", m, .05, .8, 28)
    for q in (-1, 1):                                     # まゆの石。内へ下がる
        o = [(.0, -.06), (.50, .13), (.66, .30), (.56, .47), (.26, .50), (.0, .40)]
        G.prism(ctx, f"brow{q}", soft(ctx, [(q * x, z) for x, z in o], .07, .01), -.30, .10, "edge", (), .06, 2, T(q * .015, -.62, 3.96) @ R("X", -10) @ R("Z", q * 16))
        for i, (a, L) in enumerate(((22, .74), (46, .60))):
            k = T(q * .20, -.34 + .12 * i, 4.34 - .10 * i) @ R("Y", q * a) @ R("X", -24)
            A.front(ctx, f"crest{q}{i}", A.feather(L, .24, q * .16, 7), .10, "trim" if i == 0 else "edge", k, 0, .035, segs=2)
    A.front(ctx, "crest", A.feather(.86, .30, 0, 7), .12, "edge", T(0, -.44, 4.36) @ R("X", -16), 0, .04, segs=2)
    A.line(ctx, "crest_l", [(0, .86 * t) for t in (.12, .4, .65, .85)], .045, "gold", T(0, -.56, 4.36) @ R("X", -16) @ R("X", 90), .7, taper=lambda t: 1.1 - .7 * t, seg=6)
    G.lathe(ctx, "gem", [(.10, 0), (.09, .05), (.0004, .09)], "glow", 16, T(0, -.76, 4.30) @ R("X", 80))
    for s in (-1, 1):
        swirl_on(ctx, f"hs{s}", .15, 3.80, head, .055, "trim", 84 * s, s, hs)
    # 腰から下は、だんだん小さくなる石が浮いて連なる
    G.lathe(ctx, "core", [(.0004, .32), (.10, .40), (.16, 1.0), (.26, 1.6), (.34, 2.05), (.22, 3.4), (.20, 3.56), (.0004, 3.6)], "glow", 16)
    for i, (z0, z1, r0, r1) in enumerate(((1.50, 1.88, .60, .82), (1.02, 1.40, .40, .58), (.58, .93, .23, .38))):
        h = z1 - z0
        p = _egg(ctx, f"tail{i}", [(r0 * .7, z0), (r0, z0 + .06), ((r0 + r1) / 2 + .04, z0 + h * .5), (r1, z1 - .08), (r1 * .82, z1)], "face" if i % 2 == 0 else "edge", (1, .86, 1), None, 32)
        if i == 0:
            swirl_on(ctx, "ts", .13, 1.70, p, .05, "trim", 0, 1, (1, .86))
    G.lathe(ctx, "tip", [(.0004, 0), (.07, .10), (.17, .36), (.19, .44), (.12, .50), (.0004, .50)], "trim", 20)
    for i in range(7):                                    # 腰に下がる羽根。前の 1 枚を長くする
        a = (i - 3) * 38
        L = .98 if i == 3 else .74
        k = R("Z", a) @ T(0, -.80 if abs(a) < 60 else -.88, 2.08) @ R("X", 172)
        A.front(ctx, f"skirt{i}", A.feather(L, .44, 0, 7), .08, "trim" if i % 2 else "edge", k, 0, .03, segs=2)
        A.line(ctx, f"skirt_l{i}", [(0, L * t) for t in (.15, .4, .65, .85)], .04, "gold", k @ T(0, .02, 0) @ R("X", 90), .7, taper=lambda t: 1.1 - .7 * t, seg=6)


def _arm(ctx, s):
    """s は外側の向き（-1 で画面左）。"""
    # 肩。風よけの丸い笠
    cap = [(.0, .56), (.30, .52), (.60, .33), (.74, .02), (.74, -.24), (.62, -.32), (.30, -.26)]
    M = T(s * .22, 0, 0) @ R("Y", s * 16)
    p = _egg(ctx, "cap", cap[::-1], "face", (1, .92, 1), M, 48, (-50, 40, 130, 220))
    for i, (a, L) in enumerate(((58, .62), (84, .80), (110, .62))):
        k = M @ T(s * .52, .06 * (i - 1), .02) @ R("Y", s * (a - 40))
        A.front(ctx, f"wing{i}", A.feather(L, .30, s * .14, 7), .10, "trim" if i == 1 else "edge", k, 0, .035, segs=2)
    A.ring(ctx, "cap_t", .765, .12, "trim", M @ G.S(1, .92, 1) @ T(0, 0, -.20), 0, 1.0, 36)
    A.ring(ctx, "cap_g", .755, .05, "gold", M @ G.S(1, .92, 1) @ T(0, 0, -.09), 0, .9, 36)
    for i, d in enumerate((-4, s * 78)):
        pts = [(x, .20 + z) for x, z in A.swirl(.19, 1.35, 90, .16, 24, flip=s)]
        q = [(r, z) for r, z in sorted(p, key=lambda v: v[1])]
        out = []
        for x, z in pts:
            r = radius_at(q, z)
            a = radians(d - 90) + x / max(r, .05)
            out.append(tuple(M @ Vector((r * cos(a), r * sin(a) * .92, z))))
        G.tube(ctx, f"cap_c{i}", out, lambda t: .035 * (1.1 - .55 * t), "edge", 6)
    # 光の芯でつながる、二の腕と前腕
    G.tube(ctx, "core", [(s * .22, 0, -.2), (s * .36, 0, -.6), (s * .40, -.05, -1.1), (s * .36, -.16, -1.9)], .11, "glow", 8)
    _egg(ctx, "upper", [(.12, -.17), (.27, -.12), (.32, .02), (.25, .16), (.10, .20)], "edge", (1, 1, 1), T(s * .36, 0, -.56), 24)
    F = T(s * .41, -.06, -.92) @ R("X", -10) @ R("Y", -s * 3)
    fore = [(.36, -1.02), (.56, -.95), (.63, -.66), (.54, -.32), (.38, -.06), (.18, .02)]
    _egg(ctx, "fore", fore, "face", (1, .92, 1), F, 44, (-58, 58, 150, -150))
    A.ring(ctx, "wrist", .59, .15, "trim", F @ G.S(1, .92, 1) @ T(0, 0, -.87), 0, 1.0, 32)
    A.ring(ctx, "wrist_g", .625, .05, "gold", F @ G.S(1, .92, 1) @ T(0, 0, -.77), 0, .9, 32)
    A.front(ctx, "guard", A.feather(.92, .50, 0, 7), .11, "trim", F @ T(s * .08, -.50, -.74) @ R("X", 10), 0, .035, segs=2)
    A.line(ctx, "guard_l", [(0, .92 * t) for t in (.12, .4, .65, .85)], .045, "gold", F @ T(s * .08, -.62, -.74) @ R("X", 10) @ R("X", 90), .7, taper=lambda t: 1.1 - .7 * t, seg=6)
    # 手。指は -Y へ曲がる形で作り、手首で捻って手のひらを体側へ向ける。親指は前に来る
    H = F @ T(0, -.02, -1.12) @ R("Z", -s * 78) @ G.S(1.14, 1.14, 1.10)
    _egg(ctx, "palm", [(.22, -.24), (.38, -.18), (.45, .0), (.36, .14), (.16, .18)], "edge", (1, .92, 1), H, 24)
    def finger(name, M, r, L):
        for j, (x, a) in enumerate(((0, 10), (1, 42))):
            K = M @ (T(0, 0, 0) if j == 0 else R("X", -14) @ T(0, 0, -L * .92)) @ R("X", -a)
            k = r * (1 - .10 * j)
            _egg(ctx, f"{name}{j}", [(k * .45, -L), (k * .9, -L * .86), (k, -L * .5), (k * .84, -L * .12), (k * .4, 0)] if j == 0 else [(.012, -L * 1.35), (k * .42, -L * .95), (k * .95, -L * .42), (k * .84, -L * .1), (k * .4, 0)], "face" if j == 0 else "trim", (1, 1, 1), K, 12)
    for i in (-1, 0, 1):
        finger(f"f{i + 1}", H @ T(i * .27, -.02, -.17) @ R("Y", -i * 11), .16, .37 if i == 0 else .33)
    finger("th", H @ T(s * .33, -.10, .0) @ R("Y", -s * 38), .15, .30)


def guard_arm_l(ctx):
    _arm(ctx, -1)


def guard_arm_r(ctx):
    _arm(ctx, 1)


def guard_halo(ctx):
    """頭の後ろで回る、風の羽根の輪。"""
    n = 8
    for i in range(n):
        a = 360 * i / n
        G.prism(ctx, f"seg{i}", A.sector(1.10, 1.32, a + 2.5, a + 360 / n - 2.5, 6), -.09, .09, "edge" if i % 2 else "face", (), .035, 2)
        k = R("Y", a + 180 / n + 90)
        A.front(ctx, f"fe{i}", A.feather(.72, .34, .10, 7), .08, "trim" if i % 2 else "edge", k @ T(0, .04, 1.28), 0, .03, segs=2)
        A.line(ctx, f"fl{i}", [(.10 * t * t, .72 * t) for t in (.12, .4, .65, .85)], .04, "gold", k @ T(0, -.045, 1.28) @ R("X", 90), .7, taper=lambda t: 1.1 - .7 * t, seg=6)
    A.ring(ctx, "in", 1.04, .035, "glow", R("X", 90), 0, 1, 40)
