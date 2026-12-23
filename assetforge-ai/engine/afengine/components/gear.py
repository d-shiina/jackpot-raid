"""キャラが持つ武器。ゲームの取り決め: 握りが原点、刃先が +Z、刃の向きが -Y、全高 1.0 の人物に合わせた大きさ。

輪郭は「刃の向きが +x、上が +z」の平面で描き、左右の面へ同じ形を鏡写しに置く。
"""
from math import cos, pi, radians, sin

from mathutils import Vector

from .. import geo as G
from .. import poly as P
from ..geo import R, T
from . import altar as A

HOLD = R("Z", -90)                                  # 描いた平面の +x を、ゲームの刃の向き（-Y）へ
SIDES = (HOLD, HOLD @ G.S(1, -1, 1))


def smooth(pts, n=6):
    """点をなめらかにつなぐ（閉じた輪郭）。3 つ目の値が 1 の点は角のまま残す。"""
    out, m = [], len(pts)
    for i in range(m):
        p0, p1, p2, p3 = (Vector(pts[(i + k) % m][:2]) for k in (-1, 0, 1, 2))
        if len(pts[i]) > 2:
            p0 = p1 * 2 - p2
        if len(pts[(i + 1) % m]) > 2:
            p3 = p2 * 2 - p1
        for j in range(n):
            t = j / n
            out.append(tuple(.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3)))
    return out


def both(ctx, name, outline, h, slot, base=0.0, bev=.004, segs=3, M=None, holes=()):
    for k, m in enumerate(SIDES):
        A.front(ctx, f"{name}_{k}", outline, h, slot, m @ M if M else m, base, bev, holes, segs)


def grip(ctx, z0, z1, r, turns):
    A.turned(ctx, "grip", [(.0004, z0), (r * .92, z0), (r * 1.08, (z0 + z1) / 2), (r * .92, z1), (.0004, z1)], "dark", None, 20)
    for i in range(turns):                          # 斜めに巻いた布
        z = z0 + (z1 - z0) * (i + .5) / turns
        A.ring(ctx, f"wrap{i}", r * 1.02, (z1 - z0) / turns * .98, "wrap", T(0, 0, z) @ R("X", 12), 0, .9, 24)


def sword(ctx):
    """風の遺跡の剣: 羽根の形をした幅広の刃。中を風が通り、鍔は石の羽根。"""
    ctx.node("weapon")
    blade = smooth([(.030, .080, 1), (.050, .150), (.046, .270), (.052, .420), (.060, .540), (.046, .660), (-.012, .775, 1),
                    (-.034, .690), (-.046, .600, 1), (-.026, .585, 1), (-.036, .500), (-.050, .400, 1), (-.030, .385, 1), (-.036, .290), (-.044, .200, 1), (-.026, .186, 1), (-.030, .080, 1)])
    both(ctx, "blade", blade, .0125, "blade", 0, .0105, 4)
    fuller = smooth([(.010, .105, 1), (.018, .220), (.016, .380), (.020, .520), (.004, .660, 1), (-.008, .520), (-.008, .380), (-.010, .220), (-.008, .105, 1)])
    both(ctx, "fuller", fuller, .0022, "trim", .0118, .0014, 2)
    flow = [(.005 + .0065 * sin(i * .52), .120 + .500 * i / 40) for i in range(41)]
    for k, m in enumerate(SIDES):                   # 風の光は、うねりながら先へ細くなる
        G.tube(ctx, f"flow{k}", [(x, -.0142, z) for x, z in flow], lambda t: .0046 * (1.05 - t) ** .6, "glow", 8, False, .6, m)
        A.line(ctx, f"swirl{k}", A.swirl(.017, 1.2, 90, .2, 24, .004, .0), .0055, "glow", m @ T(0, 0, .0) @ T(0, -.021, .060) @ R("X", 90), .8, 0)
    for d in (-1, 1):                               # 鍔: 左右へ開く石の羽根を 3 枚ずつ
        for i, (a, L, w) in enumerate(((104, .098, .036), (80, .112, .036), (56, .090, .030))):
            m = T(d * .012, 0, .056) @ G.S(d, 1, 1) @ R("Y", a) @ T(0, 0, .004)
            both(ctx, f"wing{d}{i}", A.feather(L, w, -.20, 10), .0110 - .002 * i, "edge" if i != 1 else "trim", 0, .005, 3, m)
    both(ctx, "hub", P.circle(.030, 40, 0, .060), .0175, "edge", 0, .006, 4)
    both(ctx, "hub_r", P.circle(.0235, 40, 0, .060), .0030, "trim", .0165, .0012, 2, None, [P.circle(.0185, 40, 0, .060)])
    grip(ctx, -.072, .034, .0125, 7)
    A.turned(ctx, "pommel", [(.0004, -.112), (.013, -.108), (.019, -.094), (.017, -.080), (.012, -.070)], "edge", None, 24)
    A.ring(ctx, "pommel_r", .0182, .006, "trim", T(0, 0, -.093), 0, .9, 32)
    for i, (x, z, a) in enumerate(((-.020, .100, -40), (-.032, .128, -70), (-.024, .150, 30))):    # 根元に芽吹いた葉
        both(ctx, f"leaf{i}", A.feather(.034, .018, .2, 6), .003, "leaf", .011, .001, 1, T(x, 0, z) @ R("Y", a))


def staff(ctx):
    """星詠みの杖: 天球の輪が星の結晶を抱き、根元で羽が開く。"""
    ctx.node("weapon")
    A.turned(ctx, "shaft", [(.0004, -.360), (.0105, -.355), (.0125, -.10), (.0115, .20), (.0135, .420), (.0004, .425)], "enamel", None, 24)
    A.turned(ctx, "foot", [(.0004, -.415), (.007, -.395), (.017, -.362), (.0145, -.345), (.011, -.338)], "trim", None, 8)
    for z, r in ((-.335, .0145), (-.115, .0160), (.075, .0160), (.330, .0155), (.385, .0165)):
        A.ring(ctx, f"ring{z}", r, .010, "trim", T(0, 0, z), 0, .9, 32)
    grip(ctx, -.105, .065, .0118, 10)
    for d in (0, 90, 180, 270):                     # 柄を昇る星
        for i, z in enumerate((-.28, -.20, .13, .21, .28)):
            A.front(ctx, f"dot{d}{i}", A.star(.0085 if i % 2 else .0060, .28, 4, 90, 0, z, 3), .0022, "trim", R("Z", d), .0108, .0004, segs=1)
    A.turned(ctx, "neck", [(.012, .405), (.026, .428), (.030, .442), (.018, .456), (.0004, .460)], "trim", None, 8)
    cz = .612
    c = lambda r, a0, a1, n=48: [(r * cos(radians(a0 + (a1 - a0) * i / n)), cz + r * sin(radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
    both(ctx, "sky", c(.146, -242, 34) + c(.122, -242, 34)[::-1], .0060, "enamel", 0, .001, 1)
    for k, m in enumerate(SIDES):
        for r, w in ((.148, .0125), (.120, .0080)):
            G.tube(ctx, f"arc{k}{r}", [(x, -.004, z) for x, z in c(r, -246, 38)], lambda t, w=w: w / 2 * (.35 + .85 * sin(pi * t) ** .6), "trim", 8, False, 1.0, m)
    for i, a in enumerate((-215, -180, -145, -110, -70, -35, 0)):    # 輪に並ぶ星
        big = i in (1, 5)
        x, z = .134 * cos(radians(a)), cz + .134 * sin(radians(a))
        both(ctx, f"st{i}", A.star(.024 if big else .012, .24, 4, 90, x, z, 4), .0045, "trim" if big else "glow", .0050, .0008, 1)
    A.ring(ctx, "orbit", .094, .0060, "trim", T(0, 0, cz) @ R("Y", 24) @ R("X", 62), 0, .9, 72)
    for a, q in ((40, .0125), (205, .0085)):
        m = T(0, 0, cz) @ R("Y", 24) @ R("X", 62) @ T(.094 * cos(radians(a)), .094 * sin(radians(a)), 0)
        G.lathe(ctx, f"planet{a}", [(.0004, -q), (q * .7, -q * .7), (q, 0), (q * .7, q * .7), (.0004, q)], "edge", 18, m)
    G.lathe(ctx, "crystal", [(.0004, -.074), (.034, -.008), (.036, .010), (.0004, .092)], "gem", 6, T(0, 0, cz))
    both(ctx, "tip", A.star(.034, .22, 4, 90, 0, cz + .172, 4), .0065, "trim", 0, .003, 2)
    for d in (-1, 1):                               # 首もとから、結晶を支えるように開く羽
        for i, (a, L, w) in enumerate(((24, .105, .030), (48, .100, .028), (74, .080, .024))):
            both(ctx, f"wing{d}{i}", A.feather(L, w, .22, 10), .0060, "edge" if i != 1 else "trim", 0, .0025, 2, T(d * .008, 0, .440) @ G.S(d, 1, 1) @ R("Y", a) @ T(0, 0, .008))
