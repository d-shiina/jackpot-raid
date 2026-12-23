"""時の執行者: 割れた文字盤を背負い、4 本の時計の針を操る。文字盤（Dial）と針の輪（Needles）はゲーム側が回す。"""
import numpy as np

from .kit import both, line, pair, r, s, smooth, standard, t

HUB = (0, .03, .765)
NAMES = ("LeftUpNeedle", "LeftLowNeedle", "RightUpNeedle", "RightLowNeedle")


def _dial(m):
    h, d = m.around(HUB, (0, 1, 0))
    return (d > .140) & (d < .26) & (m.y > np.where((m.z < .64) & (abs(m.x) < .10), .034, .012)) & (m.z > .52)


def weights(P):
    x, y, z = P.T
    ax = np.abs(x)
    edge = line(z, [.38, .45, .55, .62, .70], [.17, .125, .10, .075, .065])
    arm = smooth(edge - .012, edge + .012, ax) * smooth(.375, .39, z) * (1 - smooth(.67, .71, z))
    robe = (1 - smooth(.38, .54, z)) * (1 - arm)
    legs = (ax < .05) * (1 - smooth(.24, .32, z))
    rows = [("Body", np.ones(len(P))), ("Head", smooth(.79, .82, z) * (ax < .07)), ("Robe", robe)]
    for side, m in (("Left", x > 0), ("Right", x <= 0)):
        rows += [(side + "Hem", robe * m * (1 - smooth(.20, .36, z)) * smooth(.02, .10, ax)), (side + "Arm", arm * m), (side + "Hand", arm * m * smooth(.15, .19, ax) * (z > .55) * (1 - smooth(-.05, -.02, y)))]
    return rows + [("Legs", legs)]


def _needles(lu, ll, ru, rl):
    return dict(zip(NAMES, (lu, ll, ru, rl)))


def clips():
    n1 = _needles(t(0, 0, .02), t(0, 0, -.015), t(0, 0, -.015), t(0, 0, .02))
    n2 = _needles(t(0, 0, -.02), t(0, 0, .015), t(0, 0, .015), t(0, 0, -.02))
    f1 = {"Root": t(0, 0, .025), "Body": r(1, 0, 2), "Head": r(3, 0, 4), **both("Arm", r(-4, -5)), "Robe": r(-3), **both("Hem", r(-5, -6)), "Legs": r(4), **n1}
    f2 = {"Root": t(0, 0, .01), "Body": r(-1, 0, -2), "Head": r(-1, 0, -5), **both("Arm", r(3, 3)), "Robe": r(3), **both("Hem", r(6, 5)), "Legs": r(-3), **n2}
    # 針を手前へ向けて並べ、2 本ずつ打ち込む
    point = _needles(t(-.05, -.10, 0, (90, 0, -45)), t(-.05, -.10, .02, (-90, 0, -45)), t(.05, -.10, 0, (90, 0, 45)), t(.05, -.10, .02, (-90, 0, 45)))
    wind = {"Root": t(0, .08, .05), "Body": r(-8, 0, -14), "Head": r(6, 0, 10), "RightArm": r(-60, 40, 0), "LeftArm": r(-10, -14), "Robe": r(6), **both("Hem", r(8, -4)), "Legs": r(-8), **point}
    mid = {"Root": t(0, -.08, .03), "Body": r(4), "RightArm": r(-90, 14), "LeftArm": r(-20, -20), "Robe": r(-8), **both("Hem", r(-10, -6)), "Legs": r(10), **{**point, "RightUpNeedle": t(.12, -.45, -.10, (90, 0, 20)), "RightLowNeedle": t(.12, -.30, .06, (-90, 0, 20))}}
    stab = {"Root": t(0, -.22, .02), "Body": r(12, 0, 18), "Head": r(-6, 0, -14), "RightArm": r(-86, -10, 0), "RightHand": r(-16), "LeftArm": r(20, -20), "Robe": r(-14), **both("Hem", r(-16, -8)), "Legs": r(18),
            "RightUpNeedle": t(.22, -.85, -.16, (90, 0, 12)), "RightLowNeedle": t(.20, -.70, .04, (-90, 0, 12)), "LeftUpNeedle": t(-.12, -.50, -.06, (90, 0, -16)), "LeftLowNeedle": t(-.12, -.40, .10, (-90, 0, -16))}
    back = {"Root": t(0, -.08, .04), "Body": r(-3), **both("Arm", r(-10, -10)), "Robe": r(6), **both("Hem", r(8, 4))}
    # 強攻撃: 4 本の針を頭上で 12 時にそろえ、いっせいに振り下ろす
    noon = {"Root": t(0, .06, .12), "Body": r(-10), "Head": r(-8), **both("Arm", r(-110, -44, 0)), **both("Hand", r(20)), "Robe": r(8), **both("Hem", r(6, -16)), "Legs": r(-6),
            "LeftUpNeedle": t(-.20, -.02, .26, (0, -45, 0)), "RightUpNeedle": t(.20, -.02, .26, (0, 45, 0)), "LeftLowNeedle": t(-.12, -.02, .38, (0, -135, 0)), "RightLowNeedle": t(.12, -.02, .38, (0, 135, 0))}
    hold = {**noon, "Root": t(0, .02, .16), "Body": r(-16), "Head": r(-12)}
    fell = {"Root": t(0, -.30, -.02), "Body": r(22), "Head": r(-18), **both("Arm", r(-60, 6, 0)), **both("Hand", r(-20)), "Robe": r(-20), **both("Hem", r(-20, -10)), "Legs": r(26),
            "LeftUpNeedle": t(-.16, -.90, -.30, (90, 0, -38)), "RightUpNeedle": t(.16, -.90, -.30, (90, 0, 38)), "LeftLowNeedle": t(-.22, -.80, -.06, (-90, 0, -44)), "RightLowNeedle": t(.22, -.80, -.06, (-90, 0, 44))}
    # 防御: 針を体の前で交差させる
    guard = {"Root": t(0, .05, 0), "Body": r(6), "Head": r(14), **both("Arm", r(-70, 34, 0)), "Robe": r(4), "Legs": r(-8),
             "LeftUpNeedle": t(-.26, -.24, -.10), "RightUpNeedle": t(.26, -.24, -.10), "LeftLowNeedle": t(-.26, -.27, .10), "RightLowNeedle": t(.26, -.27, .10)}
    hurt = {"Root": t(0, .12, .02), "Body": r(-16, 4, 8), "Head": r(-18), **both("Arm", r(-24, -34)), "Robe": r(-10), **both("Hem", r(-16, -14)), "Legs": r(-16),
            **_needles(t(.05, .06, .04, (0, 16, 0)), t(.05, .06, -.04, (0, -14, 0)), t(-.05, .06, .04, (0, -16, 0)), t(-.05, .06, -.04, (0, 14, 0)))}
    droop = {"Root": t(0, 0, -.09), "Body": r(18, 5, 0), "Head": r(26, 8, 0), "LeftArm": r(-20, 12), "RightArm": r(-20, -12), "Robe": r(-10), **both("Hem", r(-6, 4)), "Legs": r(-16),
             **_needles(t(.02, -.02, -.34, (0, 60, 10)), t(.03, -.02, -.12, (0, 26, 0)), t(-.02, -.02, -.30, (0, -70, 0)), t(-.04, -.02, -.10, (0, -20, 0)))}
    droop2 = {**droop, "Root": t(0, 0, -.065), "Head": r(20, 8, 0)}
    fall = {"Root": t(0, .06, .08), "Body": r(-22, 0, 10), "Head": r(-26), **both("Arm", r(-70, -50)), "Robe": r(-12), "Legs": r(-20), **_needles(t(.08, 0, .10, (0, 30, 0)), t(.10, 0, -.02, (0, -30, 0)), t(-.08, 0, .10, (0, -30, 0)), t(-.10, 0, -.02, (0, 30, 0)))}
    lie = {"Root": t(0, .04, -.10), "Body": t(0, -.10, -.34, (62, 6, 0)), "Head": r(14, 0, 24), "LeftArm": r(-50, -30), "RightArm": r(-40, 34), "Robe": r(-58), **both("Hem", r(10, -24)), "Legs": r(-20),
           **_needles(t(.06, -.10, -.70, (0, 80, 14)), t(.04, .02, -.38, (0, 48, -20)), t(-.02, -.16, -.70, (0, -74, 20)), t(-.06, .02, -.38, (0, -46, 10)))}
    return standard([f1, f2], wind, mid, stab, back, noon, hold, fell, back, guard, hurt, droop, droop2, fall, lie, {**lie, "Head": r(10, 0, 20)}, 84)


SPECS = {"time_executor": {
    "tris": 30000, "shift": 0.0, "up": .10, "size": 1.0, "metal": .22, "rough": .45, "lift": .58, "glow": None, "weights": weights, "clips": clips,
    "rigid": [("Dial", _dial), ("LeftUpNeedle", lambda m: m.near(.35, .01, .81)), ("LeftLowNeedle", lambda m: m.near(.35, .01, .40)), ("RightUpNeedle", lambda m: m.near(-.35, .01, .81)), ("RightLowNeedle", lambda m: m.near(-.35, .01, .40))],
    "bones": {"Root": ((0, 0, 0), None), "Body": ((0, 0, .55), "Root"), "Head": ((0, 0, .80), "Body"), "Dial": (HUB, "Body"), "Robe": ((0, .01, .50), "Body"), "Legs": ((0, .02, .30), "Robe"),
              **pair("Hem", .08, .03, .34, "Robe"), **pair("Arm", .075, 0, .69, "Body"), **pair("Hand", .17, -.05, .60, "Arm", True), "Needles": ((0, .01, .62), "Root"),
              "LeftUpNeedle": ((.29, .01, .745), "Needles"), "RightUpNeedle": ((-.29, .01, .745), "Needles"), "LeftLowNeedle": ((.28, .01, .50), "Needles"), "RightLowNeedle": ((-.28, .01, .50), "Needles")},
}}
