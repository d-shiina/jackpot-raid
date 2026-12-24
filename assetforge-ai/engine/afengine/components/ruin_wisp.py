"""ランプウィスプ。古い風のランプ（笠と受け皿）をすみかにした、丸い火の精。

全高 5 で作り、ゲーム側で縮める。正面は -Y。炎は形そのものを作り、揺れと色はシェーダー（af_flame）が付ける。
炎の頂点の色: R = 熱さ（1 芯 / 0 先）、G = 揺れの大きさ、B = 部品ごとの揺れのずれ。
"""
from math import atan, cos, pi, radians, sin

from mathutils import Vector

from .. import geo as G
from .. import poly as P
from ..geo import R, S, T
from . import altar as A
from .ruin_goods import radius_at, swirl_on

GROUPS = {"wisp": ("wisp_lamp", "wisp_flame", "wisp_face", "wisp_hand_l", "wisp_hand_r", "wisp_orb")}


def fire(ctx, name, path, rad, heat, sway, seg=28, ridge=0.0, twist=0.0, lobes=5, M=None, sc=(1, 1), slot="flame"):
    """中心の線 path と太さ rad（同じ数の点）に沿う炎。ridge で、ねじれた炎の筋を付ける。"""
    pts = [Vector(p) for p in P.spline(path, 6)]
    rr = [max(r[0], .004) for r in P.spline([(r, 0) for r in rad], 6)]
    n = len(pts)
    ph = ctx.rng.uniform(0, 1)
    rings, info = [], []
    x = Vector((1, 0, 0))                                 # 輪の向きは前の輪から引き継ぐ（曲がりの途中でねじれないように）
    for i, (p, r) in enumerate(zip(pts, rr)):
        t = i / (n - 1)
        d = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        x = (x - d * x.dot(d)).normalized()
        y = d.cross(x)
        ring = []
        for j in range(seg):
            a = 2 * pi * j / seg
            k = 1 + ridge * min(1, t * 2.5) * (abs(sin(lobes * a / 2 + twist * t)) - .5)
            ring.append(p + x * (cos(a) * r * k * sc[0]) + y * (sin(a) * r * k * sc[1]))
        rings.append(ring)
        info.append(t)
    v, f = G._bridge(rings, False)
    ob = G.from_pydata(ctx, name, v, f, slot, None, recalc=True)
    at = ob.data.color_attributes.new("Shade", "FLOAT_COLOR", "POINT")
    for i, q in enumerate(ob.data.vertices):
        t = info[min(i // seg, n - 1)]                    # 頂点は輪の順に並ぶ（重なる点が無いので、整理されても順は変わらない）
        at.data[i].color = (heat[0] + (heat[1] - heat[0]) * t, sway[0] + (sway[1] - sway[0]) * t, ph, 1)
    if M is not None:
        ob.data.transform(M)
    return ob


def wisp_lamp(ctx):
    # 笠。つりがね形の緑青の屋根。上は煙突になっていて、火が抜ける
    cap = [(1.30, 3.02), (1.34, 3.10), (1.22, 3.24), (1.02, 3.50), (.80, 3.78), (.56, 3.98), (.46, 4.06)]
    G.lathe(ctx, "cap", [(1.18, 3.06)] + cap + [(.36, 4.06), (.38, 3.95), (.70, 3.70), (1.00, 3.30), (1.18, 3.06)], "trim", 56)
    A.ring(ctx, "brim", 1.33, .13, "gold", T(0, 0, 3.07), 0, .9, 56)
    A.ring(ctx, "neck", .47, .15, "gold", T(0, 0, 4.08), 0, .9, 40)
    G.lathe(ctx, "chimney", [(.40, 4.06), (.36, 4.20), (.44, 4.34), (.50, 4.38), (.44, 4.40), (.32, 4.34), (.28, 4.10)], "edge", 36)
    cs = P.spline(cap, 4)
    for i, a in enumerate((0, 90, 180, 270)):
        swirl_on(ctx, f"cs{i}", .19, 3.40, cs, .07, "gold", a, 1 if i % 2 else -1, tail=[(.0, .19), (.30, .10), (.46, -.16)])
    for i in range(8):                                    # 軒の羽根。先が少し跳ねる
        a = 22.5 + 45 * i
        k = R("Z", a) @ T(0, -1.16, 3.20) @ R("X", 122)
        A.front(ctx, f"eave{i}", A.feather(.74, .56, 0, 7), .09, "edge" if i % 2 else "trim", k, 0, .035, segs=2)
        A.line(ctx, f"eave_l{i}", [(0, .74 * t) for t in (.12, .4, .65, .85)], .05, "gold", k @ T(0, .0, 0) @ R("X", 90), .7, taper=lambda t: 1.1 - .7 * t, seg=6)
    # 受け皿。火を下から支える、つぼみの形
    bowl = [(.20, .98), (.52, 1.06), (.86, 1.30), (1.04, 1.58)]
    G.lathe(ctx, "bowl", bowl + [(.94, 1.60), (.76, 1.36), (.44, 1.16), (.20, 1.12)], "trim", 48)
    A.ring(ctx, "bowl_g", 1.02, .11, "gold", T(0, 0, 1.60), 0, .9, 48)
    A.ring(ctx, "bowl_b", .27, .13, "gold", T(0, 0, 1.00), 0, .9, 32)
    for i in range(6):
        k = R("Z", 60 * i) @ T(0, -.36, .93) @ R("X", 47)
        A.front(ctx, f"sepal{i}", A.feather(1.0, .62, 0, 8), .08, "edge", k, 0, .035, segs=2)
        A.line(ctx, f"sepal_l{i}", [(0, t) for t in (.15, .4, .65, .85)], .05, "gold", k @ T(0, -.08, 0) @ R("X", 90), .7, taper=lambda t: 1.1 - .7 * t, seg=6)
    # 笠と受け皿をつなぐ細い柱。顔の前は空ける
    for i, a in enumerate((68, 124, 180, 236, 292)):
        c, s = cos(radians(a - 90)), sin(radians(a - 90))
        G.tube(ctx, f"rib{i}", [(r * c, r * s, z) for r, z in P.spline([(1.00, 1.58), (1.26, 1.95), (1.34, 2.40), (1.24, 3.04)], 6)], .048, "gold", 8)


def wisp_flame(ctx):
    # 体。しずく形の丸い火。上は笠の中へ細くなって入る
    fire(ctx, "body", [(0, 0, 1.18), (0, 0, 1.40), (0, 0, 1.80), (0, 0, 2.25), (0, 0, 2.72), (0, 0, 3.15), (0, 0, 3.6)],
         [.30, .78, 1.05, 1.10, .98, .74, .40], (1, .72), (.0, .10), 48, .0, 0, 5)
    # 煙突から噴き出す火。前髪のように 1 回うねる
    fire(ctx, "plume", [(0, 0, 4.10), (0, 0, 4.45), (.06, .02, 4.85), (.24, .06, 5.30), (.16, .10, 5.80), (-.12, .12, 6.22), (-.42, .12, 6.46)],
         [.26, .46, .60, .54, .36, .17, .006], (1.2, .0), (.10, 1), 40, .42, 3.4, 5)
    for i, (x, r, lean, h) in enumerate(((-.30, .22, -.42, 1.0), (.36, .20, .46, .82))):
        fire(ctx, f"tuft{i}", [(x * .6, 0, 4.30), (x + lean * .3, 0, 4.62), (x + lean * .8, .04, 4.62 + h * .45), (x + lean * .6, .05, 4.62 + h * .9)],
             [r * .8, r, r * .62, .01], (.75, .05), (.2, 1), 18, .2, 2, 3)
    # ほおの火。柱のあいだから外へはねる
    for s in (-1, 1):
        for i, (z, L, r) in enumerate(((2.05, .72, .28), (2.56, .56, .22))):
            fire(ctx, f"cheek{s}{i}", [(s * .80, .12, z - .10), (s * 1.12, .16, z), (s * (1.12 + L * .55), .20, z + L * .42), (s * (1.08 + L * .62), .22, z + L * 1.05)],
                 [r * 1.2, r, r * .62, .01], (.7, .05), (.1, .9), 18, .16, 2, 3)
    # しっぽ。受け皿の下から、くるりと巻く
    fire(ctx, "tail", [(0, 0, 1.10), (.02, .04, .80), (.20, .10, .42), (.18, .14, .0), (-.14, .14, -.24), (-.54, .10, -.12), (-.68, .08, .22), (-.52, .07, .46)],
         [.20, .31, .31, .26, .19, .13, .075, .006], (1.0, .05), (.0, .9), 24, .06, 1, 3)


def _on_body(x, z, lift):
    """体の表面（正面）の位置と向き。"""
    prof = P.spline([(.78, 1.40), (1.05, 1.80), (1.10, 2.25), (.98, 2.72), (.74, 3.15)], 8)
    r = radius_at(prof, z)
    a = x / r
    dz = (radius_at(prof, z + .05) - radius_at(prof, z - .05)) / .1
    return T(r * sin(a), -r * cos(a), z) @ R("Z", math_deg(a)) @ R("X", 90 - math_deg(atan(-dz))) @ T(0, 0, lift)


def math_deg(a):
    return a * 180 / pi


def _disc(ctx, name, M, w, h, slot, dome=.05, seg=32):
    prof = [(1.0, -.6), (1.0, .0), (.86, .55), (.55, .88), (.0004, 1.0)]
    G.lathe(ctx, name, prof, slot, seg, M @ S(w, h, dome))


def wisp_face(ctx):
    for s in (-1, 1):                                     # 大きな丸い目。光を 2 つ入れる
        m = _on_body(s * .40, 2.20, 0)
        _disc(ctx, f"eye{s}", m, .185, .275, "pupil", .07)
        _disc(ctx, f"warm{s}", m @ T(0, -.12, .045), .115, .10, "amber", .03, 20)
        _disc(ctx, f"hi{s}", m @ T(-.055, .10, .055), .066, .085, "spark", .03, 18)
        _disc(ctx, f"hj{s}", m @ T(.07, -.06, .06), .028, .034, "spark", .02, 12)
        _disc(ctx, f"blush{s}", _on_body(s * .72, 1.93, .0), .13, .07, "rouge", .02, 20)
    pts = [(_on_body(x, 1.88 + 3.2 * x * x, .012).translation) for x in [-.15 + .30 * i / 10 for i in range(11)]]
    G.tube(ctx, "mouth", pts, lambda t: .030 * (sin(pi * min(max(t, .06), .94)) ** .5), "pupil", 8)


def _hand(ctx, s):
    """手。柱の外に浮く、しずく形の小さな火。手のひらを上へ向け、親指が内側に立つ。"""
    fire(ctx, "palm", [(s * 1.46, -.42, 1.40), (s * 1.52, -.56, 1.46), (s * 1.62, -.74, 1.60), (s * 1.70, -.84, 1.84), (s * 1.74, -.84, 2.06)], [.10, .21, .22, .13, .01], (.95, .25), (.0, .35), 22, 0, 0, 3)
    fire(ctx, "thumb", [(s * 1.52, -.62, 1.52), (s * 1.42, -.76, 1.68), (s * 1.40, -.80, 1.88)], [.12, .09, .01], (.85, .4), (.0, .3), 14, 0, 0, 3)


def wisp_hand_l(ctx):
    _hand(ctx, 1)


def wisp_hand_r(ctx):
    _hand(ctx, -1)


def wisp_orb(ctx):
    """まわりを漂う小さなともしび。仲間を癒やすたびに 1 つ飛んでいく。原点は中心。"""
    G.lathe(ctx, "cup", [(.0004, -.30), (.07, -.27), (.10, -.20), (.20, -.13), (.25, -.02), (.21, -.02), (.0004, -.10)], "trim", 24)
    A.ring(ctx, "cup_g", .235, .05, "gold", T(0, 0, -.02), 0, .9, 24)
    G.lathe(ctx, "knob", [(.0004, -.42), (.05, -.38), (.05, -.33), (.0004, -.28)], "gold", 12)
    fire(ctx, "light", [(0, 0, -.12), (0, 0, .0), (0, 0, .16), (.03, 0, .34), (-.02, 0, .52)], [.12, .20, .19, .10, .008], (1, .1), (.0, .7), 20, .12, 2, 3)
