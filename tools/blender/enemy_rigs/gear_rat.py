"""ギアラット: 低く構えた機械ネズミ。背中の大きな歯車（Wheel）はゲーム側が回す。"""
import numpy as np

from .kit import ball, both, complete_wheel, pair, r, s, smooth, standard, t

HUB = (0, -.02, .455)


def _wheel(m):
    h, d = m.around(HUB, (1, 0, 0))
    return (d < .20) & (abs(h) < .037) & (m.z > .395) | (d < .045) & (abs(h) < .06) & (m.z > .40)


def fix(o):
    complete_wheel(o, lambda m: _wheel(m) & (m.z > HUB[2]), HUB, (1, 0, 0), lambda m: _wheel(m) & (m.z <= HUB[2]))


def weights(P):
    x, y, z = P.T
    ax = abs(x)
    fore = smooth(.085, .105, ax) * (y > -.33) * (y < -.05) * (1 - smooth(.25, .29, z)) * np.where((z > .10) & (y < -.24), 0, 1)
    hind = smooth(.085, .105, ax) * (y > -.02) * (y < .31) * (1 - smooth(.32, .36, z))
    rows = [("Body", np.ones(len(P))), ("Head", 1 - smooth(-.26, -.21, y)),
            ("Tail", smooth(.21, .25, y) * (z > .28)), ("TailTip", smooth(.24, .30, y) * smooth(.41, .48, z))]
    for side, m in (("Left", x > 0), ("Right", x <= 0)):
        rows += [(side + "Ear", ball(P, (.15 if side == "Left" else -.15, -.25, .42), .085, .105)),
                 (side + "Arm", fore * m), (side + "Hand", fore * m * (1 - smooth(.10, .15, z))),
                 (side + "Leg", hind * m), (side + "Foot", hind * m * (1 - smooth(.13, .18, z)))]
    return rows


def clips():
    breath = {"Body": s(1.02, 1.0, 1.03, (1, 0, 0)), "Head": r(4, 0, 5), "LeftEar": r(0, 6), "RightEar": r(6, 0), "Tail": r(5, 0, 8), "TailTip": r(8, 0, 10)}
    sniff = {"Body": r(-1), "Head": r(-5, 0, -7), "LeftEar": r(-10), "RightEar": r(0, -6), "Tail": r(-4, 0, -8), "TailTip": r(-8, 0, -12)}
    wind = {"Root": t(0, .14, 0), "Body": t(0, .03, -.03, (8, 0, 0)), "Head": r(-12), "LeftEar": r(-30), "RightEar": r(-30), "Tail": r(20), "TailTip": r(20),
            **both("Arm", r(-34)), **both("Hand", r(20)), **both("Leg", r(16)), **both("Foot", r(-22))}
    leap = {"Root": t(0, -.30, .16, (-10, 0, 0)), "Body": s(.96, 1.08, .96), "Head": r(-8), "LeftEar": r(-46), "RightEar": r(-46), "Tail": r(-24), "TailTip": r(-20),
            **both("Arm", r(-62)), **both("Hand", r(-16)), **both("Leg", r(52)), **both("Foot", r(26))}
    bite = {"Root": t(0, -.62, .03, (10, 0, 0)), "Body": s(1.04, .95, 1.02), "Head": r(20), "LeftEar": r(-18), "RightEar": r(-18), "Tail": r(26), "TailTip": r(34),
            **both("Arm", r(-20)), **both("Leg", r(34)), **both("Foot", r(-10))}
    back = {"Root": t(0, -.22, .07), "Head": r(-4), "Tail": r(-10), **both("Arm", r(22)), **both("Leg", r(-20))}
    # 強攻撃: 後ろ足で立ち上がって歯車をうならせ、体ごと突っ込む
    rear = {"Root": t(0, .18, .10, (-30, 0, 0)), "Head": r(24), "LeftEar": r(-22, -10), "RightEar": r(-22, 10), "Tail": r(34), "TailTip": r(30),
            **both("Arm", r(-40)), **both("Hand", r(50)), **both("Leg", r(30)), **both("Foot", r(4))}
    dash = {"Root": t(0, -.34, .20, (6, 0, 0)), "Body": s(.94, 1.12, .94), "Head": r(8), "LeftEar": r(-56), "RightEar": r(-56), "Tail": r(-40), "TailTip": r(-26),
            **both("Arm", r(-70)), **both("Leg", r(66)), **both("Foot", r(20))}
    ram = {"Root": t(0, -.78, .02, (16, 0, 0)), "Body": s(1.08, .90, 1.02), "Head": r(26), "LeftEar": r(10), "RightEar": r(10), "Tail": r(40), "TailTip": r(44),
           **both("Arm", r(-34)), **both("Leg", r(40)), **both("Foot", r(-6))}
    guard = {"Body": t(0, .02, -.04, (10, 0, 0)), "Head": r(26), "LeftEar": r(-50, 20), "RightEar": r(-50, -20), "Tail": r(-40), "TailTip": r(-50),
             **both("Arm", r(-20)), **both("Leg", r(10))}
    hurt = {"Root": t(0, .08, .03, (-12, 0, 6)), "Head": r(-26, 0, 14), "LeftEar": r(30), "RightEar": r(30), "Tail": r(-26), "TailTip": r(-40), **both("Arm", r(-34))}
    droop = {"Body": t(0, 0, -.07, (5, 5, 0)), "Head": r(24, 10, 0), "LeftEar": r(26, 26), "RightEar": r(26, -26), "Tail": r(-50, 0, 14), "TailTip": r(-54),
             "LeftArm": r(-26, -16), "RightArm": r(-26, 16), "LeftLeg": r(-10, -14), "RightLeg": r(-10, 14)}
    droop2 = {**droop, "Body": t(0, 0, -.055, (4, 5, 0)), "Head": r(19, 8, 0)}
    fall = {"Root": t(0, .12, .22, (-24, 0, 0)), "Head": r(-30), "Tail": r(-40), "TailTip": r(-30), **both("Arm", r(-60, -20)), **both("Leg", r(-20, -20))}
    lie = {"Root": t(-.12, .06, .16, (0, 84, 0)), "Head": r(14, 16, 0), "LeftEar": r(24), "RightEar": r(10), "Tail": r(-20, 0, 20), "TailTip": r(-30, 0, 10),
           "LeftArm": r(-30, 14), "RightArm": r(24, 4), "LeftLeg": r(-24, 16), "RightLeg": r(26, 4), **both("Foot", r(30))}
    return standard([breath, sniff], wind, leap, bite, back, rear, dash, ram, back, guard, hurt, droop, droop2, fall, lie, {**lie, "Root": t(-.12, .06, .19, (0, 76, 0))}, 48)


SPECS = {"gear_rat": {
    "tris": 60000, "shift": 0.0, "size": 1.12, "metal": .45, "rough": .42, "lift": .88, "glow": None,
    "weights": weights, "clips": clips, "fix": fix, "rigid": [("Wheel", lambda m: m.mark == 1)],
    "bones": {"Root": ((0, 0, 0), None), "Body": ((0, .02, .25), "Root"), "Head": ((0, -.23, .29), "Body"), "Wheel": (HUB, "Body"),
              "Tail": ((0, .22, .32), "Body"), "TailTip": ((0, .31, .45), "Tail"), **pair("Ear", .12, -.26, .35, "Head"),
              **pair("Arm", .13, -.15, .25, "Body"), **pair("Hand", .14, -.13, .13, "Arm", True),
              **pair("Leg", .14, .08, .26, "Body"), **pair("Foot", .145, .22, .15, "Leg", True)},
}}
