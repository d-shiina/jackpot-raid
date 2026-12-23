"""タイトル画面の塔（スロットの埋まった尖塔）を作る。

使い方: python3 tools/blender/build_spire.py [出力.glb]   （要 bpy numpy。数十秒）
既定の出力は assets/models/props/spire.glb。その後 Godot で --import。

座標と材質の名前は build_props.py と同じ。足元の中心が原点、手前が +Z、高さ約 50m（根元は雲の下）。
リールの窓は中心の高さ REEL_Y。中の円筒は Godot 側（TitleStage3D）が Reel3D を置く。
回る部品（輪・歯車・核）は別の物体として書き出す。
"""
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_props import BRASS, BRASS_D, GOLD, ST, ST2, ST3, TEAL, glyph_line, vary, voussoirs  # noqa: E402
from prop_kit import Prop, export  # noqa: E402

REEL_Y = 19.0
WIN_W, WIN_H = 7.0, 5.6      # 窓の開き
WARM = (1.0, .66, .30)
ROOF = (.16, .40, .42)       # 緑青の屋根


def wall(p, w, h, y0, z, row, col, skip=None, color=ST, d=.7):
    """石積みの面（中心が x=0、手前向き）。"""
    y, k = y0, 0
    while y < y0 + h - .05:
        rh = min(row * p.rng.uniform(.9, 1.1), y0 + h - y)
        if y0 + h - y - rh < row * .35:
            rh = y0 + h - y
        x = -w / 2 - (col * .5 if k % 2 else 0)
        while x < w / 2 - .02:
            bw = col * p.rng.uniform(.75, 1.3)
            a, b = max(x, -w / 2), min(x + bw, w / 2)
            if w / 2 - b < .3:
                b = w / 2
            cx, cy = (a + b) / 2, y + rh / 2
            if b - a > .15 and not (skip and skip(cx, cy)):
                p.block((b - a - .03, rh - .03, d + p.rng.uniform(-.10, .10)), (cx, cy, z), color=vary(p, color, .12), rough=.03, bevel=.08)
            x = b if b == w / 2 else x + bw
        y += rh
        k += 1


def tier(p, w, y0, h, skip=None, front_only_skip=True, row=.95, col=1.7, color=ST):
    """四角い段。前と左右の 3 面だけ石を積む（後ろは見えない）。"""
    for yaw in (0, 90, -90):
        p.push((0, 0, 0), (0, yaw, 0))
        wall(p, w, h, y0, w / 2 - .35, row, col, skip if (yaw == 0 or not front_only_skip) else None, color)
        p.pop()


def cornice(p, w, y, h=.6, over=.5, color=ST2):
    p.block((w + over * 2, h, w + over * 2), (0, y + h / 2, 0), color=color, rough=.03, bevel=.12)
    p.block((w + over, h * .6, w + over), (0, y - h * .28, 0), color=vary(p, ST3), rough=.03, bevel=.10)
    n = int(w // 1.0)
    for yaw in (0, 90, -90):
        p.push((0, 0, 0), (0, yaw, 0))
        for i in range(n):
            p.block((.42, .62, .5), ((i - (n - 1) / 2) * w / n, y - h * .8, w / 2 + over * .55), color=vary(p, ST2), rough=.02, bevel=.06)
        p.pop()


def cone(p, r, h, pos, sides=8, ribs=True):
    """緑青の尖った屋根。先に金の玉と針。"""
    x, y, z = pos
    p.lathe([(r * 1.08, 0), (r * 1.08, h * .02), (r * .93, h * .05), (r * .60, h * .32), (r * .30, h * .64), (0, h)], sides, pos, (0, 180 / sides, 0),
            mat="stone_dark", color=lambda a, t: tuple(c * (.8 + .5 * t) for c in ROOF), cap=False)
    if ribs:
        for i in range(sides):
            a = math.tau * (i + .5) / sides
            prof = [(r * .95, h * .05), (r * .61, h * .32), (r * .31, h * .64), (.02, h)]
            p.tube([(x + math.sin(a) * q, y + v, z + math.cos(a) * q) for q, v in prof], [r * .045, r * .04, r * .03, r * .02], 5, "gold", GOLD)
    p.ball(r * .13, (x, y + h, z), mat="gold", color=GOLD, rings=6, sides=10)
    p.tube([(x, y + h, z), (x, y + h * 1.18, z)], [r * .035, r * .008], 5, "gold", GOLD)
    p.ring(r * 1.04, r * .06, (x, y + h * .03, z), n=sides * 3, sides=6, mat="gold", color=GOLD)


def turret(p, x, z, y0, h, r, roof):
    """隅の小塔。"""
    n = max(2, round(h / 1.1))
    for i in range(n):
        q = r * (1.0 if i % 2 else .97)
        p.cyl(q, q * .995, h / n - .03, (x, y0 + i * h / n, z), sides=12, bevel=.06, color=vary(p, ST, .12))
    p.cyl(r * 1.25, r * 1.3, .4, (x, y0 + h, z), sides=12, bevel=.08, color=ST2)
    for yaw in (-35, 0, 35):
        a = math.radians(yaw)
        p.block((r * .26, 1.1, .1), (x + math.sin(a) * r, y0 + h * .62, z + math.cos(a) * r), (0, yaw, 0), mat="glow_warm", color=WARM, bevel=0)
    cone(p, r * 1.22, roof, (x, y0 + h + .4, z), 10, ribs=False)


def lit_window(p, x, y, z, w, h):
    """灯りのもれるアーチ窓（壁の手前へ貼る）。"""
    n = 8
    pts = [(-w / 2, 0), (w / 2, 0), (w / 2, h - w / 2)] + [(math.cos(math.pi * i / n) * w / 2, h - w / 2 + math.sin(math.pi * i / n) * w / 2) for i in range(1, n)] + [(-w / 2, h - w / 2)]
    p.add([(x + a, y + b, z) for a, b in pts], [list(range(len(pts)))], "glow_warm", lambda i: tuple(c * (1.0 - .45 * pts[i][1] / h) for c in WARM))
    for s in (-1, 1):
        p.block((w * .22, h - w / 2, .34), (x + s * w * .62, y + (h - w / 2) / 2, z + .05), color=vary(p, ST2), rough=.02, bevel=.05)
    voussoirs(p, w / 2, w * .24, .36, 7, x, y + h - w / 2, z + .05, color=ST2)
    p.block((w * 1.6, .22, .5), (x, y - .1, z + .08), color=ST2, rough=.02, bevel=.05)
    p.block((w * .06, h * .92, .08), (x, y + h * .46, z + .05), mat="brass", color=BRASS_D, bevel=0, jitter=0)


def spire():
    p = Prop("spire", 5, ground=False, ao=1.5)
    # 芯（石の隙間から向こうが見えないように）
    for w, y0, y1 in ((12.6, -6, 11), (3.2, 11, 15.4), (9.4, 22.4, 25), (6.2, 25, 33)):
        p.block((w, y1 - y0, w), (0, (y0 + y1) / 2, 0), mat="stone_dark", color=ST3, bevel=0)
    # 下の段: 大きな扉口と控え壁
    tier(p, 13.6, -6, 17, skip=lambda x, y: abs(x) < 1.7 and y < 6 or math.hypot(x, y - 6) < 2.2, row=1.05, col=2.0)
    voussoirs(p, 1.7, .7, 1.0, 11, 0, 6, 6.6, color=ST2)
    p.block((3.4, 14, .2), (0, 0, 6.35), mat="glow_warm", color=(.24, .13, .06), bevel=0)
    for x in (-4.4, 4.4):
        lit_window(p, x, 5.0, 6.98, 1.15, 3.0)
    cornice(p, 13.6, 11.0, .8, .6)
    # リールの段: 中央は大きな窓
    hw, hh = WIN_W / 2 + .5, WIN_H / 2 + .5
    tier(p, 11.4, 11.8, 12.4, skip=lambda x, y: abs(x) < hw + .1 and abs(y - REEL_Y) < hh + .1, row=.95, col=1.6)
    for s in (-1, 1):   # 窓の奥の壁
        p.block((.5, WIN_H + 1.2, 5), (s * (WIN_W / 2 + .5), REEL_Y, 2.4), mat="stone_dark", color=ST3, bevel=0)
        p.block((WIN_W + 1.5, .5, 5), (0, REEL_Y + s * (WIN_H / 2 + .5), 2.4), mat="stone_dark", color=ST3, bevel=0)
    # 窓枠（真鍮の二重の枠、四隅の宝石、リールの間の柱）
    z = 5.75
    for s in (-1, 1):
        p.block((.62, WIN_H + 1.8, .7), (s * (WIN_W / 2 + .28), REEL_Y, z), mat="gold", color=GOLD, bevel=.12, jitter=0)
        p.block((WIN_W + 1.8, .62, .7), (0, REEL_Y + s * (WIN_H / 2 + .28), z), mat="gold", color=GOLD, bevel=.12, jitter=0)
        p.block((.30, WIN_H + 2.8, .45), (s * (WIN_W / 2 + .95), REEL_Y, z - .05), mat="brass", color=BRASS_D, bevel=.08, jitter=0)
        p.block((WIN_W + 2.8, .30, .45), (0, REEL_Y + s * (WIN_H / 2 + .95), z - .05), mat="brass", color=BRASS_D, bevel=.08, jitter=0)
        p.block((.26, WIN_H + .2, .5), (s * WIN_W / 6, REEL_Y, z - .1), mat="brass", color=BRASS, bevel=.06, jitter=0)
        for t in (-1, 1):
            at = (s * (WIN_W / 2 + .6), REEL_Y + t * (WIN_H / 2 + .6), z + .28)
            p.lathe([(.62, 0), (.60, .16), (.42, .24)], 8, at, (90, 0, 0), mat="gold", color=GOLD)
            p.lathe([(.36, .2), (.24, .42), (0, .50)], 6, at, (90, 0, 0), mat="glow_teal", color=TEAL, cap=False)
        # 判定ラインの矢じり
        p.lathe([(.30, 0), (0, .62)], 4, (s * (WIN_W / 2 + .45), REEL_Y, z + .45), (0, 0, s * 90), mat="glow_teal", color=TEAL)
    # 窓の上の飾り: 半円の日輪
    top = REEL_Y + WIN_H / 2 + 1.1
    p.lathe([(1.75, 0), (1.70, .35), (1.45, .42), (0, .42)], 32, (0, top, z - .25), (90, 0, 0), mat="brass", color=(.20, .38, .37), cap=False)
    p.ring(1.72, .17, (0, top, z + .12), (90, 0, 0), n=40, sides=6, mat="gold", color=GOLD)
    p.ring(1.05, .09, (0, top, z + .18), (90, 0, 0), n=32, sides=6, mat="gold", color=GOLD)
    p.lathe([(.62, .3), (.45, .62), (0, .78)], 8, (0, top, z), (90, 0, 0), mat="glow_teal", color=TEAL, cap=False)
    for i in range(12):
        a = math.tau * i / 12
        p.block((.46, .12, .12), (math.cos(a) * 1.38, top + math.sin(a) * 1.38, z + .2), (0, 0, math.degrees(a)), mat="gold", color=GOLD, bevel=.03, jitter=0)
    for i in range(9):   # 日輪から伸びる光条
        a = math.radians(18 + 18 * i)
        L = 1.5 if i % 2 == 0 else 1.0
        p.block((L, .16, .14), (math.cos(a) * (1.95 + L / 2), top + math.sin(a) * (1.95 + L / 2), z - .05), (0, 0, math.degrees(a)), mat="gold", color=GOLD, bevel=.05, jitter=0)
    # 回路
    zf = 6.05
    for s in (-1, 1):
        glyph_line(p, [(s * 5.15, 12.6), (s * 5.15, 15.8), (s * 4.95, 16.2), (s * 4.95, 21.6), (s * 5.15, 22.0), (s * 5.15, 23.6)], zf, .13)
        glyph_line(p, [(s * 1.2, 12.4), (s * 1.2, 13.4), (s * 2.6, 14.3), (s * 4.3, 14.3)], zf, .10)
        for q in ((s * 5.15, 12.6), (s * 5.15, 23.6), (s * 1.2, 12.4)):
            p.block((.32, .32, .05), (*q, zf), (0, 0, 45), mat="glow_teal", color=TEAL, bevel=0)
    cornice(p, 11.4, 24.2, .8, .6)
    for sx in (-1, 1):
        turret(p, sx * 6.1, 5.2, 8.0, 18.5, 1.15, 5.4)
        turret(p, sx * 6.1, -5.2, 8.0, 20.5, 1.15, 5.4)
        p.lathe([(.2, -2.2), (1.15, 0)], 12, (sx * 6.1, 8.0, 5.2), color=ST2)
    # 上の段: 灯りの窓が並ぶ
    tier(p, 7.4, 25, 8.0, row=.85, col=1.4)
    for x in (-2.2, 0, 2.2):
        lit_window(p, x, 27.0 + (.5 if x == 0 else 0), 3.76, 1.0, 3.2)
    for yaw in (90, -90):
        p.push((0, 0, 0), (0, yaw, 0))
        for x in (-1.6, 1.6):
            lit_window(p, x, 27.0, 3.76, 1.0, 3.2)
            lit_window(p, x * 1.6, 17.0, 5.76, 1.1, 3.4)
        p.pop()
    cornice(p, 7.4, 33.0, .7, .5)
    for sx in (-1, 1):
        for sz in (-1, 1):
            turret(p, sx * 3.9, sz * 3.9, 31.0, 4.2, .62, 3.4)
    # 鐘楼: 柱のあいだに核が浮く
    for i in range(8):
        a = math.tau * (i + .5) / 8
        x, zc = math.sin(a) * 2.35, math.cos(a) * 2.35
        p.cyl(.34, .28, 4.6, (x, 33.7, zc), sides=10, bevel=.05, color=vary(p, ST))
        p.block((.85, .3, .85), (x, 38.35, zc), (0, math.degrees(a), 0), color=ST2, bevel=.05)
    p.cyl(3.0, 3.0, .5, (0, 33.6, 0), sides=16, bevel=.1, color=ST2)
    p.cyl(3.0, 3.2, .7, (0, 38.5, 0), sides=16, bevel=.12, color=ST2)
    cone(p, 3.0, 11.0, (0, 39.2, 0), 8)
    return p


def halo():
    """塔のまわりに浮く輪。水平、中心が原点。"""
    p = Prop("spire_halo", 9, ground=False, ao=.6)
    p.ring(6.6, .16, n=96, sides=6, mat="gold", color=GOLD)
    p.ring(5.9, .07, n=96, sides=5, mat="gold", color=GOLD)
    for i in range(24):
        a = math.tau * i / 24
        x, z = math.sin(a), math.cos(a)
        big = i % 6 == 0
        p.block((.10, .10, .72), (x * 6.25, 0, z * 6.25), (0, math.degrees(a), 0), mat="gold", color=GOLD, bevel=0, jitter=0)
        if big:
            p.lathe([(0, -.8), (.34, 0), (0, .8)], 6, (x * 6.6, 0, z * 6.6), mat="glow_teal", color=TEAL, cap=False)
    return p


def core():
    p = Prop("spire_core", 11, ground=False, ao=.5)
    p.lathe([(0, -1.7), (.95, .1), (.6, .8), (0, 1.5)], 6, mat="glow_teal", color=lambda a, t: (.30 + .5 * t, .92, .86), cap=False)
    return p


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/models/props/spire.glb")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for make in (spire, halo, core):
        q = make()
        q.build()
        print(q.name, "tris", q.tris())
    export(os.path.abspath(out))
