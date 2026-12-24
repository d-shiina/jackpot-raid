"""モスクラブ: 門のような大きな鋏（左）と小さな腕、甲羅に木を背負う蟹。"""
import numpy as np

from .kit import ball, both, r, s, smooth, standard, t


def weights(P):
    x, y, z = P.T
    claw = smooth(np.where(z < .12, .32, .20), np.where(z < .12, .34, .25), x) * np.where((z < .25) & (y > .045), 0, 1)
    arm = (1 - smooth(-.345, -.30, x)) * (z > .185) * (z < .38) * (y < .05)
    leg = (1 - smooth(.20, .25, z)) * (1 - claw) * (1 - arm)
    rows = [("Body", np.ones(len(P))), ("Tree", (1 - smooth(-.21, -.15, x)) * smooth(.50, .56, z)), ("TreeTip", (1 - smooth(-.21, -.15, x)) * smooth(.62, .74, z))]
    for side, m, cx in (("Left", x > -.05, .045), ("Right", x <= -.05, -.165)):
        rows += [(side + "Eye", ball(P, (cx, -.28, .42), .05, .062)),
                 (side + "Front", leg * m * (y < -.12)), (side + "Mid", leg * m * (y >= -.12) * (y < .15)), (side + "Rear", leg * m * (y >= .15))]
    return rows + [("Claw", claw), ("ClawTip", claw * (1 - smooth(.20, .32, z))), ("Arm", arm)]


def _legs(front, mid, rear):
    return {**both("Front", front), **both("Mid", mid), **both("Rear", rear)}


def clips():
    breath = {"Body": s(1.015, 1.015, 1.03, (1, 0, 0)), "LeftEye": r(6, 6), "RightEye": r(-4, 6), "Claw": r(-4, 0, 3), "ClawTip": r(4), "Arm": r(-10, 0, -8), "Tree": r(0, 3), "TreeTip": r(2, 5)}
    sway = {"Body": t(.015, 0, -.01, (0, 2, 0)), "LeftEye": r(-6, -4), "RightEye": r(4, -8), "Claw": r(3, 0, -3), "Arm": r(12, 0, 10), "Tree": r(0, -3), "TreeTip": r(-2, -6)}
    # 大鋏を後ろへ引いて、横なぎに突き出す
    wind = {"Root": t(-.06, .10, 0), "Body": t(0, 0, -.02, (-7, 4, 16)), "Claw": r(-24, -26, 24), "ClawTip": r(-14), "Arm": r(-30), "Tree": r(4, 6), "TreeTip": r(6, 8), "LeftEye": r(-14), "RightEye": r(-14),
            **_legs(r(-12, -8), r(-4, -4), r(8, 6))}
    mid = {"Root": t(0, -.14, .02), "Body": r(4, 0, -4), "Claw": r(-50, -10, 0), "ClawTip": r(-20), "Arm": r(10), "Tree": r(-8, -4), "TreeTip": r(-12, -6), **_legs(r(-20), r(-6), r(16))}
    punch = {"Root": t(-.02, -.36, 0), "Body": t(0, 0, -.02, (9, 0, -26)), "Claw": r(-66, 14, -10), "ClawTip": r(12), "Arm": r(40), "Tree": r(12, 6), "TreeTip": r(18, 8), "LeftEye": r(16), "RightEye": r(16),
             **_legs(r(-22), r(6), r(22))}
    back = {"Root": t(0, -.14, .02), "Claw": r(-20), "Tree": r(-4), "TreeTip": r(-8), **_legs(r(8), r(-6), r(-8))}
    # 強攻撃: 鋏を高く掲げてから、体ごと叩きつける
    lift = {"Root": t(0, .08, .02), "Body": t(0, 0, .03, (-14, -6, 8)), "Claw": t(.03, .02, .15, (-46, -24, 10), (1.06, 1.06, 1.06)), "ClawTip": r(-10), "Arm": r(-70), "Tree": r(10), "TreeTip": r(14), "LeftEye": r(-20), "RightEye": r(-20),
            **_legs(r(-24, -14), r(-4, -8), r(14, 4))}
    hop = {"Root": t(0, -.18, .24), "Body": r(4, 0, -6), "Claw": t(-.01, -.05, .19, (-34, -12, 0), (1.1, 1.1, 1.1)), "ClawTip": r(-6), "Arm": r(-90), "Tree": r(-14), "TreeTip": r(-20), **_legs(r(26, 14), r(4, 16), r(-24, 14))}
    slam = {"Root": t(0, -.38, 0), "Body": s(1.10, 1.08, .84, (14, 0, -14)), "Claw": t(-.06, -.14, .04, (62, 8, 0), (1.1, 1.1, 1.1)), "ClawTip": r(8), "Arm": r(20), "Tree": r(22), "TreeTip": r(30), "LeftEye": r(24), "RightEye": r(24),
            **_legs(r(-14, -18), r(0, -20), r(14, -18))}
    # 防御: 鋏が門のように体の前で閉じる
    guard = {"Body": t(0, .05, -.07, (4, 0, -8)), "Claw": t(-.24, -.18, .05, (4, 2, -12), (1.18, 1.18, 1.18)), "ClawTip": r(-4), "Arm": r(-60, 0, 30), "LeftEye": s(1, 1, .5), "RightEye": s(1, 1, .5), "Tree": r(6), "TreeTip": r(8),
             **_legs(r(-6, -12), r(0, -12), r(6, -12))}
    hurt = {"Root": t(0, .09, .02), "Body": r(-13, 4, 6), "Claw": r(-20, -24), "Arm": r(-50), "Tree": r(20, 6), "TreeTip": r(26, 8), "LeftEye": r(24), "RightEye": r(24), **_legs(r(-26), r(-8), r(4))}
    # 装甲が落ちて、鋏も目も力なく垂れる
    droop = {"Body": t(0, 0, -.10, (7, -5, 0)), "Claw": t(.04, -.02, -.02, (10, -16, 0)), "ClawTip": r(-6, -10), "Arm": r(34), "LeftEye": r(40, 24), "RightEye": r(44, -24), "Tree": r(12, -16), "TreeTip": r(16, -26),
             **_legs(r(-20, -26), r(0, -28), r(20, -26))}
    droop2 = {**droop, "Body": t(0, 0, -.085, (5, -5, 0)), "TreeTip": r(12, -22)}
    fall = {"Root": t(0, .16, .24, (-50, 0, 0)), "Claw": r(-30, -40), "Arm": r(-70), "Tree": r(-20), **_legs(r(20, 10), r(0, 10), r(-20, 10))}
    lie = {"Root": t(0, .10, .50, (-164, 0, 0)), "Claw": r(-26, -30), "ClawTip": r(-10), "Arm": r(-50), "Tree": s(1, 1, .5, (30, -40, 0)), "TreeTip": r(30, -40), "LeftEye": s(1, 1, .5), "RightEye": s(1, 1, .5),
           **_legs(r(30, 30), r(0, 34), r(-30, 30))}
    return standard([breath, sway], wind, mid, punch, back, lift, hop, slam, back, guard, hurt, droop, droop2, fall, lie, {**lie, "Root": t(0, .10, .54, (-172, 0, 0))}, 66)


SPECS = {"moss_crab": {
    "tris": 70000, "shift": .02, "size": 1.15, "metal": .15, "rough": .55, "lift": .86, "glow": None, "weights": weights, "clips": clips,
    "bones": {"Root": ((-.02, 0, 0), None), "Body": ((-.05, 0, .28), "Root"), "Claw": ((.21, -.05, .33), "Body"), "ClawTip": ((.33, -.12, .27), "Claw"), "Arm": ((-.31, -.10, .32), "Body"),
              "LeftEye": ((.045, -.25, .37), "Body"), "RightEye": ((-.165, -.25, .37), "Body"), "Tree": ((-.22, 0, .52), "Body"), "TreeTip": ((-.25, 0, .66), "Tree"),
              **{side + n: ((-.05 + m * w, y, .23), "Root") for side, m in (("Left", 1), ("Right", -1)) for n, w, y in (("Front", .15, -.17), ("Mid", .20, .02), ("Rear", .15, .18))}},
}}
