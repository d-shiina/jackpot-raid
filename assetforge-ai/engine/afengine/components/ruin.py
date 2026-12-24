"""遺跡の小物と背景。取り決め AF-RUIN-1: ゲームの PropLib と同じ名前・原点・大きさで、置き換えるだけで使える。

単位は m。足元の中心が原点、手前が -Y（輪・旗だけは中心・吊り元が原点）。
形の決まり: 小さな煉瓦を積まず、大きな丸みのある石を少なく組む。彫りは渦と羽根だけにする。
"""
import sys
from math import cos, pi, radians, sin

from mathutils import Vector

from .. import geo as G
from .. import poly as P
from ..geo import R, T
from . import altar as A

# 組ごとに 1 枚の塗りを分け合う
GROUPS = {
    "hall": ("wall_arch", "pillar", "pillar_glyph"),
    "relics": ("gear_giant", "gear_a", "brazier", "banner"),
    "green": ("ginkgo_tree", "bush", "ivy", "grass_tuft"),
    "debris": ("curb", "pillar_broken", "wall_low", "rubble_a", "rubble_b", "rubble_c", "crystal_teal", "stele"),
}


def build(ctx, style, part):
    from . import ruin_goods, ruin_guard, ruin_merchant, ruin_mosideas, ruin_mosslim, ruin_site, ruin_wisp   # これらも、このファイルの形を使う
    for mod in (sys.modules[__name__], ruin_goods, ruin_site, ruin_guard, ruin_merchant, ruin_wisp, ruin_mosslim, ruin_mosideas):
        for name in mod.GROUPS.get(part, ()):
            ctx.begin_part(name)
            ctx.node(name)
            getattr(mod, name)(ctx)


# ---- 石 ----

def soft(ctx, pts, r=.12, wob=.02):
    """角を 3 点で丸め、少しだけ崩した輪郭。"""
    out, n = [], len(pts)
    for i in range(n):
        a, b, c = Vector(pts[i - 1]), Vector(pts[i]), Vector(pts[(i + 1) % n])
        k = r * ctx.rng.uniform(.6, 1.35)
        p, q = b + (a - b).normalized() * min(k, (a - b).length * .4), b + (c - b).normalized() * min(k, (c - b).length * .4)
        m = (p + q) * .25 + b * .5
        out += [tuple(v + Vector((ctx.rng.uniform(-wob, wob), ctx.rng.uniform(-wob, wob)))) for v in (p, m, q)]
    return out


def stone(ctx, name, pts, y0, y1, slot="face", r=.12, bev=.055, M=None, wob=.02):
    return G.prism(ctx, name, soft(ctx, pts, r, wob), y0, y1, slot, (), bev, 2, M)


def slab(ctx, name, w, d, h, M, slot="face", r=.12, bev=.055):
    """寝かせた石。M の原点が底の中心。"""
    return stone(ctx, name, P.rect(w, d), -h, 0, slot, r, bev, M @ R("X", -90) @ G.S(1, 1, 1))


def curl(ctx, name, r, M, w=.05, slot="edge", flip=1, turns=1.35, taper=True):
    A.line(ctx, name, A.swirl(r, turns, 90, .16, 26, flip=flip), w, slot, M, .7, 0, False, (lambda t: 1.15 - .6 * t) if taper else None, 6)


def column(ctx, name, prof, slot, flutes=0, depth=.0, seg=48, M=None, top=None):
    """丸い柱の胴。flutes で浅い縦のくぼみ。top(角度) は折れた上端の高さ。"""
    rings = []
    for i, (r, z) in enumerate(prof):
        ring = []
        for j in range(seg):
            a = 2 * pi * j / seg
            k = r * (1 - depth * (.5 + .5 * cos(flutes * a)) ** 3) if flutes else r
            h = min(z, top(a) - .06 * (len(prof) - 1 - i)) if top else z
            ring.append((k * cos(a), k * sin(a), h))
        rings.append(ring)
    v, f = G._bridge(rings, False)
    return G.weighted(G.from_pydata(ctx, name, v, f, slot, M))


def petals(ctx, name, n, L, w, z, r, tilt, slot, h=.07, off=0.0, bend=0.0):
    """柱を囲んで外へ開く石の羽根。"""
    for a, m in A.spokes(n, off):
        A.front(ctx, f"{name}{a:.0f}", A.feather(L, w, bend, 6), h, slot, m @ T(0, -r, z) @ R("X", tilt), 0, h * .4, segs=2)


# ---- 広間 ----

def wall_arch(ctx):
    """回廊の壁 1 間。馬蹄形のアーチを大きな石で組み、肩に渦を彫る。"""
    cz, r0, r1 = 2.62, 1.50, 2.02
    for s in (-1, 1):
        x = lambda a, b: sorted((s * a, s * b))
        def quad(a, b, z0, z1):
            u, v = x(a, b)
            return [(u, z0), (v, z0), (v, z1), (u, z1)]
        stone(ctx, f"base{s}", quad(1.26, 2.50, 0, .46), -.56, .5, "edge", .10, .08)
        z = .46
        for i, h in enumerate((.92, .74)):
            cut = 1.60 + ctx.rng.uniform(.10, .5)
            if i:
                stone(ctx, f"pier{s}{i}a", quad(1.42, cut + .15, z, z + h), -.42, .4, "face")
                stone(ctx, f"pier{s}{i}b", quad(cut + .15, 2.50, z, z + h), -.38, .4, "face")
            else:
                stone(ctx, f"pier{s}{i}", quad(1.42, 2.50, z, z + h), -.41, .4, "face")
            z += h
        # 肩の大きな 1 枚石。内側はアーチの丸み
        edge = [((r1 - .04) * cos(radians(a)), cz + (r1 - .04) * sin(radians(a))) for a in range(-12, 91, 9)]
        side = [(2.50, 4.72), (2.50, 2.14)]
        o = [(s * a, b) for a, b in [(edge[0][0], 2.14)] + edge + [(0.0, 4.72)] + side]
        G.prism(ctx, f"shoulder{s}", o, -.34, .36, "face", (), .03, 2)
        curl(ctx, f"curl{s}", .42, T(s * 1.96, -.345, 4.12) @ R("X", 90), .13, "edge", -s)
        A.line(ctx, f"tail{s}", P.spline([(s * 1.96, .42), (s * 2.32, .16), (s * 2.38, -.50), (s * 2.32, -1.50)], 6), .13, "edge", T(0, -.345, 4.12) @ R("X", 90), .7, taper=lambda t: 1.1 - .8 * t, seg=6)
    n = 9
    for i in range(n):                              # 楔石。1 つおきに張り出し、真ん中は羽根の要石
        a0, a1 = -14 + 208 * i / n, -14 + 208 * (i + 1) / n
        if i == n // 2:
            continue
        out = r1 + (.10 if i % 2 else 0)
        G.prism(ctx, f"wedge{i}", A.sector(r0, out, a0 + .5, a1 - .5, 5), -.50 - (.04 if i % 2 else 0), .42, "edge", (), .055, 2, T(0, 0, cz))
    stone(ctx, "key", [(-.26, cz + r0 - .10), (.26, cz + r0 - .10), (.42, cz + r1 + .34), (-.42, cz + r1 + .34)], -.62, .42, "edge", .10, .07)
    curl(ctx, "key_c", .20, T(0, -.625, cz + 1.90) @ R("X", 90), .075, "trim")
    stone(ctx, "band", P.rect(5.0, .30, 0, 4.86), -.50, .46, "edge", .04, .06, wob=0)
    for i in range(5):                              # 天端の丸い石
        w = 1.0
        h = (.50, .62, .42, .66, .54)[i]
        stone(ctx, f"crest{i}", P.rect(w - .02, h, -2.0 + i * w, 5.01 + h / 2), -.38, .36, "face", .16, .07)


def _foot(ctx, R0):
    slab(ctx, "plinth", 1.30, 1.30, .30, T(0, 0, 0), "edge", .16, .07)
    A.turned(ctx, "torus", [(R0 * 1.10, .28), (R0 * 1.34, .36), (R0 * 1.36, .46), (R0 * 1.18, .56), (R0 * 1.02, .60)], "face", None, 32)


def pillar(ctx):
    """風の柱。胴がゆるくふくらみ、上で羽根が開く。"""
    _foot(ctx, .44)
    prof = [(.44, .56), (.465, 1.2), (.475, 1.9), (.46, 2.7), (.42, 3.5), (.385, 4.0)]
    column(ctx, "shaft", prof, "face", 8, .10)
    for z, r in ((.74, .462), (3.92, .405)):
        A.ring(ctx, f"ring{z}", r, .10, "trim", T(0, 0, z), 0, .9, 32)
    petals(ctx, "leaf", 8, .74, .40, 3.98, .34, 24, "edge", .09)
    petals(ctx, "leaf2", 8, .60, .34, 4.05, .30, 12, "face", .08, 22.5)
    A.turned(ctx, "cup", [(.36, 4.0), (.44, 4.35), (.56, 4.62), (.0004, 4.62)], "face", None, 24)
    slab(ctx, "abacus", 1.28, 1.28, .34, T(0, 0, 4.66), "edge", .16, .07)


def pillar_glyph(ctx):
    """風の碑の柱。四角い石に、下から上へ昇る光の渦を彫る。"""
    slab(ctx, "plinth", 1.30, 1.30, .34, T(0, 0, 0), "edge", .16, .07)
    sq = lambda w, k=5: A.squircle(w, w, k, 32)
    G.loft(ctx, "shaft", [(sq(.98), .30), (sq(1.02), .8), (sq(.92), 2.6), (sq(.84), 4.1), (sq(.86), 4.3)], "face")
    G.loft(ctx, "collar", [(sq(1.08), .52), (sq(1.14), .58), (sq(1.14), .70), (sq(1.07), .76)], "trim")
    G.loft(ctx, "neck", [(sq(.92), 4.14), (sq(1.00), 4.20), (sq(1.00), 4.30), (sq(.94), 4.36)], "trim")
    petals(ctx, "leaf", 4, .52, .62, 4.30, .38, 26, "edge", .09)
    petals(ctx, "leaf_c", 4, .60, .40, 4.30, .52, 26, "edge", .09, 45)
    slab(ctx, "cap", 1.30, 1.30, .30, T(0, 0, 4.72), "edge", .18, .07)
    for i, m in enumerate((R("Z", 0), R("Z", 90), R("Z", -90))):
        face = m @ T(0, -.468, 2.42) @ R("X", -1.75)     # 胴は上へ細るので、面もその傾きに合わせる
        o = P.rrect(.56, 2.90, .26, 6)
        A.front(ctx, f"panel{i}", o, .02, "dark", face, 0, 0)
        A.line(ctx, f"panel_r{i}", o, .07, "trim", face @ T(0, -.02, 0) @ R("X", 90), .7, 0, True, seg=6)
        g = face @ T(0, -.024, 0) @ R("X", 90)
        curl(ctx, f"glow_a{i}", .19, g @ T(0, 1.02, 0), .062, "glow", 1, 1.4)
        for k, (x, w) in enumerate(((0, .055), (-.12, .034), (.12, .034))):
            path = P.spline([(x, .74 - abs(x)), (x - .09, .46), (x + .09, .08), (x - .09, -.34), (x + .06, -.74), (x * .4, -1.18)], 6)
            A.line(ctx, f"glow_b{i}{k}", path, w, "glow", g, .7, taper=lambda t: 1.05 - .75 * t, seg=6)


# ---- 輪・灯火・旗 ----

def _wheel(ctx, k, blades):
    """風を受けて回る石と青銅の輪。半径 4.5 を基準に k 倍で作る。"""
    M = G.S(k, k, k)
    n = blades * 2
    for i in range(n):
        a = 360 * i / n
        G.prism(ctx, f"rim{i}", A.sector(3.52, 4.12, a + .8, a + 360 / n - .8, 5), -.30, .28, "edge" if i % 2 else "face", (), .07, 2, M)
    for r, w in ((3.50, .18), (4.14, .20), (2.20, .13)):
        G.tube(ctx, f"hoop{r}", [(r * cos(2 * pi * i / 72), -.10, r * sin(2 * pi * i / 72)) for i in range(72)], w / 2, "trim", 8, True, 1.6, M)
    for i in range(blades):
        a = 360 * i / blades
        fin = A.feather(.56, .56, .45, 6)           # 外へ跳ねる短い羽根（歯の代わり）
        A.front(ctx, f"fin{i}", fin, .26, "trim", M @ R("Y", a) @ T(0, .13, 3.98), 0, .06, segs=2)
        A.front(ctx, f"blade{i}", A.feather(2.95, .92, .24, 9), .16, "edge" if i % 2 else "trim", M @ R("Y", a) @ T(0, .06, .66), 0, .06, segs=2)
        spine = [(.24 * 2.8 * t * t, 2.8 * t) for t in [j / 8 for j in range(1, 9)]]
        A.line(ctx, f"spine{i}", spine, .11, "face" if i % 2 else "edge", M @ R("Y", a) @ T(0, -.10, .66) @ R("X", 90), .6, taper=lambda t: 1.1 - .8 * t, seg=6)
    m = M @ R("X", 90)
    A.turned(ctx, "hub", [(1.02, -.24), (1.10, 0), (1.04, .20), (.86, .32), (.80, .26), (.0004, .26)], "edge", m, 40)
    A.ring(ctx, "hub_r", .97, .13, "trim", m, .24, .8, 40)
    curl(ctx, "hub_c", .56, m @ T(0, 0, .27), .15, "glow", 1, 1.5)


def gear_giant(ctx):
    _wheel(ctx, 1.0, 10)


def gear_a(ctx):
    _wheel(ctx, .222, 6)


def brazier(ctx):
    """灯火台。石の台から 3 枚の羽根が伸びて、火の皿を支える。火は高さ 1.22。"""
    A.turned(ctx, "foot", [(.36, 0), (.38, .05), (.35, .12), (.20, .17), (.0004, .18)], "edge", None, 24)
    A.turned(ctx, "stem", [(.15, .14), (.10, .34), (.085, .60), (.12, .86), (.18, .98)], "face", None, 20)
    A.ring(ctx, "knot", .098, .07, "trim", T(0, 0, .56), 0, .9, 20)
    A.turned(ctx, "bowl", [(.06, .92), (.20, .97), (.33, 1.08), (.385, 1.20), (.375, 1.25), (.335, 1.235), (.28, 1.14), (.0004, 1.10)], "trim", None, 28)
    A.ring(ctx, "lip", .378, .045, "edge", T(0, 0, 1.235), 0, .9, 28)
    for a, m in A.spokes(3, 60):
        pts = P.spline([(0, -.13, .14), (0, -.25, .38), (0, -.24, .70), (0, -.33, .98), (0, -.40, 1.18), (0, -.385, 1.36)], 5)
        G.tube(ctx, f"arm{a}", pts, lambda t: .055 * (1.05 - t) ** .5 + .008, "edge", 8, False, .55, m)
    for i in range(7):
        a = i * 2.4
        G.tube(ctx, f"coal{i}", [(cos(a) * .22, sin(a) * .22, 1.15), (cos(a + 2.6) * .16, sin(a + 2.6) * .16, 1.23)], .035, "bark", 6)


def banner(ctx):
    """風になびく長い旗。吊り元が原点。"""
    nx, nz = 14, 26
    W, H = .66, 3.20
    def at(i, j):
        u, t = i / nx * 2 - 1, j / nz
        low = H * (1 - .13 * abs(u) ** 1.2)
        z = -.06 - t * low
        return (u * W * (1 - .10 * sin(pi * t)), -.03 - .07 * sin(u * 4.2 + t * 2.2) * (.25 + t) - .05 * t * sin(t * 7), z)
    def sheet(name, i0, i1, j0, j1, slot, off, back=False):
        v = [(x, y + off, z) for j in range(j0, j1 + 1) for x, y, z in [at(i, j) for i in range(i0, i1 + 1)]]
        w = i1 - i0 + 1
        f = [(a, a + 1, a + w + 1, a + w) if back else (a, a + w, a + w + 1, a + 1) for j in range(j1 - j0) for a in range(j * w, j * w + w - 1)]
        G.from_pydata(ctx, name, v, f, slot, recalc=False)
    sheet("cloth", 0, nx, 0, nz, "cloth", 0)
    sheet("back", 0, nx, 0, nz, "cloth", .012, True)
    for name, i0, i1 in (("hem_l", 0, 1), ("hem_r", nx - 1, nx)):
        sheet(name, i0, i1, 0, nz, "gold", -.014)
    sheet("hem_t", 0, nx, 1, 2, "gold", -.015)
    sheet("hem_b", 0, nx, nz - 2, nz - 1, "gold", -.015)
    def on(x, z):                                   # 布の面に沿わせる
        i, j = (x / W + 1) / 2 * nx, (-.06 - z) / H * nz
        return (x, at(i, j)[1] - .018, z)
    big = [(x, z - 1.20) for x, z in A.swirl(.34, 1.4, 90, .14, 34)]
    G.tube(ctx, "mark", [on(x, z) for x, z in big], lambda t: .042 * (1.1 - .6 * t), "gold", 6, False, .35)
    tail = P.spline([(0, -.86), (.30, -1.02), (.33, -1.45), (.10, -1.95), (-.02, -2.50)], 7)
    G.tube(ctx, "mark_t", [on(x, z) for x, z in tail], lambda t: .042 * (1.1 - .9 * t), "gold", 6, False, .35)
    G.tube(ctx, "rod", [(-.74, -.03, -.02), (.74, -.03, -.02)], .042, "trim", 10)
    for s in (-1, 1):
        G.lathe(ctx, f"knob{s}", [(.0004, -.08), (.06, -.04), (.07, 0), (.045, .06), (.0004, .10)], "gold", 12, T(s * .75, -.03, -.02) @ R("Y", 90 * s))


# ---- 崩れた石・結晶 ----

def boulder(ctx, name, r, M, slot="face", squash=.8, n=9):
    """面取りの大きい、丸みのある岩。"""
    rings = []
    k = [ctx.rng.uniform(.84, 1.14) for _ in range(n)]
    for z, s in ((-.55, .62), (-.25, .96), (.25, 1.0), (.62, .74), (.80, .34)):
        o = ctx.rng.uniform(-.12, .12)
        rings.append([(r * s * k[j] * cos(2 * pi * (j + o) / n), r * s * k[j] * sin(2 * pi * (j + o) / n), r * squash * (z + ctx.rng.uniform(-.06, .06))) for j in range(n)])
    v, f = G._bridge(rings, False)
    ob = G.from_pydata(ctx, name, v, f, slot, M)
    ob.data.shade_flat()
    G.bevel(ob, r * .09, 2, 14)


def moss(ctx, name, M, r, n=9):
    """石の足元の草。"""
    A.tuft(ctx, name, M @ G.S(5, 5, 5), r / 5, n, r / 9, False)


def curb(ctx):
    """広場の縁の低い段。幅 2.3、奥行き 1.0、高さ .35。"""
    slab(ctx, "s0", 1.26, 1.0, .35, T(-.52, 0, 0), "edge", .10, .06)
    slab(ctx, "s1", 1.02, .94, .32, T(.63, .02, 0), "face", .10, .06)


def pillar_broken(ctx):
    _foot(ctx, .44)
    top = lambda a: 2.75 + .42 * cos(a - 2.2) + .10 * cos(3 * a)
    column(ctx, "shaft", [(.44, .56), (.465, 1.2), (.475, 1.9), (.46, 2.7), (.445, 3.2), (.34, 3.28)], "face", 8, .10, top=top)
    A.ring(ctx, "ring", .462, .10, "trim", T(0, 0, .74), 0, .9, 32)
    m = T(.98, -.38, .36) @ R("Z", 24) @ R("X", 90)  # 倒れた胴
    column(ctx, "drum", [(.30, -.52), (.36, -.46), (.38, 0), (.36, .40), (.28, .46)], "face", 8, .10, 32, m)
    boulder(ctx, "r0", .26, T(-.72, -.52, .14))
    boulder(ctx, "r1", .16, T(.42, -.76, .08), "edge")
    moss(ctx, "g", T(-.45, -.66, 0), .34)
    moss(ctx, "g1", T(.62, -.78, 0), .28)


def wall_low(ctx):
    q = lambda x0, x1, z0, z1: [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
    for i, (a, b, c, d, s) in enumerate(((-1.5, -.62, 0, .56, "face"), (-.62, .50, 0, .50, "face"), (.50, 1.46, 0, .58, "face"), (-1.36, -.30, .56, 1.02, "face"), (-.30, .52, .50, .92, "edge"))):
        stone(ctx, f"s{i}", q(a, b, c, d), -.34, .34, s, .14, .08)
    curl(ctx, "curl", .17, T(-.86, -.345, .80) @ R("X", 90), .05, "edge")
    boulder(ctx, "r", .20, T(1.02, -.44, .12))
    moss(ctx, "g", T(-1.2, -.42, 0), .34)
    moss(ctx, "g1", T(.32, -.42, 0), .28)


def rubble_a(ctx):
    """崩れ落ちた天端の石。"""
    slab(ctx, "s0", 1.10, .72, .42, T(-.12, .12, 0) @ R("Z", 14), "face", .16, .08)
    slab(ctx, "s1", .74, .56, .34, T(.62, -.30, .02) @ R("Z", -28) @ R("Y", 14), "edge", .14, .07)
    boulder(ctx, "r0", .20, T(-.62, -.52, .12))
    moss(ctx, "g", T(-.30, -.52, 0), .30)


def rubble_b(ctx):
    """渦を彫った円い石の、割れて傾いた片。"""
    m = T(-.18, .10, .10) @ R("Z", 12) @ R("X", -24)
    G.prism(ctx, "disc", soft(ctx, [(-.80, .0), (.72, .0), (.70, .38), (.34, .70), (-.16, .82), (-.62, .56)], .16, .02), -.14, .14, "face", (), .06, 2, m)
    curl(ctx, "disc_c", .26, m @ T(-.06, -.145, .40) @ R("X", 90), .07, "trim")
    boulder(ctx, "r0", .30, T(.74, -.22, .16), "face")
    boulder(ctx, "r1", .17, T(-.80, -.36, .10), "edge")
    moss(ctx, "g", T(.24, -.32, 0), .34)


def rubble_c(ctx):
    boulder(ctx, "r0", .56, T(-.10, .20, .34), "face", .85)
    boulder(ctx, "r1", .32, T(.52, -.28, .16), "edge")
    boulder(ctx, "r2", .20, T(-.60, -.38, .10))
    moss(ctx, "g", T(-.10, -.46, 0), .36)


def spire(ctx, name, r, h, M, slot, sides=6):
    """先の細い水晶。面ごとに高さを変え、頂点の色に根元からの明るさを入れる（run 側）。"""
    k = [ctx.rng.uniform(.82, 1.12) for _ in range(sides)]
    lift = [ctx.rng.uniform(-.06, .06) * h for _ in range(sides)]
    ring = lambda z, s, j=0: [(r * s * k[i] * cos(2 * pi * i / sides), r * s * k[i] * sin(2 * pi * i / sides), z + lift[i] * j) for i in range(sides)]
    v, f = G._bridge([ring(-.12 * h, .60), ring(h * .30, 1.0), ring(h * .70, .86, 1), ring(h, .05)], False)
    ob = G.from_pydata(ctx, name, v, f, slot, M)
    ob.data.shade_flat()
    return G.bevel(ob, r * .07, 1, 8)


def _cluster(ctx, slot, places):
    for i, (x, y, r, h, lean, turn) in enumerate(places):
        spire(ctx, f"c{i}", r, h, T(x, y, 0) @ R("Z", turn) @ R("Y", lean) @ R("Z", 17 * i), slot)


def crystal_teal(ctx):
    _cluster(ctx, "crystal", ((0, .06, .21, 1.42, 4, 60), (-.27, .02, .15, 1.02, 17, 172), (.28, .06, .14, .94, 19, 8), (.10, -.24, .12, .72, 17, 290), (-.18, -.26, .09, .50, 24, 235), (.44, -.12, .08, .42, 32, 340), (-.46, .06, .08, .46, 34, 176)))
    for i, (x, y, r) in enumerate(((-.42, -.24, .19), (.36, -.30, .17), (.02, .38, .24), (-.06, -.42, .12))):
        boulder(ctx, f"b{i}", r, T(x, y, .05), "face" if i % 2 else "edge")


def stele(ctx):
    """封印の石碑。しずく形の石が割れ、中に紫の結晶が眠る。"""
    half = [(.62, .0), (.92, .60), (.98, 1.25), (.80, 2.00), (.48, 2.70), (.06, 3.20)]
    gap = [(.03, 2.86), (.17, 2.40), (.10, 2.02), (.27, 1.50), (.17, 1.02), (.30, .55), (.20, .0)]
    for s in (-1, 1):
        k, m = (1, 1) if s > 0 else (.91, 1.2)
        o = P.spline([(x, z * k) for x, z in half], 4) + [(x * m, z * k) for x, z in gap]
        base = T(s * .03, 0, 0) @ R("Y", s * 2.0)
        G.prism(ctx, f"shell{s}", [(s * x, z) for x, z in o], -.42, .36, "face", (), .13, 3, base)
        rim = P.spline([(x * .80, z * k * .93 + .10) for x, z in half], 6)
        A.line(ctx, f"rim{s}", [(s * x, z) for x, z in rim], .085, "trim", base @ T(0, -.425, 0) @ R("X", 90), .8, seg=6)
        curl(ctx, f"rune{s}", .19, base @ T(s * .54, -.425, 1.42) @ R("X", 90), .060, "rune_v", s)
        A.line(ctx, f"rune_t{s}", P.spline([(s * .54, 1.61), (s * .74, 1.40), (s * .66, .95), (s * .56, .55)], 6), .052, "rune_v", base @ T(0, -.425, 0) @ R("X", 90), .7, taper=lambda t: 1.0 - .75 * t, seg=6)
    spire(ctx, "heart", .30, 2.70, T(0, -.10, .1), "crystal_v")
    for i, (x, y, r, h, lean, turn) in enumerate(((-.78, -.34, .15, .92, 20, 200), (.82, -.30, .17, 1.05, 18, -20), (-.50, -.52, .09, .52, 24, 250), (.46, -.54, .10, .58, 22, 300))):
        spire(ctx, f"c{i}", r, h, T(x, y, 0) @ R("Z", turn) @ R("Y", lean), "crystal_v")
    for i, (x, y, r) in enumerate(((-.42, -.52, .22), (.62, -.56, .18), (.05, -.50, .24), (-.95, .05, .24), (.95, .10, .22))):
        boulder(ctx, f"b{i}", r, T(x, y, .06), "edge" if i % 2 else "face")


# ---- 草木。葉は 1 枚ずつ形で作り、法線だけを木のかたまりの外へ向ける（ふんわり見せる） ----

def leaves(ctx, name, places, slot, shape="fan"):
    """places は (位置, 向く方向, 大きさ, 明るさ 0〜1)。明るさは頂点の色に入れ、A に揺れの量を入れる。"""
    unit = {"fan": [(0, 0), (.52, .50), (.40, .86), (.05, .80), (-.05, .80), (-.40, .86), (-.52, .50)],
            "ivy": [(0, 0), (.42, .22), (.30, .56), (0, 1.0), (-.30, .56), (-.42, .22)]}[shape]
    v, f, nor, col = [], [], [], []
    for p, d, r, k in places:
        d = Vector(d).normalized()
        up = Vector((ctx.rng.uniform(-1, 1), ctx.rng.uniform(-1, 1), ctx.rng.uniform(-1.4, .6)))
        u = d.cross(up).normalized()
        w = u.cross(d + Vector((ctx.rng.uniform(-.6, .6), ctx.rng.uniform(-.6, .6), ctx.rng.uniform(-.6, .6)))).normalized()
        b = len(v)
        v += [Vector(p) + (u * x + w * (y - .5)) * r for x, y in unit]
        f.append(tuple(range(b, b + len(unit))))
        nor += [d] * len(unit)
        col += [k] * len(unit)
    ob = G.from_pydata(ctx, name, v, f, slot, recalc=False)
    me = ob.data
    if len(me.vertices) == len(v):
        me.normals_split_custom_set_from_vertices(nor)
        c = me.color_attributes.new("Shade", "FLOAT_COLOR", "POINT")
        for i, k in enumerate(col):
            c.data[i].color = (k, k, k, 1)
    return ob


def clump(ctx, c, r, n, size, flat=.78):
    """丸い葉のかたまり。上と外ほど明るい。"""
    out = []
    for i in range(n):
        z = 1 - 2 * (i + .5) / n
        a = i * 2.39996 + ctx.rng.uniform(-.3, .3)
        q = (1 - z * z) ** .5
        d = Vector((q * cos(a), q * sin(a), z))
        k = ctx.rng.uniform(.72, 1.06)
        p = Vector(c) + Vector((d.x * r * k, d.y * r * k, d.z * r * flat * k))
        out.append((p, d + Vector((0, 0, .25)), size * ctx.rng.uniform(.8, 1.25), max(0, min(1, .45 + .42 * d.z + .35 * (k - .9) + ctx.rng.uniform(-.10, .10)))))
    return out


def ginkgo_tree(ctx):
    """天井の穴の下で育った銀杏。曲がった幹に、葉のかたまりが段になって載る。"""
    trunk = P.spline([(0, 0, -.12), (.06, .02, .6), (-.16, .02, 1.5), (.10, -.04, 2.5), (.02, 0, 3.5), (.12, 0, 4.5)], 6)
    G.tube(ctx, "trunk", trunk, lambda t: .27 * (1 - t) ** .8 + .05 + .16 * max(0, 1 - t * 9) ** 2, "bark", 10)
    for i in range(5):
        a = i * 1.26 + .4
        G.tube(ctx, f"root{i}", P.spline([(cos(a) * .10, sin(a) * .10, .34), (cos(a) * .42, sin(a) * .42, .08), (cos(a + .2) * .78, sin(a + .2) * .78, -.06)], 4), lambda t: .11 * (1.05 - t) + .01, "bark", 6)
    tops = [((.10, 0, 4.90), 1.05), ((-.86, .30, 4.35), 1.08), ((.95, -.15, 4.42), 1.05), ((.10, 1.00, 4.05), 1.00), ((-.15, -1.00, 4.02), 1.08), ((-1.34, -.50, 3.50), .86), ((1.40, .55, 3.55), .84), ((.92, -1.15, 3.42), .80)]
    for i, ((x, y, z), r) in enumerate(tops[1:]):
        s = Vector(trunk[14 + (i % 4) * 3])
        G.tube(ctx, f"limb{i}", P.spline([tuple(s), tuple(s.lerp(Vector((x, y, z)), .5) + Vector((0, 0, -.10))), (x * .92, y * .92, z - .1)], 5), lambda t: .10 * (1 - t) + .025, "bark", 6)
    places = []
    for c, r in tops:
        places += clump(ctx, c, r, int(210 * r * r), .30, .68)
    leaves(ctx, "crown", places, "leaf_gold")


def bush(ctx):
    places = []
    for c, r in (((0, 0, .42), .56), ((-.42, -.20, .28), .38), ((.44, -.12, .30), .40), ((.10, -.42, .22), .32)):
        places += clump(ctx, c, r, 110, .20, .9)
    leaves(ctx, "leaf", places, "leaf_green", "ivy")


def ivy(ctx):
    """柱から垂れる蔦。上端が原点の少し上、手前へ垂れる。"""
    places = []
    for i in range(9):
        x, L = -.66 + 1.32 * i / 8, ctx.rng.uniform(.7, 1.7) * (1.1 - .3 * abs(i - 4) / 4)
        n = int(L / .085)
        ph = ctx.rng.uniform(0, 6)
        pts = [(x + .07 * sin(ph + 3 * L * k / n), -.16 - .06 * sin(k * .7 + ph), .16 - L * k / n) for k in range(n + 1)]
        G.tube(ctx, f"vine{i}", pts, .011, "leaf", 4)
        for k, p in enumerate(pts):
            t = k / n
            places.append((Vector(p) + Vector((ctx.rng.uniform(-.09, .09), -.03, 0)), (ctx.rng.uniform(-.5, .5), -1, .35), .21 * (1.15 - .55 * t) * ctx.rng.uniform(.8, 1.2), ctx.rng.uniform(.30, .85)))
    leaves(ctx, "leaf", places, "leaf_green", "ivy")


def grass_tuft(ctx):
    v, f, col = [], [], []
    for i in range(11):
        a, h, lean = ctx.rng.uniform(0, 2 * pi), ctx.rng.uniform(.24, .47), ctx.rng.uniform(.05, .22)
        c, s, w = cos(a), sin(a), .028
        bx, by = ctx.rng.uniform(-.10, .10), ctx.rng.uniform(-.10, .10)
        b = len(v)
        for t, k in ((0, 1), (.5, .8)):
            v += [(bx + c * lean * t * t - s * w * k, by + s * lean * t * t + c * w * k, h * t), (bx + c * lean * t * t + s * w * k, by + s * lean * t * t - c * w * k, h * t)]
        v.append((bx + c * lean, by + s * lean, h))
        f += [(b, b + 1, b + 3, b + 2), (b + 2, b + 3, b + 4)]
        col += [.10, .10, .5, .5, .95]
    ob = G.from_pydata(ctx, "blade", v, f, "leaf_grass", recalc=False)
    ob.data.normals_split_custom_set_from_vertices([(0, 0, 1)] * len(v))
    c = ob.data.color_attributes.new("Shade", "FLOAT_COLOR", "POINT")
    for i, k in enumerate(col):
        c.data[i].color = (k, k, k, 1)
