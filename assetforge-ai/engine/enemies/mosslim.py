"""モスリム。しずくの体（Body）の上に、苔むした軸石（Head。硬いので体と一緒にはつぶれない）と双葉（Charge から先）が乗る。

双葉の付け根の Charge は、溜まり具合に合わせてゲーム側が大きくする。倒れると体が水たまりのようにつぶれ、軸石だけが残る。
"""
import numpy as np

from .kit import both, carry, r, s, smooth, t, timetable

GROUP = "mosslim"
SIZE, UP = .190, 0
BONES = {
    "Root": ((0, 0, 0), None), "Body": ((0, 0, .05), "Root"), "Head": ((0, 0, 2.10), "Root"),
    "LeftEye": ((.66, -1.7, 1.50), "Body"), "RightEye": ((-.66, -1.7, 1.50), "Body"), "Mouth": ((0, -1.9, 1.32), "Body"),
    "LeftArm": ((1.72, -.44, 1.02), "Body"), "RightArm": ((-1.72, -.44, 1.02), "Body"),
    "Charge": ((0, 0, 3.30), "Head"), "LeftLeaf": ((.10, 0, 3.80), "Charge"), "LeftLeafTip": ((.95, -.10, 4.45), "LeftLeaf"),
    "RightLeaf": ((-.10, 0, 3.80), "Charge"), "RightLeafTip": ((-1.15, -.10, 4.55), "RightLeaf"), "Flower": ((.92, -.82, 2.98), "Head"),
}
COPIES = {}


def weights(node, P):
    x, y, z = P.T
    one = np.ones(len(P))
    if node == "mos_body":
        h = smooth(1.75, 2.25, z)
        return [("Head", h), ("Body", 1 - h)]
    if node == "mos_face":
        eye = (np.abs(x) > .42) * (np.abs(x) < .90) * (z > 1.18) * one * (1 - (np.abs(x) > .88) * (z < 1.32))
        mouth = (np.abs(x) < .24) * (z > 1.06) * one
        return [("LeftEye", eye * (x > 0)), ("RightEye", eye * (x < 0)), ("Mouth", mouth), ("Body", 1 - eye - mouth)]
    if node in ("mos_leaf_l", "mos_leaf_r"):
        side = "Left" if node[-1] == "l" else "Right"
        a = smooth(3.62, 3.98, z) * smooth(.03, .16, np.abs(x))
        b = smooth(.60, 1.25, np.abs(x))
        return [("Charge", 1 - a), (side + "Leaf", a * (1 - b)), (side + "LeafTip", a * b)]
    return [({"mos_arm_l": "LeftArm", "mos_arm_r": "RightArm", "mos_cap": "Head", "mos_flower": "Flower"}[node], one)]


def _eyes(open_=1.0, slant=0.0, wide=1.0):
    return both("Eye", s(wide, 1, open_, (0, slant, 0)))


def clips():
    rest = {}
    breath = {"Body": s(1.03, None, .955), "Head": t(0, 0, -.004, (1, 0, 0)), **both("Arm", r(0, -8, 0)), **both("Leaf", r(0, 6, 0)), **both("LeafTip", r(0, 8, 0))}
    sway = {"Body": s(.99, None, 1.02, (0, 2, 0)), "Head": r(0, -3, 0), **both("Arm", r(0, 5, 0)), "LeftLeaf": r(0, -5, 0), "RightLeaf": r(0, -5, 0), "LeftLeafTip": r(0, -7, 0), "RightLeafTip": r(0, -7, 0)}
    shut = {**sway, **_eyes(.08)}
    idle = [(0, rest), (22, breath), (44, sway), (47, shut), (50, sway), (66, breath), (88, rest)]
    angry = _eyes(.82, 13)
    # 攻撃: ぺたんと縮んで、はねて体当たり
    crouch = {"Root": t(0, .07, 0), "Body": s(1.16, None, .70, (-8, 0, 0)), "Head": r(-3), **both("Arm", r(0, 24, 0)), **both("Leaf", r(-6, 16, 0)), **both("LeafTip", r(0, 14, 0)), **angry, "Mouth": s(.8)}
    leap = {"Root": t(0, -.24, .20), "Body": s(.88, None, 1.22, (14, 0, 0)), "Head": r(-6), **both("Arm", r(0, -34, 0)), **both("Leaf", r(-16, -12, 0)), **both("LeafTip", r(-18, -14, 0)), **angry, "Mouth": s(1.3)}
    bump = {"Root": t(0, -.52, .03), "Body": s(1.16, .84, .94, (26, 0, 0)), "Head": t(0, .01, .030, (-20, 0, 0)), **both("Arm", r(0, -26, 0)), **both("Leaf", r(24, 8, 0)), **both("LeafTip", r(28, 10, 0)), **angry, "Mouth": s(1.5)}
    back = {"Root": t(0, -.20, .10), "Body": s(.95, None, 1.08, (-4, 0, 0)), **both("Leaf", r(-8, 0, 0)), **both("Arm", r(0, -16, 0))}
    # 強攻撃: 双葉を広げて水をため、高く跳んで、のしかかる
    fill = {"Root": t(0, .06, 0), "Body": s(1.22, None, .72, (-6, 0, 0)), "Head": r(-4), "Flower": s(1.7), **both("Arm", r(0, -44, 0)), **both("Leaf", s(1.20, None, 1.20, (0, -10, 0))), **both("LeafTip", r(0, -10, 0)), **_eyes(.5, 16), "Mouth": s(.6)}
    high = {"Root": t(0, -.26, .46), "Body": s(.84, None, 1.28, (4, 0, 0)), "Flower": s(1.7), **both("Arm", r(0, -70, 0)), **both("Leaf", s(1.15, None, 1.15, (0, 30, 0))), **both("LeafTip", r(0, 26, 0)), **_eyes(1.1, 12), "Mouth": s(1.6)}
    slam = {"Root": t(0, -.52, 0), "Body": s(1.42, 1.34, .50, (8, 0, 0)), "Head": t(0, .01, .01, (-14, 0, 0)), "Flower": s(1.4), **both("Arm", r(0, 20, 0)), **both("Leaf", r(8, -8, 0)), **both("LeafTip", r(8, -34, 0)), **_eyes(.6, 16), "Mouth": s(1.4)}
    wilt = {"Root": t(0, -.20, .04), "Body": s(.97, None, 1.03), "Head": r(5), **both("Leaf", r(0, 36, 0)), **both("LeafTip", r(0, 46, 0)), **_eyes(.7)}
    # 防御: 体を縮めて、軸石のかさにもぐる
    guard = {"Body": s(1.20, None, .66, (6, 0, 0)), "Head": t(0, -.02, -.055, (10, 0, 0)), **both("Arm", t(-.05, -.10, .02, (0, 40, 0))), **both("Leaf", r(26, 30, 0)), **both("LeafTip", r(26, 26, 0)), **_eyes(.5, 10), "Mouth": s(.5)}
    hurt = {"Root": t(0, .12, .02), "Body": s(1.14, .84, .92, (-16, 0, 0)), "Head": t(0, .02, .03, (-10, 6, 0)), **both("Arm", r(0, -48, 0)), **both("Leaf", r(28, -10, 0)), **both("LeafTip", r(28, -10, 0)), **_eyes(.10, -8, 1.2), "Mouth": s(1.3, None, .7)}
    droop = {"Body": s(1.24, None, .64, (6, 0, 4)), "Head": t(.02, -.02, -.012, (9, 9, 0)), **both("Arm", r(0, 34, 0)), **both("Leaf", r(12, 44, 0)), **both("LeafTip", r(10, 50, 0)), **_eyes(.32, -12), "Mouth": s(.7)}
    droop2 = {**droop, "Body": s(1.20, None, .69, (5, 0, 4)), "Head": t(.02, -.02, -.012, (7, 6, 0))}
    # 撃破: はじけて、水たまりになり、軸石がぽとりと落ちて傾く
    fly = {"Root": t(0, .10, .14, (-12, 0, 0)), "Body": s(.90, None, 1.20), "Head": t(0, 0, .06, (-10, 8, 0)), **both("Arm", r(0, -60, 0)), **both("Leaf", r(18, -12, 0)), **_eyes(.10, -10, 1.2), "Mouth": s(1.5)}
    gone = {**both("Arm", s(.001)), **both("Eye", s(.001)), "Mouth": s(.001)}
    flat = {"Root": t(0, .06, 0), "Body": s(1.42, None, .10), "Head": t(.01, 0, -.045, (-5, 12, 0)), **both("Leaf", r(-8, 40, 0)), **both("LeafTip", r(-10, 50, 0)), **gone}
    flat2 = {**flat, "Head": t(.01, 0, -.005, (-5, 3, 0))}
    table = timetable(idle, crouch, leap, bump, back, fill, high, slam, wilt, guard, hurt, droop, droop2, fly, flat, flat2)
    at, to = [tuple(v * SIZE for v in BONES[b][0]) for b in ("Body", "Head")]
    return {name: [(f, carry(p, "Body", "Head", at, to)) for f, p in keys] for name, keys in table.items()}
