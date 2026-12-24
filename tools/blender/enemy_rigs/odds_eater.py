"""オッズイーター: 背中に賭け金の結晶が育つ四つ足の獣。結晶（Charge）は溜まり具合に合わせてゲーム側が大きくする。"""
import numpy as np

from .kit import both, line, pair, r, s, smooth, standard, t


def weights(P):
    x, y, z = P.T
    ax = np.abs(x)
    top = line(y, [-.35, -.25, -.1, 0, .1, .2, .25], [.47, .49, .49, .46, .41, .37, .33])
    gem = smooth(top - .01, top + .03, z) * (ax < .14) * (y > -.36) * (y < .27)
    fore = smooth(.075, .11, ax) * (1 - smooth(.33, .40, z)) * (y > -.42) * (1 - smooth(-.13, -.07, y)) * (1 - (z > .14) * (y < -.31))
    hind = smooth(.055, .085, ax) * (1 - smooth(.28, .36, z)) * smooth(.02, .06, y) * (y < .275)
    tail = smooth(.20, .28, y) * (1 - hind)
    rows = [("Body", np.ones(len(P))), ("Neck", 1 - smooth(-.33, -.22, y)), ("Head", 1 - smooth(-.37, -.30, y)), ("Jaw", (z < .235) * (y < -.36) * (ax < .045)),
            ("Tail", tail), ("TailTip", tail * smooth(.34, .42, y)), ("Charge", gem)]
    for side, m in (("Left", x > 0), ("Right", x <= 0)):
        rows += [(side + "Arm", fore * m), (side + "Hand", fore * m * (1 - smooth(.12, .20, z))), (side + "Leg", hind * m), (side + "Foot", hind * m * (1 - smooth(.13, .20, z)))]
    return rows


def clips():
    breath = {"Body": s(1.02, 1.0, 1.03, (1, 0, 0)), "Neck": r(3, 0, 3), "Head": r(3, 0, 4), "Jaw": r(-4), "Tail": r(4, 0, 9), "TailTip": r(6, 0, 12)}
    prowl = {"Neck": r(-2, 0, -4), "Head": r(-2, 0, -6), "Tail": r(-3, 0, -9), "TailTip": r(-6, 0, -14), "LeftArm": r(3), "RightArm": r(-3)}
    wind = {"Root": t(0, .16, 0), "Body": t(0, 0, -.05, (6, 0, 0)), "Neck": r(-14), "Head": r(-10), "Jaw": r(18), "Tail": r(-20), "TailTip": r(-20), **both("Arm", r(-34)), **both("Hand", r(14)), **both("Leg", r(18)), **both("Foot", r(-24))}
    leap = {"Root": t(0, -.28, .16, (-14, 0, 0)), "Neck": r(-10), "Head": r(-14), "Jaw": r(30), "Tail": r(18), "TailTip": r(20), **both("Arm", r(-56)), **both("Hand", r(-20)), **both("Leg", r(48)), **both("Foot", r(24))}
    bite = {"Root": t(0, -.62, .02, (8, 0, 0)), "Body": s(1.04, .97, .98), "Neck": r(16), "Head": r(12), "Jaw": r(-4), "Tail": r(-24), "TailTip": r(-28), **both("Arm", r(-24)), **both("Hand", r(8)), **both("Leg", r(36)), **both("Foot", r(-10))}
    back = {"Root": t(0, -.24, .05), "Neck": r(-6), "Tail": r(8), **both("Arm", r(16)), **both("Leg", r(-16))}
    # 強攻撃: 結晶を震わせて吠え、両の前足でのしかかる
    roar = {"Root": t(0, .12, .02, (-10, 0, 0)), "Body": s(1.04, 1.0, 1.05), "Neck": r(-26), "Head": r(-20), "Jaw": r(38), "Tail": r(26), "TailTip": r(34), **both("Arm", r(-12, -6)), **both("Leg", r(10))}
    rear = {"Root": t(0, -.20, .26, (-40, 0, 0)), "Neck": r(10), "Head": r(14), "Jaw": r(26), "Tail": r(26), "TailTip": r(20), **both("Arm", r(-70, -12)), **both("Hand", r(-30)), **both("Leg", r(40)), **both("Foot", r(0))}
    slam = {"Root": t(0, -.66, 0, (12, 0, 0)), "Body": s(1.10, 1.0, .88), "Neck": r(14), "Head": r(10), "Jaw": r(6), "Tail": r(-34), "TailTip": r(-34), **both("Arm", r(-36, -8)), **both("Hand", r(16)), **both("Leg", r(38)), **both("Foot", r(-12))}
    guard = {"Body": t(0, .03, -.07, (4, 0, 0)), "Neck": r(24), "Head": r(20), "Jaw": r(-4), "Tail": r(20, 0, 30), "TailTip": r(10, 0, 40), **both("Arm", r(-18, -6)), **both("Hand", r(4)), **both("Leg", r(-12)), **both("Foot", r(8))}
    hurt = {"Root": t(0, .10, .03, (-10, 0, 5)), "Neck": r(-18, 0, 14), "Head": r(-14, 0, 12), "Jaw": r(22), "Tail": r(20), "TailTip": r(24), **both("Arm", r(-30)), **both("Leg", r(10))}
    droop = {"Body": t(0, 0, -.10, (6, 6, 0)), "Neck": r(22, 0, 6), "Head": r(14, 10, 0), "Jaw": r(14), "Tail": r(-26), "TailTip": r(-34), "LeftArm": r(-34, -12), "RightArm": r(-34, 12), **both("Hand", r(20)), "LeftLeg": r(-20, -12), "RightLeg": r(-20, 12), **both("Foot", r(18))}
    droop2 = {**droop, "Body": t(0, 0, -.085, (4, 6, 0)), "Neck": r(18, 0, 6)}
    fall = {"Root": t(0, .10, .16, (-30, 0, 8)), "Neck": r(-24), "Head": r(-20), "Jaw": r(34), "Tail": r(-20), **both("Arm", r(-50, -16)), **both("Leg", r(0, -10))}
    lie = {"Root": t(-.14, .04, .17, (0, 82, 0)), "Neck": r(10, 16, 0), "Head": r(12, 10, 0), "Jaw": r(18), "Tail": r(-10, 0, 20), "TailTip": r(-20, 0, 14), "LeftArm": r(-30, 12), "RightArm": r(18, 4), "LeftLeg": r(-26, 14), "RightLeg": r(22, 4), **both("Hand", r(20)), **both("Foot", r(24))}
    return standard([breath, prowl], wind, leap, bite, back, roar, rear, slam, back, guard, hurt, droop, droop2, fall, lie, {**lie, "Root": t(-.14, .04, .20, (0, 76, 0))}, 60)


SPECS = {"odds_eater": {
    "tris": 80000, "shift": 0.0, "size": 1.25, "metal": .05, "rough": .45, "lift": .78, "glow": ("warm", (.0, .72, .5)),
    "weights": weights, "clips": clips,
    "bones": {"Root": ((0, 0, 0), None), "Body": ((0, 0, .32), "Root"), "Neck": ((0, -.24, .38), "Body"), "Head": ((0, -.33, .37), "Neck"), "Jaw": ((0, -.36, .26), "Head"),
              "Tail": ((0, .23, .34), "Body"), "TailTip": ((0, .37, .23), "Tail"), "Charge": ((0, -.05, .45), "Body"),
              **pair("Arm", .14, -.22, .36, "Body"), **pair("Hand", .17, -.25, .17, "Arm", True), **pair("Leg", .12, .10, .31, "Body"), **pair("Foot", .15, .21, .17, "Leg", True)},
}}
