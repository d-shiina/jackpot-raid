"""遺跡の背景と小物の部品を作り、1 つの GLB にまとめる。

使い方: python3 tools/blender/build_props.py [出力.glb] [名前 名前 …]   （要 bpy numpy。名前を渡すとその部品だけ）
既定の出力は assets/models/props/props.glb。その後 Godot で --import。

ゲームからは PropLib.place(親, &"pillar", 位置) のように名前で置く。材質は名前（stone・wood・brass …）で PropLib が割り当てる。
座標は Godot と同じ（Y が上、手前が +Z、m）。どの部品も足元の中心が原点。
"""
import math
import os
import sys

import bpy
from mathutils import Vector
from mathutils.noise import noise as pnoise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from prop_kit import Prop, export, rot  # noqa: E402

ST = (.77, .735, .65)       # 日なたの石
ST2 = (.70, .69, .63)       # 少し沈んだ石
ST3 = (.58, .60, .57)       # 地の石
WOOD = (.60, .42, .27)
WOOD_D = (.44, .29, .18)
BRASS = (.86, .66, .34)
BRASS_D = (.62, .45, .24)
GOLD = (1.0, .79, .32)
IRON = (.34, .36, .40)
TEAL = (.18, .82, .74)
NAVY = (.20, .25, .52)
NAVY_D = (.13, .16, .36)
PURPLE = (.40, .27, .62)
CREAM = (.90, .84, .70)
LEATHER = (.46, .28, .17)
ROPE = (.74, .60, .38)
CRY_P = (.62, .36, .92)
CRY_T = (.42, .93, .90)

PROPS = {}


def prop(seed=1, **kw):
    def deco(fn):
        def make():
            p = Prop(fn.__name__, seed, **kw)
            fn(p)
            return p
        PROPS[fn.__name__] = make
        return fn
    return deco


def lerp(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def vary(p, c, k=.08):
    q = 1 + (p.rng.random() - .5) * 2 * k
    return tuple(x * q for x in c)


# ---- 石積みの道具 ----

def courses(p, w, h, d, x0=0.0, z=0.0, row=.5, col=.95, top=None, skip=None, color=ST, rough=.018, bevel=.045, y0=0.0):
    """石積みの壁。top(x) は崩れた上端の高さ、skip(x, y) が真の石は積まない。"""
    y, k = y0, 0
    while y < h - .05:
        rh = min(row * p.rng.uniform(.88, 1.12), h - y)
        x = -w / 2 - (col * .5 if k % 2 else 0)
        while x < w / 2 - .02:
            bw = col * p.rng.uniform(.75, 1.3)
            a, b = max(x, -w / 2), min(x + bw, w / 2)
            if w / 2 - b < .22:
                b = w / 2
            cx, cy = (a + b) / 2, y + rh / 2
            if b - a > .12 and not (top and y + rh * .6 > top(cx + x0)) and not (skip and skip(cx + x0, cy)):
                p.block((b - a - .014, rh - .014, d + p.rng.uniform(-.05, .05)), (cx + x0, cy, z + p.rng.uniform(-.02, .02)),
                        (0, p.rng.uniform(-.8, .8), p.rng.uniform(-.5, .5)), color=vary(p, color), rough=rough, bevel=bevel)
            x = b if b == w / 2 else x + bw
        y += rh
        k += 1


def voussoirs(p, rad, th, d, n, cx=0.0, cy=0.0, z=0.0, a0=0, a1=180, color=ST, gap=.012, missing=()):
    for i in range(n):
        if i in missing:
            continue
        a = math.radians(a0 + (a1 - a0) * (i + .5) / n)
        w = (rad + th / 2) * math.radians(abs(a1 - a0)) / n
        key = .06 if n % 2 and i == n // 2 else 0
        p.block((w - gap, th + key * 2, d + key), (cx + math.cos(a) * (rad + th / 2 + key * .6), cy + math.sin(a) * (rad + th / 2 + key * .6), z),
                (0, 0, math.degrees(a) - 90), color=vary(p, color), rough=.012, taper=1.0 + th / (rad + th) * .5)


def rubble(p, n, area, size, color=ST2, y=0.0):
    for _ in range(n):
        s = p.rng.uniform(*size)
        x, z = p.rng.uniform(-1, 1) * area[0], p.rng.uniform(-1, 1) * area[1]
        if p.rng.random() < .55:
            p.block((s * 1.3, s * .8, s), (x, y + s * .3, z), (p.rng.uniform(-25, 25), p.rng.random() * 360, p.rng.uniform(-25, 25)), color=vary(p, color, .12), rough=s * .06, bevel=s * .08)
        else:
            p.rock((s * 1.3, s * .9, s), (x, y + s * .3, z), color=vary(p, color, .12), points=12)


GLYPH = {"glow_teal": TEAL, "glow_warm": (1, .50, .14), "glow_purple": (.86, .62, 1), "gold": GOLD}


def glyph_line(p, pts, z, w=.05, mat="glow_teal"):
    """刻まれた回路（折れ線）。XY 面、手前向き。"""
    for a, b in zip(pts, pts[1:]):
        a, b = Vector((*a, z)), Vector((*b, z))
        d = b - a
        p.block((d.length + w, w, .02), (a + b) / 2, (0, 0, math.degrees(math.atan2(d.y, d.x))), mat=mat, color=GLYPH[mat], bevel=.0, jitter=0)


def moss_skirt(p, w, d, n=8, y=0.0):
    pass


# ---- 柱・門・壁 ----

def fluted(a, t, r):
    return r * (1 - .045 * (0.5 + .5 * math.cos(a * 12)) ** 2)


def column_base(p, r=.42):
    p.block((r * 3.0, .26, r * 3.0), (0, .13, 0), color=ST2, rough=.02, bevel=.05)
    p.lathe([(r * 1.32, .26), (r * 1.36, .33), (r * 1.3, .42), (r * 1.12, .47), (r * 1.1, .54)], 20, color=ST)


def drums(p, y, h, r, n, tilt=.4, broken=False):
    for i in range(n):
        dh = h / n
        rr = r * (1 - .10 * (i + .5) / n)
        p.lathe([(rr - .035, 0), (rr, .035), (rr * .995, dh - .04), (rr - .035, dh - .005)], 24, (p.rng.uniform(-.012, .012), y + i * dh, p.rng.uniform(-.012, .012)),
                (p.rng.uniform(-tilt, tilt), p.rng.random() * 360, p.rng.uniform(-tilt, tilt)), color=vary(p, ST), shape=fluted)


@prop(3)
def pillar(p):
    """縦溝の入った円柱。高さ 5m。"""
    column_base(p)
    drums(p, .54, 3.7, .42, 4)
    p.lathe([(.40, 4.24), (.47, 4.30), (.42, 4.36), (.44, 4.42), (.60, 4.58), (.62, 4.62)], 20, color=ST)
    p.block((1.32, .22, 1.32), (0, 4.73, 0), color=ST2, rough=.02)
    p.block((1.12, .16, 1.12), (0, 4.92, 0), (0, 3, 0), color=ST, rough=.03)


@prop(5)
def pillar_broken(p):
    """上が折れた円柱。高さ約 3.2m、足元に破片。"""
    column_base(p)
    drums(p, .54, 1.9, .42, 2)
    p.lathe([(.36, 2.44), (.40, 2.48), (.39, 2.9)], 24, color=ST, shape=fluted, cap=False)
    # 折れ口
    vs = lambda a, t, r: r * (1 - .045 * (0.5 + .5 * math.cos(a * 12)) ** 2)
    p.push((0, 2.9, 0))
    n = 24
    hs = [.02 + .55 * max(0, pnoise(Vector((math.cos(math.tau * i / n) * 1.3, math.sin(math.tau * i / n) * 1.3, 4))) + .25) for i in range(n)]
    pts = [(math.sin(math.tau * i / n) * vs(math.tau * i / n, 0, .39), 0, math.cos(math.tau * i / n) * vs(math.tau * i / n, 0, .39)) for i in range(n)]
    up = [(x * .97, hs[i], z * .97) for i, (x, _, z) in enumerate(pts)]
    p.add(pts + up + [(0, .02, 0)], [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)] + [[n + i, n + (i + 1) % n, 2 * n] for i in range(n)], "stone", ST)
    p.pop()
    p.push((.95, .30, .35), (90, 35, 8))
    p.lathe([(.33, -.4), (.37, -.36), (.36, .34), (.31, .42)], 20, color=ST2, shape=fluted)
    p.pop()
    rubble(p, 7, (.95, .8), (.14, .34))


@prop(7)
def pillar_glyph(p):
    """四角い柱。正面に回路が青緑に光る。高さ 5m。"""
    p.block((1.3, .3, 1.3), (0, .15, 0), color=ST2, rough=.02, bevel=.06)
    p.block((1.08, .22, 1.08), (0, .40, 0), color=ST, rough=.015)
    y = .51
    for i in range(5):
        h = [.78, .82, .74, .80, .72][i]
        p.block((.84, h - .012, .84), (0, y + h / 2, 0), (0, p.rng.uniform(-1, 1), 0), color=vary(p, ST), rough=.014, bevel=.05)
        y += h
    p.block((1.04, .2, 1.04), (0, y + .10, 0), color=ST, rough=.02)
    p.block((1.24, .24, 1.24), (0, y + .32, 0), color=ST2, rough=.03, bevel=.06)
    p.block((.8, .2, .8), (.02, y + .53, 0), (0, 6, 0), color=ST2, rough=.05)
    z = .432
    glyph_line(p, [(0, .9), (0, 1.7), (-.18, 1.9), (-.18, 2.5), (0, 2.7), (0, 3.9)], z)
    glyph_line(p, [(.18, 1.2), (.18, 2.1), (0, 2.3)], z, .035)
    glyph_line(p, [(.18, 3.6), (.18, 3.0), (0, 2.85)], z, .035)
    for q in ((0, .9), (.18, 1.2), (.18, 3.6), (0, 3.9)):
        p.block((.12, .12, .025), (*q, z), (0, 0, 45), mat="glow_teal", color=TEAL, bevel=0)


@prop(11)
def arch_gate(p):
    """崩れたアーチ門。幅 6.4m、高さ約 6m。"""
    for s, h in ((-1, 3.0), (1, 3.0)):
        courses(p, 1.3, h, 1.2, x0=2.35 * s, row=.6, col=.9)
        p.block((1.6, .28, 1.5), (2.35 * s, h + .13, 0), color=ST2, rough=.03)
    voussoirs(p, 1.72, .72, 1.1, 13, cy=3.27, missing=(3,))
    top = lambda x: 5.75 + .55 * pnoise(Vector((x * .8, 2, 0))) - (1.6 if x > 1.6 else 0) - max(0, x - .6) * .5
    courses(p, 5.7, 6.3, .9, row=.48, col=.9, y0=3.4, top=top, skip=lambda x, y: math.hypot(x, y - 3.27) < 2.42 or y < 3.45)
    glyph_line(p, [(-2.35, .5), (-2.35, 2.5)], .64)
    glyph_line(p, [(2.35, .5), (2.35, 2.5)], .64)
    rubble(p, 9, (2.6, 1.3), (.2, .55))


@prop(13)
def wall_ruin(p):
    """上が崩れた石積みの壁。幅 4m、高さ最大 3.4m。"""
    top = lambda x: 2.5 + 1.1 * pnoise(Vector((x * .55, 8.3, 0))) + .5 * math.sin(x * 1.3 + 1)
    courses(p, 4.0, 3.6, .7, row=.46, col=.9, top=top)
    rubble(p, 6, (1.9, .75), (.15, .36))


@prop(17)
def wall_low(p):
    """低い崩れた壁。幅 3m、高さ約 1m。"""
    top = lambda x: .95 + .5 * pnoise(Vector((x * .9, 3.1, 0))) - max(0, x - .5) * .45
    courses(p, 3.0, 1.4, .6, row=.38, col=.75, top=top)
    rubble(p, 5, (1.5, .6), (.12, .30))


@prop(19)
def wall_arch(p):
    """アーチの開いた回廊の壁。幅 5m、高さ 5.6m。横につなげられる。"""
    hole = lambda x, y: abs(x) < 1.42 + .52 and y < 2.75 or math.hypot(x, y - 2.7) < 1.98
    for s in (-1, 1):
        courses(p, 1.05, 2.7, .95, x0=1.95 * s, row=.52, col=.8)
        p.block((1.2, .2, 1.1), (1.95 * s, 2.78, 0), color=ST2, rough=.02)
    voussoirs(p, 1.42, .52, .92, 11, cy=2.86)
    courses(p, 5.0, 5.05, .78, row=.44, col=.9, y0=2.9, skip=lambda x, y: math.hypot(x, y - 2.86) < 2.0)
    for i in range(5):
        p.block((.985, .24, 1.12), (-2 + i, 5.17, 0), color=vary(p, ST2), rough=.02)
    for i in range(5):
        if i != 3:
            p.block((.55, .36, .8), (-2 + i, 5.46, 0), (0, p.rng.uniform(-3, 3), 0), color=vary(p, ST), rough=.03)


@prop(23)
def rubble_a(p):
    rubble(p, 14, (.9, .7), (.18, .5))
    p.block((.9, .42, .5), (-.2, .24, .1), (8, 24, 6), color=ST, rough=.04, bevel=.06)


@prop(29)
def rubble_b(p):
    p.push((-.3, .33, 0), (82, 60, 0))
    p.lathe([(.35, -.7), (.40, -.65), (.39, .6), (.33, .7)], 24, color=ST, shape=fluted)
    p.pop()
    rubble(p, 10, (1.1, .7), (.15, .45))


@prop(31)
def rubble_c(p):
    p.rock((1.5, 1.0, 1.1), (0, .36, 0), color=ST2, points=20)
    rubble(p, 11, (1.1, .9), (.14, .42))


@prop(37)
def rock_a(p):
    p.rock((1.6, 1.3, 1.3), (0, .45, 0), color=ST3, points=22)
    p.rock((.8, .7, .8), (.8, .22, .3), color=ST3, points=16)


@prop(41)
def rock_b(p):
    p.rock((1.1, 2.0, 1.0), (0, .75, 0), color=ST3, points=22)
    p.rock((.9, 1.0, .8), (-.6, .3, .2), color=ST3, points=16)
    p.rock((.5, .5, .5), (.5, .15, .45), color=ST2, points=12)


@prop(43)
def pebbles(p):
    for _ in range(9):
        s = p.rng.uniform(.06, .16)
        p.rock((s * 1.4, s * .8, s), (p.rng.uniform(-.6, .6), s * .25, p.rng.uniform(-.5, .5)), color=vary(p, ST2, .15), points=9)


# ---- 床・段 ----

@prop(47, ao=.25)
def floor_tile(p):
    """石畳 8×8m。四方につなげられる。上面が y=0。"""
    z = -4.0
    rows = [.62, .74, .58, .70, .66, .78, .60, .68, .72, .64, .70, .58]
    k = 8.0 / sum(rows)
    for j, r in enumerate(rows):
        r *= k
        off = p.rng.uniform(0, .9)
        xs = [off]
        while xs[-1] < 8.0 + off - 1.5:
            xs.append(xs[-1] + p.rng.uniform(.62, 1.35))
        xs[-1:] = [(xs[-2] + 8.0 + off) / 2] if 8.0 + off - xs[-1] < .5 else [xs[-1]]
        xs.append(8.0 + off)
        for a, b in zip(xs, xs[1:]):
            dy = p.rng.uniform(-.03, .012) - (.05 if p.rng.random() < .06 else 0)
            p.block((b - a - .035, .22, r - .035), ((a + b) / 2 - 4.0, -.11 + dy, z + r / 2), (p.rng.uniform(-.9, .9), 0, p.rng.uniform(-.7, .7)),
                    color=vary(p, ST, .10), rough=.014, bevel=.035)
        z += r
    p.add([(-4, -.09, 4), (4, -.09, 4), (4, -.09, -4), (-4, -.09, -4)], [[0, 1, 2, 3]], "soil", (.42, .46, .28))


@prop(53)
def steps(p):
    """石の階段 4 段。幅 3.6m、奥行き 2m、高さ 1m。"""
    for i in range(4):
        x = -1.8
        while x < 1.79:
            w = min(p.rng.uniform(.8, 1.5), 1.8 - x)
            if 1.8 - x - w < .4:
                w = 1.8 - x
            p.block((w - .02, .25, .56), (x + w / 2, .125 + .25 * i, .75 - .5 * i), color=vary(p, ST), rough=.014, bevel=.04)
            p.block((w - .02, .25 * i + .01, .5), (x + w / 2, .125 * i, .72 - .5 * i), color=ST2, bevel=.0) if i else None
            x += w


@prop(59)
def dais(p):
    """八角の壇 3 段。直径 4.8m、高さ 0.75m。上段の縁に回路。"""
    for i in range(3):
        R = 2.4 - .45 * i
        for k in range(8):
            a = 45 * k + 22.5
            ap = R * math.cos(math.radians(22.5))
            side = 2 * R * math.sin(math.radians(22.5))
            for h in (-1, 1):
                p.push((0, .25 * i, 0), (0, a, 0))
                p.block((side / 2 + .02, .25, .62), (h * side / 4, .125, ap - .31), color=vary(p, ST), rough=.012, bevel=.04)
                p.pop()
    p.lathe([(1.2, .5), (1.2, .74), (0, .745)], 8, r=(0, 22.5, 0), color=ST2)
    p.lathe([(1.18, .747), (1.12, .752)], 32, mat="glow_teal", color=TEAL, cap=False)


@prop(61)
def plinth(p):
    """台座。幅 1.1m、高さ 0.7m。"""
    p.block((1.2, .18, 1.2), (0, .09, 0), color=ST2, rough=.015)
    p.block((.92, .36, .92), (0, .36, 0), color=ST, rough=.012)
    p.block((1.12, .17, 1.12), (0, .62, 0), color=ST2, rough=.018)
    glyph_line(p, [(-.25, .36), (.25, .36)], .468, .04)


# ---- 歯車・扉 ----

@prop(67, ground=False)
def gear_a(p):
    """歯車。直径 2m、軸は Z、中心が原点。"""
    p.gear(1.0, 16, .24, hole=.70, spokes=6)


@prop(71, ground=False)
def gear_b(p):
    """小さい歯車。直径 2m、歯が粗い。"""
    p.gear(1.0, 10, .30, hole=.62, spokes=4, depth=.20, color=BRASS_D)


@prop(73, ground=False, ao=1.2)
def gear_giant(p):
    """背景の巨大な歯車。直径 9m。地面へ半分沈めて置く。中心が原点。"""
    p.gear(4.5, 22, .9, hole=.74, spokes=8, depth=.13, color=(.62, .52, .36))
    p.ring(2.0, .16, r=(90, 0, 0), n=32, sides=6, color=(.66, .54, .34))
    for i in range(16):
        a = math.tau * i / 16
        p.lathe([(.13, 0), (.12, .08), (.0, .13)], 6, (math.cos(a) * 3.65, math.sin(a) * 3.65, .45), (90, 0, 0), mat="brass", color=BRASS, cap=False)


@prop(79, ground=False, ao=.9)
def seal_disc(p):
    """封印の扉の中央。直径 4.4m、中心が原点。環が重なり、鋲と放射の飾り。"""
    p.lathe([(2.1, -.2), (2.1, 0), (0, 0)], 48, r=(90, 0, 0), mat="brass", color=(.20, .38, .37), cap=False)
    p.ring(2.05, .15, r=(90, 0, 0), n=56, sides=8, color=BRASS)
    p.ring(1.55, .07, (0, 0, .04), (90, 0, 0), n=48, sides=6, color=BRASS)
    p.ring(1.0, .10, (0, 0, .05), (90, 0, 0), n=40, sides=6, color=BRASS)
    for i in range(24):
        a = math.tau * i / 24
        p.block((.30, .07, .06), (math.cos(a) * 1.8, math.sin(a) * 1.8, .04), (0, 0, math.degrees(a)), mat="brass", color=BRASS_D, bevel=.015)
    for i in range(8):
        a = 45 * i + 22.5
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        p.block((.5, .16, .12), (c * 1.28, s * 1.28, .05), (0, 0, a), mat="brass", color=BRASS, bevel=.03)
        p.block((.13, .13, .05), (c * 1.55, s * 1.55, .13), (0, 0, a + 45), mat="glow_teal", color=TEAL, bevel=.0)
    for i in range(6):
        a = 60 * i
        p.push((0, 0, .06), (0, 0, a))
        p.add([(.42, -.10, 0), (.98, -.03, 0), (.98, .03, 0), (.42, .10, 0), (.5, 0, .1), (.96, 0, .05)], [[0, 1, 5, 4], [4, 5, 2, 3], [0, 4, 3]], "brass", GOLD)
        p.pop()
    p.lathe([(.52, 0), (.50, .14), (.38, .20), (.36, .12)], 24, r=(90, 0, 0), mat="brass", color=GOLD, cap=False)


@prop(83, ao=.9)
def seal_gate(p):
    """封印の間の門構え（扉の円盤と歯車は別部品）。幅 11m、高さ 8m。中央の穴は半径 2.35m、中心の高さ 3.6m。"""
    courses(p, 9.0, 7.0, 1.3, row=.62, col=1.25, z=-.3, skip=lambda x, y: math.hypot(x, y - 3.6) < 2.62)
    voussoirs(p, 2.3, .55, 1.5, 24, cy=3.6, a0=0, a1=360)
    for s in (-1, 1):
        y = .0
        p.block((1.7, .5, 2.0), (4.7 * s, .25, .1), color=ST2, rough=.03, bevel=.07)
        for i in range(8):
            p.block((1.25, .82, 1.55), (4.7 * s, .5 + .41 + .83 * i, .1), (0, p.rng.uniform(-.7, .7), 0), color=vary(p, ST), rough=.018, bevel=.06)
        p.block((1.6, .3, 1.9), (4.7 * s, 7.29, .1), color=ST2, rough=.03)
        p.block((1.9, .34, 2.1), (4.7 * s, 7.6, .1), color=ST, rough=.03, bevel=.07)
        glyph_line(p, [(4.7 * s, 1.0), (4.7 * s, 2.6), (4.7 * s - .25, 2.9), (4.7 * s - .25, 4.0), (4.7 * s, 4.3), (4.7 * s, 6.6)], .89, .08)
        glyph_line(p, [(4.7 * s + .28, 1.6), (4.7 * s + .28, 3.3), (4.7 * s, 3.6)], .89, .05)
    for i in range(8):
        p.block((1.02, .42, 1.9), (-3.6 + 1.03 * i, 7.2, -.2), color=vary(p, ST2), rough=.025, bevel=.06)
    for i in range(6):
        p.block((.8, .5, 1.3), (-3.3 + 1.32 * i, 7.65, -.2), (0, p.rng.uniform(-3, 3), 0), color=vary(p, ST), rough=.04, bevel=.06)


# ---- 野営地 ----

def tent_side(s):
    def fn(u, v):
        z = -1.25 + 2.5 * u
        sag = .10 * math.sin(math.pi * u)
        t = v
        x = s * (.05 + 1.28 * t + .18 * t * t)
        y = 1.95 - sag - 1.95 * t + .16 * math.sin(math.pi * t) * -1
        x += s * .05 * math.sin(u * math.pi * 4) * t
        return (x, max(y, .02), z * (1 + .10 * t))
    return fn


def tent_col(u, v):
    if v > .90 or u < .05 or u > .95:
        return (.86, .66, .30)
    if .78 < v < .83:
        return (.86, .66, .30)
    return lerp(NAVY, (.26, .33, .62), .5 + .5 * math.sin(u * 25)) if False else lerp((.27, .33, .62), NAVY, v)


@prop(89, ao=.8)
def tent(p):
    """三角の天幕。間口が +Z。幅 3m、奥行き 2.5m、高さ 2m。"""
    for s in (-1, 1):
        p.sheet(tent_side(s), 20, 18, .035, "cloth", tent_col)
    # 奥の布
    p.sheet(lambda u, v: ((u - .5) * 2 * 1.35 * v, 1.9 - 1.88 * v, -1.2 - .12 * v), 8, 10, .03, "cloth", lambda u, v: NAVY_D)
    # 巻き上げた入口の布
    for s in (-1, 1):
        p.tube([(s * .10, 1.86, 1.27), (s * .52, 1.22, 1.33), (s * .92, .62, 1.38), (s * 1.28, .05, 1.40)], [.05, .10, .12, .07], 8, "cloth", (.30, .37, .66), lump=.35)
    # 支柱と綱と杭
    p.tube([(0, 1.98, -1.55), (0, 1.90, 0), (0, 1.98, 1.65)], [.045, .05, .045], 7, "wood", WOOD, lump=.15)
    for s in (-1, 1):
        p.tube([(s * .55, 0, 1.45), (-s * .10, 2.15, 1.42)], [.05, .04], 7, "wood", WOOD, lump=.2)
        p.tube([(s * .55, 0, -1.38), (-s * .10, 2.15, -1.35)], [.05, .04], 7, "wood", WOOD, lump=.2)
        for z in (1.2, -1.1):
            p.tube([(s * .8, .9, z), (s * 2.0, .02, z * 1.3)], .012, 5, "paint", ROPE)
            p.tube([(s * 1.98, .18, z * 1.3), (s * 2.05, -.05, z * 1.3)], [.035, .025], 6, "wood", WOOD_D)
    p.ring(.055, .025, (0, 1.96, 1.42), (90, 0, 0), n=10, sides=5, mat="paint", color=ROPE)
    # 中の敷物
    p.block((1.5, .10, 2.1), (0, .06, -.05), color=(.62, .30, .22), mat="cloth", bevel=.04)
    p.block((.9, .16, .4), (0, .18, -.85), color=CREAM, mat="cloth", bevel=.07, seg=2)


def bark(a, t, r):
    return r * (1 + .05 * math.sin(a * 7 + t * 3) + .03 * math.sin(a * 13 + t * 9))


def log(p, length, rad, pos, r, color=WOOD_D, sides=18):
    """丸太。軸は X。切り口に年輪。"""
    p.push(pos, r)
    p.lathe([(rad, -length / 2), (rad * 1.02, -length * .2), (rad * .97, length * .15), (rad, length / 2)], sides, r=(0, 0, 90), mat="bark", color=color, shape=bark, cap=False)
    for s in (-1, 1):
        rings = [(rad, 0), (rad * .93, .012), (rad * .70, .016), (rad * .66, .012), (rad * .42, .016), (rad * .38, .012), (.0, .018)]
        cs = [WOOD_D, (.80, .62, .40), (.82, .64, .42), (.62, .44, .27), (.84, .66, .44), (.62, .44, .27), (.70, .50, .31)]
        p.push((s * length / 2, 0, 0), (0, 0, -90 * s))
        p.lathe(rings, sides, mat="wood", color=lambda a, t: cs[min(int(round(t * 6)), 6)], shape=lambda a, t, q: bark(a, 0, q), cap=False)
        p.pop()
    p.pop()


@prop(97)
def log_seat(p):
    """丸太の腰かけ。長さ 1.9m。"""
    log(p, 1.9, .27, (0, .30, 0), (0, 0, 0))
    p.tube([(.35, .45, .10), (.42, .62, .22), (.40, .74, .26)], [.07, .05, .035], 7, "bark", WOOD_D, lump=.2)
    for x in (-.6, .65):
        p.rock((.34, .2, .5), (x, .07, .0), color=ST2, points=12)


@prop(101)
def campfire(p):
    """焚き火の石組みと薪（炎は別）。直径 1.9m。"""
    for i in range(11):
        a = math.tau * i / 11 + p.rng.uniform(-.08, .08)
        s = p.rng.uniform(.30, .44)
        p.rock((s * 1.2, s * .85, s), (math.sin(a) * .78, s * .26, math.cos(a) * .78), color=vary(p, ST2, .12), points=16, bevel=.08)
    for i in range(6):
        a = 60 * i + 14
        p.push((0, .0, 0), (0, a, 0))
        p.lathe([(.075, 0), (.08, .4), (.07, .85)], 9, (0, .06, .58), (-58, 0, 0), mat="bark", color=lerp(WOOD_D, (.12, .09, .08), .35), shape=bark, cap=True)
        p.pop()
    for i in range(4):
        a = 90 * i + 40
        p.push((0, .10, 0), (0, a, 0))
        log(p, .85, .07, (0, 0, .22), (0, 0, 6), (.20, .14, .11), 8)
        p.pop()
    p.lathe([(.55, .02), (.35, .09), (0, .12)], 14, mat="paint", color=(.17, .15, .15), cap=False)
    for i in range(12):
        a, q = p.rng.random() * math.tau, p.rng.uniform(.05, .42)
        s = p.rng.uniform(.06, .12)
        p.rock((s, s * .7, s), (math.sin(a) * q, .12, math.cos(a) * q), mat="glow_warm", color=(1, .42, .10), points=8)


@prop(103)
def pot_tripod(p):
    """三脚と吊り鍋。高さ 1.9m。"""
    for i in range(3):
        a = math.radians(120 * i + 30)
        p.tube([(math.sin(a) * .78, 0, math.cos(a) * .78), (-math.sin(a) * .09, 1.92, -math.cos(a) * .09)], [.045, .035], 7, "bark", WOOD, lump=.25)
    p.ring(.075, .03, (0, 1.72, 0), n=10, sides=5, mat="paint", color=ROPE)
    for i in range(7):
        p.ring(.032, .009, (0, 1.64 - i * .075, 0), (90, 90 * (i % 2), 0), n=8, sides=4, mat="iron", color=IRON, s=(1, 1, 1.3))
    p.lathe([(.0, .60), (.18, .62), (.30, .74), (.33, .88), (.29, 1.02), (.33, 1.06), (.30, 1.075), (.26, 1.0), (.0, .98)], 20, mat="iron", color=(.27, .28, .31), cap=False)
    p.lathe([(.27, 1.005), (0, 1.01)], 16, mat="paint", color=(.86, .56, .24), cap=False)
    p.tube([(-.31, 1.03, 0), (-.22, 1.13, 0), (0, 1.17, 0), (.22, 1.13, 0), (.31, 1.03, 0)], .014, 5, "iron", IRON)
    p.tube([(.10, 1.0, .05), (.30, 1.34, .14)], [.018, .016], 6, "wood", WOOD)


@prop(107)
def backpack(p):
    """革の背負い袋と寝袋。高さ 0.9m。"""
    sag = lambda a, t, r: r * (1 + .05 * math.sin(a * 2 + 1) + .03 * math.sin(a * 5 + t * 6))
    p.lathe([(.0, .0), (.30, .0), (.37, .10), (.38, .34), (.34, .56), (.24, .66), (.0, .68)], 18, mat="leather", color=LEATHER, shape=sag, cap=False, scale=(1.05, .75))
    p.sheet(lambda u, v: ((u - .5) * .74, .70 - .02 * math.cos(u * 6) - .42 * max(0, v - .35) ** 1.2, -.18 + .58 * min(v / .55, 1) - .02 * v), 8, 10, .04, "leather", lambda u, v: lerp(LEATHER, (.62, .40, .24), .4 + .3 * (v > .9)))
    for x in (-.17, .17):
        p.block((.07, .42, .03), (x, .42, .325), (4, 0, 0), mat="leather", color=(.32, .19, .12), bevel=.01)
        p.block((.10, .08, .04), (x, .38, .345), mat="brass", color=GOLD, bevel=.012)
    p.block((.34, .24, .14), (0, .17, .33), mat="leather", color=(.54, .34, .21), bevel=.05, seg=2)
    p.block((.15, .20, .30), (.42, .22, 0), mat="leather", color=(.54, .34, .21), bevel=.05, seg=2)
    roll(p, (0, .82, 0), .15, .92, (.80, .66, .42))


def roll(p, pos, rad, length, color):
    p.push(pos)
    p.lathe([(rad * .9, -length / 2), (rad, -length / 2 + .03), (rad * .93, -length * .2), (rad * 1.02, 0), (rad * .93, length * .2), (rad, length / 2 - .03), (rad * .9, length / 2)], 16, r=(0, 0, 90), mat="cloth", color=color)
    for s in (-1, 1):
        q = [((rad * .85 - rad * .8 * i / 26) * math.cos(i * .62), (rad * .85 - rad * .8 * i / 26) * math.sin(i * .62)) for i in range(27)]
        p.tube([(s * (length / 2 + .004), a, b) for a, b in q], rad * .075, 4, "cloth", tuple(k * .72 for k in color))
        p.ring(rad * 1.0, .022, (s * length * .2, 0, 0), (0, 0, 90), n=16, sides=5, mat="leather", color=(.34, .20, .12))
    p.pop()


@prop(109)
def bedroll(p):
    roll(p, (0, .19, 0), .19, 1.0, (.70, .34, .24))


@prop(113)
def crate(p):
    """木箱。0.8m。"""
    p.block((.70, .66, .70), (0, .37, 0), color=WOOD_D, mat="wood", bevel=.01)
    for s in (-1, 1):
        for i in range(4):
            y = .11 + .175 * i
            p.block((.74, .16, .04), (0, y, .36 * s), (0, 0, p.rng.uniform(-.6, .6)), mat="wood", color=vary(p, WOOD, .12), bevel=.012)
            p.block((.04, .16, .74), (.36 * s, y, 0), mat="wood", color=vary(p, WOOD, .12), bevel=.012)
        for t in (-1, 1):
            p.block((.11, .78, .11), (.35 * s, .39, .35 * t), mat="wood", color=vary(p, (.52, .35, .22), .08), bevel=.018)
        p.block((.86, .09, .05), (0, .38, .40 * s), (0, 0, 40), mat="wood", color=vary(p, (.54, .37, .23), .08), bevel=.014)
    for i in range(4):
        p.block((.19, .045, .82), (-.30 + .2 * i, .74, 0), mat="wood", color=vary(p, WOOD, .12), bevel=.012)


@prop(127)
def barrel(p):
    """樽。高さ 0.95m。"""
    stave = lambda a, t, r: r * (1 - .035 * (abs(math.sin(a * 7)) < .16))
    pr = [(.30, .0), (.36, .16), (.40, .36), (.41, .48), (.40, .60), (.36, .80), (.30, .95)]
    p.lathe(pr, 42, mat="wood", color=lambda a, t: tuple(k * (.86 + .22 * ((int(a / math.tau * 14) * 37 % 11) / 11)) for k in WOOD), shape=stave, cap=False)
    p.lathe([(.29, .90), (0, .90)], 18, mat="wood", color=WOOD_D, cap=False)
    for y, r in ((.13, .355), (.30, .395), (.66, .395), (.83, .355)):
        p.lathe([(r, y - .035), (r + .015, y - .03), (r + .015, y + .03), (r, y + .035)], 24, mat="iron", color=IRON, cap=False)


@prop(131)
def lantern(p):
    """置き行灯。高さ 0.75m。"""
    p.lathe([(.23, 0), (.24, .05), (.18, .09)], 8, mat="brass", color=BRASS)
    p.lathe([(.13, .10), (.15, .28), (.13, .46)], 8, mat="glow_warm", color=(1, .72, .30))
    for i in range(8):
        a = math.tau * (i + .5) / 8
        p.tube([(math.sin(a) * .18, .08, math.cos(a) * .18), (math.sin(a) * .20, .28, math.cos(a) * .20), (math.sin(a) * .17, .48, math.cos(a) * .17)], .014, 5, "brass", BRASS_D)
    p.ring(.195, .012, (0, .28, 0), n=16, sides=4, color=BRASS)
    p.lathe([(.21, .47), (.23, .50), (.15, .58), (.07, .62), (.08, .66), (.0, .68)], 8, mat="brass", color=BRASS)
    p.ring(.07, .012, (0, .73, 0), (90, 0, 0), n=14, sides=5, color=BRASS)


# ---- 宝物庫 ----

@prop(137, ground=True)
def chest_base(p):
    """宝箱の下の箱。幅 1.7m、奥行き 1.1m、高さ 0.8m。"""
    p.block((1.56, .66, .96), (0, .42, 0), mat="paint", color=(.12, .34, .34), bevel=.02)
    for x in (-.52, 0, .52):
        p.block((.40, .40, .03), (x, .42, .485), mat="gold", color=lerp(GOLD, BRASS, .35), bevel=.012)
        p.block((.18, .18, .03), (x, .42, .505), (0, 0, 45), mat="brass", color=BRASS_D, bevel=.01)
    for y, h in ((.10, .16), (.74, .12)):
        p.block((1.70, h, 1.08), (0, y, 0), mat="gold", color=GOLD, bevel=.03)
    for s in (-1, 1):
        for t in (-1, 1):
            p.block((.17, .80, .17), (.77 * s, .42, .46 * t), mat="gold", color=GOLD, bevel=.035)
            p.lathe([(.12, 0), (.13, .05), (.09, .10)], 10, (.77 * s, -.0, .46 * t), mat="brass", color=BRASS_D)
        p.block((.10, .56, .05), (.27 * s, .42, .50), mat="gold", color=GOLD, bevel=.015)
        p.ring(.13, .024, (.82 * s, .46, 0), (0, 0, 80 * s), n=16, sides=6, mat="gold", color=GOLD)
    for x in (-.77, -.27, .27, .77):
        for y in (.10, .74):
            p.ball(.028, (x, y, .56), (1, 1, .6), rings=4, sides=8, mat="gold", color=(1, .88, .5))
    coin_heap(p, (0, .66, 0), .72, .42, .20, 60)


def coin(p, pos, r, rad=.075):
    p.lathe([(rad * .82, -.012), (rad, -.007), (rad, .007), (rad * .82, .012), (rad * .74, .006), (0, .006)], 9, pos, r, mat="gold", color=vary(p, GOLD, .10), cap=False)


def coin_heap(p, pos, rx, rz, h, n):
    p.push(pos)
    p.lathe([(1.0, 0), (.8, h * .45), (.5, h * .8), (.0, h)], 18, mat="gold", color=(.86, .62, .20), cap=False, scale=(rx, rz), shape=lambda a, t, r: r * (1 + .06 * math.sin(a * 5 + t * 9)))
    for _ in range(n):
        a, q = p.rng.random() * math.tau, math.sqrt(p.rng.random())
        y = h * max(0, 1 - q ** 1.5) + .012
        coin(p, (math.sin(a) * q * rx, y, math.cos(a) * q * rz), (p.rng.uniform(-38, 38), p.rng.random() * 360, p.rng.uniform(-38, 38)))
    p.pop()


@prop(139, ground=False)
def chest_lid(p):
    """宝箱のふた。原点は後ろの蝶番。閉じた姿勢。"""
    p.push((0, 0, .5))
    def half(rad, x0, x1, mat, col, n=14):
        vs, fs = [], []
        for x in (x0, x1):
            for q in (rad, rad - .06):
                for i in range(n + 1):
                    a = math.pi * i / n
                    vs.append((x, math.sin(a) * q * .86, math.cos(a) * q))
        w = n + 1
        for i in range(n):
            fs += [[i, i + 1, 2 * w + i + 1, 2 * w + i], [w + i + 1, w + i, 3 * w + i, 3 * w + i + 1], [i + 1, i, w + i, w + i + 1], [2 * w + i, 2 * w + i + 1, 3 * w + i + 1, 3 * w + i]]
        fs += [[0, 2 * w, 3 * w, w], [n, w + n, 3 * w + n, 2 * w + n]]
        p.add(vs, fs, mat, col)
    half(.49, -.78, .78, "gold", lerp(GOLD, BRASS, .35))
    for x in (-.77, -.27, .27, .77):
        half(.54, x - .075, x + .075, "gold", GOLD)
        for i in range(5):
            a = math.pi * (i + .5) / 5
            p.ball(.028, (x, math.sin(a) * .545 * .86, math.cos(a) * .545), rings=4, sides=8, mat="gold", color=(1, .88, .5))
    for s in (-1, 1):
        vs = [(s * .74, 0, 0)] + [(s * .74, math.sin(math.pi * i / 14) * .47 * .86, math.cos(math.pi * i / 14) * .47) for i in range(15)]
        p.add(vs, [[0, i + 1, i + 2] if s < 0 else [0, i + 2, i + 1] for i in range(14)], "paint", (.12, .34, .34))
        p.add(vs, [[0, i + 2, i + 1] if s < 0 else [0, i + 1, i + 2] for i in range(14)], "paint", (.12, .34, .34))
    p.block((1.70, .10, .12), (0, .05, .50), mat="gold", color=GOLD, bevel=.025)
    p.block((.30, .34, .09), (0, .02, .56), mat="gold", color=GOLD, bevel=.04)
    p.block((.15, .15, .06), (0, .03, .605), (0, 0, 45), mat="crystal_teal", color=CRY_T, bevel=.03)
    p.pop()


@prop(149)
def coin_pile(p):
    """金貨の山。直径 1.3m。"""
    coin_heap(p, (0, 0, 0), .62, .52, .30, 90)
    for i in range(10):
        a = p.rng.random() * math.tau
        coin(p, (math.sin(a) * .78, .012, math.cos(a) * .68), (0, 0, 0))


@prop(151)
def coins_scatter(p):
    for i in range(16):
        coin(p, (p.rng.uniform(-.8, .8), .014, p.rng.uniform(-.6, .6)), (p.rng.uniform(-4, 4), 0, 0))
    for x in (-.35, .2, .5):
        for i in range(p.rng.randint(3, 7)):
            coin(p, (x + p.rng.uniform(-.01, .01), .014 + .025 * i, .1 * x), (0, 0, 0))


def vase_col(base, band, y0, y1, zig=8):
    def f(a, t):
        if y0 < t < y1:
            k = (t - y0) / (y1 - y0)
            tri = abs(((a / math.tau * zig) % 1) * 2 - 1)
            if k < .10 or k > .90:
                return (.93, .76, .40)
            return band if tri > k else base
        return base
    return f


@prop(157)
def vase_a(p):
    """幾何学模様の壺。高さ 1m。"""
    pr = [(.17, 0), (.20, .03), (.27, .13), (.36, .27), (.42, .40), (.44, .50), (.43, .58), (.39, .67), (.32, .75), (.23, .81), (.19, .85), (.19, .89), (.25, .94), (.26, .97), (.23, .985), (.17, .95), (.15, .85)]
    dense = [(a[0] + (b[0] - a[0]) * k / 4, a[1] + (b[1] - a[1]) * k / 4) for a, b in zip(pr, pr[1:]) for k in range(4)] + [pr[-1]]
    p.lathe(dense, 64, mat="ceramic", color=vase_col((.84, .74, .58), (.17, .52, .56), .22, .58), cap=False)


@prop(163)
def vase_b(p):
    """取っ手のある細い壺。高さ 1.25m。"""
    pr = [(.16, 0), (.19, .04), (.14, .10), (.20, .22), (.31, .42), (.35, .58), (.33, .72), (.24, .84), (.14, .92), (.12, 1.02), (.13, 1.14), (.19, 1.21), (.19, 1.25), (.12, 1.20), (.10, 1.05)]
    dense = [(a[0] + (b[0] - a[0]) * k / 4, a[1] + (b[1] - a[1]) * k / 4) for a, b in zip(pr, pr[1:]) for k in range(4)] + [pr[-1]]
    p.lathe(dense, 60, mat="ceramic", color=vase_col((.24, .50, .54), (.90, .80, .60), .28, .52, 10), cap=False)
    for s in (-1, 1):
        p.tube([(s * .12, 1.12, 0), (s * .28, 1.10, 0), (s * .34, .94, 0), (s * .29, .78, 0)], .028, 7, "ceramic", (.90, .74, .42))


@prop(167)
def goblet(p):
    p.lathe([(.14, 0), (.14, .02), (.04, .05), (.03, .16), (.05, .18), (.03, .20), (.11, .26), (.14, .36), (.13, .40), (.11, .36), (0, .28)], 18, mat="gold", color=GOLD, cap=False)
    for i in range(4):
        a = math.radians(90 * i + 45)
        p.rock((.05, .05, .05), (math.sin(a) * .13, .32, math.cos(a) * .13), mat="crystal_teal", color=CRY_T, points=8)


# ---- 石碑・結晶 ----

def shard(p, h, r, pos, rr, mat, color, sides=6, tip=.28):
    k = [p.rng.uniform(.82, 1.15) for _ in range(sides)]
    f = lambda a, t, q: q * k[int(round(a / math.tau * sides)) % sides]
    p.push(pos, rr)
    # 面ごとに頂点を分けて、角を立てる
    ring = lambda q, y: [(math.sin(math.tau * i / sides) * q * k[i], y, math.cos(math.tau * i / sides) * q * k[i]) for i in range(sides)]
    a, b, c = ring(r * .72, 0), ring(r, h * .35), ring(r * .82, h * (1 - tip))
    top = (p.rng.uniform(-.2, .2) * r, h, p.rng.uniform(-.2, .2) * r)
    for i in range(sides):
        j = (i + 1) % sides
        g = p.rng.uniform(.78, 1.18)
        q = lambda c_, m: tuple(min(1, x * g * m) for x in c_)
        p.add([a[i], a[j], b[j], b[i], c[j], c[i], top], [[0, 1, 2, 3], [3, 2, 4, 5], [5, 4, 6]], mat, lambda n: q(color, [.62, .62, .85, .85, 1.05, 1.05, 1.3][n]))
    p.pop()


@prop(173)
def crystal_teal(p):
    """青緑の結晶の群れ。高さ 1.5m。"""
    shard(p, 1.5, .22, (0, -.05, 0), (4, 0, -5), "crystal_teal", CRY_T)
    for i in range(7):
        a = math.tau * i / 7 + .3
        h = p.rng.uniform(.45, 1.05)
        shard(p, h, h * .17, (math.sin(a) * .24, -.03, math.cos(a) * .22), (math.cos(a) * 26, 0, -math.sin(a) * 26), "crystal_teal", CRY_T)
    rubble(p, 6, (.6, .5), (.14, .3))


@prop(179)
def crystal_purple(p):
    """紫の結晶の群れ。高さ 1.2m。"""
    shard(p, 1.2, .20, (0, -.05, 0), (-3, 0, 6), "crystal_purple", CRY_P)
    for i in range(6):
        a = math.tau * i / 6 + .5
        h = p.rng.uniform(.4, .85)
        shard(p, h, h * .19, (math.sin(a) * .22, -.03, math.cos(a) * .2), (math.cos(a) * 28, 0, -math.sin(a) * 28), "crystal_purple", CRY_P)
    rubble(p, 5, (.5, .45), (.12, .26))


@prop(181, ground=False)
def crystal_shard(p):
    """浮かぶ欠片。中心が原点、長さ 0.5m。"""
    q = [(math.sin(math.tau * i / 5) * .11, .03 * math.sin(i * 2.3), math.cos(math.tau * i / 5) * .085) for i in range(5)]
    for i in range(5):
        g, h = p.rng.uniform(.9, 1.3), p.rng.uniform(.6, .9)
        p.add([q[i], q[(i + 1) % 5], (.01, .30, 0)], [[0, 1, 2]], "crystal_purple", tuple(min(1, c * g) for c in CRY_P))
        p.add([q[i], q[(i + 1) % 5], (-.01, -.24, 0)], [[1, 0, 2]], "crystal_purple", tuple(c * h for c in CRY_P))


@prop(191, ao=.7)
def stele(p):
    """紫の石碑。黒い石の殻が割れて中の結晶が見える。高さ 3m。"""
    n = 9
    k = [p.rng.uniform(.9, 1.12) for _ in range(n)]
    lv = [(.62, 0), (.80, .5), (.84, 1.2), (.74, 2.0), (.50, 2.65), (.18, 3.05)]
    for j in range(len(lv) - 1):
        for i in range(n):
            q = lambda i_, l: (math.sin(math.tau * i_ / n) * l[0] * k[i_ % n], l[1] + .08 * math.sin(i_ * 2.1), math.cos(math.tau * i_ / n) * l[0] * k[i_ % n] * .72)
            a, b, c, d = q(i, lv[j]), q(i + 1, lv[j]), q(i + 1, lv[j + 1]), q(i, lv[j + 1])
            g = p.rng.uniform(.74, 1.16)
            t0, t1 = .60 + .10 * j, .70 + .10 * j
            p.add([a, b, c, d], [[0, 1, 2, 3]], "crystal_purple", lambda m, g=g, t0=t0, t1=t1: tuple(min(1, x * g * (t0 if m < 2 else t1)) for x in CRY_P))
    q = [(math.sin(math.tau * i / n) * .18 * k[i], 3.05 + .08 * math.sin(i * 2.1), math.cos(math.tau * i / n) * .18 * k[i] * .72) for i in range(n)]
    p.add(q + [(0.02, 3.22, 0)], [[i, (i + 1) % n, n] for i in range(n)], "crystal_purple", CRY_P)
    # 足元を抱える石
    for i in range(10):
        a = math.tau * i / 10
        s = p.rng.uniform(.42, .72)
        p.rock((s, s * p.rng.uniform(.8, 1.5), s * .8), (math.sin(a) * .80, .18, math.cos(a) * .62), color=vary(p, ST3, .1), points=16)
    for s in (-1, 1):
        shard(p, .9, .16, (s * .75, .1, .35), (12, 0, -s * 24), "crystal_purple", CRY_P)
        shard(p, .6, .12, (s * .5, .1, .62), (28, 0, -s * 12), "crystal_purple", CRY_P)
    # 刻印（菱形と縦線）
    z = .66
    d = [(0, 2.25), (.26, 1.75), (0, 1.25), (-.26, 1.75), (0, 2.25)]
    glyph_line(p, d, z, .05, "glow_purple")
    glyph_line(p, [(0, 2.5), (0, 1.0)], z, .035, "glow_purple")
    glyph_line(p, [(-.12, 1.75), (0, 1.9), (.12, 1.75), (0, 1.6), (-.12, 1.75)], z + .01, .04, "glow_purple")


@prop(193)
def brazier(p):
    """火皿の台（炎は別）。高さ 1.35m。"""
    for i in range(3):
        a = math.radians(120 * i)
        p.tube([(math.sin(a) * .36, 0, math.cos(a) * .36), (math.sin(a) * .12, .45, math.cos(a) * .12), (math.sin(a) * .10, .8, math.cos(a) * .10), (math.sin(a) * .26, 1.12, math.cos(a) * .26)], [.05, .035, .035, .03], 7, "brass", BRASS_D)
    p.ring(.13, .03, (0, .62, 0), n=16, sides=6, color=BRASS)
    p.lathe([(.08, 1.0), (.24, 1.06), (.36, 1.20), (.40, 1.33), (.37, 1.34), (.32, 1.22), (.0, 1.16)], 20, mat="brass", color=BRASS, cap=False)
    for i in range(9):
        a, q = p.rng.random() * math.tau, p.rng.uniform(0, .24)
        p.rock((.12, .09, .11), (math.sin(a) * q, 1.24, math.cos(a) * q), mat="glow_warm" if i % 2 else "paint", color=(1, .42, .10) if i % 2 else (.16, .14, .14), points=8)


# ---- 鍛冶・整備 ----

@prop(197, ao=.8)
def furnace(p):
    """石の炉。幅 2.8m、高さ 4.6m。火口は手前（炎は別）。"""
    courses(p, 2.8, 2.6, 1.6, row=.42, col=.72, skip=lambda x, y: abs(x) < .78 and y < 1.55, color=ST2)
    for s in (-1, 1):
        p.block((.36, .95, .3), (.80 * s, .55, .82), color=ST, rough=.015)
    voussoirs(p, .62, .32, .36, 7, cy=1.02, z=.82)
    p.block((1.5, .16, .5), (0, .10, .95), color=ST, rough=.02)
    p.block((1.45, 1.5, .1), (0, .85, -.1), mat="paint", color=(.10, .07, .07), bevel=0)
    for i in range(16):
        s = p.rng.uniform(.14, .26)
        p.rock((s, s * .7, s), (p.rng.uniform(-.5, .5), .26, p.rng.uniform(.2, .75)), mat="glow_warm" if i % 3 else "paint", color=(1, .40, .08) if i % 3 else (.14, .12, .12), points=9)
    p.block((3.1, .24, 1.9), (0, 2.72, 0), color=ST, rough=.03, bevel=.06)
    p.block((1.9, .5, 1.3), (0, 3.05, -.05), color=ST2, rough=.03, bevel=.06, taper=.8)
    for i in range(3):
        p.block((1.15 - .06 * i, .45, .95), (0, 3.5 + .46 * i, -.05), (0, p.rng.uniform(-2, 2), 0), color=vary(p, ST), rough=.02)
    for y in (3.35, 4.3):
        p.block((1.26, .10, 1.06), (0, y, -.05), mat="brass", color=BRASS_D, bevel=.02)
    glyph_line(p, [(-1.15, .5), (-1.15, 1.6), (-.85, 1.9), (.85, 1.9), (1.15, 1.6), (1.15, .5)], .83, .05, "glow_warm")


@prop(199)
def anvil(p):
    """切り株の上の金床。高さ 1.05m。"""
    p.lathe([(.42, 0), (.38, .12), (.36, .5), (.37, .56)], 20, mat="bark", color=WOOD_D, shape=bark, cap=False)
    p.lathe([(.36, .56), (.33, .57), (0, .57)], 20, mat="wood", color=(.78, .60, .38), cap=False)
    p.ring(.375, .025, (0, .42, 0), n=20, sides=5, mat="iron", color=IRON)
    p.block((.56, .10, .36), (0, .62, 0), mat="iron", color=IRON, bevel=.02)
    p.block((.30, .20, .22), (0, .75, 0), mat="iron", color=IRON, bevel=.03, taper=1.2)
    p.block((.78, .19, .34), (-.02, .93, 0), mat="iron", color=(.42, .44, .49), bevel=.025)
    p.lathe([(.15, 0), (.13, .16), (.07, .34), (.0, .46)], 12, (.36, .94, 0), (0, 0, -84), mat="iron", color=(.42, .44, .49), cap=False, scale=(.7, 1))
    p.block((.34, .05, .22), (-.05, 1.05, .02), (0, 12, 0), mat="glow_warm", color=(1, .5, .14), bevel=.012)


@prop(211, ground=False)
def hammer(p):
    """槌。原点は柄の端、頭は +Y。長さ 0.95m。"""
    p.tube([(0, 0, 0), (0, .45, 0), (0, .95, 0)], [.036, .030, .034], 8, "wood", WOOD)
    p.lathe([(.042, 0), (.044, .22), (.036, .24)], 8, mat="leather", color=LEATHER)
    p.block((.44, .20, .20), (0, .86, 0), mat="iron", color=(.40, .42, .47), bevel=.03)
    for s in (-1, 1):
        p.block((.08, .24, .24), (.21 * s, .86, 0), mat="iron", color=(.50, .52, .58), bevel=.03)
    p.block((.08, .24, .23), (0, .86, 0), mat="brass", color=BRASS, bevel=.015)


@prop(223)
def workbench(p):
    """整備台。幅 4.2m、奥行き 1.9m、天板の高さ 1.1m。"""
    for i in range(5):
        p.block((4.2 + p.rng.uniform(-.06, .06), .13, .365), (0, 1.035, -.76 + .38 * i), mat="wood", color=vary(p, WOOD, .12), bevel=.02, rough=.004)
    for s in (-1, 1):
        for t in (-1, 1):
            p.block((.24, 1.0, .24), (1.82 * s, .49, .72 * t), mat="wood", color=vary(p, WOOD_D), bevel=.03)
            p.block((.27, .12, .27), (1.82 * s, .10, .72 * t), mat="brass", color=BRASS_D, bevel=.02)
        p.block((.14, .16, 1.5), (1.82 * s, .34, 0), mat="wood", color=WOOD_D, bevel=.02)
        p.block((.10, .14, .06), (2.05 * s, 1.03, .955), mat="brass", color=BRASS, bevel=.015)
    p.block((3.7, .16, .12), (0, .88, .80), mat="wood", color=WOOD_D, bevel=.02)
    p.block((3.6, .08, 1.3), (0, .36, 0), mat="wood", color=vary(p, WOOD_D), bevel=.02)
    for i, x in enumerate((-.9, .3)):
        p.block((1.0, .22, .06), (x, .86, .87), mat="wood", color=vary(p, WOOD), bevel=.02)
        p.ball(.035, (x, .86, .92), rings=5, sides=8, mat="brass", color=GOLD)


@prop(227)
def tools_set(p):
    """台に置く工具（スパナ・ねじ回し・歯車・小瓶）。幅 1.3m。"""
    p.push((-.30, .03, .10), (0, 24, 0))
    p.block((.60, .035, .07), (0, 0, 0), mat="iron", color=(.50, .52, .57), bevel=.012)
    for s in (-1, 1):
        for t in (-1, 1):
            p.block((.13, .04, .045), (.35 * s, 0, .05 * t), (0, 18 * s * t, 0), mat="iron", color=(.50, .52, .57), bevel=.012)
    p.pop()
    p.push((.10, .045, -.22), (0, -30, 0))
    p.lathe([(.03, 0), (.045, .03), (.04, .2), (.025, .24)], 8, (0, 0, 0), (0, 0, 90), mat="wood", color=(.60, .20, .16))
    p.tube([(0, 0, 0), (.34, 0, 0)], .013, 6, "iron", (.55, .57, .62))
    p.pop()
    p.gear(.16, 10, .05, (.42, .03, .12), (90, 0, 0), spokes=4)
    p.gear(.10, 8, .05, (.60, .03, -.06), (90, 0, 0), spokes=3, color=BRASS_D)
    p.lathe([(.08, 0), (.09, .02), (.09, .13), (.04, .17), (.04, .21), (.05, .22)], 12, (.36, 0, -.24), mat="crystal_teal", color=CRY_T)
    p.lathe([(.035, .21), (.03, .27)], 8, (.36, 0, -.24), mat="wood", color=WOOD)


@prop(229, ground=False)
def tool_rack(p):
    """壁の工具掛け。幅 2.2m、高さ 1.2m。背面が z=0。"""
    for i in range(3):
        p.block((2.2, .36, .06), (0, .2 + .38 * i, .03), mat="wood", color=vary(p, WOOD_D), bevel=.02)
    for x in (-1.0, 1.0):
        p.block((.10, 1.2, .10), (x, .58, .05), mat="brass", color=BRASS_D, bevel=.02)
    p.push((-.62, .15, .14), (0, 0, 4))
    p.tube([(0, 0, 0), (0, .8, 0)], .03, 7, "wood", WOOD)
    p.block((.34, .16, .14), (0, .80, 0), mat="iron", color=(.44, .46, .51), bevel=.025)
    p.pop()
    p.push((-.10, .10, .12))
    for s in (-1, 1):
        p.tube([(s * .09, 0, 0), (s * .05, .45, 0), (-s * .02, .62, 0), (s * .07, .78, 0), (0, .95, 0)], .018, 6, "iron", IRON)
    p.pop()
    p.gear(.26, 12, .06, (.50, .60, .10), spokes=5)
    p.push((.86, .12, .12))
    p.tube([(0, 0, 0), (0, .5, 0)], .028, 7, "wood", (.52, .20, .15))
    p.tube([(0, .5, 0), (0, .98, 0)], .016, 6, "iron", (.55, .57, .62))
    p.pop()


# ---- マップの置物 ----

def sword(p, pos, r, s=1.0, gem=(.2, .8, .75)):
    """原点は鍔、刃は +Y。長さ約 1.9m。"""
    p.push(pos, r, s)
    st = (.84, .89, .95)
    w, L = .105, 1.34
    vs = [(-w, 0, 0), (0, 0, .035), (w, 0, 0), (0, 0, -.035), (-w * .82, L, 0), (0, L, .028), (w * .82, L, 0), (0, L, -.028), (0, L + .24, 0)]
    fs = [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 8], [5, 6, 8], [6, 7, 8], [7, 4, 8]]
    for k, f in enumerate(fs):
        c = tuple(x * (.80 if k in (1, 3, 5, 7) else 1.05) for x in st)
        p.add([vs[i] for i in f], [list(range(len(f)))], "steel", c)
    p.block((.56, .10, .12), (0, -.03, 0), mat="gold", color=GOLD, bevel=.03)
    for q in (-1, 1):
        p.ball(.065, (q * .29, -.01, 0), rings=5, sides=8, mat="gold", color=GOLD)
    p.block((.10, .10, .15), (0, -.02, 0), (0, 0, 45), mat="crystal_teal", color=CRY_T, bevel=.02)
    p.lathe([(.042, -.42), (.052, -.36), (.044, -.30), (.052, -.24), (.044, -.18), (.050, -.10)], 8, mat="leather", color=(.42, .20, .15))
    p.ball(.075, (0, -.46, 0), rings=6, sides=10, mat="gold", color=GOLD)
    p.pop()


@prop(233)
def marker_battle(p):
    """戦闘の部屋: 台座に交差して立つ剣。高さ 1.9m。"""
    p.lathe([(.64, 0), (.64, .12), (.58, .16)], 8, color=ST2)
    p.block((.86, .30, .62), (0, .29, 0), color=ST, rough=.02, bevel=.05)
    for s in (-1, 1):
        sword(p, (s * .50, .80, .07 * s), (0, 0, 33 * s), .98)
    rubble(p, 6, (.6, .45), (.10, .2), y=.1)


@prop(239, ao=.7)
def marker_elite(p):
    """強敵の部屋: 角のある赤い石像。高さ 2.3m。"""
    red, red2, dk = (.72, .24, .18), (.62, .19, .15), (.46, .14, .12)
    p.block((1.7, .22, 1.4), (0, .11, 0), color=(.60, .30, .25), rough=.02)
    p.block((1.45, .18, 1.15), (0, .30, 0), color=(.68, .34, .28), rough=.015)
    p.push((0, .38, 0))
    # 組んだ脚
    for s in (-1, 1):
        p.rock((.52, .42, .70), (s * .40, .20, .22), (0, s * 28, 0), color=red2, points=24)
        p.rock((.30, .22, .40), (s * .30, .10, .52), (0, s * 10, 0), color=red, points=18)
    p.lathe([(.36, .10), (.44, .30), (.40, .55), (.52, .85), (.56, 1.02), (.40, 1.18), (.20, 1.24)], 12, color=red, scale=(1.05, .75))
    p.block((.44, .30, .10), (0, .42, .30), (-6, 0, 0), color=(.80, .62, .34), mat="brass", bevel=.03)
    for s in (-1, 1):
        p.rock((.22, .22, .16), (s * .17, .92, .36), (0, 0, 0), color=red, points=20)
        p.rock((.46, .42, .46), (s * .62, .98, 0), (0, 0, 0), color=red2, points=24)
        p.tube([(s * .68, .92, .02), (s * .74, .58, .14), (s * .52, .30, .44)], [.15, .15, .12], 8, "stone", red)
        p.rock((.26, .22, .26), (s * .48, .26, .50), (0, 0, 0), color=red2, points=18)
        p.ring(.15, .035, (s * .66, .42, .28), (52, 0, s * 26), n=12, sides=5, mat="brass", color=BRASS)
    # 頭
    p.push((0, 1.38, .16))
    p.rock((.56, .54, .52), (0, .06, 0), (0, 0, 0), color=red, points=34)
    p.block((.50, .11, .14), (0, .13, .22), (10, 0, 0), color=dk, rough=.01, bevel=.03)
    p.block((.30, .20, .18), (0, -.10, .22), color=red2, rough=.01, bevel=.05)
    for s in (-1, 1):
        p.block((.12, .06, .05), (s * .13, .045, .255), (0, 0, -14 * s), mat="glow_warm", color=(1, .76, .25), bevel=0)
        p.tube([(s * .10, -.17, .29), (s * .12, -.06, .34)], [.028, .008], 5, "paint", CREAM)
        p.tube([(s * .20, .22, .0), (s * .42, .34, .02), (s * .54, .56, .06), (s * .46, .80, .12)], [.10, .085, .055, .012], 8, "paint", CREAM)
        p.ring(.105, .025, (s * .24, .25, .0), (0, 0, s * 62), n=10, sides=5, mat="brass", color=BRASS)
    p.pop()
    p.pop()


@prop(241, ao=.7)
def marker_shop(p):
    """行商人の部屋: 紫の幕の露店。幅 2.3m、高さ 1.9m。"""
    for sx in (-1, 1):
        p.tube([(1.0 * sx, 0, .55), (1.02 * sx, 1.35, .58)], .045, 7, "wood", WOOD, lump=.15)
        p.tube([(1.0 * sx, 0, -.5), (1.02 * sx, 1.85, -.52)], .045, 7, "wood", WOOD, lump=.15)
    gold = lambda u, v: (.90, .70, .32) if v > .93 or u < .03 or u > .97 or .80 < v < .84 else lerp((.50, .33, .74), PURPLE, v)
    def fn(u, v):
        x = (u - .5) * 2.35
        sag = .13 * math.sin(math.pi * u) * math.sin(math.pi * min(v / .8, 1))
        if v < .8:
            t = v / .8
            return (x, 1.90 - .48 * t - sag, -.58 + 1.28 * t)
        t = (v - .8) / .2
        return (x, 1.42 - (.30 + .05 * abs(math.sin(u * math.pi * 5))) * t, .70 + .05 * t)
    p.sheet(fn, 26, 14, .035, "cloth", gold)
    p.sheet(lambda u, v: ((u - .5) * 2.0, 1.80 - 1.3 * v, -.50 + .04 * math.sin(u * 18) * v), 16, 6, .03, "cloth", lambda u, v: (.30, .20, .48))
    d = [(0, .20), (.13, 0), (0, -.20), (-.13, 0), (0, .20)]
    p.push((0, 1.62, .32), (-69, 0, 0))
    glyph_line(p, d, .02, .035, "gold")
    p.pop()
    for i in range(4):
        p.block((1.86, .12, .05), (0, .12 + .135 * i, .42), mat="wood", color=vary(p, WOOD, .12), bevel=.012)
    p.block((2.0, .07, .62), (0, .64, .22), mat="wood", color=WOOD, bevel=.02)
    p.block((1.5, .02, .66), (0, .685, .22), mat="cloth", color=(.66, .24, .22), bevel=.005)
    for i, c in enumerate([(.35, .9, .5), (.95, .45, .35), (.45, .65, 1.0), (.98, .80, .35)]):
        p.lathe([(.06, 0), (.085, .05), (.08, .12), (.03, .17), (.03, .22)], 10, (-.60 + .27 * i, .69, .30), mat="glass", color=c)
        p.lathe([(.032, .21), (.028, .26)], 7, (-.60 + .27 * i, .69, .30), mat="wood", color=WOOD)
    p.lathe([(.11, 0), (.16, .08), (.13, .18), (.10, .20)], 12, (.62, .69, .22), mat="ceramic", color=(.20, .54, .56))
    for s in (-1, 1):
        p.push((1.12 * s, 1.0, .66), (0, 0, 0), .5)
        p.tube([(-.14 * s, .55, 0), (0, .55, 0), (0, .42, 0)], .02, 5, "iron", IRON)
        p.lathe([(.13, 0), (.16, .04), (.15, .32), (.18, .34), (.0, .46)], 8, mat="brass", color=BRASS)
        p.lathe([(.155, .06), (.165, .18), (.155, .30)], 8, mat="glow_warm", color=(1, .72, .30), cap=False)
        p.pop()
    p.push((-.95, 0, .95), (0, 20, 0), .55)
    PROPS_INNER["crate"](p)
    p.pop()


@prop(251)
def marker_rest(p):
    """野営地の部屋: 焚き火・鍋の三脚・丸太（炎は別）。"""
    p.push((0, 0, 0), (0, 0, 0), .72)
    PROPS_INNER["campfire"](p)
    p.pop()
    for s in (-1, 1):
        p.tube([(.92 * s, 0, -.1), (.90 * s, 1.32, -.1)], .045, 7, "bark", WOOD_D, lump=.2)
        p.tube([(.90 * s, 1.18, -.1), (1.02 * s, 1.42, -.1)], [.035, .02], 6, "bark", WOOD_D)
    p.tube([(-1.05, 1.30, -.1), (0, 1.27, -.1), (1.05, 1.30, -.1)], .032, 7, "bark", WOOD, lump=.2)
    p.lathe([(.0, .86), (.14, .88), (.19, .98), (.16, 1.08), (.19, 1.10), (.0, 1.06)], 14, (0, -.02, -.1), mat="iron", color=(.27, .28, .31), cap=False)
    p.tube([(-.17, 1.06, -.1), (0, 1.26, -.1), (.17, 1.06, -.1)], .012, 5, "iron", IRON)
    log(p, 1.0, .15, (-.95, .16, .75), (0, 50, 0), sides=12)
    log(p, 1.0, .15, (1.0, .16, .70), (0, -48, 0), sides=12)


@prop(257, ao=.6)
def marker_treasure(p):
    """宝物庫の部屋: 台座の宝箱（閉じた姿）と金貨。"""
    p.lathe([(1.0, 0), (1.0, .14), (.94, .18)], 8, r=(0, 22.5, 0), color=ST2)
    p.push((0, .18, 0), (0, -14, 0), .74)
    PROPS_INNER["chest_base"](p)
    p.push((0, .80, -.5), (-16, 0, 0))
    PROPS_INNER["chest_lid"](p)
    p.pop()
    p.pop()
    for i in range(22):
        a, q = p.rng.random() * math.tau, p.rng.uniform(.62, .92)
        coin(p, (math.sin(a) * q, .195, math.cos(a) * q), (p.rng.uniform(-8, 8), 0, 0))


@prop(263, ao=.6)
def marker_event(p):
    """石碑の部屋。高さ 2.1m。"""
    p.lathe([(.86, 0), (.86, .14), (.80, .18)], 8, r=(0, 22.5, 0), color=ST2)
    p.push((0, .14, 0), (0, 0, 0), .62)
    PROPS_INNER["stele"](p)
    p.pop()


# ---- マップの地形 ----

@prop(269, ao=.45)
def map_room(p):
    """部屋の床。半径 1.85m の円い石畳、縁の石、下へ続く石積みの塔（深さ 3m）。上面が y=0。"""
    for (r0, r1, n) in ((.0, .42, 1), (.44, .92, 9), (.94, 1.42, 14), (1.44, 1.86, 20)):
        off = p.rng.random()
        for i in range(n):
            if n == 1:
                p.lathe([(r1, -.2), (r1, -.03), (r1 - .03, 0), (0, 0)], 12, color=ST, cap=False)
                continue
            a0, a1 = math.tau * (i + off) / n + .012 / r1, math.tau * (i + off + 1) / n - .012 / r1
            wedge(p, r0 + .01, r1 - .01, a0, a1, p.rng.uniform(-.02, .008), .24, vary(p, ST, .10))
    for j in range(6):
        n = 16
        rr = 1.90 if j == 0 else 1.74 - .03 * j
        h = .30 if j == 0 else .52
        y = -.16 if j == 0 else -.31 - .52 * (j - 1)
        for i in range(n):
            a = 360 * (i + .5 * (j % 2)) / n
            q = math.radians(a)
            w = math.tau * rr / n
            p.block((w - .01, h - .012, .42), (math.sin(q) * (rr - .20), y - h / 2 + (.15 if j == 0 else 0), math.cos(q) * (rr - .20)), (0, a, 0), color=vary(p, lerp(ST, ST3, min(1, j * .22))), rough=.014, bevel=.035)


def wedge(p, r0, r1, a0, a1, y, h, color, seg=2, b=.03):
    """円い石畳の 1 枚。"""
    vs, fs = [], []
    def ring(d, yy):
        rs, k0, k1 = (r0 + d, r1 - d), a0 + d / max(r1, .3), a1 - d / max(r1, .3)
        out = [(math.sin(k0 + (k1 - k0) * i / seg) * rs[1], yy, math.cos(k0 + (k1 - k0) * i / seg) * rs[1]) for i in range(seg + 1)]
        k0, k1 = a0 + d / max(r0, .3), a1 - d / max(r0, .3)
        out += [(math.sin(k1 - (k1 - k0) * i / seg) * rs[0], yy, math.cos(k1 - (k1 - k0) * i / seg) * rs[0]) for i in range(seg + 1)]
        return out
    n = 2 * (seg + 1)
    vs = ring(0, y - h) + ring(0, y - b) + ring(b, y)
    for j in range(2):
        for i in range(n):
            fs.append([j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i])
    fs.append([2 * n + i for i in range(n)])
    p.add(vs, fs, "stone", color)


@prop(271, ao=.45)
def map_parapet(p):
    """部屋の縁の低い壁の一片。45 度ぶん。原点は部屋の中心、+Z 側に立つ。高さ最大 0.75m。"""
    for j in range(3):
        n = 3
        for i in range(n):
            if j == 2 and i == p.rng.randint(0, 2):
                continue
            a = -22.5 + 45 * (i + .5) / n + (4 if j % 2 else 0)
            q = math.radians(a)
            p.block((.46, .23, .30), (math.sin(q) * 1.72, .115 + .235 * j, math.cos(q) * 1.72), (0, a + p.rng.uniform(-2, 2), 0), color=vary(p, ST, .1), rough=.02, bevel=.035)
    q = math.radians(-22.5)
    p.block((.32, .86, .36), (math.sin(q) * 1.72, .43, math.cos(q) * 1.72), (0, -22.5, 0), color=ST2, rough=.02, bevel=.045)
    p.block((.42, .10, .46), (math.sin(q) * 1.72, .90, math.cos(q) * 1.72), (0, -22.5, 0), color=ST, rough=.015, bevel=.03)


@prop(277, ao=.4)
def map_bridge(p):
    """橋の 1m ぶん。幅 1.3m、上面が y=0、進む向きは Z。つなげて使う。"""
    for j in range(2):
        z = -.25 + .5 * j
        xs = [-.5, -.5 + p.rng.uniform(.35, .65), .5]
        for a, b in zip(xs, xs[1:]):
            p.block((b - a - .015, .22, .485), ((a + b) / 2, -.11 + p.rng.uniform(-.012, .006), z), color=vary(p, ST, .1), rough=.010, bevel=.028)
    for s in (-1, 1):
        p.block((.20, .34, .985), (.60 * s, .03, 0), color=vary(p, ST2), rough=.012, bevel=.035)
        p.block((.24, .26, .985), (.54 * s, -.32, 0), color=vary(p, ST3), rough=.012, bevel=.03)
    p.block((1.0, .18, .985), (0, -.34, 0), color=ST3, bevel=.02)
    p.block((.10, .018, 1.0), (0, .006, 0), mat="map_link", color=(1, 1, 1), bevel=0, jitter=0)


@prop(281, ao=.4)
def map_step(p):
    """階段の 1 段。幅 1.3m、奥行き 0.5m、上面が y=0。"""
    p.block((.62, .30, .54), (-.31, -.15, 0), color=vary(p, ST), rough=.010, bevel=.03)
    p.block((.62, .30, .54), (.31, -.15, 0), color=vary(p, ST), rough=.010, bevel=.03)
    for s in (-1, 1):
        p.block((.20, .46, .54), (.68 * s, -.03, 0), color=vary(p, ST2), rough=.012, bevel=.035)
    p.block((1.24, .3, .5), (0, -.42, 0), color=ST3, bevel=.02)
    p.block((.10, .018, .5), (0, .006, 0), mat="map_link", color=(1, 1, 1), bevel=0, jitter=0)


@prop(283, ao=.5)
def map_post(p):
    """橋の折れ目の広場。1.9m 角、上面が y=0。下に細い橋脚。"""
    for i in range(2):
        for j in range(2):
            p.block((.80, .24, .80), (-.41 + .82 * i, -.12, -.41 + .82 * j), color=vary(p, ST), rough=.012, bevel=.035)
    p.block((.46, .018, .46), (0, .008, 0), (0, 45, 0), mat="map_link", color=(1, 1, 1), bevel=0, jitter=0)
    p.block((1.5, .26, 1.5), (0, -.37, 0), color=ST2, rough=.02, bevel=.05)
    y = -.5
    for i in range(6):
        p.block((.95 - .03 * i, .56, .95 - .03 * i), (0, y - .28, 0), (0, p.rng.uniform(-2, 2), 0), color=vary(p, lerp(ST2, ST3, min(1, i * .3))), rough=.02, bevel=.05)
        y -= .565
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.block((.24, .46, .24), (.74 * sx, .12, .74 * sz), color=vary(p, ST2), rough=.015, bevel=.035)


@prop(293, ao=.9)
def cliff_wall(p):
    """谷の側壁。幅 10m、高さ 13m、正面 +Z。二連アーチの回廊で、下は石積み。上端が y=6、下端が y=-7。"""
    def hole(x, y):
        for c in (-2.5, 2.5):
            if abs(x - c) < 1.55 + .5 and -.6 < y < 2.2 or math.hypot(x - c, y - 2.2) < 2.05:
                return True
        return False
    courses(p, 10.0, 5.6, 1.4, row=.78, col=1.55, y0=-7.0, skip=hole, color=lerp(ST, ST3, .5), rough=.03, bevel=.07)
    for c in (-2.5, 2.5):
        voussoirs(p, 1.55, .5, 1.6, 9, cx=c, cy=2.2, color=ST)
        for s in (-1, 1):
            for i in range(4):
                p.block((.52, .72, 1.6), (c + s * 1.80, -.25 + .73 * i, 0), color=vary(p, ST), rough=.02, bevel=.05)
        p.block((4.0, .3, 1.9), (c, -.78, .1), color=ST2, rough=.03, bevel=.06)
        p.block((3.6, 5.6, .2), (c, 1.6, -.75), mat="paint", color=(.13, .30, .31), bevel=0)
    for i in range(7):
        p.block((1.42, .34, 1.9), (-4.28 + 1.427 * i, 5.75, .05), color=vary(p, ST2), rough=.025, bevel=.06)


# ---- 幕・草木 ----

@prop(307, ground=False)
def banner(p):
    """下げ幕。幅 1m、長さ 3m。上端の中央が原点。"""
    p.tube([(-.62, 0, .06), (.62, 0, .06)], .045, 8, "brass", BRASS)
    for s in (-1, 1):
        p.ball(.075, (.64 * s, 0, .06), rings=6, sides=8, mat="brass", color=GOLD)
    def fn(u, v):
        x = (u - .5) * 1.0
        y = -3.0 * v * (1 if v < .85 else 1)
        if v > .84:
            y = -2.52 - (v - .84) * 3.0 * (1 - abs(u - .5) * 2) * 1.6
        return (x, y, .07 + .05 * math.sin(u * 9 + v * 5) * v)
    p.sheet(fn, 14, 26, .025, "cloth", lambda u, v: (.88, .68, .32) if u < .08 or u > .92 or v > .95 or .10 < v < .13 or .72 < v < .75 else lerp((.44, .24, .52), (.34, .17, .42), v), sway=lambda u, v: .35 * v)
    p.push((0, -1.35, .13))
    glyph_line(p, [(0, .42), (.26, 0), (0, -.42), (-.26, 0), (0, .42)], .01, .045, "gold")
    p.ring(.13, .018, (0, 0, .01), (90, 0, 0), n=16, sides=4, mat="gold", color=GOLD)
    p.pop()


def canopy(p, centers, n, size, mat, tint):
    for (c, rad) in centers:
        c = Vector(c)
        for i in range(n):
            z = 1 - 2 * (i + .5) / n
            a = i * 2.39996 + p.rng.random()
            q = math.sqrt(max(0, 1 - z * z))
            d = Vector((math.cos(a) * q, z, math.sin(a) * q))
            pos = c + d * rad * p.rng.uniform(.62, 1.0)
            k = .70 + .34 * (d.y * .5 + .5)
            col = tuple(min(1, x * k * p.rng.uniform(.92, 1.08)) for x in tint)
            nn = (d + Vector([p.rng.uniform(-.5, .5) for _ in range(3)])).normalized()
            p.card(pos, size * p.rng.uniform(.8, 1.2), nn, p.rng.random() * 6.28, mat, col, d)


@prop(311)
def ginkgo_tree(p):
    """金色の銀杏の木。高さ 5.5m。"""
    trunk = [(0, -.1, 0), (.10, .7, .02), (-.05, 1.5, .06), (.12, 2.3, 0), (.05, 3.2, -.05), (.10, 4.2, 0)]
    p.tube(trunk, [.34, .24, .20, .16, .11, .05], 10, "bark", (.50, .38, .27), lump=.25)
    for i in range(5):
        a = math.tau * i / 5
        p.tube([(math.sin(a) * .10, .28, math.cos(a) * .10), (math.sin(a) * .40, .05, math.cos(a) * .40), (math.sin(a) * .66, -.08, math.cos(a) * .66)], [.13, .09, .03], 6, "bark", (.46, .35, .25), lump=.2)
    tips = [((-1.25, 3.3, .35), .85), ((1.35, 3.5, -.1), .90), ((.15, 3.5, 1.05), .80), ((-.2, 3.7, -1.1), .85), ((.1, 4.7, 0), 1.05), ((-.85, 4.25, -.2), .7), ((.95, 4.45, .35), .7)]
    for (t, r) in tips[:4]:
        b = Vector((.05, 2.2, .03))
        m = b.lerp(Vector(t), .55) + Vector((0, -.18, 0))
        p.tube([b, m, t], [.11, .07, .03], 7, "bark", (.50, .38, .27), lump=.25)
    canopy(p, tips, 26, .46, "leaf_gold", (1.0, .97, .90))


@prop(313)
def round_tree(p):
    """丸い樹冠の広葉樹。高さ 4.5m。"""
    p.tube([(0, -.1, 0), (-.06, .7, 0), (.06, 1.5, .04), (0, 2.4, 0), (.05, 3.2, 0)], [.30, .21, .18, .14, .06], 10, "bark", (.44, .33, .24), lump=.25)
    tips = [((-.85, 2.8, .3), .80), ((.90, 2.9, -.05), .80), ((.05, 2.9, .85), .72), ((0, 3.0, -.85), .75), ((.05, 3.75, 0), .95)]
    for (t, r) in tips[:4]:
        p.tube([(0, 1.6, .02), Vector((0, 1.6, 0)).lerp(Vector(t), .6), t], [.10, .06, .03], 7, "bark", (.44, .33, .24))
    canopy(p, tips, 28, .44, "leaf_green", (.95, 1.0, .90))


@prop(317, ground=False)
def ginkgo_branch(p):
    """画面の手前に垂らす枝。根元が原点、+X へ約 3m。"""
    p.tube([(0, 0, 0), (.8, .12, .05), (1.6, -.02, .1), (2.5, -.30, .1)], [.11, .08, .055, .02], 8, "bark", (.44, .33, .24), lump=.25)
    p.tube([(.9, .10, .05), (1.4, .45, .15), (2.0, .60, .2)], [.05, .035, .015], 6, "bark", (.44, .33, .24))
    p.tube([(1.2, .05, .08), (1.5, -.35, .2), (1.7, -.70, .2)], [.045, .03, .012], 6, "bark", (.44, .33, .24))
    canopy(p, [((1.0, .25, .1), .42), ((1.9, .55, .2), .50), ((2.5, -.25, .1), .52), ((1.7, -.60, .2), .45), ((1.75, .05, .15), .45), ((.5, -.05, .1), .3)], 13, .30, "leaf_gold", (1, .97, .9))


@prop(331)
def bush(p):
    """低い茂み。幅 1.5m、高さ 0.9m。"""
    canopy(p, [((-.35, .32, .05), .40), ((.35, .30, .0), .42), ((0, .48, -.05), .42), ((.05, .24, .32), .34)], 13, .27, "leaf_green", (.95, 1, .9))


@prop(337)
def grass_tuft(p):
    """草の株。高さ 0.45m、約 60 三角形。"""
    for i in range(15):
        a = p.rng.random() * math.tau
        q = p.rng.uniform(.0, .13)
        h = p.rng.uniform(.24, .48)
        ln = p.rng.uniform(.06, .22)
        b = p.rng.random() * math.tau
        w = .022
        x, z = math.sin(a) * q, math.cos(a) * q
        dx, dz = math.sin(a) * ln, math.cos(a) * ln
        sx, sz = math.cos(b) * w, math.sin(b) * w
        k = p.rng.uniform(.85, 1.1)
        lo, mi, hi = tuple(c * k for c in (.22, .36, .13)), tuple(c * k for c in (.42, .58, .19)), tuple(c * k for c in (.72, .80, .34))
        vs = [(x - sx, 0, z - sz), (x + sx, 0, z + sz), (x + dx * .35 + sx * .8, h * .6, z + dz * .35 + sz * .8), (x + dx * .35 - sx * .8, h * .6, z + dz * .35 - sz * .8), (x + dx, h, z + dz)]
        cs = [(*lo, 0), (*lo, 0), (*mi, .4), (*mi, .4), (*hi, 1)]
        p.add(vs, [[0, 1, 2, 3], [3, 2, 4]], "grass", lambda n, cs=cs: cs[n], normals=[(dx * .8, 1, dz * .8)] * 5)


@prop(347)
def flowers(p):
    """白と青緑の小花の株。"""
    for i in range(9):
        a, q = p.rng.random() * math.tau, p.rng.uniform(.03, .30)
        x, z, h = math.sin(a) * q, math.cos(a) * q, p.rng.uniform(.16, .34)
        p.tube([(x * .8, 0, z * .8), (x, h, z)], .008, 4, "grass", (.36, .52, .20), cap=False)
        c = [(.98, .96, .90), (.55, .90, .88), (.98, .88, .55)][i % 3]
        for k in range(5):
            b = math.tau * k / 5
            u, v = Vector((math.sin(b), 0, math.cos(b))), Vector((math.cos(b), 0, -math.sin(b)))
            o = Vector((x, h, z))
            p.add([o, o + u * .035 + v * .022 + Vector((0, .012, 0)), o + u * .062 + Vector((0, .004, 0)), o + u * .035 - v * .022 + Vector((0, .012, 0))], [[0, 1, 2, 3]], "grass", c, normals=[(0, 1, 0)] * 4)
        p.ball(.014, (x, h + .006, z), rings=3, sides=5, mat="grass", color=(1, .78, .25))
    for i in range(8):
        a = math.tau * i / 8
        u = Vector((math.sin(a), 0, math.cos(a)))
        v = Vector((u.z, 0, -u.x))
        p.add([(0, .01, 0), u * .13 + v * .045 + Vector((0, .07, 0)), u * .28 + Vector((0, .05, 0)), u * .13 - v * .045 + Vector((0, .07, 0))], [[0, 1, 2, 3]], "grass", (.34, .50, .20), normals=[(0, 1, 0)] * 4)


@prop(349, ground=False)
def ivy(p):
    """壁に垂れる蔦。上端の中央が原点、幅 1.3m、長さ 1.8m。背面が z=0。"""
    for i in range(7):
        x = -.55 + 1.1 * i / 6 + p.rng.uniform(-.08, .08)
        L = p.rng.uniform(.6, 1.8) * (1.1 - abs(x) * .5)
        n = int(L / .17)
        for k in range(n):
            t = k / max(n - 1, 1)
            s = .15 * (1.1 - .45 * t)
            c = tuple(q * p.rng.uniform(.85, 1.12) * (1.05 - .25 * t) for q in (.95, 1.0, .88))
            p.card((x + .06 * math.sin(k * 1.3 + i), -L * t, .05 + .05 * (1 - t) + p.rng.uniform(0, .04)), s, (p.rng.uniform(-.5, .5), p.rng.uniform(-.1, .5), 1), p.rng.random() * 6.28, "leaf_green", c, (0, .4, 1), sway=.4 * t)
    for i in range(9):
        p.card((p.rng.uniform(-.6, .6), p.rng.uniform(-.05, .08), p.rng.uniform(.0, .10)), .18, (p.rng.uniform(-.4, .4), 1, .5), p.rng.random() * 6, "leaf_green", (1, 1, .9), (0, 1, .6), sway=.1)


@prop(353, ground=False)
def moss_edge(p):
    """縁に掛ける苔と葉の帯。幅 1m。上面が y=0、+Z 側へ垂れる。"""
    for i in range(15):
        x = p.rng.uniform(-.5, .5)
        z = p.rng.uniform(-.12, .10)
        dn = p.rng.random() < .5
        p.card((x, -.02 - (.22 * p.rng.random() if dn else -.03), .10 if dn else z), p.rng.uniform(.09, .15), (0, .3 if dn else 1, 1 if dn else .3), p.rng.random() * 6.28, "leaf_green", (.95, 1, .85), (0, .8, .6), sway=.1)


@prop(359)
def fallen_leaves(p):
    """床に積もった銀杏の葉。1.6m 四方。"""
    for i in range(26):
        a, q = p.rng.random() * math.tau, abs(p.rng.gauss(0, .42))
        p.card((math.sin(a) * q, .015 + .002 * i, math.cos(a) * q), p.rng.uniform(.07, .11), (p.rng.uniform(-.18, .18), 1, p.rng.uniform(-.18, .18)), p.rng.random() * 6.28, "leaf_one", (1, .95, .85), (0, 1, 0), sway=0)


# ---- 行商人の店 ----

@prop(367, ao=.8)
def shop_shelf(p):
    """石の棚。幅 9.4m、奥行き 2.2m、高さ 5.4m。棚の面は y=0.65 と y=2.55、中央が原点。"""
    courses(p, 8.6, 5.1, .7, row=.62, col=1.2, z=-1.0, color=lerp(ST, ST3, .22))
    for y, d in ((.65, 1.5), (2.55, 1.3)):
        for i in range(5):
            p.block((1.66, .32, d), (-3.32 + 1.66 * i, y - .16, .05 - (1.5 - d) / 2), color=vary(p, ST), rough=.018, bevel=.05)
    for i in range(6):
        p.block((1.38, .5, 1.2), (-3.45 + 1.38 * i, .23, 0), color=vary(p, ST2), rough=.02, bevel=.05)
    for x in (-2.75, 0, 2.75):
        p.block((.42, .5, .5), (x, 2.0, -.35), color=ST2, rough=.02, taper=1.2)
        p.block((.34, .3, .8), (x, 2.24, -.15), color=ST2, rough=.02)
    for s in (-1, 1):
        p.block((1.25, .3, 1.7), (4.45 * s, .10, -.1), color=ST2, rough=.02, bevel=.06)
        for i in range(6):
            p.block((.92, .80, 1.3), (4.45 * s, .65 + .81 * i, -.1), (0, p.rng.uniform(-.8, .8), 0), color=vary(p, ST), rough=.02, bevel=.055)
        p.block((1.2, .26, 1.6), (4.45 * s, 5.2, -.1), color=ST2, rough=.03, bevel=.06)
        glyph_line(p, [(4.45 * s, .6), (4.45 * s, 1.7), (4.45 * s - .2 * s, 1.9), (4.45 * s - .2 * s, 2.9), (4.45 * s, 3.1), (4.45 * s, 4.4)], .565, .055)
    for y in (.33, 2.38):
        z = .815 if y < 1 else .715
        glyph_line(p, [(-3.6, y), (-1.6, y), (-1.45, y + .08), (-.6, y + .08), (-.45, y), (.45, y), (.6, y + .08), (1.45, y + .08), (1.6, y), (3.6, y)], z, .035)
    for i in range(7):
        if i not in (2, 5):
            p.block((1.05, .4, .9), (-3.6 + 1.2 * i, 5.27, -1.0), (0, p.rng.uniform(-3, 3), 0), color=vary(p, ST2), rough=.04, bevel=.06)


@prop(373, ground=False)
def shop_awning(p):
    """行商人の天幕の屋根。幅 5m、奥行き 3.4m。中央が原点、手前が下がる。"""
    def fn(u, v):
        x = (u - .5) * 5.0
        sag = .28 * math.sin(math.pi * u) * math.sin(math.pi * min(v / .84, 1))
        if v < .84:
            t = v / .84
            return (x, .62 - 1.0 * t - sag, -1.6 + 3.1 * t)
        t = (v - .84) / .16
        return (x + .05 * math.sin(v * 20), -.38 - (.50 + .10 * abs(math.sin(u * math.pi * 6))) * t, 1.5 + .06 * math.sin(u * 26) + .08 * t)
    def col(u, v):
        if v > .95 or .83 < v < .86 or u < .02 or u > .98:
            return (.92, .72, .32)
        if .88 < v < .94:
            return (.92, .72, .32) if (u * 40) % 2 < .9 and ((v - .88) * 60) % 2 < 1.2 else NAVY
        if .70 < v < .73 or .76 < v < .775:
            return (.80, .62, .30)
        return lerp((.27, .33, .64), NAVY, .5 + .5 * math.sin(u * 40) * .4)
    p.sheet(fn, 44, 30, .05, "cloth", col, sway=lambda u, v: .12 * max(0, v - .84) / .16)
    p.tube([(-2.7, -.36, 1.5), (0, -.40, 1.5), (2.7, -.36, 1.5)], .06, 8, "wood", WOOD, lump=.12)
    p.tube([(-2.7, .60, -1.6), (2.7, .60, -1.6)], .06, 8, "wood", WOOD, lump=.12)
    # 吊り飾り
    p.gear(.24, 12, .05, (-1.55, -1.42, 1.62), spokes=5)
    p.tube([(-1.55, -.40, 1.55), (-1.55, -1.18, 1.62)], .013, 5, "paint", ROPE)
    p.tube([(-.55, -.40, 1.55), (-.55, -1.08, 1.62)], .013, 5, "paint", ROPE)
    p.lathe([(.17, 0), (.15, .05), (.10, .18), (.07, .26), (.03, .29)], 14, (-.55, -1.36, 1.62), mat="gold", color=GOLD)
    p.ball(.035, (-.55, -1.38, 1.62), rings=5, sides=7, mat="brass", color=BRASS_D)
    p.tube([(1.75, -.40, 1.55), (1.75, -.95, 1.62)], .013, 5, "paint", ROPE)
    p.lathe([(.0, -.34), (.09, -.12), (.0, .0)], 6, (1.75, -.95, 1.62), mat="crystal_teal", color=CRY_T, cap=False)


@prop(379, ao=.7)
def merchant_body(p):
    """行商人の体（頭と腕は別）。高さ 2m。"""
    fold = lambda a, t, r: r * (1 + (.07 * math.cos(a * 9 + .6 * math.sin(a * 2)) + .03 * math.cos(a * 17)) * (1 - t) ** .7)
    def col(a, t):
        if t < .05 or .12 < t < .15:
            return (.92, .72, .32)
        if .055 < t < .115:
            return (.80, .62, .30) if (a / math.tau * 32) % 1 < .45 else NAVY_D
        return lerp((.20, .25, .54), (.27, .33, .66), t)
    pr = [(1.12, .0), (1.11, .06), (1.10, .10), (1.09, .16), (1.08, .22), (1.07, .28), (1.05, .36), (1.02, .55), (.98, .8), (.92, 1.05), (.84, 1.3), (.72, 1.55), (.56, 1.76), (.36, 1.9)]
    n = len(pr) - 1
    ys = [q[1] / 1.9 for q in pr]
    p.lathe(pr, 72, mat="cloth", color=lambda a, t: col(a, ys[int(round(t * n))]), shape=fold, scale=(1.0, .90))
    # 前の合わせと帯
    p.sheet(lambda u, v: ((u - .5) * (.50 + .30 * v), 1.62 - 1.55 * v, .60 + .42 * math.sin(v * 1.5) - .16 * ((u - .5) * 2) ** 2), 12, 20, .05, "cloth", lambda u, v: (.92, .72, .32) if u < .10 or u > .90 or v > .95 else (.17, .40, .50))
    p.ring(.99, .075, (0, .92, 0), n=40, sides=7, wob=.05, s=(1, 1, .92), mat="leather", color=LEATHER)
    p.block((.30, .26, .07), (.05, .92, 1.0), mat="gold", color=GOLD, bevel=.03)
    p.block((.16, .13, .09), (.05, .92, 1.0), mat="leather", color=LEATHER, bevel=.015)
    for x, s in ((-.52, 1.0), (.58, .85)):
        p.push((x, .66, .90), (0, x * 40, 0), s)
        p.block((.34, .34, .18), (0, 0, 0), mat="leather", color=(.52, .32, .19), bevel=.05, seg=2)
        p.block((.37, .18, .21), (0, .11, .01), mat="leather", color=(.40, .24, .15), bevel=.04)
        p.ball(.032, (0, .02, .12), rings=5, sides=8, mat="gold", color=GOLD)
        p.pop()
    # 襟巻き
    for k, (y, r, c) in enumerate(((1.70, .60, (.93, .60, .18)), (1.86, .52, (.98, .68, .24)))):
        p.ring(r, .17, (0, y, .04), (6, 40 * k, 4 - 8 * k), n=36, sides=9, wob=.16, s=(1, .8, .95), mat="cloth", color=c)
    p.sheet(lambda u, v: (-.34 + (u - .5) * .34 + .10 * v, 1.62 - .85 * v, .70 + .26 * math.sin(v * 1.9) + .03 * math.sin(u * 12)), 8, 12, .05, "cloth", lambda u, v: (.80, .44, .12) if v > .88 or .74 < v < .80 else (.95, .63, .20))
    p.ring(.09, .025, (-.30, 1.52, .84), (80, 0, 0), n=16, sides=6, mat="gold", color=GOLD)
    # 背の荷
    p.push((-.30, .62, -1.0), (0, 186, 0), 1.75)
    PROPS_INNER["backpack"](p)
    p.pop()


@prop(383, ground=False, ao=.5)
def merchant_head(p):
    """行商人の頭巾とフクロウの仮面（目の光は別）。原点は首。"""
    # 頭巾: 前が開いた球
    def hood(rad):
        def fn(u, v):
            a = math.radians(48 + 264 * u)
            e = math.pi * (.06 + .84 * v)
            open_ = 1 - .10 * math.exp(-((u - .5) * 3) ** 2)
            peak = .32 * max(0, math.cos(e)) ** 3
            r = rad * open_ * math.sin(e) ** .8
            return (math.sin(a) * r, math.cos(e) * rad * 1.02 + peak + .05, math.cos(a) * r - .05 - peak * .5)
        return fn
    p.sheet(hood(.86), 34, 20, .06, "cloth", lambda u, v: (.92, .72, .32) if u < .035 or u > .965 else ((.80, .62, .30) if (.07 < u < .10 or .90 < u < .93) else lerp((.29, .35, .68), (.19, .24, .52), v)))
    p.ball(.66, (0, .02, .06), rings=10, sides=20, mat="paint", color=(.05, .05, .08))
    p.push((0, 0, .60))
    # 目のまわりの羽根（二重）
    for s in (-1, 1):
        for ring_, (n, r0, L, w, z) in enumerate(((11, .22, .26, .13, .02), (9, .19, .15, .10, .07))):
            for i in range(n):
                a = math.radians(-150 + 300 * i / (n - 1)) + (0 if s > 0 else math.pi)
                c, d = math.cos(a), math.sin(a)
                k = 1.0 - .25 * (abs(i - (n - 1) / 2) / ((n - 1) / 2))
                p.push((s * .27 + c * r0, .02 + d * r0, z), (0, 0, math.degrees(a) - 90))
                l = L * k
                p.add([(-w * .4, 0, 0), (w * .4, 0, 0), (w * .5, l * .6, -.02), (0, l, -.05), (-w * .5, l * .6, -.02), (0, 0, .045), (0, l * .62, .03)],
                      [[0, 5, 6, 4], [5, 1, 2, 6], [6, 2, 3], [4, 6, 3]], "brass", vary(p, (.80, .62, .36) if ring_ else (.68, .51, .29), .10))
                p.pop()
        p.ring(.185, .034, (s * .27, .02, .10), (90, 0, 0), n=26, sides=7, color=GOLD)
        # 眉の羽角
        p.push((s * .12, .24, .10), (0, 0, s * -58))
        for i in range(4):
            p.block((.10, .50 - .07 * i, .035), (s * (-.02 + .07 * i), .26 - .03 * i, .05 - .018 * i), (0, 0, s * -7 * i), mat="brass", color=vary(p, (.84, .65, .36), .08), bevel=.014, taper=.35)
        p.pop()
    # くちばし
    p.add([(-.12, .10, .10), (.12, .10, .10), (.09, -.12, .10), (0, -.36, .20), (-.09, -.12, .10), (0, .12, .20), (0, -.08, .36)],
          [[0, 6, 5], [5, 6, 1], [1, 6, 2], [6, 3, 2], [6, 4, 3], [0, 4, 6]], "brass", GOLD)
    p.block((.13, .17, .05), (0, .33, .15), (0, 0, 45), mat="crystal_teal", color=CRY_T, bevel=.03)
    p.block((.19, .23, .04), (0, .33, .125), (0, 0, 45), mat="brass", color=GOLD, bevel=.02)
    p.pop()


@prop(389, ground=False)
def merchant_arm(p):
    """行商人の腕。肩が原点、+Y へ伸びる。長さ 1.15m。手のひらは上。"""
    p.lathe([(.17, 0), (.20, .2), (.24, .45), (.29, .66), (.30, .74), (.25, .73), (.12, .60)], 18, mat="cloth", color=lambda a, t: (.92, .72, .32) if .66 < t < .9 else (.24, .30, .60), shape=lambda a, t, r: r * (1 + .06 * math.cos(a * 5) * t), cap=False)
    p.tube([(0, .5, 0), (0, .80, 0), (0, .92, 0)], [.10, .085, .10], 9, "leather", (.14, .13, .16))
    p.ball(.125, (0, .97, 0), (1.0, 1.0, .62), rings=7, sides=10, mat="leather", color=(.14, .13, .16))
    for i in range(4):
        x = -.085 + .057 * i
        p.tube([(x, 1.03, 0), (x * 1.25, 1.15, .015), (x * 1.3, 1.24, .06)], [.036, .034, .026], 6, "leather", (.14, .13, .16))
    p.tube([(.10, .95, .02), (.19, 1.02, .05), (.21, 1.10, .08)], [.038, .034, .026], 6, "leather", (.14, .13, .16))


# ---- ショップの商品（大きさ 1m に収まる形。並べるときに縮める） ----

@prop(401)
def item_stand(p):
    """商品を載せる真鍮の台。直径 0.8m、高さ 0.1m。"""
    p.lathe([(.42, 0), (.42, .04), (.38, .06), (.35, .10), (0, .10)], 32, mat="brass", color=BRASS, cap=False)
    for i in range(4):
        a = math.tau * i / 4
        p.ball(.035, (math.sin(a) * .40, .05, math.cos(a) * .40), rings=6, sides=8, mat="glow_teal", color=TEAL)


@prop(403)
def item_potion(p):
    """霊薬の瓶。高さ 1m。"""
    p.lathe([(.30, 0), (.33, .03), (.30, .08), (.24, .10)], 28, mat="brass", color=BRASS, cap=False)
    p.lathe([(.20, .08), (.33, .16), (.39, .30), (.385, .42), (.30, .56), (.17, .66), (.125, .72), (.12, .82)], 32, mat="glass", color=lambda a, t: (.30, .84, .32) if t < .60 else (.66, .95, .80), cap=False)
    p.lathe([(.12, .80), (.17, .81), (.17, .85), (.12, .86)], 24, mat="glass", color=(.80, .98, .90), cap=False)
    p.lathe([(.10, .84), (.115, .97), (.09, 1.0), (0, 1.0)], 16, mat="wood", color=(.74, .54, .32), cap=False)
    p.ring(.135, .022, (0, .74, 0), n=24, sides=6, mat="leather", color=(.60, .42, .22))
    p.block((.16, .22, .02), (.22, .56, .28), (-14, 24, -12), mat="wood", color=(.86, .72, .46), bevel=.01)


@prop(407)
def item_board(p):
    """魔導基板。幅 1m、高さ 0.8m、少し後ろへ傾けて立つ。"""
    p.push((0, .42, 0), (-12, 0, 0))
    p.block((.98, .72, .07), (0, 0, 0), mat="paint", color=(.12, .36, .34), bevel=.02)
    for (w, h, x, y) in ((1.04, .06, 0, .36), (1.04, .06, 0, -.36), (.06, .78, .5, 0), (.06, .78, -.5, 0)):
        p.block((w, h, .11), (x, y, 0), mat="brass", color=BRASS, bevel=.015)
    for s in (-1, 1):
        for k in range(3):
            y = .22 - .22 * k
            glyph_line(p, [(.14 * s, y * .4), (.26 * s, y), (.44 * s, y)], .045, .022)
        for y in (-.36, .36):
            p.ball(.05, (.5 * s, y, .05), rings=6, sides=8, mat="brass", color=GOLD)
    p.lathe([(.17, .03), (.17, .07), (.12, .09)], 24, r=(90, 0, 0), mat="brass", color=GOLD, cap=False)
    p.lathe([(.12, .07), (.08, .13), (0, .15)], 8, r=(90, 0, 0), mat="glow_teal", color=TEAL, cap=False)
    p.pop()
    for s in (-1, 1):
        p.block((.12, .10, .40), (.36 * s, .05, 0), mat="brass", color=BRASS_D, bevel=.02)


@prop(409)
def item_reel(p):
    """リールの筒。軸は X、幅 1m、直径 0.8m、中心の高さ 0.46m（絵柄は別）。"""
    p.push((0, .46, 0), (0, 0, 90))
    p.lathe([(.36, -.42), (.36, .42)], 40, mat="paint", color=(.95, .91, .80), cap=False)
    for y in (-.14, .14):
        p.ring(.362, .012, (0, y, 0), n=40, sides=5, mat="brass", color=BRASS)
    for s in (-1, 1):
        p.lathe([(.0, .52 * s), (.12, .52 * s), (.14, .48 * s), (.36, .48 * s), (.42, .45 * s), (.42, .39 * s), (.36, .37 * s)][::1 if s < 0 else -1], 40, mat="brass", color=BRASS, cap=False)
        for i in range(8):
            a = math.tau * i / 8
            p.ball(.03, (math.cos(a) * .30, .485 * s, math.sin(a) * .30), rings=5, sides=7, mat="gold", color=GOLD)
    p.pop()
    for s in (-1, 1):
        p.block((.10, .16, .62), (.43 * s, .06, 0), mat="brass", color=BRASS_D, bevel=.025)


# ---- 筐体のレバーの玉（中心が原点。Cabinet3D が差し替える） ----

def knob_cup(p, r0):
    """玉を受ける真鍮の杯と爪。"""
    p.lathe([(.055, -.150), (.075, -.142), (.080, -.128), (.072, -.118), (.092, -.100), (.112, -.076), (.115, -.056), (.112, -.040), (.104, -.036), (.080, -.040)], 48, mat="brass", color=BRASS, cap=False)
    p.ring(.114, .007, (0, -.058, 0), n=48, sides=8, mat="brass", color=GOLD)
    for i in range(6):
        a = math.tau * i / 6
        c, q = math.sin(a), math.cos(a)
        p.tube([(c * .106, -.044, q * .106), (c * (r0 + .009), -.014, q * (r0 + .009)), (c * (r0 + .004), .018, q * (r0 + .004))], [.011, .009, .004], 8, "brass", GOLD)


@prop(421, ground=False, ao=.05)
def knob_round(p):
    """なめらかな水晶の玉。半径 0.095m。"""
    p.ball(.095, rings=24, sides=48, mat="crystal_teal", color=(.30, .78, .74))
    knob_cup(p, .095)


@prop(423, ground=False, ao=.05)
def knob_cut(p):
    """面取りした宝石の玉。半径 0.1m。"""
    n = 10
    rows = [(-.092, .040), (-.055, .084), (.0, .102), (.052, .086), (.086, .048)]
    pts = [[(math.sin(math.tau * (i + .5 * (j % 2)) / n) * r, y, math.cos(math.tau * (i + .5 * (j % 2)) / n) * r) for i in range(n)] for j, (y, r) in enumerate(rows)]
    base = (.20, .55, .92)
    tone = lambda: tuple(min(1, c * p.rng.uniform(.80, 1.22)) for c in base)
    for j in range(len(rows) - 1):
        for i in range(n):
            a, b = pts[j], pts[j + 1]
            k = (i + 1) % n
            if j % 2 == 0:
                p.add([a[i], a[k], b[i]], [[0, 1, 2]], "crystal_teal", tone())
                p.add([a[k], b[k], b[i]], [[0, 1, 2]], "crystal_teal", tone())
            else:
                p.add([a[i], b[k], b[i]], [[0, 1, 2]], "crystal_teal", tone())
                p.add([a[i], a[k], b[k]], [[0, 1, 2]], "crystal_teal", tone())
    p.add(pts[-1], [list(range(n))], "crystal_teal", (.45, .78, 1.0))
    p.add(pts[0], [list(range(n))[::-1]], "crystal_teal", base)
    knob_cup(p, .098)


PROPS_INNER = {n: globals()[n] for n in list(PROPS)}


def main():
    args = sys.argv[1:]
    out = args[0] if args else os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/models/props/props.glb")
    names = args[1:] or list(PROPS)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    total = 0
    for n in names:
        p = PROPS[n]()
        t = p.tris()
        total += t
        p.build()
        print("%-18s %6d 三角形" % (n, t))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    export(os.path.abspath(out))
    print("合計 %d 部品 %d 三角形 -> %s (%.1f MB)" % (len(names), total, out, os.path.getsize(out) / 1e6))


if __name__ == "__main__":
    main()
