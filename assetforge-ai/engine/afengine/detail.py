"""Detail Engine：レリーフ・唐草・刻文・継ぎ目など、構造の上に載せる 2 次・3 次のディテール。"""
from math import cos, pi, sin

from mathutils import Matrix, Vector

from . import geo as G
from . import poly as P
from .core import component

# 運命機関の刻文。3x4 の格子の上の線で書く、この道具のための架空の字
GLYPHS = [
    [[(0, 0), (0, 3), (2, 3)], [(1, 1.5), (2, 1.5)]], [[(0, 3), (1, 0), (2, 3)], [(1, 0), (1, 3)]],
    [[(0, 0), (2, 0), (2, 2), (0, 3)]], [[(0, 1.5), (1, 3), (2, 1.5), (1, 0), (0, 1.5)]],
    [[(0, 0), (0, 3)], [(0, 1), (2, 2.5)], [(2, 0), (2, 1.4)]], [[(1, 0), (1, 3)], [(0, 2), (1, 3), (2, 2)]],
    [[(0, 3), (2, 3), (0, 0), (2, 0)]], [[(0, 0), (1, 1.6), (2, 0)], [(1, 1.6), (1, 3)]],
    [[(0, 3), (0, 1), (2, 1), (2, 3)], [(1, 1), (1, 0)]], [[(0, 0), (2, 1.5), (0, 3)], [(2, 0), (2, .8)]],
]


def _strokes(ctx, name, strokes, width, slot, M):
    verts, faces = [], []
    for s in strokes:
        for a, b in zip(s, s[1:]):
            a, b = Vector((a[0], 0, a[1])), Vector((b[0], 0, b[1]))
            d = (b - a).normalized()
            n = Vector((-d.z, 0, d.x)) * width / 2
            a, b = a - d * width * .4, b + d * width * .4
            base = len(verts)
            up = Vector((0, -width * .55, 0))
            verts += [a + n, b + n, b - n, a - n] + [a + n * .5 + up, b + n * .5 + up, b - n * .5 + up, a - n * .5 + up]
            faces += [tuple(base + i for i in q) for q in
                      ((4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0))]
    ob = G.from_pydata(ctx, name, verts, faces, slot, M, smooth=False, recalc=False)
    return ob


def rune_line(ctx, name, width, h, slot, M, gap=.55, stroke=.13):
    """横書きの刻文。M の原点が中央、XZ 平面に置く。"""
    u = h / 3
    step = (2 + gap * 2) * u
    count = max(1, int(width / step))
    out = []
    for i in range(count):
        ox = (i - (count - 1) / 2) * step - u
        out += [[(ox + x * u, z * u - h / 2) for x, z in s] for s in ctx.rng.choice(GLYPHS)]
    return _strokes(ctx, name, out, h * stroke, slot, M)


def rune_ring(ctx, name, r, h, slot, M, a0=0.0, a1=2 * pi, spacing=1.2, stroke=.13):
    u = h / 3
    count = max(1, int((a1 - a0) * r / (h * spacing)))
    out = []
    for i in range(count):
        a = a0 + (a1 - a0) * (i + .5) / count
        for s in ctx.rng.choice(GLYPHS):
            line = []
            for x, z in s:
                lx, rr = (x - 1) * u, r + z * u - h / 2
                line.append((cos(a) * rr + sin(a) * lx, sin(a) * rr - cos(a) * lx))
            out.append(line)
    return _strokes(ctx, name, out, h * stroke, slot, M)


def leaf(ctx, name, length, width, slot, M, thick=.35):
    """中央に稜のある葉。原点から +X へ伸びる。"""
    n = 7
    verts, faces = [], []
    for i in range(n + 1):
        t = i / n
        w = width / 2 * sin(pi * t ** .75) * (1 - .25 * t)
        bend = .12 * length * sin(pi * t)
        verts += [(t * length, 0, bend - w), (t * length, -w * thick * 2, bend), (t * length, 0, bend + w)]
    for i in range(n):
        a, b = i * 3, (i + 1) * 3
        faces += [(a, b, b + 1, a + 1), (a + 1, b + 1, b + 2, a + 2)]
    return G.from_pydata(ctx, name, verts, faces, slot, M)


def scroll(ctx, name, size, slot, M, thick=.05, turns=1.35):
    """唐草の 1 単位。原点から右上へ伸びて巻く。size はおよその幅。"""
    s = size
    stem = P.spline([(0, 0), (.28 * s, .02 * s), (.52 * s, .16 * s), (.70 * s, .34 * s)], 6)
    curl = P.spiral(.52 * s, .40 * s, .19 * s, .035 * s, -.32, turns, 26)
    line = stem[:-1] + curl
    path = [(x, 0, z) for x, z in line]
    G.tube(ctx, name, path, lambda t: thick * s * (1.05 - .7 * t), slot, seg=6, flat=.75, M=M)
    end = curl[-1]
    G.dome(ctx, name + "_eye", thick * s * 1.1, thick * s * 1.0, slot, 8, 2, M @ G.T(end[0], 0, end[1]) @ G.R("X", 90))
    for t, ang, ln in ((.30, -38, .30), (.42, 62, .24), (.62, -20, .26)):
        x, z = line[int(t * len(stem))]
        leaf(ctx, name + "_leaf", ln * s, ln * s * .62, slot, M @ G.T(x, 0, z) @ G.R("Y", -ang))


@component("detail.scroll_panel", "1.0.0", "detail", ["slot_cabinet", "chest", "ornament", "furniture"], "左右対称の唐草パネル",
           {"width": (0.5, .1, 3.0, "幅"), "thick": (.05, .02, .12, "太さ")})
def scroll_panel_component(ctx, width, thick):
    ctx.node("Shell")
    scroll_pair(ctx, "scroll", width, "accent", Matrix(), thick)


def scroll_pair(ctx, name, width, slot, M, thick=.05, down=True):
    """中央から左右へ広がる唐草。"""
    for sx in (1, -1):
        for sz in ((1, -1) if down else (1,)):
            scroll(ctx, name, width / 2 * .95, slot, M @ G.S(sx, 1, sz), thick)
    G.brilliant(ctx, name + "_boss", width * .045, width * .04, slot, 8, M)


def panel(ctx, name, outline, y, slot_panel, slot_frame, frame=.03, depth=.02, recess=.012, style="ogee", holes=(), M=None):
    """枠つきの鏡板。y は枠の取り付け面。"""
    G.prism(ctx, name, outline, y + recess, y + recess + .02, slot_panel, holes=holes, bev=.002, M=M)
    G.molding(ctx, name + "_frame", P.offset(P.ccw(outline), -.002), G.frame_profile(frame, depth, y + recess, style), slot_frame, M=M)


def gear(ctx, name, r, thick, teeth, slot, M, spokes=5, hub=.22, depth=None, bev=.0025):
    d = depth or r * .16
    rim = r - d
    holes = P.spoke_holes(spokes, r * (hub + .08), rim * .80, r * .13, 7) if spokes else []
    G.prism(ctx, name, P.gear(teeth, r, d), -thick / 2, thick / 2, slot, holes=holes, bev=min(bev, r * .03), segs=1, M=M)
    prof = [(r * hub, -thick * .9), (r * hub, thick * .7), (r * hub * .8, thick * .9), (r * hub * .5, thick * .9), (r * hub * .4, thick * 1.15), (0, thick * 1.2)]
    G.lathe(ctx, name + "_hub", prof, slot, 16, M @ G.R("X", 90))


@component("detail.gear", "1.0.0", "detail", ["slot_cabinet", "machine", "weapon"], "肉抜きした歯車",
           {"radius": (.2, .02, 1.5, "半径"), "teeth": (24, 8, 96, "歯の数"), "spokes": (5, 0, 12, "腕の数")})
def gear_component(ctx, radius, teeth, spokes):
    ctx.node("Shell")
    gear(ctx, "gear", radius, radius * .2, teeth, "metal", Matrix(), spokes)


@component("detail.rivet_path", "1.0.0", "geometry_nodes", ["slot_cabinet", "machine", "armor", "chest"], "鋲の列（Geometry Nodes）",
           {"spacing": (.05, .005, .5, "間隔"), "radius": (.008, .001, .05, "半径")})
def rivet_component(ctx, spacing, radius):
    ctx.node("Shell")
    G.gn_rivets(ctx, "rivets", [(x, 0, z) for x, z in P.rrect(.6, .4, .05)], "metal", spacing, radius, closed=True)
