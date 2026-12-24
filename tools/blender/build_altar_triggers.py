"""祭壇の右の台に載る 2 つの仕掛け（運命解放のレバーと、必殺技の封印ボタン）の部品を作る。

使い方: python3 tools/blender/build_altar_triggers.py [出力.glb]   （要 bpy numpy）
既定の出力は assets/models/altar/altar_triggers.glb。その後 Godot で --import。
色・石・金具はシリーズの表（build_altar.SERIES）を使い、ほかの部位と混ぜても合うようにする。
寸法は FateLever3D・UltimateSeal3D（src/view3d/altar/）と合わせる。原点は台の上面、手前が +Z。
"""
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_altar as A  # noqa: E402
from build_altar import SERIES, glyph, jewel, lerp, mul, poly, ribbon  # noqa: E402
from prop_kit import Prop, export  # noqa: E402

PIVOT = .066            # レバーの軸の高さ
ARM = .205              # 軸から玉の中心まで
PLATE_R = .150          # 扇の半径
SEAL_Y, SEAL_TILT = .112, 52   # ボタンの面の中心の高さと、手前への傾き


def plinth(p, w, S):
    """石の台座。手前に銘板（文字はゲームの側で載せる）。"""
    p.block((w, .050, .130), (0, .020, .010), mat=S["mat"], color=S["edge"], bevel=.010, seg=2, jitter=0)
    p.block((w - .022, .012, .108), (0, .050, .006), mat=S["mat"], color=S["face"], bevel=.004, jitter=0)
    p.push((0, .020, .0755), (90, 0, 0))
    a, b = w * .5 - .012, .0185
    q = [(-a, 0), (-a + .012, -b), (a - .012, -b), (a, 0), (a - .012, b), (-a + .012, b)]
    poly(p, q, .003, -.001, "a_dark", mul(S["dark"], .4), .001)
    ribbon(p, q, .0045, S["trim"], S["tc"], .004, closed=True)
    p.pop()


def fate_base(p, s, S):
    """扇の目盛り板。真上（戻った位置）から右へ 84 度まで、3 つの切り欠き。"""
    t, c = S["trim"], S["tc"]
    plinth(p, .250, S)
    p.push((0, PIVOT, -.012), (90, 0, 0))              # 以後、面の (x, z) が画面の (右, 下)
    pol = lambda deg, r: (math.sin(math.radians(deg)) * r, -math.cos(math.radians(deg)) * r)
    lo, hi = -24, 104
    arc = lambda r, a=lo, b=hi, n=30: [pol(a + (b - a) * i / n, r) for i in range(n + 1)]
    poly(p, arc(PLATE_R) + [pol(hi, .030), (0, .020), pol(lo, .030)], .016, -.010, S["mat"], S["face"], .004)
    poly(p, arc(PLATE_R - .012, lo + 6, hi - 6) + arc(.074, hi - 6, lo + 6), .003, .005, "a_dark", mul(S["dark"], .45), .001)
    ribbon(p, arc(PLATE_R - .003), .010, t, c, .008, .005)
    ribbon(p, arc(.072, lo + 4, hi - 4), .005, t, c, .006, .006)
    for i in range(13):                                # 細かい目盛り
        a = 84 * i / 12
        if i % 4:
            ribbon(p, [pol(a, PLATE_R - .012), pol(a, PLATE_R - .022)], .0022, t, c, .003, .008)
    for a in (-12, 96):                                # 端の止め
        x, z = pol(a, PLATE_R - .004)
        p.push((x, .006, z), (0, -a, 0))
        p.block((.012, .020, .030), (0, .004, 0), mat=t, color=c, bevel=.003, jitter=0)
        p.pop()
    for k, a in enumerate((14, 42, 70)):
        x, z = pol(a, .094)
        glyph(p, (k * 5 + 2) % 16, (x, .0095, z), .013, -a + 180 + 180)
    p.pop()
    for d in (-1, 1):                                  # 軸受け
        p.block((.016, .050, .040), (d * .030, .066, .024), mat=S["metal"], color=S["mc"], bevel=.006, seg=2, jitter=0)
    p.cyl(.013, .013, .090, (.045, PIVOT, .024), (0, 0, 90), 20, .003, mat=t, color=c)


def fate_pip(p, s, S):
    jewel(p, 0, 0, 0, .0105, S["gem"], S["trim"], S["tc"], sides=6, h=.7)


def fate_arm(p, s, S):
    """腕。原点が軸、+Y が玉の側。"""
    t, c = S["trim"], S["tc"]
    p.lathe([(.024, -.010), (.027, -.006), (.027, .006), (.024, .010), (.012, .013), (0, .013)], 28, (0, 0, .004), (90, 0, 0), mat=t, color=c)
    p.lathe([(.011, .012), (.0085, .030), (.0072, .090), (.0085, .118), (.013, .124), (.013, .132), (.0085, .138), (.0080, .158), (.018, .168), (.024, .176), (.020, .182), (.010, .180)], 24,
            mat=S["metal"], color=S["mc"], cap=False)
    for y in (.040, .062, .084):
        p.ring(.0098, .0024, (0, y, 0), n=24, sides=6, mat=t, color=c)
    for i in range(4):                                 # 玉を抱く爪
        p.push((0, ARM, 0), (0, 45 + 90 * i, 0))
        if s == "maw":
            A.fang(p, (0, -.028, .020), (24, 0, 0), .046, .16, 6)
        else:
            p.tube([(0, -.030, .017), (0, -.012, .036), (0, .010, .038), (0, .024, .030)], [.0050, .0048, .0036, .0012], 7, t, c)
        p.pop()


def fate_knob(p, s, S):
    n = {"thunder": 6, "blood": 5, "bastion": 8, "maw": 7, "orrery": 12}.get(s, 8)
    A.facet_dome(p, [(.010, -.034), (.028, -.022), (.034, .000), (.027, .022), (.012, .034)], n, "shell", S["gem"], .5)


def ult_base(p, s, S):
    """封印の台。手前へ傾いた丸い口に、結晶のボタンが沈む。"""
    t, c = S["trim"], S["tc"]
    plinth(p, .220, S)
    p.lathe([(.062, .048), (.050, .062), (.048, .086), (.066, .104)], 28, (0, 0, -.012), mat=S["mat"], color=S["face"], cap=False)
    p.push((0, SEAL_Y, 0), (SEAL_TILT, 0, 0))
    n = 48
    p.lathe([(.040, -.052), (.076, -.040), (.098, -.016), (.100, .004), (.096, .010), (.090, .012)], n, mat=S["mat"], color=S["edge"], cap=False)
    p.lathe([(.092, .010), (.091, .017), (.072, .021), (.070, .018)], n, mat="a_dark", color=mul(S["tc"], .20), cap=False)
    for i in range(12):
        a = math.tau * (i + .5) / 12
        glyph(p, (i * 3 + 1) % 16, (math.sin(a) * .0815, .0205, math.cos(a) * .0815), .0115, 180 + math.degrees(a))
    p.lathe([(.0725, .016), (.072, .026), (.068, .029), (.0645, .026), (.064, -.006), (0, -.008)], n, mat="a_dark", color=mul(S["dark"], .4), cap=False)
    p.ring(.0695, .0032, (0, .026, 0), n=n, sides=7, mat=t, color=c)
    p.ring(.0965, .0034, (0, .009, 0), n=n, sides=6, mat=t, color=c)
    p.pop()


def ult_petal(p, s, S):
    """蓋の 1 枚。原点が蝶番、閉じると中心（-Z）へ .070 伸びる。6 枚で口をふさぐ。"""
    t, c = S["trim"], S["tc"]
    k = math.tan(math.radians(30))
    R = .070
    # 円の中心から見た扇（半径 0.004〜0.070）を、中央が高い板にする
    out = [(-R * k * .97, 0), (R * k * .97, 0), (.0025, -R + .003), (-.0025, -R + .003)]
    vs = [(x, .000, z) for x, z in out] + [(x * .88, .008 + (.012 if z < -.01 else 0), z * .97 - .002) for x, z in out]
    fs = [[4, 5, 6, 7]] + [[i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4] for i in range(4)] + [[3, 2, 1, 0]]
    p.add(vs, fs, S["mat"], S["face"])
    p.tube([(-R * k * .80, .010, -.004), (0, .021, -R * .93), (R * k * .80, .010, -.004)], .0019, 6, t, c)
    p.tube([(-R * k * .86, .006, 0), (R * k * .86, .006, 0)], .0042, 8, t, c)
    p.push((0, .0125, -.020), (-9, 0, 0))
    p.lathe([(.0070, 0), (.0045, .005), (0, .007)], 4, mat="gem", color=S["gem"], cap=False)
    p.pop()


def ult_cap(p):
    """結晶のボタン（半径 0.062）。色は主人公の色をゲームの側で掛ける。"""
    r = .062
    p.lathe([(r * .98, -.006), (r, .012), (r * .97, .020), (r * .88, .030), (r * .66, .0365), (r * .34, .0395), (.001, .0405)], 48, mat="shell", color=(.94, .97, 1.0), cap=False)


def ult_mark_blade(p):
    """剣士の印: 三つの刃。"""
    for d, L in ((-34, .036), (34, .036), (0, .046)):
        p.push((0, 0, .022), (0, -d, 0))
        A.ridge(p, A.Vector((0, 0)), A.Vector((0, -L)), A.Vector((.0070 if d == 0 else .0052, 0)), .006, "emblem", (1.0, .92, .66))
        p.pop()
    poly(p, [(-.012, .022), (.012, .022), (.008, .028), (-.008, .028)], .005, 0, "emblem", (1.0, .84, .46), .001)


def ult_mark_meteor(p):
    """魔法使いの印: 尾を引く星。"""
    p.ball(.0125, (-.012, .004, .013), (1, .7, 1), 8, 16, mat="emblem", color=(1.0, .72, .36))
    for o, L, w in ((0, .052, .0040), (-.011, .036, .0026), (.011, .036, .0026)):
        a, b = (-.006 + o * .7, .006 + o * .7), (L * .707, -L * .707)
        p.tube([(a[0], .004, a[1]), (a[0] + b[0], .004, a[1] + b[1])], [w, .0004], 7, "emblem", (.86, .94, 1.0))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/models/altar/altar_triggers.glb")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    total = 0
    jobs = [("%s_%s" % (fn.__name__, s), lambda p, fn=fn, s=s: fn(p, s, SERIES[s])) for fn in (fate_base, fate_pip, fate_arm, fate_knob, ult_base, ult_petal) for s in SERIES]
    jobs += [(fn.__name__, fn) for fn in (ult_cap, ult_mark_blade, ult_mark_meteor)]
    for i, (name, fn) in enumerate(jobs):
        p = Prop(name, 200 + i, ground=False, ao=.05)
        fn(p)
        total += p.tris()
        p.build()
    export(os.path.abspath(out))
    print("%d 部品 %d 三角形 -> %s (%.1f MB)" % (len(jobs), total, out, os.path.getsize(out) / 1e6))


if __name__ == "__main__":
    main()
