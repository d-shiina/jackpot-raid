"""スクラップゴーレム: 右腕が大槌の巨体。胸の炉心（Core）はゲーム側が回す。"""
import numpy as np

from .kit import line, r, s, smooth, standard, t

CORE = (.045, -.19, .49)
CX = .045


def _core(m):
    h, d = m.around(CORE, (0, 1, 0))
    return (d < .112) & (m.y < -.12)


def weights(P):
    x, y, z = P.T
    re = line(z, [0, .045, .07, .09, .11, .45, .5, .55, .65, .7, .8], [-.27, -.27, -.25, -.225, -.2, -.2, -.175, -.13, -.11, -.11, -.11])
    le = line(z, [.1, .35, .45, .5, .6, .7], [.33, .29, .27, .25, .225, .225])
    soft = np.where(z < .15, .003, .02)
    right = 1 - smooth(re - soft, re + soft, x)
    left = smooth(le - .02, le + .02, x) * (z > .10) * (z < .69)
    leg = (1 - smooth(.33, .39, z)) * (1 - (np.abs(x - CX) < .05) * (y < 0) * (z > .2))
    head = (np.abs(x - CX) < .052) * smooth(.60, .62, z) * (1 - smooth(.725, .74, z)) * (y < -.05)
    return [("Hips", np.ones(len(P))), ("Torso", smooth(.36, .44, z)), ("Head", head),
            ("LeftLeg", leg * (x > CX)), ("RightLeg", leg * (x <= CX)), ("LeftShin", leg * (x > CX) * (1 - smooth(.17, .23, z))), ("RightShin", leg * (x <= CX) * (1 - smooth(.17, .23, z))),
            ("LeftArm", left), ("LeftForearm", left * (1 - smooth(.40, .47, z))), ("LeftHand", left * (1 - smooth(.25, .29, z))),
            ("RightArm", right), ("RightForearm", right * (1 - smooth(.47, .53, z))), ("Hammer", right * (1 - smooth(.28, .33, z)))]


def clips():
    breath = {"Hips": t(0, 0, -.008), "Torso": s(1.015, 1.02, 1.01, (2, 0, 0)), "Head": r(-3, 0, 4), "LeftArm": r(3, -3), "LeftForearm": r(-4), "RightArm": r(3, 2), "RightForearm": r(-4)}
    look = {"Torso": r(0, 0, -2), "Head": r(0, 0, -8), "LeftArm": r(-3), "LeftHand": r(-8), "RightArm": r(-2)}
    # 左の鋏腕で払う前に、右腕を引いて構える
    wind = {"Root": t(0, .06, 0), "Torso": r(-7, 0, -22), "Head": r(4, 0, 18), "RightArm": r(38, 12), "RightForearm": r(-50), "Hammer": t(0, 0, .05), "LeftArm": r(-28), "LeftForearm": r(-26), "LeftLeg": r(-12), "RightLeg": r(10), "LeftShin": r(8)}
    mid = {"Root": t(0, -.10, 0), "Torso": r(4, 0, 4), "RightArm": r(-30, 10), "RightForearm": r(-40), "Hammer": t(0, 0, .04), "LeftArm": r(10), "LeftLeg": r(-20), "RightLeg": r(16)}
    punch = {"Root": t(0, -.28, 0), "Torso": r(12, 0, 30), "Head": r(-8, 0, -24), "RightArm": r(-78, 0, 0), "RightForearm": r(-8), "Hammer": t(0, 0, -.06), "LeftArm": r(30, -10), "LeftForearm": r(-30), "LeftLeg": r(-24), "LeftShin": r(16), "RightLeg": r(22), "RightShin": r(8)}
    back = {"Root": t(0, -.10, 0), "Torso": r(4, 0, 8), "RightArm": r(-24), "RightForearm": r(-16), "LeftLeg": r(-8), "RightLeg": r(8)}
    # 強攻撃: 大槌を頭上へ。ピストンが縮んでから、地面へ打ち下ろす
    lift = {"Root": t(0, .07, 0), "Hips": t(0, 0, .01), "Torso": r(-15, 0, -14), "Head": r(12, 0, 10), "RightArm": r(-146, 12, 0), "RightForearm": r(-26), "Hammer": t(0, 0, .09), "LeftArm": r(-46, -20), "LeftForearm": r(-30), "LeftLeg": r(-14), "RightLeg": r(12), "LeftShin": r(8)}
    swing = {"Root": t(0, -.14, .02), "Torso": r(4, 0, 0), "RightArm": r(-124, 4), "RightForearm": r(-10), "Hammer": t(0, 0, -.02), "LeftArm": r(-10, -26), "LeftLeg": r(-26), "RightLeg": r(18)}
    slam = {"Root": t(0, -.30, 0), "Hips": t(0, 0, -.05), "Torso": r(34, 0, 14), "Head": r(-24, 0, -8), "RightArm": r(-66), "RightForearm": r(4), "Hammer": t(0, 0, -.09), "LeftArm": r(34, -26), "LeftForearm": r(-20), "LeftLeg": r(-38), "LeftShin": r(34), "RightLeg": r(30), "RightShin": r(14)}
    guard = {"Hips": t(0, 0, -.03), "Torso": r(12, 0, 20), "Head": r(8, 0, -14), "RightArm": r(-62, -30, 24), "RightForearm": r(-40, -16), "Hammer": t(0, 0, .05), "LeftArm": r(-60, 22), "LeftForearm": r(-50, 30), "LeftLeg": r(-14), "LeftShin": r(18), "RightLeg": r(-8), "RightShin": r(16)}
    hurt = {"Root": t(0, .07, 0), "Torso": r(-14, 0, 8), "Head": r(-16), "RightArm": r(-24, 14), "RightForearm": r(-20), "LeftArm": r(-30, -24), "LeftForearm": r(-24), "LeftLeg": r(-16), "RightLeg": r(4)}
    droop = {"Hips": t(0, 0, -.06), "Torso": r(26, 5, 0), "Head": r(24, 10, 0), "RightArm": r(-16, 6), "RightForearm": r(-8), "LeftArm": r(-22, -6), "LeftForearm": r(-6), "LeftHand": r(14), "LeftLeg": r(-26, -6), "LeftShin": r(38), "RightLeg": r(-20, 6), "RightShin": r(36)}
    droop2 = {**droop, "Torso": r(22, 5, 0), "Head": r(20, 10, 0)}
    fall = {"Root": t(0, .04, 0), "Torso": r(-20, -8, 0), "Head": r(-20), "RightArm": r(-50, 40), "LeftArm": r(-50, -50), "LeftForearm": r(-30)}
    lie = {"Hips": t(0, -.05, -.20, (16, 0, 0)), "Torso": r(44, 0, 6), "Head": r(26, 16, 0), "RightArm": r(-64, 26), "RightForearm": r(14), "LeftArm": r(-70, -34), "LeftForearm": r(10), "LeftHand": r(20),
           "LeftLeg": r(-70, -16), "LeftShin": r(108), "RightLeg": r(-66, 16), "RightShin": r(104)}
    return standard([breath, look], wind, mid, punch, back, lift, swing, slam, back, guard, hurt, droop, droop2, fall, lie, {**lie, "Torso": r(38, 0, 6)}, 72)


SPECS = {"scrap_golem": {
    "tris": 34000, "shift": -.02, "size": 1 / .9, "metal": .42, "rough": .48, "lift": .70, "glow": ("warm", (.38, .75, -.10)),
    "weights": weights, "clips": clips, "rigid": [("Core", _core)],
    "bones": {"Root": ((.02, 0, 0), None), "Hips": ((CX, 0, .36), "Root"), "Torso": ((CX, 0, .40), "Hips"), "Head": ((CX, -.08, .62), "Torso"), "Core": (CORE, "Torso"),
              "LeftArm": ((.27, 0, .62), "Torso"), "LeftForearm": ((.35, 0, .44), "LeftArm"), "LeftHand": ((.38, -.02, .27), "LeftForearm"),
              "RightArm": ((-.2, 0, .63), "Torso"), "RightForearm": ((-.32, 0, .50), "RightArm"), "Hammer": ((-.35, 0, .31), "RightForearm"),
              "LeftLeg": ((.16, 0, .35), "Hips"), "LeftShin": ((.18, 0, .20), "LeftLeg"), "RightLeg": ((-.07, 0, .35), "Hips"), "RightShin": ((-.09, 0, .20), "RightLeg")},
}}
