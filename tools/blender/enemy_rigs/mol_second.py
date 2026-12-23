"""モール第 2 形態: 腹の口が開ききり、777 のリールが見えている大モグラ。背中の歯車（Gear）と口のリール（Reels の位置に置く）はゲーム側が回す。"""
import numpy as np

from .kit import both, complete_wheel, line, pair, r, s, smooth, standard, t

HUB = (.09, .10, .72)


def _gear(m):
    h, d = m.around(HUB, (0, 1, 0))
    return (d < .21) & (m.y > .0) & (m.y < .165) & (m.z > .70) & ((d > .06) | (m.y > .06)) & (m.x > -.115)


def fix(o):
    complete_wheel(o, lambda m: _gear(m) & (m.z > HUB[2]), HUB, (0, 1, 0), lambda m: _gear(m) & (m.z <= HUB[2]))


def weights(P):
    x, y, z = P.T
    ax = np.abs(x)
    edge = line(z, [.1, .3, .42, .5, .6, .7], [.27, .265, .25, .255, .28, .30])
    soft = np.where(z < .42, .006, .035)
    arm = smooth(edge - soft, edge + soft, ax) * (1 - smooth(.56, .66, z)) * np.where(z < .33, (z > .08) * ((y < line(z, [.10, .20, .28, .33], [-.15, -.12, -.05, .11])) | (ax > .305)), 1)
    head = (1 - smooth(-.15, -.08, y)) * smooth(.64, .70, z) * (ax < .16)
    leg = (1 - smooth(.10, .20, z)) * (1 - arm) * (ax > .09)
    rows = [("Body", np.ones(len(P))), ("Chest", smooth(.30, .52, z)), ("Head", head), ("Tail", smooth(.20, .25, y) * (1 - smooth(.28, .33, z)) * (ax < .1))]
    for side, m in (("Left", x > 0), ("Right", x <= 0)):
        rows += [(side + "Leg", leg * m), (side + "Arm", arm * m), (side + "Forearm", arm * m * (1 - smooth(.36, .46, z))), (side + "Hand", arm * m * (1 - smooth(.28, .36, z)) * (y < -.05))]
    return rows


def clips():
    breath = {"Body": s(1.015, 1.02, .985), "Chest": s(1.02, 1.03, 1.01, (-2, 0, 0)), "Head": r(-5, 0, 4), "Tail": r(0, 0, 8), **both("Arm", r(4, -4)), **both("Hand", r(-8))}
    growl = {"Chest": r(3), "Head": r(6, 0, -5), "Tail": r(0, 0, -8), **both("Arm", r(-3)), **both("Hand", r(6))}
    wind = {"Root": t(0, .06, 0), "Body": r(-6, 0, 10), "Chest": r(-8, 0, 14), "Head": r(4, 0, -18), "RightArm": r(-128, 30, 0), "RightForearm": r(-24), "RightHand": r(30), "LeftArm": r(18, -12), "LeftForearm": r(-16)}
    mid = {"Root": t(0, -.14, 0), "Body": r(3), "Chest": r(4), "Head": r(-6), "RightArm": r(-96, 6, 0), "RightForearm": r(-20), "LeftArm": r(20, -16)}
    swipe = {"Root": t(0, -.30, 0), "Body": r(10, 0, -14), "Chest": r(16, 0, -22), "Head": r(-14, 0, 22), "RightArm": r(-50, -24, 0), "RightForearm": r(-14), "RightHand": r(-26), "LeftArm": r(30, -20), "LeftForearm": r(-20)}
    back = {"Root": t(0, -.10, 0), "Body": s(1.02, 1.02, .97, (3, 0, 0)), "Chest": r(4), **both("Arm", r(8))}
    # 強攻撃: 反り返って咆哮し、両腕を振り上げてから腹の口ごと覆いかぶさる
    roar = {"Root": t(0, .09, 0), "Body": s(1.02, 1.02, 1.03, (-11, 0, 0)), "Chest": s(1.05, 1.08, 1.04, (-20, 0, 0)), "Head": r(-34), "Tail": r(20), **both("Arm", r(-66, -58, 0)), **both("Forearm", r(-22, -14)), **both("Hand", r(34))}
    loom = {"Root": t(0, -.12, .05), "Body": r(-4), "Chest": r(-6), "Head": r(-10), **both("Arm", r(-138, -20, 0)), **both("Forearm", r(-20)), **both("Hand", r(20)), **both("Leg", r(-8))}
    crash = {"Root": t(0, -.44, 0), "Body": s(1.08, 1.04, .90, (17, 0, 0)), "Chest": r(22), "Head": r(-26), "Tail": r(-24), **both("Arm", r(-62, 14, 0)), **both("Forearm", r(-10, 12)), **both("Hand", r(-26)), **both("Leg", r(12))}
    guard = {"Body": s(1.03, 1.03, .95, (8, 0, 0)), "Chest": r(12), "Head": r(12), **both("Arm", r(-64, 30, 0)), **both("Forearm", r(-20, 24)), **both("Hand", r(16))}
    hurt = {"Root": t(0, .06, 0), "Body": r(-7), "Chest": r(-12, 0, 5), "Head": r(-18, 0, 8), **both("Arm", r(-24, -24)), **both("Forearm", r(-20)), **both("Hand", r(14))}
    droop = {"Root": t(0, 0, -.02), "Body": s(1.04, 1.04, .92, (11, 0, 0)), "Chest": r(18, 3, 0), "Head": r(26, 8, 6), **both("Arm", r(-18, -8)), **both("Forearm", r(-6)), **both("Hand", r(22))}
    droop2 = {**droop, "Chest": r(14, 3, 0), "Head": r(22, 8, 6)}
    fall = {"Root": t(0, .04, .02), "Body": r(-12), "Chest": r(-20), "Head": r(-30), **both("Arm", r(-70, -60)), **both("Forearm", r(-24)), **both("Hand", r(20))}
    lie = {"Root": t(0, -.12, -.03), "Body": s(1.10, 1.06, .80, (24, 0, 0)), "Chest": r(28), "Head": r(20, 0, 14), "Tail": r(-20), **both("Arm", r(-52, -44)), **both("Forearm", r(-26)), **both("Hand", r(-14))}
    return standard([breath, growl], wind, mid, swipe, back, roar, loom, crash, back, guard, hurt, droop, droop2, fall, lie, {**lie, "Body": s(1.08, 1.05, .83, (21, 0, 0))}, 70)


SPECS = {"mol_second": {
    "tris": 100000, "shift": 0.0, "size": 1.12, "metal": .35, "rough": .58, "lift": .74, "glow": ("warm", (.25, .60, -.18)),
    "weights": weights, "clips": clips, "fix": fix, "rigid": [("Gear", lambda m: m.mark == 1)],
    "bones": {"Root": ((0, 0, 0), None), "Body": ((0, .04, .12), "Root"), "Chest": ((0, .04, .36), "Body"), "Head": ((0, -.10, .72), "Chest"), "Gear": (HUB, "Chest"), "Reels": ((0, -.185, .422), "Chest"),
              "Tail": ((0, .22, .24), "Body"), **pair("Arm", .28, 0, .57, "Chest"), **pair("Forearm", .38, -.04, .43, "Arm", True), **pair("Hand", .38, -.14, .34, "Forearm", True), **pair("Leg", .20, 0, .16, "Root")},
}}
