"""運命機関の祭壇（筐体）の部品を作り、1 つの GLB にまとめる。

使い方: python3 tools/blender/build_altar.py [出力.glb] [名前 名前 …]   （要 bpy numpy。名前を渡すとその部品だけ）
既定の出力は assets/models/altar/altar.glb。その後 Godot で --import。

部品の名前は「部位_シリーズ」（例 core_base_thunder）。シリーズは shrine・thunder・blood・bastion・maw（暴食の顎）・orrery（天球の機構）・kaisen（特上海鮮丼）の 7 つで、
どのシリーズも同じ位置・同じ大きさなので、装備の部位ごとに混ぜて使える（docs/FATE_ENGINE.md）。
座標は Godot と同じ（Y が上、手前が +Z）。単位は筐体のローカル座標（画面では 1.30 倍）。
操作台の面（deck）は手前へ 38.5 度傾いた平面で、部品は「面の上」の座標（x, 高さ, 手前向き）で書く。
FateEngine3D（src/view3d/altar/）の寸法と合わせること。
"""
import math
import os
import sys

import bpy
from mathutils import Vector
from mathutils.noise import noise as pnoise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import prop_kit  # noqa: E402
from prop_kit import Prop, export  # noqa: E402

# ---- 寸法（FateEngine3D と共通） ----
DECK = ((0, .6675, .605), (38.5, 0, 0))   # 操作台の面の中心と傾き
REEL_R, REEL_W, PITCH, REEL_Y = .4108, .505, .517, 1.2182     # REEL_R はリールの手前の面の位置（Cabinet3D.REEL_FRONT）。ゲームでは窓ごと Cabinet3D.REEL_LIFT だけ上げて置く
HALF = 49.2                               # リール窓の上下の端（度）
CORE_X, BTN_X = -.90, (-.484, 0, .484)
BOARD_X = 1.60
RACK = (-.90, .842, .400)                 # 装填部の台の上面の中心
SOCKET_DX = .128

prop_kit.WEAR.update({"a_stone": .26, "a_armor": .5, "a_obsid": .7, "a_steel": .45, "a_dark": .1, "gold": .3, "gem": .3})
prop_kit.WEAR.update({"ascend": .2, "a_wood": .2, "a_food": .0})
prop_kit.FLAT |= {"circuit", "rune", "shell", "gem", "emblem"}

SERIES = {
    # 面の石・縁の石・象嵌・金具・くぼみ・宝石
    "shrine": dict(mat="a_stone", face=(.84, .81, .73), edge=(.93, .90, .82), dark=(.40, .40, .37), trim="gold", tc=(1.0, .79, .34), metal="brass", mc=(.80, .60, .30), gem=(.30, .92, .80), sides=0),
    "thunder": dict(mat="a_armor", face=(.17, .22, .42), edge=(.24, .31, .56), dark=(.06, .08, .17), trim="gold", tc=(1.0, .82, .36), metal="gold", mc=(.88, .68, .28), gem=(.36, .72, 1.0), sides=6),
    "blood": dict(mat="a_obsid", face=(.135, .095, .115), edge=(.22, .13, .15), dark=(.06, .03, .04), trim="brass", tc=(.74, .36, .24), metal="brass", mc=(.50, .22, .18), gem=(.98, .16, .20), sides=0),
    "bastion": dict(mat="a_steel", face=(.46, .50, .55), edge=(.62, .66, .70), dark=(.18, .20, .23), trim="brass", tc=(.86, .70, .42), metal="iron", mc=(.40, .44, .50), gem=(.62, .84, 1.0), sides=0),
    "maw": dict(mat="a_obsid", face=(.23, .10, .10), edge=(.34, .15, .13), dark=(.09, .03, .03), trim="brass", tc=(.80, .52, .26), metal="iron", mc=(.36, .25, .20), gem=(1.0, .58, .12), sides=0),
    "orrery": dict(mat="a_stone", face=(.30, .30, .46), edge=(.90, .87, .80), dark=(.10, .10, .22), trim="gold", tc=(1.0, .84, .48), metal="gold", mc=(.86, .78, .60), gem=(.42, .42, .84), sides=0),
    # 白木のカウンターと朱塗りの縁。宝石はいくら
    "kaisen": dict(mat="a_wood", face=(.88, .70, .47), edge=(.66, .15, .09), dark=(.09, .13, .11), trim="gold", tc=(1.0, .80, .38), metal="gold", mc=(.30, .33, .30), gem=(1.0, .42, .12), sides=0),
}
BONE = (.90, .82, .64)                    # 暴食の顎の牙
CORES = ((.98, .26, .20), (.30, .56, 1.0), (.34, .92, .50))   # オルディアの三つの核（赤・青・緑）

PARTS = {}


def part(name, seed=1, **kw):
    """シリーズごとに作る部品。kw は Prop へ。"""
    def deco(fn):
        for s in SERIES:
            def make(s=s):
                p = Prop("%s_%s" % (name, s), seed, **{"ground": False, "ao": .10, **kw})
                fn(p, s, SERIES[s])
                return p
            PARTS["%s_%s" % (name, s)] = make
        return fn
    return deco


def common(name, seed=1, **kw):
    def deco(fn):
        def make():
            p = Prop(name, seed, **{"ground": False, "ao": .08, **kw})
            fn(p)
            return p
        PARTS[name] = make
        return fn
    return deco


def lerp(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def mul(c, k):
    return tuple(x * k for x in c)


def vary(p, c, k=.06):
    return mul(c, 1 + (p.rng.random() - .5) * 2 * k)


# ---- 面の上の帯（象嵌・回路）----

def spline(pts, n=10):
    """点を通るなめらかな線（Catmull-Rom）。"""
    P = [Vector(q) for q in pts]
    P = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]
    out = []
    for i in range(1, len(P) - 2):
        for k in range(n):
            t = k / n
            a, b, c, d = P[i - 1], P[i], P[i + 1], P[i + 2]
            out.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(P[-2])
    return out


def ribbon(p, pts, width, mat, color, h=.004, base=0.0, uv=False, taper=False, closed=False):
    """面（x, 手前）の上の線に沿う、かまぼこ形の帯。uv のとき U は始点からの長さ（m）、V は幅。"""
    P = [Vector((q[0], q[1])) for q in pts]
    n = len(P)
    acc, vs, us = 0.0, [], []
    for i, q in enumerate(P):
        a = P[(i - 1) % n] if closed else P[max(i - 1, 0)]
        b = P[(i + 1) % n] if closed else P[min(i + 1, n - 1)]
        d = (b - a)
        d = d.normalized() if d.length > 1e-7 else Vector((1, 0))
        nn = Vector((-d.y, d.x))
        w = width * .5
        if taper:
            t = i / max(n - 1, 1)
            w *= max(math.sin(math.pi * min(max(t, .02), .98)) ** .6, .12) if taper is True else taper(t)
        if i:
            acc += (q - P[i - 1]).length
        for s, y in ((-1, 0), (-.62, h), (.62, h), (1, 0)):
            e = q + nn * w * s
            vs.append((e.x, base + y, e.y))
            us.append((acc, s * .5 + .5))
    fs, uvs = [], []
    for i in range(n if closed else n - 1):
        for k in range(3):
            j = (i + 1) % n
            f = [i * 4 + k, i * 4 + k + 1, j * 4 + k + 1, j * 4 + k]
            fs.append(f)
            uvs.append([us[q] for q in f])
    p.add(vs, fs, mat, color, uvs=uvs if uv else None)


def spiral(cx, cy, r0, r1, a0, a1, n=22):
    out = []
    for i in range(n + 1):
        t = i / n
        a, r = math.radians(a0 + (a1 - a0) * t), r0 + (r1 - r0) * t
        out.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return out


def poly(p, pts, h, base, mat, color, bevel=.004):
    """面の上に置く、角を落とした板（多角形）。"""
    n = len(pts)
    c = Vector((sum(q[0] for q in pts) / n, sum(q[1] for q in pts) / n))
    inner = []
    for q in pts:
        d = c - Vector(q)
        inner.append(Vector(q) + d.normalized() * min(bevel * 1.4, d.length * .5))
    area = sum(pts[i][0] * pts[(i + 1) % n][1] - pts[(i + 1) % n][0] * pts[i][1] for i in range(n))
    vs = [(q[0], base, q[1]) for q in pts] + [(q[0], base + h - bevel, q[1]) for q in pts] + [(q.x, base + h, q.y) for q in inner]
    fs = []
    for j in range(2):
        for i in range(n):
            a, b = j * n + i, j * n + (i + 1) % n
            fs.append([a, b, b + n, a + n])
    fs.append([2 * n + i for i in range(n)])
    if area > 0:                       # 上から見て表が上を向くようにそろえる
        fs = [f[::-1] for f in fs]
    p.add(vs, fs, mat, color)


def jewel(p, x, y, z, r, color, setting="gold", sc=(1.0, .79, .34), sides=4, h=.6, rot=0.0):
    """台座つきの小さな宝石（上向き）。"""
    p.lathe([(r * 1.55, 0), (r * 1.55, r * .30), (r * 1.25, r * .52), (r * 1.02, r * .40), (r * .95, r * .1)], sides, (x, y, z), (0, rot, 0), mat=setting, color=sc, cap=False)
    p.lathe([(r * 1.02, r * .2), (r * .72, r * h), (0, r * (h + .18))], sides, (x, y, z), (0, rot, 0), mat="gem", color=lambda a, t: lerp(color, (1, 1, 1), .45 * t), cap=False)


def ngon_shape(sides, soft=0.0):
    """回転体の断面を多角形にする（半径の倍率）。"""
    if not sides:
        return None
    step = math.tau / sides

    def f(a, t, r):
        k = math.cos(step / 2) / math.cos((a % step) - step / 2)
        return r * (k * (1 - soft) + soft)
    return f


def fang(p, at, rot, L, w=.26, n=7):
    """牙 1 本。根元から先へ、内側に反る。"""
    p.push(at, rot)
    k = L * w
    p.tube([(0, -L * .08, 0), (0, L * .30, L * .05), (0, L * .66, L * .02), (0, L, -L * .10)], [k, k * .86, k * .50, k * .04], n, "a_stone", vary(p, BONE, .10))
    p.pop()


def orbit(p, r, tilt, yaw, S, beads=(), w=.0034, at=(0, 0, 0)):
    """傾いた軌道の輪と、その上の星。beads は [(角度, 大きさ, 色)]。"""
    p.push(at, (tilt, yaw, 0))
    p.ring(r, w, (0, 0, 0), n=56, sides=6, mat=S["trim"], color=S["tc"])
    for a, k, col in beads:
        b = math.radians(a)
        p.ball(k, (math.sin(b) * r, 0, math.cos(b) * r), (1, 1, 1), 8, 14, mat="gem", color=col)
    p.pop()


# ---- 海鮮（特上海鮮丼） ----

TUNA, TORO, SALMON = (.80, .10, .13), (.98, .52, .50), (1.0, .46, .20)
IKURA, NORI, SHISO, RICE = (1.0, .36, .08), (.045, .075, .055), (.22, .50, .16), (.98, .96, .90)


def neta(p, at, rot, size, color, lines=4):
    """刺身の一切れ。長さは X、手前が Z。白い筋が斜めに入り、両端が垂れる。"""
    L, H, W = size
    p.push(at, rot)
    droop = lambda x: -H * 1.1 * (abs(x) / (L * .5)) ** 2.4
    n = 9
    xs = [L * (i / (n - 1) - .5) for i in range(n)]
    ring = [(-.50, -.25), (-.42, .32), (-.18, .5), (.18, .5), (.42, .32), (.50, -.25), (.34, -.5), (-.34, -.5)]
    vs, fs, k = [], [], len(ring)
    for x in xs:
        s = (1 - (abs(x) / (L * .5)) ** 5 * .35)
        vs += [(x, droop(x) + H * y, W * z * s) for z, y in ring]
    for i in range(n - 1):
        for j in range(k):
            a, b = i * k + j, i * k + (j + 1) % k
            fs.append([a, b, b + k, a + k])
    fs += [list(reversed(range(k))), [(n - 1) * k + j for j in range(k)]]
    top = lerp(color, (1, .9, .85), .16)
    p.add(vs, fs, "a_food", lambda i: top if i % k in (2, 3) else vary(p, color, .05))
    for i in range(lines):                         # 白い筋
        x = L * (-.36 + .72 * i / max(lines - 1, 1))
        q = [(x + W * .30 * u, droop(x + W * .30 * u) + H * (.52 if abs(u) < .6 else .36), W * .40 * u) for u in (-1, -.5, 0, .5, 1)]
        p.tube(q, [H * .03, H * .08, H * .09, H * .08, H * .03], 5, "a_food", lerp(color, (1, .93, .88), .72))
    p.pop()


def ikura(p, at, r, mat="gem", q=(7, 12)):
    """いくら 1 粒。中に濃い核が見える。"""
    x, y, z = at
    p.ball(r, at, (1, .95, 1), *q, mat=mat, color=lambda a, t: lerp(vary(p, IKURA, .03), (1, .74, .40), .5 * t))
    p.ball(r * .34, (x + r * .22, y + r * .70, z + r * .42), (1, .8, 1), 4, 6, mat="a_food", color=(.86, .10, .03))


def shrimp(p, at, rot, L, r, curl=165):
    """エビ。付け根から上へ伸びて前（-Z）へ丸まり（curl 度）、先に尾びれが開く。"""
    p.push(at, rot)
    n = 13
    pts, rad = [], []
    for i in range(n):
        t = i / (n - 1)
        a = math.radians(-10 + curl * t)
        pts.append((0, L * .46 * math.sin(a) / math.sin(math.radians(90)) + L * .10 * t, L * .34 * (math.cos(a) - 1)))
        rad.append(r * (1.0 - .55 * t) * (1.08 if i % 2 == 0 else .92))
    p.tube(pts, rad, 9, "a_food", lambda i: (1.0, .36, .17) if (i // 9) % 2 == 0 else (1.0, .86, .77))   # 赤と白の縞
    end, d = Vector(pts[-1]), (Vector(pts[-1]) - Vector(pts[-2])).normalized()
    for s in (-1, 0, 1):                           # 尾びれ
        tip = end + d * r * 2.4 + Vector((s * r * 1.5, 0, 0))
        p.tube([end, (end + tip) / 2 + Vector((s * r * .3, 0, 0)), tip], [r * .30, r * .46, r * .08], 6, "a_food", (.95, .20, .10))
    p.pop()


def shiso(p, at, rot, L):
    """大葉。"""
    p.push(at, rot)
    n = 9
    side = [(math.sin(math.pi * (i / n) ** .8) * L * .36 * (1.0 if i % 2 else .86), L * (i / n)) for i in range(n + 1)]
    vs, cs, fs = [], [], []
    for x, z in side:
        for u in (-1, 0, 1):
            vs.append((x * u, .10 * abs(x) + .10 * L * math.sin(z / L * 3), z))
            cs.append(lerp(SHISO, (.45, .72, .30), .5 if u == 0 else 0))
    for i in range(n):
        for u in (0, 1):
            a = i * 3 + u
            fs.append([a, a + 3, a + 4, a + 1])
    p.add(vs, fs, "a_food", lambda i: cs[i])       # 表と裏
    p.add(vs, [f[::-1] for f in fs], "a_food", lambda i: cs[i])
    p.pop()


def rice(p, at, r, h, grains=60):
    """ごはんの山。表面に米粒が並ぶ。"""
    x, y, z = at
    p.lathe([(r, 0), (r * .92, h * .5), (r * .62, h * .88), (0, h)], 24, at, mat="a_food", color=mul(RICE, .94), cap=False)
    for i in range(grains):
        a, q = i * 2.39996, math.sqrt((i + .5) / grains)
        hh = h * (1 - q * q * .62)
        k = r * .075
        p.push((x + math.cos(a) * q * r * .95, y + hh, z + math.sin(a) * q * r * .95), (0, p.rng.random() * 360, 0))
        p.ball(k, (0, 0, 0), (1.9, .8, .8), 3, 5, mat="a_food", color=vary(p, RICE, .04))
        p.pop()


def toppings(p, r, y, lit="gem"):
    """丼の上の具。上から見て、奥にエビ、左にマグロ、右にサーモン、手前にいくら。"""
    for i in range(4):                             # マグロと大トロ
        a = 200 + 30 * i
        b = math.radians(a)
        neta(p, (math.sin(b) * -r * .52, y + r * .13 + .02 * r * i, math.cos(b) * r * .50), (12, 90 - a + 180, 0), (r * .74, r * .15, r * .36), TUNA if i % 2 == 0 else TORO, 4)
    for i in range(3):                             # サーモン
        a = math.radians(38 + 34 * i)
        neta(p, (math.sin(a) * r * .55, y + r * .13 + .02 * r * i, -math.cos(a) * r * .34), (10, 90 - math.degrees(a), 0), (r * .70, r * .15, r * .36), SALMON, 5)
    for i, s in enumerate((-1, 0, 1)):
        shiso(p, (s * r * .30, y + r * .10, -r * .55), (-30, 180 + s * 34, 0), r * .52)
    shrimp(p, (-r * .10, y + r * .08, -r * .30), (0, 25, 0), r * .92, r * .125)
    shrimp(p, (r * .20, y + r * .08, -r * .26), (0, -20, 0), r * .92, r * .125)
    k = r * .105                                   # いくら
    for i in range(15):
        a, q = i * 2.39996, math.sqrt(i / 15)
        ikura(p, (math.cos(a) * q * r * .34, y + r * .22 + k * (1.7 - 1.9 * q * q), r * .42 + math.sin(a) * q * r * .30), k, lit)
    p.ball(r * .10, (-r * .44, y + r * .24, r * .52), (1.2, .8, 1), 6, 10, mat="a_food", color=(.58, .78, .32))   # わさび


def donburi(p, at, r, S, food=True):
    """海鮮丼 1 杯。r は口の半径。朱塗りの椀に金の口。"""
    p.push(at)
    t, c = S["trim"], S["tc"]
    p.lathe([(0, .0), (r * .46, 0), (r * .46, r * .10), (r * .52, r * .12), (r * .84, r * .36), (r * 1.0, r * .72)], 36, mat="a_food", color=(.50, .06, .045), cap=False)
    p.lathe([(r * .96, r * .72), (r * .90, r * .56), (r * .70, r * .40)], 36, mat="a_food", color=(.10, .03, .03), cap=False)
    p.ring(r * .98, r * .030, (0, r * .72, 0), n=36, sides=6, mat=t, color=c)
    p.ring(r * .74, r * .014, (0, r * .285, 0), n=36, sides=5, mat=t, color=c)
    if food:
        rice(p, (0, r * .50, 0), r * .90, r * .26, 40)
        toppings(p, r * .94, r * .70)
    p.pop()


def nigiri(p, at, L, color, yaw=0):
    """握り 1 貫。"""
    p.push(at, (0, yaw, 0))
    p.ball(L * .5, (0, L * .16, 0), (.86, .34, .44), 8, 14, mat="a_food", color=RICE)
    neta(p, (0, L * .36, 0), (0, 0, 0), (L, L * .15, L * .46), color, 5)
    p.pop()


def gunkan(p, at, L):
    """いくらの軍艦巻き。"""
    p.push(at)
    p.lathe([(L * .5, 0), (L * .5, L * .52), (L * .46, L * .52), (L * .46, L * .36), (0, L * .36)], 24, mat="a_food", color=NORI, cap=False, scale=(1, .62))
    for i in range(9):
        a, q = i * 2.39996, math.sqrt(i / 9)
        ikura(p, (math.cos(a) * q * L * .36, L * (.56 - .10 * q), math.sin(a) * q * L * .20), L * .115, q=(5, 9))
    p.pop()


def deck(p):
    p.push(*DECK)


# ---- 祭壇の本体 ----

SECTIONS = [(-2.75, -2.02), (-2.02, -1.235), (-1.235, -.665), (-.665, -.234), (-.234, .234), (.234, .640), (.640, 1.405), (1.405, 2.02), (2.02, 2.75)]


def scroll(p, x, side, S, k=1.0, z=0.0):
    """金の唐草。side = +1 で右へ伸びる。"""
    q = lambda pts: [(x + side * a * k, z + b * k) for a, b in pts]
    t, c = S["trim"], S["tc"]
    w = .0125 * k
    main = q(spiral(.10, .0, .012, .058, 520, 180)) + q(spline([(.042, .0), (.06, -.055), (.13, -.095), (.22, -.06), (.30, .03), (.40, .075), (.50, .04), (.56, -.03)]))
    ribbon(p, main, w, t, c, .0055, taper=lambda u: .45 + .55 * math.sin(math.pi * min(u * 1.05, 1)))
    ribbon(p, q(spiral(.505, -.045, .008, .055, 420, 60)), w * .85, t, c, .005, taper=lambda u: .5 + .5 * u)
    ribbon(p, q(spline([(.22, -.06), (.27, -.10), (.34, -.105), (.38, -.075)])), w * .8, t, c, .005, taper=True)
    ribbon(p, q(spiral(.255, .068, .006, .034, 560, 250)), w * .7, t, c, .0045, taper=lambda u: .5 + .5 * u)
    for a, b, r in ((.165, -.055, -40), (.325, .035, 60), (.44, .10, 10), (.44, -.015, 150)):   # 葉
        ca, sa = math.cos(math.radians(r)), math.sin(math.radians(r))
        leaf = [(a + ca * u * .06 - sa * .010 * math.sin(u * 3.1), b + sa * u * .06 + ca * .010 * math.sin(u * 3.1)) for u in (0, .2, .4, .6, .8, 1)]
        ribbon(p, q(leaf), .021 * k, t, c, .0055, taper=True)


def bolt_mark(p, x, z, k, side, S):
    """稲妻の紋（雷神）。"""
    pts = [(.05, -.10), (-.045, .012), (.004, .012), (-.03, .10), (.062, -.022), (.012, -.022)]
    q = [(x + side * a * k, z + b * k) for a, b in pts]
    c = Vector((x, z))
    n = len(q)
    vs = [(a, .0, b) for a, b in q] + [(a, .010, b) for a, b in q]
    fs = [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)] + [[n, n + 1, n + 2, n + 5], [n + 2, n + 3, n + 4, n + 5]]
    if side < 0:
        fs = [f[::-1] for f in fs]
    fs = [f[::-1] for f in fs[:n]] + [f for f in fs[n:]]
    p.add(vs, fs + [f[::-1] for f in fs], S["trim"], S["tc"])


def wing(p, s, S, side):
    """操作台の左右の翼の飾り。画面の端まで続く。"""
    a, b = side * 1.30, side * 2.70
    x0, x1 = min(a, b), max(a, b)
    # 金の縁取り（内側に細い線）
    for z, w in ((-.142, .010), (.142, .010), (-.126, .0035), (.126, .0035)):
        ribbon(p, [(x0, z), (x1, z)], w, S["trim"], S["tc"], .005)
    if s == "shrine":
        for x, k, d in ((1.99, 1.0, -1), (2.02, 1.0, 1)):
            if side < 0 or d > 0:
                scroll(p, side * x, side * d, S, k)
        if side < 0:
            jewel(p, -2.005, .002, 0, .024, S["gem"], S["trim"], S["tc"])
    elif s == "thunder":
        for i in range(7):
            x = side * (1.40 + .19 * i)
            if side > 0 and i < 3:
                continue
            q = [(x, -.11), (x + side * .17, -.11), (x + side * .13, .11), (x - side * .04, .11)]
            poly(p, q, .016, 0, S["mat"], vary(p, S["edge"]), .005)
            ribbon(p, [(x + side * .018, -.098), (x - side * .022, .098)], .006, S["trim"], S["tc"], .005, .016)
            if i % 2 == 0:
                p.push((0, .016, 0))
                bolt_mark(p, x + side * .065, 0, .72, side, S)
                p.pop()
    elif s == "blood":
        for i in range(26):
            x = side * (1.36 + p.rng.random() * 1.3)
            if side > 0 and x < 1.82:
                continue
            z = p.rng.uniform(-.10, .10)
            h = p.rng.uniform(.03, .085)
            p.lathe([(h * .30, -.01), (h * .22, h * .45), (0, h)], 5, (x, 0, z), (p.rng.uniform(-25, 25), p.rng.random() * 90, side * p.rng.uniform(-10, 40)), mat=S["mat"], color=vary(p, S["edge"], .3), cap=False)
        for i in range(4):
            y = -.09 + .06 * i
            pts = [(side * (1.36 + .11 * k), y + .02 * math.sin(k * 1.7 + i * 2)) for k in range(12)]
            if side > 0:
                pts = pts[5:]
            p.tube([(q[0], .004, q[1]) for q in spline(pts, 4)], .0065, 6, S["trim"], S["tc"])
    elif s == "maw":                          # 上下から噛み合う牙の列
        for i in range(15):
            x = side * (1.38 + .088 * i)
            if side > 0 and i < 5:
                continue
            up = i % 2 == 0
            fang(p, (x, .004, .118 if up else -.118), (-74 if up else 74, 0, 0), .135 + .02 * p.rng.random(), .20)
        for z in (-.118, .118):
            p.tube([(x0, .006, z), (x1, .006, z)], .015, 8, S["mat"], S["edge"], lump=.2)
    elif s == "kaisen":                       # 青海波の金の波
        for j in range(3):
            for i in range(13):
                x = side * (1.40 + .105 * i + (.0525 if j % 2 else 0))
                if abs(x) > 2.66 or (side > 0 and x < 1.82):
                    continue
                for k, r in enumerate((.050, .034, .018)):
                    ribbon(p, [(x + math.cos(a) * r, .088 - .060 * j - math.sin(a) * r) for a in [math.pi * u / 10 for u in range(11)]], .0055 - .001 * k, S["trim"], S["tc"], .0045, .001 * (2 - j))
    elif s == "orrery":                       # 軌道の図と三つの核
        for i in range(3):
            x = side * (1.52 + .33 * i)
            if side > 0 and i < 1:
                continue
            for r in (.105, .072, .038):
                p.ring(r, .0028, (x, .004, 0), n=44, sides=6, mat=S["trim"], color=S["tc"])
            for k, r in enumerate((.105, .072, .038)):
                a = math.radians(70 * i + 130 * k + 20)
                p.ball(.013 - .002 * k, (x + math.cos(a) * r, .010, math.sin(a) * r), (1, .8, 1), 7, 12, mat="gem", color=CORES[(i + k) % 3])
            jewel(p, x, .002, 0, .013, S["gem"], S["trim"], S["tc"], sides=8)
            if i < 2:
                ribbon(p, [(x + side * .108, 0), (x + side * .222, 0)], .005, S["trim"], S["tc"], .004)
    else:
        for i in range(4):
            x = side * (1.45 + .34 * i)
            if side > 0 and i < 2:
                continue
            q = [(x, -.115), (x + side * .31, -.115), (x + side * .31, .06), (x + side * .25, .115), (x + side * .06, .115), (x, .06)]
            poly(p, q, .022, 0, S["mat"], vary(p, S["edge"]), .007)
            q2 = [(x + side * .155 + (a[0] - x - side * .155) * .72, a[1] * .72) for a in q]
            poly(p, q2, .012, .022, S["mat"], vary(p, S["face"]), .004)
            for a in q:
                bx, bz = x + side * .155 + (a[0] - x - side * .155) * .86, a[1] * .86
                p.ball(.0085, (bx, .021, bz), (1, .7, 1), 5, 8, mat=S["metal"], color=S["mc"])
            ribbon(p, [(x + side * .155, -.06), (x + side * .155, .06)], .012, S["trim"], S["tc"], .006, .034)
            ribbon(p, [(x + side * .105, -.012), (x + side * .205, -.012)], .012, S["trim"], S["tc"], .006, .034)


@part("body", 11, ao=.16)
def body(p, s, S):
    m, face, edge, dk = S["mat"], S["face"], S["edge"], S["dark"]
    deck(p)
    # 面の石板。1 枚ずつ、色も高さもわずかに違う
    for i, (a, b) in enumerate(SECTIONS):
        w = b - a
        p.block((w - .008, .13, .352), ((a + b) / 2, -.065 + p.rng.uniform(-.003, .002), 0), mat=m, color=vary(p, face, .05), bevel=.010, rough=.0015 if s in ("shrine", "blood") else 0, seg=2, jitter=0)
        if s == "shrine" and i in (0, 1, 7, 8):    # 古い欠け
            for _ in range(3):
                p.rock((.05, .02, .03), (p.rng.uniform(a, b), .0, p.rng.choice((-.17, .17))), mat=m, color=vary(p, face, .1), points=10)
    for side in (-1, 1):
        wing(p, s, S, side)
    # 停止ボタンの列の縁取りと、中央の溝
    for z, w in ((-.150, .008), (.150, .008)):
        ribbon(p, [(-.655, z), (.632, z)], w, S["trim"], S["tc"], .005)
    # 刻印の並ぶ石板（くぼみと金の枠）
    x0, x1, z0, z1 = .672, 1.372, -.108, .108
    c = .030
    rim = [(x0 + c, z0), (x1 - c, z0), (x1, z0 + c), (x1, z1 - c), (x1 - c, z1), (x0 + c, z1), (x0, z1 - c), (x0, z0 + c)]
    poly(p, rim, .003, 0, "a_dark", mul(dk, .55), .001)
    ribbon(p, rim, .016, S["trim"], S["tc"], .010, closed=True)
    ribbon(p, [(x0 + c - .030, z0 - .018), (x1 - c + .030, z0 - .018)], .004, S["trim"], S["tc"], .004)
    ribbon(p, [(x0 + c - .030, z1 + .018), (x1 - c + .030, z1 + .018)], .004, S["trim"], S["tc"], .004)
    for x in (x0, x1):
        jewel(p, x, .004, 0, .014, S["gem"], S["trim"], S["tc"])
    p.pop()
    # 奥の縁: 笠石と、金の線。左右の翼は一段高い
    for i, (a, b) in enumerate(SECTIONS):
        w = b - a
        hi = .030 if i in (0, 1, 7, 8) else 0.0
        p.block((w - .006, .17, .15), ((a + b) / 2, .705, .405), mat=m, color=vary(p, mul(face, .92), .05), bevel=.008, jitter=0)
        p.block((w - .002, .040 + hi, .120), ((a + b) / 2, .787 + hi / 2, .424), mat=m, color=vary(p, edge, .04), bevel=.010, seg=2, jitter=0)
    p.tube([(-2.75, .786, .488), (2.75, .786, .488)], .0065, 8, S["trim"], S["tc"])
    # 手前の縁: 面取りした笠石、金の線、古代文字の帯、中央の宝石
    for i, (a, b) in enumerate(SECTIONS):
        w = b - a
        p.block((w - .004, .075, .080), ((a + b) / 2, .538, .772), (12, 0, 0), mat=m, color=vary(p, edge, .04), bevel=.018, seg=3, jitter=0)
        p.block((w - .004, .30, .08), ((a + b) / 2, .37, .762), mat=m, color=vary(p, mul(face, .8), .05), bevel=.006, jitter=0)
    p.tube([(-2.75, .585, .765), (2.75, .585, .765)], .0055, 8, S["trim"], S["tc"])
    p.tube([(-2.75, .497, .806), (2.75, .497, .806)], .0075, 8, S["trim"], S["tc"])
    p.push((0, .545, .815), (102, 0, 0))
    q = [(-.115, 0), (-.05, -.030), (.05, -.030), (.115, 0), (.05, .034), (-.05, .034)]
    poly(p, q, .012, -.004, S["trim"], S["tc"], .004)
    jewel(p, 0, .006, 0, .023, S["gem"], S["trim"], mul(S["tc"], .8), sides=4)
    for d in (-1, 1):
        ribbon(p, spline([(d * .11, .0), (d * .20, -.014), (d * .30, .006), (d * .42, .0)]), .011, S["trim"], S["tc"], .006, taper=True)
        ribbon(p, spline([(d * .15, .012), (d * .22, .018), (d * .27, .008)]), .008, S["trim"], S["tc"], .005, taper=True)
    p.pop()
    # リールの受け台（リールの下端から操作台へつながる石の台と持ち送り）
    for i in range(3):
        x = (i - 1) * PITCH
        p.block((PITCH - .006, .050, .20), (x, .796, .335), mat=m, color=vary(p, edge, .03), bevel=.012, seg=2, jitter=0)
        p.block((REEL_W * .55, .022, .012), (x, .796, .438), mat=S["trim"], color=S["tc"], bevel=.004, jitter=0)
        jewel_front(p, x, .797, .444, .013, S)
    # 装填部の台（起動核の奥の段）
    x, y, z = RACK
    p.block((.520, .060, .135), (x, y - .045, z), mat=m, color=vary(p, edge, .03), bevel=.012, seg=2, jitter=0)
    p.block((.470, .026, .110), (x, y - .010, z), mat=m, color=vary(p, face, .03), bevel=.007, jitter=0)
    p.tube([(x - .255, y - .042, z + .070), (x + .255, y - .042, z + .070)], .0045, 6, S["trim"], S["tc"])
    if s == "shrine":
        moss(p)
    elif s == "thunder":
        for sx in (-1, 1):
            for i in range(3):
                p.lathe([(.020, 0), (.013, .05), (0, .13 - .025 * i)], 4, (sx * (1.52 + .17 * i) + (.12 if sx > 0 else 0), .83, .40), (0, 45, -sx * 14), mat=S["trim"], color=S["tc"], cap=False)
    elif s == "blood":
        for i in range(34):
            x = p.rng.choice((-1, 1)) * p.rng.uniform(1.30, 2.6)
            h = p.rng.uniform(.05, .17)
            p.lathe([(h * .20, -.02), (h * .15, h * .4), (0, h)], 5, (x, .83, .40 + p.rng.uniform(-.03, .03)), (p.rng.uniform(-14, 14), p.rng.random() * 90, p.rng.uniform(-24, 24)), mat=m, color=vary(p, edge, .3), cap=False)
    elif s == "maw":
        for i in range(15):                          # 奥の縁に並ぶ牙
            for sx in (-1, 1):
                x = sx * (1.30 + .092 * i)
                fang(p, (x, .822, .420), (0, 90, sx * p.rng.uniform(4, 12)), .10 + .05 * abs(math.sin(i * 1.3)), .24)
    elif s == "kaisen":
        for sx in (-1, 1):                           # 奥の縁に、丼と握りの下駄
            donburi(p, (sx * 1.50, .815, .415), .125, S)
            for k, x in enumerate((1.86, 2.34)):
                p.block((.42, .020, .130), (sx * x, .842, .420), mat=m, color=vary(p, S["face"], .04), bevel=.005, seg=2, jitter=0)
                for d in (-1, 1):
                    p.block((.030, .026, .120), (sx * x + d * .13, .824, .420), mat=m, color=mul(S["face"], .8), bevel=.004, jitter=0)
                for i, kind in enumerate((TUNA, None, SALMON) if k == 0 else (TORO, SALMON, None)):
                    at = (sx * (x + (i - 1) * .130), .852, .420)
                    if kind is None:
                        gunkan(p, at, .100)
                    else:
                        nigiri(p, at, .112, kind, 62)
    elif s == "orrery":
        for sx in (-1, 1):                           # 奥の縁に立つ小さな天球儀
            for i, r in enumerate((.105, .078, .060)):
                x = sx * (1.52 + .36 * i)
                p.lathe([(.034, 0), (.030, .012), (.010, .022), (.008, .050), (.016, .058)], 16, (x, .818, .420), mat=S["trim"], color=S["tc"], cap=False)
                o = (x, .876 + r, .420)
                p.ball(r * .34, o, (1, 1, 1), 10, 16, mat="gem", color=CORES[i])
                orbit(p, r, 90, 12, S, [(40, r * .10, CORES[(i + 1) % 3])], .0036, o)
                orbit(p, r * .84, 62, 70, S, [(200, r * .10, CORES[(i + 2) % 3])], .0028, o)
    else:
        for i in range(14):                          # 胸壁
            x = -2.60 + .20 * i
            for sx in (x, -x):
                if 1.28 < abs(sx) < 2.7 and i % 2 == 0:
                    p.block((.105, .070, .085), (sx, .868, .420), mat=m, color=vary(p, edge), bevel=.008, jitter=0)


def jewel_front(p, x, y, z, r, S):
    p.push((x, y, z), (90, 0, 0))
    jewel(p, 0, 0, 0, r, S["gem"], S["trim"], mul(S["tc"], .85))
    p.pop()


def moss(p):
    """控えめな苔と蔦（奥の縁と翼の角だけ。操作する部品には掛けない）。"""
    for i in range(70):
        sx = p.rng.choice((-1, 1))
        x = sx * p.rng.uniform(1.24, 2.4)
        r = p.rng.uniform(.012, .034)
        p.ball(r, (x, .834 + r * .05, .425 + p.rng.uniform(-.05, .055)), (1.5, .42, 1.2), 5, 8, mat="a_moss", color=vary(p, (.34, .44, .20), .25))
    for x, d in ((-1.36, 1), (-2.05, -1), (1.90, 1)):
        pts = [(x, .83, .485)]
        for k in range(8):
            q = pts[-1]
            pts.append((q[0] + d * p.rng.uniform(.0, .05), q[1] - .022, q[2] + .026))
        pts = [tuple(v) for v in spline(pts, 3)]
        p.tube(pts, .0035, 5, "a_moss", (.34, .32, .18))
        for i, q in enumerate(pts):
            if i % 2:
                for sgn in (-1, 1):
                    r = p.rng.uniform(.011, .018)
                    p.ball(r, (q[0] + sgn * r, q[1] + .008, q[2] + .007), (1.25, .3, .9), 4, 7, mat="a_moss", color=vary(p, (.42, .55, .24), .25))


# ---- リールの外装 ----

def sweep(p, path, section, mat, color, closed=False):
    """path の各点は (位置, 横, 上)。section は (横, 上) の多角形。"""
    n, k = len(path), len(section)
    vs = [Vector(o) + Vector(a) * u + Vector(b) * v for o, a, b in path for u, v in section]
    fs = []
    for i in range(n if closed else n - 1):
        for j in range(k):
            a, b = i * k + j, i * k + (j + 1) % k
            c, d = ((i + 1) % n) * k + (j + 1) % k, ((i + 1) % n) * k + j
            fs.append([a, b, c, d])
    if not closed:
        fs.append(list(range(k))[::-1])
        fs.append([(n - 1) * k + j for j in range(k)])
    p.add(vs, fs, mat, color)


def arc_path(x, r, a0, a1, n=26):
    out = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        out.append(((x, REEL_Y + math.sin(a) * r, math.cos(a) * r), (1, 0, 0), (0, math.sin(a), math.cos(a))))
    return out


# 液晶の面と、リールの窓（Cabinet3D の LCD_* と合わせること）。
# 液晶はリールの手前の端より少しだけ前にあり、窓を通して奥の円筒が見える。
LCD_Z = .432
WIN_X, WIN_HW, WIN_Y0, WIN_Y1 = .5134, .232, .832, 1.672     # 3 コマと、上下に 0.5 コマずつ（Cabinet3D のリールの傾きと合わせて決めた高さ）
MARK_Y = (WIN_Y0 + WIN_Y1) / 2            # 中段の中心
HOUSE = .030                              # 3 つの窓をまとめて囲む筐体の枠の幅


def window_path(x, r, seg, hw=WIN_HW, grow=0.0):
    """窓のふちを一周する道。(位置, 外向き, 手前向き) の並び。"""
    out = []
    hw, y0, y1 = hw + grow, WIN_Y0 - grow, WIN_Y1 + grow
    for cx, cy, a0 in ((x + hw - r, y1 - r, 0), (x - hw + r, y1 - r, 90), (x - hw + r, y0 + r, 180), (x + hw - r, y0 + r, 270)):
        for i in range(seg + 1):
            a = math.radians(a0 + 90 * i / seg)
            n = (math.cos(a), math.sin(a), 0)
            out.append(((cx + n[0] * r, cy + n[1] * r, LCD_Z), n, (0, 0, 1)))
    return out


@part("reel", 21, ao=.02)
def reel_frames(p, s, S):
    """液晶に埋め込んだリールの筐体。3 つの窓を 1 つの枠でまとめ、間は細い金属の仕切りでふさぐ。"""
    t, c, mt, mc = S["trim"], S["tc"], S["metal"], S["mc"]
    seg = 1 if s in ("thunder", "bastion") else 6
    steel = (.20, .21, .23)   # シリーズによらない暗い鋼。3 本を 1 つの筐体に見せる
    for i in range(3):
        # 側壁: 奥のリールまで続く、光の届かない暗い面
        sweep(p, window_path((i - 1) * WIN_X, .012, seg), [(.0, .0), (.0, -.330), (.006, -.330), (.006, .0)][::-1], "a_dark", mul(S["dark"], .55), closed=True)
    # 仕切り: 隙間をすべてふさぐ金属の板と、中央の細い筋
    gap = WIN_X - WIN_HW * 2
    h = WIN_Y1 - WIN_Y0
    for sx in (-1, 1):
        x = sx * WIN_X / 2
        p.block((gap + .002, h + .010, .030), (x, MARK_Y, LCD_Z - .011), mat="iron", color=steel, bevel=.007, seg=2, jitter=0)
        p.block((gap * .30, h - .030, .012), (x, MARK_Y, LCD_Z + .002), mat=mt, color=mul(mc, .82), bevel=.004, seg=2, jitter=0)
    # 3 本に共通の枠: 暗い金属の面と、外側の細い金の縁
    half = WIN_X + WIN_HW
    path = window_path(0, .012, seg, half)
    sweep(p, path, [(-.001, -.030), (HOUSE, -.030), (HOUSE, .000), (HOUSE - .006, .006), (.006, .006), (-.001, -.002)], "iron", steel, closed=True)
    sweep(p, window_path(0, .012 + HOUSE, seg, half, HOUSE), [(-.004, -.020), (.004, -.020), (.004, .006), (.001, .010), (-.004, .006)], t, c, closed=True)
    # 中段の印（白い三角とひし形）は付けない（人間の指示、2026-12-24）。中段は AimGuide3D の細い線で分かる
    if s == "blood":
        for i in range(3):
            for k in range(-3, 4):
                p.lathe([(.007, 0), (.005, .016), (0, .040 - .006 * abs(k))], 5, ((i - 1) * WIN_X + k * .060, WIN_Y1 + HOUSE, LCD_Z), (0, 0, -k * 5), mat=S["mat"], color=S["edge"], cap=False)
    elif s == "maw":
        for i in range(3):
            for k in range(-4, 5):
                L = .046 - .005 * abs(k)
                fang(p, ((i - 1) * WIN_X + k * .050, WIN_Y1 + HOUSE + .002, LCD_Z + .002), (0, 0, -k * 4), L, .20, 6)
    elif s == "orrery":
        for i in range(3):
            p.ball(.0085, ((i - 1) * WIN_X, WIN_Y1 + HOUSE * .5, LCD_Z + .006), (1, 1, .8), 6, 10, mat="gem", color=CORES[i])
    elif s == "kaisen":
        for i in range(3):
            for k in range(-2, 3):
                ikura(p, ((i - 1) * WIN_X + k * .017, WIN_Y1 + HOUSE * .5, LCD_Z + .006), .0082)
    elif s == "bastion":
        for sx in (-1, 1):
            for k in range(6):
                p.ball(.006, (sx * (half + HOUSE * .5), WIN_Y0 + .06 + k * (h - .12) / 5, LCD_Z + .006), (1, 1, .6), 5, 8, mat=S["metal"], color=S["mc"])
    crest(p, s, S)


def crest(p, s, S):
    """中央のリールの上の紋。シリーズごとに形が違う。"""
    o = (0, WIN_Y1 + HOUSE + .012, LCD_Z + .004)
    t, c = S["trim"], S["tc"]
    p.push(o, (90, 0, 0))
    if s == "shrine":           # 太陽
        for i in range(12):
            b = math.tau * i / 12
            L = .070 if i % 2 == 0 else .052
            if math.sin(b) > .35:
                continue
            d, e = Vector((math.cos(b), math.sin(b))), Vector((-math.sin(b), math.cos(b)))
            poly(p, [tuple(d * .030 - e * .010), tuple(d * L), tuple(d * .030 + e * .010)], .010, 0, t, c, .003)
        p.ring(.031, .005, (0, .008, 0), n=28, sides=6, mat=t, color=c)
        jewel(p, 0, .002, 0, .020, S["gem"], t, c, sides=12)
    elif s == "thunder":        # 雷神の眼
        eye = [(math.cos(math.tau * i / 20) * .064, math.sin(math.tau * i / 20) * .030 * (1 - .25 * abs(math.cos(math.tau * i / 20)) ** 3)) for i in range(20)]
        poly(p, eye, .010, 0, t, c, .004)
        jewel(p, 0, .008, 0, .017, S["gem"], S["mat"], S["face"], sides=6)
        for d in (-1, 1):
            poly(p, [(d * .050, -.012), (d * .120, -.052), (d * .080, .006)], .009, 0, t, c, .003)
            poly(p, [(d * .030, -.026), (d * .066, -.082), (d * .058, -.020)], .009, 0, t, c, .003)
    elif s == "blood":          # 血の雫と棘
        for i in range(7):
            b = math.radians(-90 + (i - 3) * 24)
            L = .085 - .012 * abs(i - 3)
            d, e = Vector((math.cos(b), math.sin(b))), Vector((-math.sin(b), math.cos(b)))
            poly(p, [tuple(d * .016 - e * .008), tuple(d * L), tuple(d * .016 + e * .008)], .011, 0, S["mat"], S["edge"], .003)
        jewel(p, 0, .006, 0, .022, S["gem"], t, c, sides=8, h=.8)
    elif s == "maw":            # 開いた顎と琥珀の喉
        for sg in (-1, 1):
            p.tube([(math.cos(math.radians(a)) * .066, .004, sg * math.sin(math.radians(a)) * .036 - .014) for a in range(12, 169, 12)], .0085, 8, S["mat"], S["edge"])
            for k in range(-2, 3):
                fang(p, (k * .021, .008, sg * (.034 - .003 * abs(k)) - .014), (-sg * 80, 0, 0), .026, .24, 6)
        jewel(p, 0, .002, -.014, .012, S["gem"], t, c, sides=8, h=.8)
    elif s == "kaisen":         # 海鮮丼と箸
        p.push((0, 0, 0), (-90, 0, 0))
        p.push((0, -.012, .020), (14, 0, 0))
        donburi(p, (0, 0, 0), .078, S)
        p.pop()
        for d in (-1, 1):
            p.tube([(-.150, .012 + d * .006, .030), (.150, .030 + d * .010, .030)], [.0032, .0050], 6, S["mat"], S["edge"])
        p.pop()
    elif s == "orrery":         # 三つの核の軌道
        p.push((0, 0, -.016))
        for r in (.050, .034):
            p.ring(r, .0034, (0, .006, 0), n=40, sides=6, mat=t, color=c)
        for i in range(3):
            a = math.radians(90 + 120 * i)
            p.ball(.0115, (math.cos(a) * .050, .008, math.sin(a) * .050), (1, .9, 1), 8, 14, mat="gem", color=CORES[i])
        jewel(p, 0, .002, 0, .015, S["gem"], t, c, sides=12)
        p.pop()
    else:                       # 盾
        sh = [(-.046, -.056), (0, -.066), (.046, -.056), (.046, .0), (.028, .032), (0, .048), (-.028, .032), (-.046, .0)]
        poly(p, sh, .012, 0, S["mat"], S["edge"], .004)
        ribbon(p, [(q[0] * .86, q[1] * .86) for q in sh], .007, t, c, .005, .012, closed=True)
        jewel(p, 0, .012, -.008, .014, S["gem"], t, c)
    p.pop()


@part("reel_awaken", 23, ao=.05)
def reel_awaken(p, s, S):
    """真覚醒で開くリールの冠。原点はリールの上の中央、ここから広がる。"""
    t, c = S["trim"], S["tc"]
    for i in range(3):
        x = (i - 1) * PITCH
        for k in range(5):
            u = (k - 2) / 2
            L = (.150 - .045 * abs(u)) * (1.25 if i == 1 else 1.0)
            lean = u * 26
            base = (x + u * .15, 0, 0)
            if s == "thunder":
                p.push(base, (0, 0, -lean))
                q = [(-.012, 0), (.014, 0), (.004, L * .45), (.022, L * .45), (-.004, L), (.002, L * .58), (-.016, L * .58)]
                p.push((0, 0, 0), (-90, 0, 0))
                poly(p, [(a, -b) for a, b in q], .010, -.005, t, c, .002)
                p.pop()
                p.pop()
            elif s == "bastion":
                p.block((.052, L * .8, .020), (base[0], L * .4, 0), (0, 0, -lean * .5), mat=S["mat"], color=vary(p, S["edge"]), bevel=.008, seg=2, jitter=0)
                p.block((.030, L * .5, .008), (base[0], L * .4, .012), (0, 0, -lean * .5), mat=t, color=c, bevel=.003, jitter=0)
            elif s == "maw":
                fang(p, base, (0, 90, -lean), L * 1.05, .13)
            elif s == "kaisen":
                shrimp(p, base, (0, -90 if u > 0 else 90, 0), L * 1.7, L * .125, 85) if k != 2 else shiso(p, base, (-84, 0, 0), L * 1.15)
            elif s == "orrery":
                p.tube([base, (base[0] + u * .02, L * .5, .012), (base[0] + u * .06, L, 0)], [.006, .005, .002], 6, t, c)
                p.ball(.011, (base[0] + u * .06, L, 0), (1, 1, 1), 8, 14, mat="gem", color=CORES[k % 3])
            else:
                m, cc = (t, c) if s == "shrine" else (S["mat"], S["edge"])
                p.lathe([(.006, 0), (.0135, L * .30), (.009, L * .62), (0, L)], 5, base, (0, 0, -lean), mat=m, color=cc, cap=False, scale=(1, .6))
        jewel_front(p, x, .012, .012, .017, S)


# ---- 上位 RUSH の変形（シリーズ共通。AltarAscension3D が動かす）----

PEARL, GOLD_C, LIGHT = (.93, .90, .84), (1.0, .80, .36), (1.0, .93, .66)


def upright(pts, k=1.0):
    """正面を向けて立てた板の点。(横, 上) を poly の面の座標へ直す。"""
    return [(x * k, -y * k) for x, y in pts]


@common("ascend_blade", 51, ao=.03)
def ascend_blade(p):
    """リールの肩から扇に開く、羽根の形の刃 1 枚。原点は付け根、+Y が先。"""
    p.push((0, 0, 0), (90, 0, 0))
    out = [(-.013, 0), (.013, 0), (.022, .070), (.036, .170), (.031, .270), (.014, .350), (0, .420), (-.014, .350), (-.031, .270), (-.036, .170), (-.022, .070)]
    poly(p, upright(out), .012, -.004, "gold", GOLD_C, .004)
    mid = [(-.007, .030), (.007, .030), (.014, .080), (.025, .170), (.021, .260), (0, .372), (-.021, .260), (-.025, .170), (-.014, .080)]
    poly(p, upright(mid), .009, .008, "ascend", PEARL, .004)
    poly(p, upright([(-.0035, .050), (.0035, .050), (.0065, .170), (0, .330), (-.0065, .170)]), .005, .017, "gem", LIGHT, .002)
    for d in (-1, 1):                       # 付け根の小さな羽
        poly(p, upright([(d * .010, .020), (d * .040, .075), (d * .046, .130), (d * .020, .085)]), .009, .002, "gold", mul(GOLD_C, .86), .003)
    p.pop()


@common("ascend_joint", 52, ao=.05)
def ascend_joint(p):
    """刃の付け根の留め具。歯車と宝石。"""
    p.push((0, 0, 0), (90, 0, 0))
    p.lathe([(.066, 0), (.066, .012), (.058, .020), (.050, .014), (.046, .014), (.044, .024), (.030, .030)], 28, mat="gold", color=GOLD_C)
    for i in range(12):
        a = 360 * i / 12
        p.push((0, 0, 0), (0, a, 0))
        p.block((.016, .014, .020), (0, .007, .070), mat="gold", color=mul(GOLD_C, .9), bevel=.003, jitter=0)
        p.pop()
    jewel(p, 0, .022, 0, .023, LIGHT, "gold", GOLD_C, sides=8, h=.75)
    p.pop()


@common("ascend_spire", 53, ao=.04)
def ascend_spire(p):
    """中央のリールの上に立つ冠。原点は下端の中央。"""
    p.push((0, 0, 0), (90, 0, 0))
    for d in (-1, 1):
        for k, (x, L, lean) in enumerate([(.040, .185, 12), (.086, .140, 27), (.128, .100, 44)]):
            r = math.radians(lean)
            ux, uy = math.sin(r), math.cos(r)
            o = Vector((x, .012 * (2 - k)))
            q = [(-.013, 0), (-.017, L * .45), (0, L), (.017, L * .45), (.013, 0)]
            pts = [(d * (o.x + a * uy + b * ux), o.y - a * ux + b * uy) for a, b in q]
            poly(p, upright(pts), .012, -.004 * k, "gold", GOLD_C, .004)
            inner = [(d * (o.x + a * .5 * uy + (b * .72 + L * .10) * ux), o.y - a * .5 * ux + (b * .72 + L * .10) * uy) for a, b in q]
            poly(p, upright(inner), .006, .012 - .004 * k, "ascend", PEARL, .002)
        ribbon(p, spline(upright([(d * .02, .006), (d * .09, -.006), (d * .16, .018), (d * .186, .058)])), .016, "gold", GOLD_C, .012, 0, taper=True)
    poly(p, upright([(-.022, 0), (.022, 0), (.034, .100), (.016, .205), (0, .285), (-.016, .205), (-.034, .100)]), .016, 0, "gold", GOLD_C, .005)
    poly(p, upright([(-.012, .020), (.012, .020), (.021, .100), (0, .240), (-.021, .100)]), .010, .016, "ascend", PEARL, .004)
    jewel(p, 0, .026, -.092, .021, LIGHT, "gold", GOLD_C, sides=8, h=.8)
    p.pop()


ARC_R, ARC_N = 1.02, 8


@common("ascend_arc", 54, ao=.03)
def ascend_arc(p):
    """リールの後ろで組み上がる大きな歯車の輪の 1/8。原点は輪の中心、+Y の側にある。"""
    half = math.pi / ARC_N * .94

    def at(a, r):
        return (math.sin(a) * r, math.cos(a) * r)
    p.push((0, 0, 0), (90, 0, 0))
    n = 12
    A = [-half + 2 * half * i / n for i in range(n + 1)]
    for r0, r1, h, b, m, c in ((ARC_R - .030, ARC_R + .020, .016, 0, "gold", GOLD_C), (ARC_R - .018, ARC_R + .008, .007, .016, "ascend", PEARL), (ARC_R - .076, ARC_R - .064, .010, 0, "gold", mul(GOLD_C, .85))):
        for i in range(n):                  # 凹んだ形は扇に割って並べる
            poly(p, upright([at(A[i], r0), at(A[i], r1), at(A[i + 1], r1), at(A[i + 1], r0)]), h, b, m, c, .0)
    for i in range(4):
        a = -half + 2 * half * (i + .5) / 4
        w = half * .13
        poly(p, upright([at(a - w, ARC_R + .018), at(a - w * .7, ARC_R + .062), at(a + w * .7, ARC_R + .062), at(a + w, ARC_R + .018)]), .016, 0, "gold", GOLD_C, .004)
    for s in (-1, 1):                       # 内側の輪とのつなぎ
        a = s * half * .62
        poly(p, upright([at(a - .010, ARC_R - .070), at(a - .010, ARC_R - .026), at(a + .010, ARC_R - .026), at(a + .010, ARC_R - .070)]), .010, 0, "gold", GOLD_C, .002)
    x, y = at(0, ARC_R - .005)
    jewel(p, x, .018, -y, .020, LIGHT, "gold", GOLD_C, sides=4, h=.7)
    p.pop()


# ---- 起動核 ----

def seat(p, r, s, S, sides=0, h=.05):
    """部品が沈み込む台座: 操作台から立ち上がる石の縁、金の輪、暗いくぼみ。"""
    sh = ngon_shape(sides, .25)
    n = 48
    p.lathe([(r * 1.28, -.02), (r * 1.28, h * .30), (r * 1.22, h * .62), (r * 1.10, h * .92), (r * 1.02, h), (r * .98, h * .9)], n, mat=S["mat"], color=S["edge"], shape=sh, cap=False)
    p.lathe([(r * 1.03, h * .98), (r * 1.01, h * 1.16), (r * .955, h * 1.16), (r * .93, h * .9), (r * .93, h * .2)], n, mat=S["trim"], color=S["tc"], shape=sh, cap=False)
    p.lathe([(r * .94, h * .55), (r * .90, -.012), (0, -.018)], n, mat="a_dark", color=mul(S["dark"], .45), shape=sh, cap=False)


@part("core_base", 31, ao=.07)
def core_base(p, s, S):
    """起動核の台座（半径 0.205、操作台の面が原点）。中央は暗いくぼみで、輪と水晶はその中で動く。"""
    t, c = S["trim"], S["tc"]
    sides = {"thunder": 8, "bastion": 8}.get(s, 0)
    sh = ngon_shape(sides, .15)
    p.lathe([(.206, -.03), (.206, .012), (.198, .026), (.186, .034), (.176, .034)], 64, mat=S["mat"], color=S["edge"], shape=sh, cap=False)
    p.lathe([(.190, .030), (.188, .041), (.176, .043), (.170, .036), (.170, -.015), (0, -.022)], 64, mat="a_dark", color=mul(S["dark"], .42), cap=False)
    p.ring(.183, .0052, (0, .040, 0), n=64, sides=8, mat=t, color=c)
    p.ring(.2045, .0040, (0, .010, 0), n=64, sides=6, mat=t, color=c, s=(1, 1, 1)) if not sides else None
    if s == "shrine":
        for i in range(24):
            a = math.tau * i / 24
            d, e = Vector((math.cos(a), math.sin(a))), Vector((-math.sin(a), math.cos(a)))
            L = .238 if i % 2 == 0 else .222
            poly(p, [tuple(d * .204 - e * .012), tuple(d * L), tuple(d * .204 + e * .012)], .010, 0, t, c, .003)
    elif s == "thunder":
        for i in range(8):
            a = 45 * i + 22.5
            p.push((0, 0, 0), (0, a, 0))
            p.block((.110, .040, .034), (0, .018, .207), (18, 0, 0), mat=S["mat"], color=vary(p, S["edge"]), bevel=.009, seg=2, jitter=0)
            p.block((.080, .006, .016), (0, .040, .210), (18, 0, 0), mat=t, color=c, bevel=.002, jitter=0)
            if i % 2 == 0:
                p.lathe([(.013, 0), (.008, .025), (0, .062)], 4, (.056, .018, .210), (62, 45, 0), mat=t, color=c, cap=False)
            p.pop()
    elif s == "blood":
        for i in range(22):
            a = 360 * i / 22 + p.rng.uniform(-6, 6)
            L = p.rng.uniform(.05, .095)
            p.push((0, 0, 0), (0, a, 0))
            p.lathe([(L * .26, -.01), (L * .20, L * .4), (0, L)], 5, (0, .004, .200), (p.rng.uniform(38, 66), 0, p.rng.uniform(-15, 15)), mat=S["mat"], color=vary(p, S["edge"], .3), cap=False)
            p.pop()
        for i in range(6):
            a = math.tau * i / 6
            pts = [(math.sin(a + k * .10) * (.172 + .010 * k), .042 - .006 * k, math.cos(a + k * .10) * (.172 + .010 * k)) for k in range(6)]
            p.tube(pts, [.010, .009, .008, .007, .005, .003], 7, t, c)
    elif s == "maw":                                   # 核を噛む牙の輪
        p.ring(.212, .016, (0, .006, 0), n=56, sides=8, mat=S["mat"], color=S["edge"])
        for i in range(18):
            p.push((0, 0, 0), (0, 20 * i, 0))
            fang(p, (0, .012, .214), (-46 if i % 2 == 0 else 58, 0, 0), .072 if i % 2 == 0 else .056, .24)
            p.pop()
    elif s == "kaisen":                                # 丼のふち。外に波、間にいくら
        for r, h in ((.206, .016), (.226, .004)):
            p.ring(r, .0075, (0, h, 0), n=64, sides=8, mat="a_food", color=(.50, .06, .045))
        p.ring(.236, .0036, (0, .006, 0), n=72, sides=6, mat=t, color=c)
        for i in range(24):
            a = math.tau * i / 24
            ikura(p, (math.sin(a) * .2165, .018, math.cos(a) * .2165), .0085 if i % 2 else .0105)
    elif s == "orrery":                                # 二重の軌道と三つの核
        for r in (.222, .240):
            p.ring(r, .0036, (0, .008, 0), n=72, sides=6, mat=t, color=c)
        for i in range(24):
            p.push((0, 0, 0), (0, 15 * i, 0))
            p.block((.003, .005, .014 if i % 3 == 0 else .008), (0, .010, .231), mat=t, color=c, bevel=.001, jitter=0)
            p.pop()
        for i in range(3):
            a = math.radians(30 + 120 * i)
            p.lathe([(.026, 0), (.024, .012), (.017, .016)], 20, (math.sin(a) * .231, 0, math.cos(a) * .231), mat=t, color=c, cap=False)
            p.ball(.018, (math.sin(a) * .231, .020, math.cos(a) * .231), (1, .9, 1), 10, 18, mat="gem", color=CORES[i])
    else:
        for i in range(8):
            p.push((0, 0, 0), (0, 45 * i + 22.5, 0))
            p.block((.130, .046, .040), (0, .012, .214), mat=S["mat"], color=vary(p, S["face"]), bevel=.008, jitter=0)
            for d in (-1, 1):
                p.ball(.0085, (d * .042, .036, .216), (1, .6, 1), 5, 10, mat=S["metal"], color=S["mc"])
            p.block((.044, .010, .030), (0, .036, .214), mat=t, color=c, bevel=.003, jitter=0)
            p.pop()


@part("core_outer", 33, ao=.03)
def core_outer(p, s, S):
    """外の魔導リング（古代文字の金属の輪、半径 0.168）。ゆっくり回る。"""
    p.lathe([(.169, 0), (.169, .012), (.166, .016), (.145, .018), (.142, .014), (.142, 0)], 72, mat=S["metal"], color=S["mc"], cap=False)
    n = 16
    for i in range(n):
        a = math.tau * i / n
        glyph(p, i * 5 % 16, (math.sin(a) * .1555, .0190, math.cos(a) * .1555), .0215, 180 + math.degrees(a))
        b = a + math.pi / n
        p.ball(.0032, (math.sin(b) * .1555, .018, math.cos(b) * .1555), (1, .6, 1), 4, 8, mat=S["trim"], color=S["tc"])
    for i in range(4):
        p.push((0, 0, 0), (0, 90 * i + 45, 0))
        p.block((.030, .016, .012), (0, .012, .168), mat=S["trim"], color=S["tc"], bevel=.003, jitter=0)
        p.pop()


def glyph(p, g, at, r, yaw, mat="rune", color=(1, 1, 1)):
    """古代文字 1 つ（glyph_sheet の 8×2 のうち g 番）を、上向きの板に貼る。"""
    u0, v0 = (g % 8) / 8, 1 - (g // 8 + 1) / 2
    p.push(at, (0, yaw, 0))
    p.add([(-r, 0, r), (r, 0, r), (r, 0, -r), (-r, 0, -r)], [[0, 1, 2, 3]], mat, color, uvs=[[(u0, v0), (u0 + .125, v0), (u0 + .125, v0 + .5), (u0, v0 + .5)]])
    p.pop()


@part("core_inner", 35, ao=.03)
def core_inner(p, s, S):
    """内の魔導リング（歯のある輪、半径 0.139）。外の輪と逆に回る。"""
    t, c = S["trim"], S["tc"]
    N = 24 if s != "bastion" else 16
    sub = 4
    prof = (0, 1, 1, 0)
    k = N * sub
    ro = [.1385 - .006 * (1 - prof[i % sub]) for i in range(k)]
    vs, fs = [], []
    for y, f in ((.004, lambda i: ro[i]), (.016, lambda i: ro[i]), (.019, lambda i: ro[i] - .003), (.019, lambda i: .124), (.016, lambda i: .122), (.004, lambda i: .122)):
        vs += [(math.sin(math.tau * i / k) * f(i), y, math.cos(math.tau * i / k) * f(i)) for i in range(k)]
    for j in range(5):
        for i in range(k):
            a, b = j * k + i, j * k + (i + 1) % k
            fs.append([a, b, b + k, a + k])
    p.add(vs, fs, t, c)
    for i in range(6):
        a = math.tau * i / 6
        jewel(p, math.sin(a) * .130, .016, math.cos(a) * .130, .0055, S["gem"], t, c, sides=6)


@part("core_emblem", 37, ao=.03)
def core_emblem(p, s, S):
    """水晶の中に浮く紋章（半径 0.085）。石の祠は太陽、雷神は眼、血は心臓、城塞は大盾、暴食は顎、天球は三つの核。"""
    c = S["tc"]
    p.push((0, .020, 0))
    if s == "shrine":
        for i in range(16):
            a = math.tau * i / 16
            L, w = (.092, .013) if i % 2 == 0 else (.070, .009)
            d, e = Vector((math.cos(a), math.sin(a))), Vector((-math.sin(a), math.cos(a)))
            ridge(p, d * .040, d * L, e * w, .010, "emblem", c)
        p.ring(.040, .0065, (0, .005, 0), n=36, sides=8, mat="emblem", color=c)
        p.ring(.026, .0030, (0, .009, 0), n=30, sides=6, mat="emblem", color=lerp(c, (1, 1, 1), .4))
        p.ball(.019, (0, .008, 0), (1, .7, 1), 8, 16, mat="emblem", color=(1.0, .95, .74))
    elif s == "thunder":
        n = 36
        for k, w in ((1.0, .0075), (.80, .004)):
            pts = [(math.cos(math.tau * i / n) * .092 * k, math.sin(math.tau * i / n) * .052 * k * (1 - .35 * abs(math.cos(math.tau * i / n)) ** 4)) for i in range(n)]
            p.tube([(a, .006, b) for a, b in pts + pts[:1]], w * .8, 6, "emblem", c, cap=False)
        p.ring(.034, .005, (0, .008, 0), n=30, sides=8, mat="emblem", color=c)
        p.ball(.030, (0, .002, 0), (.36, .6, 1.0), 8, 14, mat="emblem", color=(.92, .98, 1.0))
        for i in range(6):
            a = math.radians(30 + 60 * i)
            d, e = Vector((math.cos(a), math.sin(a))), Vector((-math.sin(a), math.cos(a)))
            q = [d * .058 + e * .006, d * .080 - e * .008, d * .078 + e * .004, d * .104 - e * .004]
            p.tube([(v.x, .006, v.y) for v in q], [.004, .004, .0035, .001], 5, "emblem", (.75, .90, 1.0))
    elif s == "blood":
        p.ball(.040, (-.018, .006, -.016), (1, .8, 1), 8, 14, mat="emblem", color=(.95, .22, .22))
        p.ball(.036, (.024, .006, -.012), (1, .8, 1), 8, 14, mat="emblem", color=(.86, .16, .18))
        p.lathe([(.046, 0), (.038, .024), (.020, .050), (0, .072)], 14, (.002, .006, -.006), (90, 0, 0), mat="emblem", color=(.90, .18, .20), cap=False, scale=(1, .7))
        for i in range(9):
            a = math.tau * i / 9 + .3
            q = [(math.cos(a) * r + .012 * math.sin(r * 90 + i), .004 + .006 * math.sin(r * 60), math.sin(a) * r) for r in (.030, .050, .072, .098)]
            p.tube(q, [.008, .006, .004, .0015], 6, "emblem", (.80, .16, .18))
    elif s == "maw":
        for sg in (-1, 1):
            p.tube([(math.cos(math.radians(a)) * .086, .004, sg * math.sin(math.radians(a)) * .070) for a in range(14, 167, 8)], .0075, 7, "emblem", (1.0, .66, .26))
            for k in range(-3, 4):
                z = sg * (.066 - .0036 * k * k)
                p.tube([(k * .020, .006, z), (k * .019, .009, z - sg * (.034 - .002 * abs(k)))], [.0085, .0008], 6, "emblem", (1.0, .92, .70))
        p.ball(.017, (0, .004, 0), (1.3, .7, .8), 8, 16, mat="emblem", color=(1.0, .50, .14))
    elif s == "kaisen":                            # 具だくさんの丼を上から
        rice(p, (0, -.022, 0), .100, .016, 70)
        p.ring(.101, .0035, (0, -.014, 0), n=48, sides=6, mat="emblem", color=c)
        toppings(p, .094, -.012, "emblem")
    elif s == "orrery":
        for i in range(3):
            orbit(p, .078, 24, 120 * i, dict(trim="emblem", tc=c), [], .0032, (0, .010, 0))
            a = math.radians(120 * i)
            p.ball(.017, (math.sin(a) * .066, .010, math.cos(a) * .066), (1, .8, 1), 8, 16, mat="emblem", color=CORES[i])
        p.ball(.024, (0, .008, 0), (1, .8, 1), 10, 18, mat="emblem", color=(1.0, .94, .78))
    else:
        for k, h in ((1.0, .0), (.76, .007), (.50, .014)):
            sh = [(-.066, -.076), (0, -.090), (.066, -.076), (.066, .0), (.042, .048), (0, .084), (-.042, .048), (-.066, .0)]
            poly(p, [(a * k, b * k) for a, b in sh], .008, h, "emblem", lerp(c, (.86, .92, 1.0), h * 40), .003)
        ribbon(p, [(0, -.07), (0, .06)], .010, "emblem", (1, .96, .86), .004, .010)
        ribbon(p, [(-.05, -.02), (.05, -.02)], .010, "emblem", (1, .96, .86), .004, .010)
    p.pop()


def ridge(p, a, b, w, h, mat, color):
    """中央が高いひし形の光条。"""
    m = a + (b - a) * .35
    vs = [(a.x, .002, a.y), ((m + w).x, .002, (m + w).y), (b.x, .002, b.y), ((m - w).x, .002, (m - w).y), (m.x, .002 + h, m.y)]
    p.add(vs, [[4, 1, 0], [4, 2, 1], [4, 3, 2], [4, 0, 3]], mat, color)
    p.add(vs, [[0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4]], mat, color)


def facet_dome(p, rows, n, mat, color, flip=0.5):
    """面取りした水晶の山。rows は [(半径, 高さ)]、段ごとに半分ずらして三角の面を作る。"""
    pts = [[(math.sin(math.tau * (i + flip * (j % 2)) / n) * r, y, math.cos(math.tau * (i + flip * (j % 2)) / n) * r) for i in range(n)] for j, (r, y) in enumerate(rows)]
    tone = lambda: mul(color, p.rng.uniform(.80, 1.15))
    for j in range(len(rows) - 1):
        a, b = pts[j], pts[j + 1]
        for i in range(n):
            k = (i + 1) % n
            if j % 2 == 0:
                tris = ([a[i], a[k], b[i]], [a[k], b[k], b[i]])
            else:
                tris = ([a[i], b[k], b[i]], [a[i], a[k], b[k]])
            for t in tris:
                p.add(t, [[0, 1, 2]], mat, tone())
    p.add(pts[-1], [list(range(n))], mat, tone())


@part("core_crystal", 39)
def core_crystal(p, s, S):
    """起動核の水晶の殻（半径 0.128、高さ 0.075。半透明で、中の紋章が見える）。"""
    g = S["gem"]
    if s == "thunder":
        facet_dome(p, [(.126, .006), (.127, .026), (.100, .056), (.052, .078)], 8, "shell", g)
    elif s == "blood":
        facet_dome(p, [(.124, .006), (.128, .030), (.106, .060), (.066, .082), (.024, .094)], 9, "shell", g)
    elif s == "maw":
        facet_dome(p, [(.122, .006), (.128, .034), (.118, .062), (.082, .086), (.030, .098)], 7, "shell", g)
    elif s == "kaisen":                            # 丼にかぶせた、つゆのようにすんだ球面
        p.lathe([(.126, .004), (.128, .024), (.121, .050), (.103, .074), (.072, .092), (.036, .100), (.001, .102)], 48, mat="shell", color=(1.0, .80, .58), cap=False)
    elif s == "orrery":                            # 磨いた球面
        p.lathe([(.126, .004), (.127, .020), (.118, .042), (.098, .060), (.068, .073), (.034, .080), (.001, .082)], 48, mat="shell", color=g, cap=False)
    elif s == "bastion":
        facet_dome(p, [(.126, .006), (.127, .034), (.104, .056), (.084, .060)], 8, "shell", g, 0.0)
    else:
        facet_dome(p, [(.126, .006), (.128, .026), (.112, .050), (.078, .070), (.034, .080)], 16, "shell", g)


@part("core_petal", 41, ao=.03)
def core_petal(p, s, S):
    """水晶を押さえる外周装甲 1 枚。原点は付け根（半径 0.176）で、真覚醒では外へ倒れて開く。手前(+Z)が外。"""
    t, c = S["trim"], S["tc"]
    if s == "shrine":
        p.tube([(0, -.004, .006), (0, .034, .010), (0, .060, -.012), (0, .066, -.040), (0, .058, -.058)], [.013, .0125, .011, .008, .003], 8, t, c)
        p.push((0, .040, .014), (72, 0, 0))
        jewel(p, 0, 0, 0, .0075, S["gem"], t, c)
        p.pop()
    elif s == "thunder":
        p.block((.050, .016, .070), (0, .050, -.018), (28, 0, 0), mat=S["mat"], color=S["edge"], bevel=.006, seg=2, taper=.7, jitter=0)
        p.block((.012, .010, .078), (0, .060, -.018), (28, 0, 0), mat=t, color=c, bevel=.003, jitter=0)
        p.block((.044, .050, .018), (0, .022, .008), mat=S["mat"], color=S["face"], bevel=.005, jitter=0)
        p.lathe([(.010, 0), (.006, .014), (0, .040)], 4, (0, .058, -.048), (-62, 45, 0), mat=t, color=c, cap=False)
    elif s == "blood":
        p.tube([(0, -.006, .012), (.004, .038, .018), (-.002, .072, -.004), (.002, .086, -.034), (0, .078, -.066)], [.017, .015, .012, .008, .001], 7, S["mat"], S["edge"], lump=.25)
        p.tube([(.010, .0, .020), (.012, .036, .026), (.006, .064, .008)], [.004, .005, .002], 6, t, c)
    elif s == "maw":
        p.block((.060, .034, .026), (0, .010, .008), (-8, 0, 0), mat=S["mat"], color=S["edge"], bevel=.009, seg=2, jitter=0)
        for d, L in ((-1, .062), (0, .092), (1, .062)):
            fang(p, (d * .021, .020, .010), (-34, 0, -d * 6), L, .16)
    elif s == "kaisen":                            # 殻を抱えるエビ
        shrimp(p, (0, .006, .012), (0, 0, 0), .105, .0155)
    elif s == "orrery":
        p.tube([(0, -.004, .008), (0, .030, .014), (0, .058, -.004), (0, .066, -.034)], [.007, .0065, .005, .003], 8, t, c)
        for r in (.026, .017):
            p.push((0, .034, .016), (78, 0, 0))
            p.ring(r, .0024, (0, 0, 0), n=28, sides=6, mat=t, color=c)
            p.pop()
        p.ball(.010, (0, .034, .018), (1, 1, 1), 8, 14, mat="gem", color=S["gem"])
        p.ball(.0065, (0, .066, -.036), (1, 1, 1), 6, 12, mat="gem", color=S["gem"])
    else:
        p.block((.082, .060, .022), (0, .026, .006), (-6, 0, 0), mat=S["mat"], color=S["edge"], bevel=.006, seg=2, jitter=0)
        p.block((.072, .018, .056), (0, .060, -.018), (14, 0, 0), mat=S["mat"], color=S["face"], bevel=.006, seg=2, jitter=0)
        for d in (-1, 1):
            p.ball(.0065, (d * .026, .070, -.010), (1, .6, 1), 5, 8, mat=S["metal"], color=S["mc"])
        p.block((.030, .008, .040), (0, .070, -.018), (14, 0, 0), mat=t, color=c, bevel=.002, jitter=0)


# ---- 停止結晶 ----

def claw(p, r, h, S, w=.0085):
    """水晶を押さえる金の爪。外の輪から立ち上がり、水晶の肩へかかる。"""
    p.tube([(0, .010, r + .022), (0, h * .75, r + .018), (0, h * 1.18, r + .002), (0, h * 1.22, r - .016)], [w, w * .95, w * .75, w * .35], 8, S["trim"], S["tc"])
    p.ball(w * 1.15, (0, .012, r + .023), (1, .8, 1), 6, 10, mat=S["trim"], color=S["tc"])


@part("button_base", 51, ao=.05)
def button_base(p, s, S):
    """停止結晶の台座（半径 0.128）。低い石の段、文字の刻まれた金属の輪、水晶のための深いくぼみ、金の爪。"""
    t, c = S["trim"], S["tc"]
    sh = ngon_shape(S["sides"], .20)
    n = 48
    # 石の段（二段）
    p.lathe([(.134, -.02), (.134, .006), (.130, .012), (.124, .013)], n, mat=S["mat"], color=S["edge"], shape=sh, cap=False)
    p.lathe([(.1255, .008), (.1255, .017), (.122, .021)], n, mat=t, color=c, shape=sh, cap=False)
    # 文字の輪（暗い金属）
    p.lathe([(.122, .017), (.121, .024), (.103, .029), (.101, .027)], n, mat="a_dark", color=mul(S["tc"], .20), shape=sh, cap=False)
    m = 12
    for i in range(m):
        a = math.tau * (i + .5) / m
        if i % 3 == 1:
            continue                              # 爪の場所は空ける
        glyph(p, (i * 5 + 3) % 16, (math.sin(a) * .1115, .0285, math.cos(a) * .1115), .0150, 180 + math.degrees(a))
    # 水晶を受ける金の口と、くぼみの内側
    p.lathe([(.104, .024), (.1035, .034), (.0995, .0375), (.0955, .035), (.0945, .026), (.0945, .002)], n, mat=t, color=c, shape=sh, cap=False)
    p.ring(.0955, .0022, (0, .031, 0), n=48, sides=6, mat="gem", color=S["gem"]) if not S["sides"] else None
    p.lathe([(.0945, .010), (.0945, .001), (0, .000)], n, mat="a_dark", color=mul(S["dark"], .35), shape=sh, cap=False)
    for i in range(4):
        p.push((0, 0, 0), (0, 45 + 90 * i, 0))
        if s == "blood":
            claw(p, .094, .036, S, .0075)
            p.lathe([(.011, -.004), (.008, .018), (0, .044)], 5, (0, .006, .122), (62, 0, 0), mat=S["mat"], color=vary(p, S["edge"], .2), cap=False)
        elif s == "maw":
            fang(p, (0, .010, .116), (-30, 0, 0), .056, .22)
            for d in (-1, 1):
                p.push((0, 0, 0), (0, d * 24, 0))
                fang(p, (0, .008, .120), (-14, 0, 0), .030, .26, 6)
                p.pop()
        elif s == "kaisen":
            claw(p, .094, .032, S, .0065)
            ikura(p, (0, .022, .121), .0110)
        elif s == "orrery":
            claw(p, .094, .030, S, .0060)
            p.ball(.0105, (0, .020, .122), (1, 1, 1), 8, 14, mat="gem", color=(CORES + ((.80, .78, 1.0),))[i])
        elif s == "bastion":
            p.block((.046, .030, .030), (0, .020, .108), (14, 0, 0), mat=S["mat"], color=vary(p, S["face"]), bevel=.006, seg=2, jitter=0)
            p.block((.026, .012, .030), (0, .040, .096), (14, 0, 0), mat=t, color=c, bevel=.003, seg=2, jitter=0)
            for d in (-1, 1):
                p.ball(.0052, (d * .016, .037, .114), (1, .6, 1), 5, 8, mat=S["metal"], color=S["mc"])
        else:
            claw(p, .094, .034, S)
        p.pop()
    if s == "shrine":                             # 太陽の光芒
        for i in range(16):
            if i % 4 == 2:
                continue
            a = math.tau * i / 16
            L = .152 if i % 4 == 0 else .144
            d, e = Vector((math.cos(a), math.sin(a))), Vector((-math.sin(a), math.cos(a)))
            poly(p, [tuple(d * .131 - e * .0085), tuple(d * L), tuple(d * .131 + e * .0085)], .008, 0, t, c, .002)
    elif s == "kaisen":                           # 軍艦の海苔
        p.lathe([(.1285, .012), (.1290, .030), (.1255, .033), (.1225, .030)], 48, mat="a_food", color=NORI, cap=False)
        p.ring(.143, .0026, (0, .005, 0), n=56, sides=6, mat=t, color=c)
    elif s == "orrery":
        p.ring(.143, .0026, (0, .005, 0), n=56, sides=6, mat=t, color=c)
    elif s == "thunder":
        for i in range(4):
            p.push((0, 0, 0), (0, 90 * i, 0))
            p.block((.040, .016, .016), (0, .010, .134 if i % 2 == 0 else .120), mat=t, color=c, bevel=.004, seg=2, jitter=0)
            p.pop()


@part("button_cap", 53)
def button_cap(p, s, S):
    """停止結晶（半径 0.093）。上の面は穴のないなめらかな丸み、肩だけ細かく面を取って光らせる。"""
    g = S["gem"]
    r = .093
    if s in ("blood", "maw"):
        facet_dome(p, [(r * .98, .004), (r, .022), (r * .82, .042), (r * .56, .049)], 10 if s == "blood" else 7, "shell", g, 0.0)
        return
    sh = ngon_shape(S["sides"], .12)
    prof = [(r * .98, .002), (r, .013), (r * .985, .021), (r * .90, .0345), (r * .87, .0365), (r * .74, .0415), (r * .54, .0455), (r * .30, .0480), (.001, .0488)]
    if s == "bastion":
        prof = [(r * .98, .002), (r * .98, .020), (r * .90, .032), (r * .84, .0345), (r * .6, .037), (r * .3, .038), (.001, .038)]
    p.lathe(prof, 48, mat="shell", color=g, shape=sh, cap=False)
    if s == "kaisen":                             # 中に見える粒
        for i in range(11):                       # 中央は文字のために空ける
            a = math.tau * i / 11
            ikura(p, (math.cos(a) * r * .74, .014, math.sin(a) * r * .74), r * .185)


# ---- 欠片と装填部 ----

@part("socket", 61, ao=.04)
def socket(p, s, S):
    """欠片の受け（半径 0.05、高さ 0.05）。金属の杯と 4 本の爪、暗いくぼみ。"""
    t, c = S["trim"], S["tc"]
    sh = ngon_shape(S["sides"], .2)
    p.lathe([(.053, -.006), (.053, .006), (.044, .012), (.038, .020), (.046, .032), (.048, .040), (.041, .040), (.036, .028), (0, .022)], 36, mat=t, color=c, shape=sh, cap=False)
    p.lathe([(.037, .030), (0, .024)], 36, mat="a_dark", color=mul(S["dark"], .4), cap=False)
    for i in range(4):
        p.push((0, 0, 0), (0, 45 + 90 * i, 0))
        if s == "blood":
            p.tube([(0, .024, .046), (0, .050, .054), (0, .078, .046), (0, .098, .036)], [.007, .0065, .005, .001], 6, S["mat"], S["edge"])
        elif s == "maw":
            fang(p, (0, .022, .046), (-8, 0, 0), .070, .13, 6)
        elif s == "bastion":
            p.block((.020, .050, .010), (0, .058, .047), (-7, 0, 0), mat=S["mat"], color=S["edge"], bevel=.003, jitter=0)
        else:
            p.tube([(0, .030, .046), (0, .050, .051), (0, .070, .045), (0, .082, .039)], [.0060, .0060, .0045, .002], 7, t, c)
        p.pop()


@part("shard", 63)
def shard(p, s, S):
    """運命の欠片（高さ 0.205）。縦長の六角の結晶。底の尖った所が受けに刺さる。"""
    n = {"thunder": 6, "blood": 5, "bastion": 4, "maw": 3, "orrery": 8}.get(s, 6)
    g = S["gem"]
    if s == "kaisen":                             # 弁当のたい形しょうゆ差し
        q = [(.007, 0), (.010, .010), (.026, .034), (.040, .070), (.041, .100), (.030, .135), (.013, .162), (.011, .170)]
        p.lathe(q, 14, mat="shell", color=lambda a, t: lerp((1.0, .56, .34), (1.0, .86, .70), t), cap=False, scale=(1, .55))
        for d in (-1, 1):
            f = [(0, .160), (d * .036, .205), (d * .030, .176), (d * .010, .158)]
            fv = [(x, y, z) for z in (-.004, .004) for x, y in f]
            fs = [[0, 1, 2, 3], [7, 6, 5, 4]] + [[i, i + 4, (i + 1) % 4 + 4, (i + 1) % 4] for i in range(4)]
            for q in (fs, [x[::-1] for x in fs]):
                p.add(fv, q, "shell", (1.0, .60, .38))
        return
    rows = [(.004, .0), (.036, .046), (.040, .118), (.026, .168), (.003, .205)]
    if s == "bastion":
        rows = [(.010, .0), (.040, .036), (.042, .140), (.026, .182), (.010, .194)]
    pts = [[(math.sin(math.tau * (i + .5) / n) * r, y, math.cos(math.tau * (i + .5) / n) * r) for i in range(n)] for r, y in rows]
    for j in range(len(rows) - 1):
        for i in range(n):
            k = (i + 1) % n
            q = [pts[j][i], pts[j][k], pts[j + 1][k], pts[j + 1][i]]
            tone = p.rng.uniform(.78, 1.16)
            p.add(q, [[0, 1, 2, 3]], "shell", lambda v, tone=tone, q=q: mul(lerp(g, (1, 1, 1), .25 * q[v][1] / .2), tone))


@part("shard_glyph", 65)
def shard_glyph(p, s, S):
    """欠片の芯の古代文字（手前を向いた板）。"""
    p.push((0, .098, 0), (90, 0, 0))
    glyph(p, {"shrine": 0, "thunder": 3, "blood": 4, "bastion": 11, "maw": 7, "orrery": 13, "kaisen": 9}[s], (0, 0, 0), .042, 0)
    p.pop()


@common("shard_chip", 67)
def shard_chip(p):
    """砕けた欠片の破片。"""
    p.rock((.020, .034, .014), (0, 0, 0), (0, 0, 0), "shell", (.8, .95, .92), points=9, bevel=.01)


@part("counter", 69, ao=.04)
def counter(p, s, S):
    """4 回転め以降の数を示す小さな石碑（装填部の左）。"""
    p.block((.104, .150, .034), (0, .075, 0), (-6, 0, 0), mat=S["mat"], color=S["face"], bevel=.012, seg=2, taper=.88, jitter=0)
    p.push((0, .078, .0185), (84, 0, 0))
    q = [(-.036, -.040), (0, -.056), (.036, -.040), (.036, .044), (0, .056), (-.036, .044)]
    poly(p, q, .002, -.001, "a_dark", mul(S["dark"], .5), .0005)
    ribbon(p, q, .006, S["trim"], S["tc"], .004, closed=True)
    p.pop()


# ---- 魔導基板 ----

@part("board", 71, ao=.05)
def board(p, s, S):
    """魔導基板のはまる円盤（半径 0.145）。操作台の右の奥まった所に埋まる。"""
    t, c = S["trim"], S["tc"]
    p.lathe([(.158, -.01), (.158, .012), (.148, .020), (.138, .014), (.134, .004), (0, .004)], 56, mat=S["mat"], color=S["edge"], cap=False)
    p.ring(.143, .0045, (0, .017, 0), n=56, sides=6, mat=t, color=c)
    p.gear(.118, 20, .010, (0, .009, 0), (90, 0, 0), hole=.80, spokes=4, mat=S["metal"], color=S["mc"])
    p.gear(.050, 12, .012, (.040, .013, .030), (90, 0, 0), hole=.62, spokes=3, mat=t, color=c)
    p.gear(.036, 10, .012, (-.042, .013, -.036), (90, 0, 0), hole=.58, spokes=3, mat=t, color=mul(c, .85))
    jewel(p, 0, .016, 0, .020, S["gem"], t, c, sides=8)


# ---- 回路（操作台の上。UV の U が流れる向き） ----

def groove(p, pts, w=.012):
    ribbon(p, pts, w * 1.9, "a_dark", (.10, .11, .11), .0012)
    ribbon(p, pts, w, "circuit", (1, 1, 1), .0026, uv=True)


def circuit(name):
    def deco(fn):
        def make():
            p = Prop(name, 5, ground=False, ao=.03)
            deck(p)
            fn(p)
            p.pop()
            return p
        PARTS[name] = make
        return fn
    return deco


@common("kaisen_bowl", 73)
def kaisen_bowl(p):
    """覚醒の一撃「特上・全部のせ」で空から落ちてくる丼（口の半径 1）。"""
    donburi(p, (0, 0, 0), 1.0, SERIES["kaisen"])


@circuit("circuit_shard")
def circuit_shard(p):
    """装填部から起動核へ。"""
    for d in (-1, 0, 1):
        x = CORE_X + d * SOCKET_DX
        groove(p, [(x, -.172), (x, -.150 if d == 0 else -.120), (CORE_X + d * .085, -.150 if d == 0 else -.085)][: 2 if d == 0 else 3], .012)
    for d in (-1, 1):       # 台座の外を回る細い輪
        groove(p, [(CORE_X + math.sin(a) * .247, -math.cos(a) * .247 * .66) for a in [d * math.radians(k) for k in range(38, 150, 8)]], .007)


@circuit("circuit_main")
def circuit_main(p):
    """起動核から 3 つの停止結晶へ。"""
    x = CORE_X + .235
    for z in (-.030, .030):
        groove(p, [(x, z), (BTN_X[0] - .150, z), (BTN_X[0] - .128, z * .7)], .009)
    for i in range(2):
        a, b = BTN_X[i] + .128, BTN_X[i + 1] - .128
        m = (a + b) / 2
        groove(p, [(a, 0), (m - .035, 0), (m, -.035), (m + .035, 0), (b, 0)], .010)
        groove(p, [(a, 0), (m - .035, 0), (m, .035), (m + .035, 0), (b, 0)], .010)
    groove(p, [(BTN_X[2] + .128, 0), (.655, 0)], .010)
    for z in (-.132, .132):
        groove(p, [(x - .02, z), (.632, z)], .006)


for _i in range(3):
    def _mk(i):
        @circuit("circuit_reel_%d" % i)
        def f(p):
            """停止結晶から対応するリールへ。"""
            x = BTN_X[i]
            for d in (-1, 0, 1):
                groove(p, [(x + d * .042, -.112 - .012 * (d == 0)), (x + d * .042, -.135), (x + d * .085, -.158), (x + d * .085, -.176)] if d else [(x, -.126), (x, -.176)], .009)
    _mk(_i)


@circuit("circuit_wings")
def circuit_wings(p):
    """左右の翼と魔導基板へ広がる回路。"""
    groove(p, [(CORE_X - .235, 0), (-1.28, 0), (-1.33, -.05), (-1.46, -.05), (-1.50, -.112), (-2.7, -.112)], .010)
    groove(p, [(CORE_X - .235, .030), (-1.27, .030), (-1.33, .075), (-1.42, .075), (-1.47, .112), (-2.7, .112)], .008)
    for z in (-1, 1):
        groove(p, [(.66, z * .150), (1.395, z * .150), (1.45, z * .110), (BOARD_X - .10, z * .118)], .008)
        groove(p, [(BOARD_X + .115, z * .115), (1.82, z * .112), (2.7, z * .112)], .008)


@circuit("runes")
def runes(p):
    """真覚醒で浮かぶ古代文字（操作台の全面）。"""
    k = 0
    for x in [i * .115 for i in range(-23, 24)]:
        for z in (-.105, .105):
            if abs(x - CORE_X) < .26 or any(abs(x - b) < .13 for b in BTN_X) and abs(z) < .09 or .64 < x < 1.40:
                continue
            glyph(p, k * 7 % 16, (x, .008, z), .030, 0)
            k += 1


def main():
    args = sys.argv[1:]
    out = args[0] if args else os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/models/altar/altar.glb")
    names = args[1:] or list(PARTS)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    total = 0
    for n in names:
        p = PARTS[n]()
        t = p.tris()
        total += t
        p.build()
        print("%-24s %6d 三角形" % (n, t), flush=True)
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    export(os.path.abspath(out))
    print("合計 %d 部品 %d 三角形 -> %s (%.1f MB)" % (len(names), total, out, os.path.getsize(out) / 1e6))


if __name__ == "__main__":
    main()
