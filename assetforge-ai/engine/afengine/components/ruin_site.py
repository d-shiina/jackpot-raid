"""遺跡の場所: 封印の門・壁・段・店・行商人・マップの足場と目印・草木。取り決めは ruin.py と同じ（AF-RUIN-1）。"""
from math import asin, cos, pi, radians, sin, sqrt

from mathutils import Vector

from .. import geo as G
from .. import poly as P
from ..geo import R, T
from . import altar as A
from . import ruin as U
from . import ruin_goods as K
from .ruin import boulder, clump, curl, leaves, moss, petals, slab, spire, stone
from .ruin_goods import band, block, sheet, swirl_on

GROUPS = {
    "gate": ("seal_gate", "seal_disc", "gear_b", "steps", "dais", "plinth"),
    "walls": ("wall_ruin", "arch_gate", "cliff_wall", "floor_tile"),
    "shop": ("shop_shelf", "shop_awning"),
    "merchant": ("merchant_body", "merchant_head", "merchant_arm"),
    "wares": ("item_stand", "item_potion", "item_board", "item_reel"),
    "map": ("map_room", "map_parapet", "map_bridge", "map_step", "map_post"),
    "marks": ("marker_battle", "marker_elite", "marker_shop", "marker_rest", "marker_treasure", "marker_event"),
    "nature": ("round_tree", "ginkgo_branch", "flowers", "moss_edge", "fallen_leaves", "rock_a", "rock_b", "pebbles", "crystal_purple", "crystal_shard"),
}


# ---- 石積み ----

def courses(ctx, name, x0, x1, zs, y0, y1, w=1.3, slots=("face",), cut=None, bev=.07, r=.13):
    """大きな石を段に積む。cut(下, 上) は、その段で石を置かない区間のリスト。"""
    rng = ctx.rng
    for k, (a, b) in enumerate(zip(zs, zs[1:])):
        spans, x = [], x0
        for c, d in sorted(cut(a, b)) if cut else ():
            if c - x > .12:
                spans.append((x, min(c, x1)))
            x = max(x, d)
        if x1 - x > .12:
            spans.append((x, x1))
        for j, (c, d) in enumerate(spans):
            n = max(1, round((d - c) / w + (.35 if k % 2 else -.1)))
            at = [c] + [c + (d - c) * (i + rng.uniform(-.16, .16)) / n for i in range(1, n)] + [d]
            for i in range(n):
                dy = rng.uniform(-.03, .03)
                stone(ctx, f"{name}{k}_{j}{i}", [(at[i], a), (at[i + 1], a), (at[i + 1], b), (at[i], b)], y0 + dy, y1, slots[(i + k) % len(slots)], r, bev)


def round_cut(cx, cz, r):
    def f(a, b):
        d = 0 if a <= cz <= b else min(abs(a - cz), abs(b - cz))
        return [(cx - sqrt(r * r - d * d), cx + sqrt(r * r - d * d))] if d < r else []
    return f


def glow_vine(ctx, name, M, H, w=.05, flip=1, slot="glow"):
    """柱を昇る光。上に渦、下へ 1 本の流れ。原点が足元。"""
    curl(ctx, name + "_c", H * .085, M @ T(0, 0, H * .88) @ R("X", 90), w, slot, flip)
    pts = P.spline([(0, H * .795), (flip * H * .05, H * .66), (-flip * H * .05, H * .44), (flip * H * .04, H * .22), (0, 0)], 7)
    A.line(ctx, name + "_l", pts, w, slot, M @ R("X", 90), .7, taper=lambda t: 1.05 - .7 * t, seg=6)


# ---- 封印の門 ----

def seal_gate(ctx):
    """封印の門。大きな輪を、左右の太い柱と 2 枚の羽根の石が抱える。穴の中心は高さ 3.6、半径 2.35。"""
    cz = 3.6
    cut = round_cut(0, cz, 2.62)
    courses(ctx, "wall", -3.95, 3.95, [0, .95, 1.95, 2.95, 4.05, 5.10, 6.05, 7.0], -.42, .42, 1.6, ("face", "face", "edge"), cut)
    G.prism(ctx, "back", [(-3.95, .9), (3.95, .9), (3.95, 7.0), (-3.95, 7.0)], -.32, .36, "face", ([(2.6 * cos(2 * pi * i / 40), cz + 2.6 * sin(2 * pi * i / 40)) for i in range(40)],), .02, 1)
    n = 16
    for i in range(n):
        a0, a1 = 360 * i / n, 360 * (i + 1) / n
        big = i % 2 == 0
        G.prism(ctx, f"ring{i}", A.sector(2.32, 2.98 if big else 2.84, a0 + .5, a1 - .5, 5), -.78 if big else -.70, .42, "edge" if big else "face", (), .07, 2, T(0, 0, cz))
        if big:
            curl(ctx, f"ring_c{i}", .13, T(0, 0, cz) @ R("Y", -(a0 + a1) / 2 + 90) @ T(0, -.785, 2.66) @ R("X", 90), .045, "trim", 1 if i % 4 else -1)
    G.tube(ctx, "hoop", [(2.36 * cos(2 * pi * i / 72), -.72, cz + 2.36 * sin(2 * pi * i / 72)) for i in range(72)], .075, "trim", 8, True)
    for s in (-1, 1):
        slab(ctx, f"base{s}", 1.80, 2.0, .55, T(s * 4.70, 0, 0), "edge", .18, .09)
        q = lambda w, d: A.squircle(w, d, 5.5, 32)
        G.loft(ctx, f"post{s}", [(q(1.44, 1.62), .50), (q(1.48, 1.66), 1.2), (q(1.34, 1.52), 4.6), (q(1.30, 1.48), 6.9)], "face", M=T(s * 4.70, 0, 0))
        for z, w in ((.92, 1.50), (6.55, 1.33)):
            G.loft(ctx, f"cuff{s}{z}", [(q(w, w + .17), z - .12), (q(w + .10, w + .27), z - .06), (q(w + .10, w + .27), z + .08), (q(w, w + .17), z + .14)], "trim", M=T(s * 4.70, 0, 0))
        petals(ctx, f"leaf{s}", 4, .78, .92, 6.72, .58, 18, "edge", .12)
        petals(ctx, f"leafc{s}", 4, .82, .60, 6.72, .76, 18, "face", .12, 45)
        for ob in ctx.objects[-8:]:
            ob.matrix_world = T(s * 4.70, 0, 0)
        slab(ctx, f"cap{s}", 1.9, 2.1, .40, T(s * 4.70, 0, 7.38), "edge", .20, .10)
        glow_vine(ctx, f"vine{s}", T(s * 4.70, -.815, 1.35) @ R("X", -.9), 4.9, .10, s)
        for k, (L, w, a, x, z) in enumerate(((2.3, .74, -40, 1.5, 6.55), (1.8, .60, -62, 2.0, 6.35))):   # 輪の上に掛かる羽根の石
            A.front(ctx, f"wing{s}{k}", A.feather(L, w, .16 * s, 9), .16, "edge" if k else "face", T(s * (.55 + .35 * k), -.50 - .10 * k, 6.66 - .28 * k) @ R("Y", s * (62 + 16 * k)), 0, .06, segs=2)
    for i in range(5):
        stone(ctx, f"top{i}", P.rect(1.52, .56 if i % 2 else .68, -3.08 + 1.54 * i, 7.28), -.52, .46, "edge" if i % 2 else "face", .18, .09)


def seal_disc(ctx):
    """封印の円盤。5 枚の羽根が中心を閉じる。中心が原点。"""
    m = R("X", 90)
    G.lathe(ctx, "plate", [(2.12, -.22), (2.14, -.04), (2.04, .02), (1.0, .03), (.0004, .03)], "trim", 56, m)
    A.ring(ctx, "rim", 2.06, .24, "gold", m, .0, .8, 56)
    A.ring(ctx, "mid", 1.42, .09, "gold", m, .035, .8, 48)
    for i in range(5):
        k = R("Y", 72 * i)
        A.front(ctx, f"blade{i}", A.feather(1.36, .86, .34, 9), .12, "edge", k @ T(0, -.02, .40), 0, .045, segs=2)
        A.line(ctx, f"spine{i}", [(.34 * 1.3 * t * t, 1.3 * t) for t in [j / 8 for j in range(1, 9)]], .065, "gold", k @ T(0, -.145, .40) @ R("X", 90), .7, taper=lambda t: 1.1 - .8 * t, seg=6)
        curl(ctx, f"c{i}", .20, k @ R("Y", 36) @ T(0, -.03, 1.74) @ R("X", 90), .06, "glow")
    G.lathe(ctx, "hub", [(.62, .0), (.60, .14), (.48, .22), (.42, .17), (.0004, .15)], "gold", 32, m)


def gear_b(ctx):
    U._wheel(ctx, .222, 5)


def steps(ctx):
    """3 段の階段。奥（+Y）が高い。"""
    for i, (y0, h, w) in enumerate(((-1.04, .34, 3.6), (-.36, .67, 3.46), (.32, 1.0, 3.32))):
        cut = ctx.rng.uniform(-.5, .5)
        for k, (a, b) in enumerate(((-w / 2, cut), (cut, w / 2))):
            slab(ctx, f"s{i}{k}", b - a, 1.04 - y0 if i < 2 else .72, .34, T((a + b) / 2, (y0 + 1.04) / 2, h - .34), "edge" if (i + k) % 2 else "face", .10, .06)
    moss(ctx, "g", T(-1.5, -1.0, 0), .26, 6)


def _drum(ctx, name, r0, r1, z0, z1, n, slots, bev=.06, seg=4, bs=2):
    for i in range(n):
        a0, a1 = 360 * (i + .25) / n, 360 * (i + 1.25) / n
        G.prism(ctx, f"{name}{i}", A.sector(r0, r1, a0 + .5, a1 - .5, seg), -z1, -z0, slots[i % len(slots)], (), bev, bs, R("X", -90))


def dais(ctx):
    """円い 2 段の台。上面の輪に、うすく光る渦。"""
    G.lathe(ctx, "core", [(2.0, 0), (1.62, .40), (1.50, .735), (.0004, .735)], "face", 40)
    _drum(ctx, "low", 1.55, 2.38, 0, .38, 12, ("edge", "face"), .08)
    _drum(ctx, "up", 1.02, 1.72, .36, .74, 9, ("face", "edge"), .07)
    G.lathe(ctx, "mid", [(1.0, .70), (1.0, .742), (.96, .755), (.0004, .755)], "edge", 40)
    for a, m in A.spokes(3, 30):
        A.line(ctx, f"glow{a:.0f}", P.spline([(x, z) for x, z in A.swirl(.90, .55, 90, .42, 16)], 1), .05, "glow", m @ T(0, 0, .755), .5, taper=lambda t: 1.1 - .7 * t, seg=6)
    A.ring(ctx, "ring", 1.76, .06, "trim", T(0, 0, .39), 0, .8, 48)


def plinth(ctx):
    slab(ctx, "a", 1.18, 1.18, .22, T(), "edge", .14, .06)
    q = lambda w: A.squircle(w, w, 5, 28)
    G.loft(ctx, "b", [(q(.98), .20), (q(.90), .36), (q(.94), .56)], "face")
    slab(ctx, "c", 1.14, 1.14, .18, T(0, 0, .54), "edge", .14, .06)
    curl(ctx, "d", .10, T(0, -.468, .38) @ R("X", 90), .035, "trim")


# ---- 壁と床 ----

def wall_ruin(ctx):
    """崩れた壁。左が高く、右へ段々に低い。"""
    tops = {0: 2.0, 1: 2.0, 2: 1.35, 3: .35}
    zs = [0, .78, 1.52, 2.18, 2.76]
    for k, (a, b) in enumerate(zip(zs, zs[1:])):
        courses(ctx, f"r{k}", -2.0, tops[k], [a, b], -.30, .40, 1.25, ("face", "edge", "face"), None, .09, .16)
    boulder(ctx, "b0", .24, T(1.55, -.52, .12))
    boulder(ctx, "b1", .15, T(1.16, -.62, .06), "edge")
    moss(ctx, "g0", T(-1.4, -.46, 0), .34)
    moss(ctx, "g1", T(.70, -.46, 0), .28)


def arch_gate(ctx):
    """独り立ちの門。馬蹄形のアーチと、羽根の開く柱頭。"""
    cz = 3.05
    for s in (-1, 1):
        slab(ctx, f"base{s}", 1.40, 1.70, .46, T(s * 2.36, 0, 0), "edge", .16, .08)
        q = lambda w, d: A.squircle(w, d, 5, 32)
        G.loft(ctx, f"post{s}", [(q(1.06, 1.26), .42), (q(1.10, 1.30), 1.0), (q(.98, 1.16), 2.9)], "face", M=T(s * 2.36, 0, 0))
        G.loft(ctx, f"cuff{s}", [(q(1.11, 1.31), .70), (q(1.20, 1.40), .76), (q(1.20, 1.40), .90), (q(1.11, 1.31), .96)], "trim", M=T(s * 2.36, 0, 0))
        petals(ctx, f"leaf{s}", 4, .54, .66, 2.62, .46, 22, "edge", .10)
        for ob in ctx.objects[-4:]:
            ob.matrix_world = T(s * 2.36, 0, 0)
        slab(ctx, f"cap{s}", 1.36, 1.54, .28, T(s * 2.36, 0, 2.94), "edge", .14, .07)
        glow_vine(ctx, f"v{s}", T(s * 2.36, -.655, 1.04) @ R("X", -1.6), 1.70, .06, s)
    n = 11
    for i in range(n):
        a0, a1 = -4 + 188 * i / n, -4 + 188 * (i + 1) / n
        k = i == n // 2
        G.prism(ctx, f"w{i}", A.sector(1.80, 2.56 + (.10 if i % 2 else 0) + (.12 if k else 0), a0 + .5, a1 - .5, 4), -.66 - (.12 if k else .05 * (i % 2)), .60, "edge" if i % 2 else "face", (), .07, 2, T(0, 0, cz))
    curl(ctx, "key", .22, T(0, -.785, cz + 2.24) @ R("X", 90), .07, "trim")
    for i, (x, w, h) in enumerate(((-1.62, .9, .5), (1.75, .8, .4))):
        boulder(ctx, f"r{i}", .30, T(x * 1.55, -.72, .12), "face" if i else "edge")
        moss(ctx, f"g{i}", T(x * 1.2, -.92, 0), .34)


def cliff_wall(ctx):
    """谷の側壁。二連の馬蹄形アーチの回廊と、下へ続く大きな石。上端が 6、下端が -7。"""
    cz = 2.35
    def cut(a, b):
        out = []
        for c in (-2.5, 2.5):
            if a < cz and b > -.55:
                out.append((c - 1.92, c + 1.92))
            else:
                out += round_cut(c, cz, 2.0)(a, b)
        return out
    courses(ctx, "low", -5.0, 5.0, [-7.0, -5.4, -3.8, -2.2, -.72], -.62, .60, 2.2, ("face", "face", "edge"), None, .12, .24)
    courses(ctx, "up", -5.0, 5.0, [-.60, .80, 2.35, 3.45, 4.50, 5.45], -.60, .30, 1.6, ("face",), cut, .10, .18)
    for c in (-2.5, 2.5):                           # アーチの肩の、石と輪のすき間をうめる
        G.prism(ctx, f"sp{c}", [(c - 2.5, 2.2), (c - 2.5, 5.45), (c + 2.5, 5.45), (c + 2.5, 2.2)] + [(c + 1.95 * cos(radians(a)), cz + 1.95 * sin(radians(a))) for a in range(0, 181, 12)], -.48, .56, "face", (), .02, 1)
    slab(ctx, "sill", 10.0, 1.70, .30, T(0, -.05, -.84), "edge", .10, .07)
    for c in (-2.5, 2.5):
        for i in range(9):
            a0, a1 = -14 + 208 * i / 9, -14 + 208 * (i + 1) / 9
            G.prism(ctx, f"w{c}{i}", A.sector(1.52, 2.10 + (.10 if i % 2 else 0), a0 + .5, a1 - .5, 4), -.78 - (.06 if i % 2 else 0), .55, "edge", (), .07, 2, T(c, 0, cz))
        for s in (-1, 1):
            stone(ctx, f"p{c}{s}", [(c + s * 1.48, -.55), (c + s * 2.12, -.55), (c + s * 2.12, cz - .42), (c + s * 1.48, cz - .42)], -.72, .55, "edge", .10, .07)
        block(ctx, f"in{c}", (3.7, .12, 5.2), (c, .62, 1.7), "dark", 0)
    for i in range(5):
        stone(ctx, f"top{i}", P.rect(1.97, .50, -4.0 + 2.0 * i, 5.70), -.82, .72, "edge" if i % 2 else "face", .16, .09)


def floor_tile(ctx):
    """8m 四方の石畳。模様は材質が計算で描くので、並べても継ぎ目が出ない。上面が 0。"""
    G.box(ctx, "tile", (8, 8, .5), (0, 0, -.25), "floor", 0)


# ---- 店 ----

def shop_shelf(ctx):
    """店の石の棚。棚の面は高さ .65 と 2.55、中央が原点。"""
    courses(ctx, "back", -4.0, 4.0, [0, 1.0, 2.05, 3.10, 4.10, 5.0], .72, 1.30, 1.7, ("face", "face", "edge"), None, .08, .16)
    for z, d, y in ((.65, 1.50, -.05), (2.55, 1.30, .05)):
        for i in range(3):
            slab(ctx, f"b{z}{i}", 2.74, d, .30, T(-2.76 + 2.76 * i, y, z - .30), "edge", .12, .07)
    for i in range(4):
        slab(ctx, f"f{i}", 2.02, 1.16, .38, T(-3.09 + 2.06 * i, .02, 0), "face", .12, .07)
    for x in (-2.75, 0, 2.75):                      # 上の棚を支える、丸い持ち送り
        o = [(.80, 1.60), (.80, 2.27), (-.30, 2.27), (-.34, 2.12), (-.10, 2.02), (.22, 1.86), (.48, 1.62)]
        G.prism(ctx, f"corbel{x}", P.spline(o, 3, True), x - .22, x + .22, "edge", (), .06, 2, R("Z", 90))
    q = lambda w, d: A.squircle(w, d, 5.5, 32)
    for s in (-1, 1):
        M = T(s * 4.45, .10, 0)
        slab(ctx, f"base{s}", 1.24, 1.68, .34, M, "edge", .14, .08)
        G.loft(ctx, f"post{s}", [(q(.98, 1.32), .30), (q(1.0, 1.36), .9), (q(.90, 1.24), 4.8)], "face", M=M)
        for z, w in ((.62, 1.0), (4.56, .905)):
            G.loft(ctx, f"cuff{s}{z}", [(q(w, w + .35), z - .08), (q(w + .08, w + .43), z - .03), (q(w + .08, w + .43), z + .06), (q(w, w + .35), z + .11)], "trim", M=M)
        petals(ctx, f"leaf{s}", 4, .50, .62, 4.66, .44, 18, "edge", .09)
        for ob in ctx.objects[-4:]:
            ob.matrix_world = M
        slab(ctx, f"cap{s}", 1.18, 1.56, .30, M @ T(0, 0, 5.10), "edge", .14, .08)
        glow_vine(ctx, f"v{s}", T(s * 4.45, -.585, .95) @ R("X", -.9), 3.40, .065, s)
    for z, y in ((.36, -.565), (2.40, -.605)):
        for s in (-1, 1):
            curl(ctx, f"e{z}{s}", .075, T(s * .16, y - (.0 if z > 1 else .0), z) @ R("X", 90), .03, "glow", s)
            A.line(ctx, f"el{z}{s}", P.spline([(s * .16, z + .075), (s * .9, z), (s * 2.0, z + .05), (s * 3.4, z)], 6), .035, "glow", T(0, y, 0) @ R("X", 90), .7, taper=lambda t: 1.05 - .8 * t, seg=6)
    for i, (x, w, h) in enumerate(((-3.2, 1.5, .44), (-1.75, 1.3, .32), (.4, 1.6, .40), (3.1, 1.6, .46))):
        stone(ctx, f"c{i}", P.rect(w, h, x, 5.0 + h / 2), .70, 1.32, "edge" if i % 2 else "face", .15, .08)


def shop_awning(ctx):
    """行商人の日よけ。生成りと青の太い縞、裾は羽根の形に切ってある。中央が原点、手前が下がる。"""
    def fn(u, v):
        x = (u - .5) * 5.1
        sag = .24 * sin(pi * u) * sin(pi * min(v, 1))
        return (x, 1.6 - 3.1 * v, .62 - 1.0 * v - sag)
    n = 9
    for i in range(n):
        a, b = i / n, (i + 1) / n
        slot = "dye" if i % 2 == 0 else "canvas"
        sheet(ctx, f"s{i}", lambda u, v, a=a, b=b: fn(a + (b - a) * u, v), 3, 14, slot, .045)
        cx = (fn(a, 1)[0] + fn(b, 1)[0]) / 2
        w = 5.1 / n
        o = [(-w / 2, 0), (w / 2, 0), (w / 2, -.30), (w * .30, -.52), (0, -.64), (-w * .30, -.52), (-w / 2, -.30)]
        z = -.38
        A.front(ctx, f"f{i}", o, .035, slot, T(cx, -1.50, z) @ R("X", -5), 0, .010, segs=1)
        A.line(ctx, f"fe{i}", P.spline(o[2:], 4), .045, "gold", T(cx, -1.535, z) @ R("X", 85), .6, seg=5)
        if i % 2 == 0:
            curl(ctx, f"fc{i}", .095, T(cx, -1.56, z - .28) @ R("X", 85), .032, "gold")
    for y, z in ((-1.50, -.36), (1.60, .60)):
        G.tube(ctx, f"bar{y}", [(-2.68, y, z), (0, y, z - .03), (2.68, y, z)], .065, "wood", 10)
        for s in (-1, 1):
            G.lathe(ctx, f"kn{y}{s}", [(.0004, -.04), (.09, 0), (.095, .05), (.05, .12), (.0004, .16)], "gold", 12, T(s * 2.62, y, z) @ R("Y", 90 * s))
    def drop(name, x, L):
        G.tube(ctx, name, [(x, -1.60, -.42), (x, -1.62, -.42 - L)], .014, "canvas", 5)
    drop("r0", -1.70, .62)
    w = T(-1.70, -1.62, -1.26) @ R("X", 90)
    A.ring(ctx, "wh", .21, .05, "trim", w, 0, .9, 24)
    for a, k in A.spokes(5):
        A.front(ctx, f"wh{a}", A.feather(.19, .11, .3, 6), .03, "gold", w @ k @ R("X", -90) @ T(0, .015, .01), 0, .008, segs=1)
    drop("r1", -.57, .60)
    G.lathe(ctx, "bell", [(.19, 0), (.165, .05), (.12, .17), (.09, .26), (.03, .31), (.0004, .32)], "gold", 20, T(-.57, -1.62, -1.30))
    G.dome(ctx, "clap", .045, .05, "iron", 8, 2, T(-.57, -1.62, -1.29) @ R("X", 180))
    drop("r2", 1.70, .50)
    spire(ctx, "cr", .085, .40, T(1.70, -1.62, -.90) @ R("X", 180), "crystal")


def merchant_body(ctx):
    """行商人の体。羽根を重ねたような丸い外套。"""
    prof = [(1.08, 0), (1.10, .10), (1.06, .40), (.98, .80), (.86, 1.20), (.70, 1.55), (.50, 1.82), (.36, 1.95)]
    sc = (1.0, .90, 1)
    rings, n = [], 60
    for r, z in P.spline(prof, 3):
        k = .045 * max(0, 1 - z / 1.8)
        rings.append([(r * (1 + k * cos(8 * a)) * cos(a), r * (1 + k * cos(8 * a)) * .9 * sin(a), z) for a in [2 * pi * i / n for i in range(n)]])
    v, f = G._bridge(rings, False)
    G.weighted(G.from_pydata(ctx, "robe", v, f, "night"))
    band(ctx, "hem", prof, .03, .19, .055, "dye", 48, sc)
    band(ctx, "hem2", prof, .20, .25, .060, "gold", 48, sc)
    for row, (z, L, w, m, off, slot) in enumerate(((.62, .80, .48, 12, 0, "night"), (1.02, .72, .42, 11, 15, "dye"))):   # 肩から下がる羽根
        for i in range(m):
            a = 360 * i / m + off
            if abs((a + 180) % 360 - 180) < 26:
                continue
            r = K.radius_at(prof, z + L * .45) + .02
            A.front(ctx, f"fe{row}{i}", A.feather(L, w, 0, 7), .05, slot, R("Z", a) @ T(0, -r * .93 - .02, z + L) @ R("X", -14) @ R("Y", 180), 0, .02, segs=2)
            A.line(ctx, f"fl{row}{i}", [(0, .08), (0, L * .88)], .030, "gold", R("Z", a) @ T(0, -r * .93 - .075, z + L) @ R("X", -14) @ R("Y", 180) @ R("X", 90), .6, taper=lambda t: 1.0 - .8 * t, seg=5)
    # 前掛け
    sheet(ctx, "apron", lambda u, x: ((u - .5) * (.56 + .30 * x), -(K.radius_at(prof, 1.55 - 1.42 * x) * .90 + .085) * (1 - .10 * (2 * u - 1) ** 2), 1.55 - 1.42 * x), 8, 16, "canvas", .05)
    curl(ctx, "mark", .15, T(0, -1.075, .50) @ R("X", 86), .05, "dye")
    band(ctx, "belt", prof, .86, 1.00, .10, "leather", 40, sc)
    A.ring(ctx, "buckle", .13, .055, "gold", T(0, -1.05, .93) @ R("X", 90), 0, .9, 18)
    for x, k in ((-.56, 1.0), (.60, .85)):
        m = T(x, -.90, .66) @ R("Z", x * 38) @ G.S(k, k, k)
        q = lambda w, d: A.squircle(w, d, 4, 20)
        G.loft(ctx, f"bag{x}", [(q(.24, .14), -.20), (q(.36, .24), -.13), (q(.36, .24), .06), (q(.30, .18), .14)], "leather", M=m)
        A.front(ctx, f"bagf{x}", [(-.19, .15), (.19, .15), (.17, -.02), (0, -.09), (-.17, -.02)], .04, "madder", m @ T(0, -.11, 0), 0, .012, segs=1)
        G.dome(ctx, f"bagb{x}", .035, .03, "gold", 8, 2, m @ T(0, -.15, -.02) @ R("X", 90))
    for k, (z, r, h) in enumerate(((1.68, .60, .17), (1.86, .52, .16))):                # 襟巻き
        G.tube(ctx, f"scarf{k}", [(r * cos(a), r * .93 * sin(a) - .02, z + .05 * sin(2 * a + k)) for a in [2 * pi * i / 32 for i in range(32)]], h, "madder", 10, True, .85)
    sheet(ctx, "scarf_t", lambda u, x: (-.36 + (u - .5) * .30 + .10 * x, -.70 - .40 * sin(x * 1.7), 1.64 - .74 * x), 4, 10, "madder", .06)
    A.line(ctx, "scarf_l", [(-.27, -.02), (-.13, .02)], .05, "canvas", T(0, -1.10, .97) @ R("X", 90), .6, seg=5)
    # 背の荷
    q = lambda w, d: A.squircle(w, d, 3.6, 28)
    M = T(.15, 1.02, .55)
    G.loft(ctx, "pack", [(q(.95, .55), 0), (q(1.25, .80), .10), (q(1.32, .86), .50), (q(1.15, .74), .95), (q(.70, .44), 1.12)], "leather", M=M)
    K._roll(ctx, "roll", .22, 1.55, M @ T(0, 0, 1.30), "dye")


def merchant_head(ctx):
    """フクロウの仮面と頭巾。原点は首。目は (±.27, -.70, .02) にゲームが置く。"""
    def hood(rad, o):
        def fn(u, v):
            a = radians(46 + 268 * u)
            e = pi * (.04 + .86 * v)
            peak = .26 * max(0, cos(e)) ** 3
            r = rad * sin(e) ** .75
            return (sin(a) * r, -(cos(a) * r - .05) + peak * .8, cos(e) * rad * 1.02 + peak + .05 + o)
        return fn
    h = hood(.86, 0)
    sheet(ctx, "hood", h, 32, 20, "night", .07)
    for k, u in enumerate((.0, 1.0)):
        G.tube(ctx, f"trim{k}", [h(u, i / 20) for i in range(21)], .060, "dye", 8)
        G.tube(ctx, f"trimg{k}", [h(abs(u - .045), .02 + .96 * i / 20) for i in range(21)], .055, "gold", 6, flat=.8)
    G.lathe(ctx, "in", [(.0004, -.62), (.45, -.45), (.62, 0), (.45, .45), (.0004, .62)], "soot", 24, T(0, -.02, .03))
    # 顔の羽根: 白い羽根がハート形に開く
    F = T(0, -.56, .02)
    for s in (-1, 1):
        for i in range(8):
            a = -20 + 200 * i / 7
            L = .40 + .10 * sin(radians(a)) if a < 150 else .34
            d = R("Y", 90 - a) if s > 0 else R("Y", -(90 - a))
            A.front(ctx, f"f{s}{i}", A.feather(L, .22, .10 * s, 6), .045, "bone" if i % 2 else "canvas", F @ T(s * .27, .02 - .012 * (i % 2), 0) @ d @ T(0, 0, .13) @ R("X", 8), 0, .018, segs=2)
        A.ring(ctx, f"eye{s}", .185, .075, "gold", F @ T(s * .27, -.09, 0) @ R("X", 90), 0, .8, 26)
        G.lathe(ctx, f"cup{s}", [(.17, 0), (.15, .02), (.0004, .02)], "soot", 20, F @ T(s * .27, -.06, 0) @ R("X", 90))
        for i in range(3):                          # 羽角
            A.front(ctx, f"ear{s}{i}", A.feather(.62 - .13 * i, .19, .20 * s, 7), .045, ("bone", "dye", "canvas")[i], F @ T(s * (.13 + .10 * i), -.08 + .03 * i, .23 - .03 * i) @ R("Y", s * (36 + 17 * i)), 0, .018, segs=2)
    G.prism(ctx, "beak", [(-.105, .06), (0, .13), (.105, .06), (.07, -.12), (0, -.29), (-.07, -.12)], -.15, .04, "gold", (), .07, 3, F @ T(0, -.08, -.02))
    G.brilliant(ctx, "gem", .075, .05, "glow", 8, F @ T(0, -.12, .28))
    A.ring(ctx, "gem_r", .088, .035, "gold", F @ T(0, -.12, .28) @ R("X", 90), 0, .9, 18)


def merchant_arm(ctx):
    """腕。肩が原点、+Z へ伸びる。"""
    G.lathe(ctx, "sleeve", [(.17, 0), (.205, .18), (.25, .45), (.30, .68), (.29, .72), (.24, .70), (.12, .58)], "night", 20)
    prof = [(.17, 0), (.205, .18), (.25, .45), (.30, .68)]
    band(ctx, "hem", prof, .55, .66, .02, "dye", 20)
    band(ctx, "hem2", prof, .50, .54, .018, "gold", 20)
    # 左手の手袋。手のひらを手前へ向けて振るので、親指は顔の側（-X）。指は 1 つにつなぎ、付け根をなめらかにする
    obs = [G.lathe(ctx, "hand", [(.085, .48), (.082, .78), (.10, .85), (.142, .94), (.150, 1.01), (.125, 1.07), (.0004, 1.10)], "glove", 20, None, (1, .60, 1))]
    tip = lambda r: (lambda t: r * (1 - .16 * t) * sqrt(max(.02, 1 - max(0, (t - .80) / .20) ** 2)))
    for x, lean, L, r in ((.105, .055, .205, .040), (.036, .018, .245, .042), (-.034, -.020, .228, .040), (-.099, -.055, .172, .035)):
        pts = [(-x * .8, 0, .98), (-x, -.004, 1.05), (-x - lean * .55, -.016, 1.05 + L * .55), (-x - lean, -.050, 1.05 + L)]
        obs.append(G.tube(ctx, f"f{x}", P.spline(pts, 5), tip(r), "glove", 12))
    th = [(-.04, -.01, .88), (-.11, -.025, .925), (-.185, -.045, .985), (-.222, -.065, 1.075)]
    obs.append(G.tube(ctx, "th", P.spline(th, 5), tip(.047), "glove", 12))
    hand = G.weld(ctx, obs)
    m = hand.modifiers.new("AF Remesh", "REMESH")
    m.mode, m.voxel_size, m.use_smooth_shade = "VOXEL", .011, True
    m = hand.modifiers.new("AF Smooth", "SMOOTH")
    m.factor, m.iterations = .5, 5
    m = hand.modifiers.new("AF Decimate", "DECIMATE")
    m.ratio = .30
    cuff = [(.10, .74), (.118, .79), (.112, .85), (.09, .87)]
    G.lathe(ctx, "cuff", cuff, "leather", 20, None, (1, .74, 1))


# ---- 商品 ----

def item_stand(ctx):
    G.lathe(ctx, "plate", [(.40, 0), (.42, .02), (.40, .06), (.35, .095), (.0004, .10)], "trim", 32)
    A.ring(ctx, "rim", .385, .045, "gold", T(0, 0, .072), 0, .8, 32)
    for a, m in A.spokes(4, 45):
        G.dome(ctx, f"d{a}", .036, .03, "glow", 8, 2, m @ T(0, -.40, .04) @ R("X", 90))


def item_potion(ctx):
    prof = [(.14, .06), (.30, .10), (.39, .24), (.395, .38), (.32, .54), (.18, .65), (.125, .72), (.12, .80)]
    G.lathe(ctx, "glass", prof + [(.17, .82), (.17, .86), (.10, .865), (.0004, .86)], "jade", 32)
    band(ctx, "neck", prof, .66, .73, .025, "gold", 28)
    G.lathe(ctx, "cork", [(.095, .85), (.115, .96), (.09, 1.0), (.0004, 1.0)], "wood_l", 14)
    petals(ctx, "leaf", 5, .30, .20, .0, .20, 34, "gold", .03)
    G.lathe(ctx, "foot", [(.24, 0), (.25, .03), (.16, .08), (.0004, .09)], "gold", 24)
    swirl_on(ctx, "c", .11, .36, prof, .038, "gold", 0, tail=[(0, .11), (.17, .04), (.26, -.08)])


def item_board(ctx):
    """魔導基板。少し後ろへ傾けて立つ。"""
    m = T(0, 0, .42) @ R("X", -12)
    G.prism(ctx, "slab", P.rrect(.98, .72, .10, 5), -.04, .04, "trim", (), .015, 2, m)
    o = P.rrect(1.0, .74, .11, 5)
    G.tube(ctx, "rim", [(x, -.02, z) for x, z in o], .038, "gold", 8, True, 1, m)
    f = m @ T(0, -.045, 0) @ R("X", 90)
    A.ring(ctx, "eye", .16, .05, "gold", f, .01, .8, 24)
    G.brilliant(ctx, "gem", .115, .06, "glow", 10, m @ T(0, -.05, 0))
    for s in (-1, 1):
        for k in (-1, 1):
            curl(ctx, f"c{s}{k}", .075, m @ T(s * .33, -.045, k * .17) @ R("X", 90), .028, "glow", s * k)
        A.front(ctx, f"foot{s}", A.feather(.34, .16, 0, 6), .07, "gold", T(s * .34, .16, .035) @ R("X", 90) @ T(0, 0, 0), 0, .02, segs=1)


def item_reel(ctx):
    """リールの筒。軸は X、中心の高さ .46（絵柄はゲームが貼る）。"""
    m = T(0, 0, .46) @ R("Y", 90)
    G.lathe(ctx, "drum", [(.36, -.42), (.36, .42)], "bone", 40, m)
    for s in (-1, 1):
        k = m if s > 0 else m @ R("X", 180)
        G.lathe(ctx, f"cap{s}", [(.36, .37), (.41, .385), (.42, .42), (.40, .46), (.34, .48), (.16, .485), (.13, .52), (.0004, .525)], "gold", 40, k)
        A.ring(ctx, f"in{s}", .25, .10, "trim", k, .478, .5, 32)
        curl(ctx, f"c{s}", .075, k @ T(0, 0, .525), .025, "trim")
        G.loft(ctx, f"foot{s}", [(A.squircle(.12, .62, 4, 20), 0), (A.squircle(.13, .60, 4, 20), .05), (A.squircle(.09, .34, 4, 20), .15)], "trim", M=T(s * .43, 0, 0))


# ---- マップの足場 ----

def map_room(ctx):
    """部屋の円い床と、下へ続く塔。上面が 0。"""
    for r0, r1, n in ((.62, 1.26, 7), (1.28, 1.90, 11)):
        _drum(ctx, f"t{r0}", r0, r1, -.30, 0, n, ("face", "edge"), .035, 3, 1)
    G.lathe(ctx, "eye", [(.60, -.2), (.60, -.02), (.57, .0), (.0004, .0)], "edge", 28)
    G.lathe(ctx, "core", [(1.60, -2.9), (1.62, -.2), (.0004, -.2)], "face", 24)
    z = -.30
    for j, h in enumerate((.86, .88, .86)):
        _drum(ctx, f"d{j}", 1.30, 1.78 - .05 * j, z - h, z - .01, 7, ("face", "edge") if j % 2 else ("face",), .05, 4, 1)
        z -= h
    A.ring(ctx, "hoop", 1.79, .09, "trim", T(0, 0, -.38), 0, .9, 28)


def map_parapet(ctx):
    """部屋の縁の低い壁 45 度ぶん。原点は部屋の中心、手前（-Y）側に立つ。"""
    m = R("X", -90)
    for j, (a0, a1, r0, r1, z0, z1, s) in enumerate(((-17, 22.5, 1.55, 1.88, 0, .40, "face"), (-17, 6, 1.57, 1.86, .39, .68, "edge"))):
        G.prism(ctx, f"s{j}", A.sector(r0, r1, a0 - 90, a1 - 90, 5), -z1, -z0, s, (), .05, 2, m)
    k = R("Z", -20.5) @ T(0, -1.72, 0)
    stone(ctx, "post", P.rect(.36, .84, 0, .42), -.18, .18, "edge", .06, .05, k)
    G.lathe(ctx, "bud", [(.13, .82), (.17, .87), (.12, .95), (.0004, 1.0)], "trim", 12, k)


def _link(ctx, name, o, M):
    """通路の光の帯。色はゲームが変える。"""
    G.prism(ctx, name, o, -.012, .0, "link", (), 0, 1, M)


def map_bridge(ctx):
    """橋 1m ぶん。上面が 0、進む向きは Y。"""
    for i, (x, w) in enumerate(((-.29, .60), (.31, .56))):
        slab(ctx, f"s{i}", w, .985, .22, T(x, 0, -.22), "face" if i else "edge", .05, .035)
    for s in (-1, 1):
        slab(ctx, f"r{s}", .20, .99, .42, T(s * .60, 0, -.24), "edge", .04, .045)
    slab(ctx, "u", 1.08, .99, .26, T(0, 0, -.46), "face", .03, .05)
    _link(ctx, "l", P.rect(.10, 1.0), T(0, 0, .002) @ R("X", -90))


def map_step(ctx):
    slab(ctx, "s", 1.22, .55, .32, T(0, 0, -.32), "edge", .06, .035)
    for s in (-1, 1):
        slab(ctx, f"r{s}", .20, .55, .46, T(s * .68, 0, -.26), "face", .04, .045)
    slab(ctx, "u", 1.24, .52, .26, T(0, 0, -.57), "face", .03, .04)
    _link(ctx, "l", P.rect(.10, .5), T(0, 0, .002) @ R("X", -90))


def map_post(ctx):
    """橋の折れ目の広場。上面が 0。"""
    for i in range(2):
        slab(ctx, f"s{i}", .82, 1.68, .24, T(-.42 + .84 * i, 0, -.24), "face" if i else "edge", .08, .045)
    _link(ctx, "l", P.rect(.46, .46), T(0, 0, .002) @ R("X", -90) @ R("Y", 45))
    slab(ctx, "u", 1.5, 1.5, .28, T(0, 0, -.51), "edge", .10, .07)
    q = lambda w: A.squircle(w, w, 5, 20)
    G.loft(ctx, "leg", [(q(.70), -3.88), (q(.92), -.50)], "face")
    A.turned(ctx, "ring", [(.50, -1.0), (.60, -.92), (.60, -.80), (.52, -.72)], "trim", None, 20)
    for sx in (-1, 1):
        for sy in (-1, 1):
            k = T(sx * .73, sy * .73, 0)
            stone(ctx, f"p{sx}{sy}", P.rect(.25, .42, 0, .10), -.125, .125, "edge", .05, .04, k)


# ---- マップの目印 ----

def _round_base(ctx, r=1.0, h=.20):
    _drum(ctx, "base", .0004 + r * .5, r, 0, h, 7, ("edge", "face"), .05)
    G.lathe(ctx, "base_c", [(r * .52, 0), (r * .52, h - .01), (.0004, h - .01)], "face", 24)


def marker_battle(ctx):
    """戦い: 台に交差する 2 本の剣。"""
    _round_base(ctx, .74, .18)
    stone(ctx, "rock", [(-.44, .12), (.44, .12), (.34, .46), (-.30, .50)], -.30, .30, "face", .12, .08)
    for s in (-1, 1):
        m = T(s * .50, -.07 * s, .80) @ R("Y", -33 * s)
        G.prism(ctx, f"bl{s}", [(-.10, 0), (.10, 0), (.135, .55), (.12, 1.10), (0, 1.52), (-.12, 1.10), (-.135, .55)], -.045, .045, "steel", (), .035, 2, m)
        A.line(ctx, f"fl{s}", [(0, .10), (0, 1.05)], .045, "glow", m @ T(0, -.046, 0) @ R("X", 90), .5, taper=lambda t: 1.1 - .7 * t, seg=6)
        for k in (-1, 1):
            A.front(ctx, f"gd{s}{k}", A.feather(.36, .16, .25 * k, 6), .10, "gold", m @ T(0, .05, -.02) @ R("Y", 78 * k), 0, .03, segs=2)
        G.tube(ctx, f"gr{s}", [(0, 0, -.42), (0, 0, -.02)], .052, "madder", 8, M=m)
        G.lathe(ctx, f"pm{s}", [(.0004, -.56), (.08, -.50), (.08, -.44), (.04, -.39), (.0004, -.39)], "gold", 12, m)


def marker_elite(ctx):
    """強敵: 角のある、丸い赤い石の番人。"""
    slab(ctx, "b0", 1.66, 1.36, .22, T(), "edge", .14, .07)
    slab(ctx, "b1", 1.40, 1.10, .18, T(0, 0, .20), "face", .12, .06)
    q = lambda w, d, k=3: A.squircle(w, d, k, 28)
    G.loft(ctx, "body", [(q(.80, .66), .36), (q(1.02, .82), .56), (q(1.10, .84), .92), (q(1.24, .82), 1.24), (q(.86, .62), 1.50), (q(.4, .34), 1.56)], "red")
    for s in (-1, 1):
        boulder(ctx, f"leg{s}", .34, T(s * .40, -.34, .52) @ R("Z", -20 * s), "red", .78, 9)
        boulder(ctx, f"sh{s}", .32, T(s * .70, 0, 1.30), "red", .9, 9)
        G.tube(ctx, f"arm{s}", P.spline([(s * .76, -.04, 1.22), (s * .82, -.18, .90), (s * .56, -.52, .72)], 5), lambda t: .15 + .03 * sin(pi * t), "red", 10)
        boulder(ctx, f"fist{s}", .18, T(s * .46, -.58, .70), "red", .9, 8)
        A.ring(ctx, f"cuff{s}", .185, .07, "gold", T(s * .76, -.34, .84) @ R("Y", 24 * s) @ R("X", 40), 0, .9, 16)
        curl(ctx, f"sh_c{s}", .11, T(s * .72, -.31, 1.32) @ R("X", 90), .04, "gold", s)
        G.tube(ctx, f"horn{s}", P.spline([(s * .20, -.12, 1.94), (s * .50, -.12, 2.04), (s * .64, -.16, 2.32), (s * .48, -.22, 2.54)], 6), lambda t: .115 * (1 - t) ** .8 + .012, "bone", 10)
        A.ring(ctx, f"horn_r{s}", .115, .05, "gold", T(s * .27, -.12, 1.97) @ R("Y", 72 * s), 0, .9, 14)
        A.front(ctx, f"brow{s}", A.feather(.30, .13, .25 * s, 6), .07, "red", T(s * .03, -.40, 1.82) @ R("Y", s * 66), 0, .025, segs=2)
        G.dome(ctx, f"eye{s}", .062, .04, "ember", 10, 2, T(s * .135, -.415, 1.765) @ R("X", 90))
        G.tube(ctx, f"fang{s}", [(s * .10, -.42, 1.55), (s * .115, -.45, 1.67)], lambda t: .034 * (1 - t) + .006, "bone", 6)
    G.loft(ctx, "head", [(q(.34, .34), 1.44), (q(.56, .52), 1.56), (q(.62, .56), 1.78), (q(.52, .48), 1.98), (q(.24, .22), 2.08)], "red", M=T(0, -.14, 0))
    G.loft(ctx, "jaw", [(q(.28, .14), 1.50), (q(.38, .18), 1.55), (q(.36, .16), 1.64)], "red", M=T(0, -.38, 0))
    curl(ctx, "belly", .19, T(0, -.425, .98) @ R("X", 90), .06, "ember")


def marker_shop(ctx):
    """店: 縞の日よけの露店。"""
    for s in (-1, 1):
        G.tube(ctx, f"p{s}", [(s * .98, -.56, 0), (s * 1.0, -.56, 1.40)], .048, "wood", 8)
        G.tube(ctx, f"q{s}", [(s * .98, .50, 0), (s * 1.0, .50, 1.86)], .048, "wood", 8)
    n, W = 5, 2.36
    for i in range(n):
        a, b = i / n - .5, (i + 1) / n - .5
        slot = "dye" if i % 2 == 0 else "canvas"
        sheet(ctx, f"s{i}", lambda u, v, a=a, b=b: ((a + (b - a) * u) * W, .60 - 1.32 * v, 1.90 - .46 * v - .10 * sin(pi * v)), 2, 8, slot, .05)
        w = W / n
        A.front(ctx, f"f{i}", [(-w / 2, 0), (w / 2, 0), (w / 2, -.16), (w * .28, -.29), (0, -.34), (-w * .28, -.29), (-w / 2, -.16)], .04, slot, T((a + b) / 2 * W, -.70, 1.45), 0, .01, segs=1)
    G.tube(ctx, "bar", [(-1.2, -.72, 1.44), (1.2, -.72, 1.44)], .05, "gold", 8)
    stone(ctx, "desk", P.rect(1.94, .56, 0, .30), -.50, .10, "wood", .08, .04)
    curl(ctx, "desk_c", .15, T(0, -.505, .30) @ R("X", 90), .05, "gold")
    slab(ctx, "top", 2.08, .76, .09, T(0, -.20, .58), "wood_l", .06, .03)
    for i, (x, slot) in enumerate(((-.62, "jade"), (-.32, "madder"), (-.04, "dye"))):
        G.lathe(ctx, f"v{i}", [(.07, 0), (.11, .06), (.10, .14), (.045, .20), (.045, .25), (.06, .27), (.0004, .27)], slot, 14, T(x, -.28, .67))
    G.lathe(ctx, "pot", [(.10, 0), (.17, .10), (.15, .20), (.10, .24), (.13, .27), (.0004, .27)], "clay", 18, T(.40, -.24, .67))
    K.coins(ctx, "co", [(T(.72, -.26, .69 + .03 * i), .8) for i in range(5)] + [(T(.80, -.40, .69), .8)])
    for s in (-1, 1):
        G.lathe(ctx, f"la{s}", [(.0004, -.30), (.07, -.27), (.09, -.18), (.07, -.09), (.0004, -.07)], "ember", 12, T(s * 1.10, -.74, 1.38))
        G.lathe(ctx, f"lc{s}", [(.10, -.10), (.06, -.04), (.0004, -.01)], "gold", 12, T(s * 1.10, -.74, 1.38))
        G.lathe(ctx, f"lb{s}", [(.0004, -.34), (.07, -.31), (.05, -.27)], "gold", 12, T(s * 1.10, -.74, 1.38))


def marker_rest(ctx):
    """野営: 焚き火と、つり鍋と、丸太。"""
    n0 = len(ctx.objects)
    K.campfire(ctx)
    for ob in ctx.objects[n0:]:
        ob.matrix_world = G.S(.72, .72, .72) @ ob.matrix_world
    for s in (-1, 1):
        G.tube(ctx, f"p{s}", [(s * .92, .10, 0), (s * .90, .10, 1.42)], lambda t: .055 - .015 * t, "wood", 8)
        G.tube(ctx, f"y{s}", [(s * .90, .10, 1.20), (s * 1.04, .10, 1.44)], .032, "wood", 6)
        K.wood_log(ctx, f"log{s}", 1.0, .16, T(s * .98, -.72, .17) @ R("Z", 48 * s), 14)
    G.tube(ctx, "bar", [(-1.06, .10, 1.30), (0, .10, 1.27), (1.06, .10, 1.30)], .036, "wood", 8)
    M = T(0, .10, 0)
    G.lathe(ctx, "pot", [(.0004, .80), (.13, .82), (.21, .92), (.19, 1.04), (.22, 1.07), (.18, 1.08), (.0004, 1.05)], "iron", 20, M)
    G.lathe(ctx, "stew", [(.17, 1.075), (.0004, 1.085)], "broth", 14, M)
    G.tube(ctx, "bail", [(.20 * cos(pi * i / 8), .10, 1.06 + .20 * sin(pi * i / 8)) for i in range(9)], .013, "iron", 5)


def _inner(ctx, fn, M):
    n0 = len(ctx.objects)
    fn(ctx)
    for ob in ctx.objects[n0:]:
        ob.matrix_world = M @ ob.matrix_world


def marker_treasure(ctx):
    """宝: 円い台の宝箱と金貨。"""
    _round_base(ctx, 1.0, .18)
    M = T(0, 0, .18) @ R("Z", -14) @ G.S(.74, .74, .74)
    _inner(ctx, K.chest_base, M)
    _inner(ctx, K.chest_lid, M @ T(0, .5, .80) @ R("X", -16))
    K.coins(ctx, "co", [(T(cos(a) * q, sin(a) * q, .20), 1.0) for a, q in [(-2.4 + .23 * i, .80 + .06 * (i % 3)) for i in range(16)]])


def marker_event(ctx):
    """謎: 台の上の、割れた石碑。"""
    _round_base(ctx, .86, .18)
    _inner(ctx, U.stele, T(0, 0, .14) @ G.S(.62, .62, .62))


# ---- 草木・岩 ----

def round_tree(ctx):
    trunk = P.spline([(0, 0, -.12), (-.08, .02, .6), (.08, -.04, 1.4), (-.04, 0, 2.3), (.05, 0, 3.2)], 6)
    G.tube(ctx, "trunk", trunk, lambda t: .25 * (1 - t) ** .8 + .05 + .15 * max(0, 1 - t * 9) ** 2, "bark", 10)
    for i in range(5):
        a = i * 1.26 + .9
        G.tube(ctx, f"root{i}", P.spline([(cos(a) * .10, sin(a) * .10, .30), (cos(a) * .40, sin(a) * .40, .07), (cos(a + .2) * .72, sin(a + .2) * .72, -.06)], 4), lambda t: .10 * (1.05 - t) + .01, "bark", 6)
    tops = [((.05, 0, 3.86), 1.02), ((-.82, -.28, 3.25), .92), ((.90, .05, 3.30), .92), ((.05, -.86, 3.10), .86), ((0, .86, 3.15), .90), ((-1.15, .42, 2.70), .68), ((1.18, -.48, 2.75), .66)]
    places = []
    for i, ((x, y, z), r) in enumerate(tops):
        if i:
            s = Vector(trunk[10 + (i % 3) * 3])
            G.tube(ctx, f"limb{i}", P.spline([tuple(s), tuple(s.lerp(Vector((x, y, z)), .5) + Vector((0, 0, -.08))), (x * .92, y * .92, z - .1)], 4), lambda t: .09 * (1 - t) + .022, "bark", 6)
        places += clump(ctx, (x, y, z), r, int(200 * r * r), .29, .74)
    leaves(ctx, "crown", places, "leaf_green", "ivy")


def ginkgo_branch(ctx):
    """画面の手前に垂らす枝。根元が原点、+X へ約 3m。"""
    G.tube(ctx, "b0", P.spline([(0, 0, 0), (.8, -.05, .12), (1.6, -.1, -.02), (2.5, -.1, -.30)], 6), lambda t: .11 * (1 - t) + .02, "bark", 8)
    G.tube(ctx, "b1", P.spline([(.9, -.05, .10), (1.4, -.15, .45), (2.0, -.2, .60)], 5), lambda t: .05 * (1 - t) + .012, "bark", 6)
    G.tube(ctx, "b2", P.spline([(1.2, -.08, .05), (1.5, -.2, -.35), (1.7, -.2, -.70)], 5), lambda t: .045 * (1 - t) + .012, "bark", 6)
    places = []
    for c, r in (((1.0, -.1, .25), .42), ((1.9, -.2, .55), .50), ((2.5, -.1, -.25), .52), ((1.7, -.2, -.60), .45), ((1.75, -.15, .05), .45), ((.5, -.1, -.05), .30)):
        places += clump(ctx, c, r, int(260 * r * r), .19, .85)
    leaves(ctx, "leaf", places, "leaf_gold")


def flowers(ctx):
    """白い小花の株。中心は金。"""
    places = []
    for i in range(7):
        a, q, h = i * 2.4 + .3, .08 + .025 * i, ctx.rng.uniform(.20, .32)
        x, y = cos(a) * q, sin(a) * q
        G.tube(ctx, f"st{i}", [(x * .6, y * .6, 0), (x * .85, y * .85, h * .6), (x, y, h)], .008, "leaf", 4)
        m = T(x, y, h) @ R("Z", a * 57.3) @ R("Y", 26)
        for k in range(5):
            A.front(ctx, f"p{i}{k}", A.feather(.075, .052, 0, 3), .006, "bone" if i % 3 else "dye", m @ R("Z", 72 * k) @ R("X", 90) @ R("X", -8), 0, 0, segs=1)
        G.dome(ctx, f"c{i}", .020, .016, "gold", 6, 2, m)
        places += [((x * .8 + .05 * cos(k * 2.1), y * .8 + .05 * sin(k * 2.1), .05 + .05 * k), (cos(k * 2.1), sin(k * 2.1), .8), .09, .45 + .1 * k) for k in range(3)]
    leaves(ctx, "leaf", places, "leaf_green", "ivy")


def moss_edge(ctx):
    """縁に掛ける葉の帯。幅 1m、上面が 0、手前へ垂れる。"""
    places = []
    for i in range(46):
        x, t = ctx.rng.uniform(-.5, .5), ctx.rng.random()
        p = (x, -.10 + .22 * (1 - t * 2) if t < .5 else -.12, .02 if t < .5 else .02 - .34 * (t - .5) * 2 * (.6 + .4 * sin(x * 9)))
        places.append((p, (ctx.rng.uniform(-.4, .4), -.4 if t < .5 else -1, 1 if t < .5 else .3), ctx.rng.uniform(.10, .16), .80 - .5 * t))
    leaves(ctx, "leaf", places, "leaf_green", "ivy")


def fallen_leaves(ctx):
    places = []
    for i in range(30):
        a, q = i * 2.4, .13 * i ** .5 + ctx.rng.uniform(-.05, .05)
        places.append(((cos(a) * q, sin(a) * q, .018 + .0015 * i), (ctx.rng.uniform(-.2, .2), ctx.rng.uniform(-.2, .2), 1), ctx.rng.uniform(.10, .15), ctx.rng.uniform(.45, .85)))
    leaves(ctx, "leaf", places, "leaf_gold")


def rock_a(ctx):
    boulder(ctx, "r0", .78, T(-.12, .05, .40), "face", .98)
    boulder(ctx, "r1", .38, T(.78, -.34, .14), "edge")
    moss(ctx, "g", T(-.30, -.52, 0), .32)


def rock_b(ctx):
    boulder(ctx, "r0", .62, T(-.32, .04, .62), "face", 1.85)
    boulder(ctx, "r1", .32, T(.36, -.20, .12), "edge")


def pebbles(ctx):
    for i in range(7):
        a, q = i * 2.4, .14 + .09 * i
        r = ctx.rng.uniform(.06, .12)
        boulder(ctx, f"p{i}", r, T(cos(a) * q, sin(a) * q, r * .3), "face" if i % 2 else "edge", .7, 6)


def crystal_purple(ctx):
    U._cluster(ctx, "crystal_v", ((0, .05, .19, 1.10, 5, 60), (-.24, .02, .14, .80, 18, 172), (.26, .04, .13, .74, 20, 8), (.08, -.22, .11, .56, 20, 290), (-.16, -.24, .085, .40, 26, 235)))
    for i, (x, y, r) in enumerate(((-.36, -.22, .16), (.32, -.26, .15), (.02, .34, .20))):
        boulder(ctx, f"b{i}", r, T(x, y, .04), "face" if i % 2 else "edge", .7, 7)


def crystal_shard(ctx):
    k = [ctx.rng.uniform(.85, 1.1) for _ in range(6)]
    ring = lambda r, z: [(r * k[i] * cos(pi * i / 3), r * k[i] * sin(pi * i / 3), z) for i in range(6)]
    v, f = G._bridge([ring(.008, -.24), ring(.09, -.03), ring(.10, .05), ring(.008, .30)], False)
    G.from_pydata(ctx, "s", v, f, "crystal_v").data.shade_flat()
