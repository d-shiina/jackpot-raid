"""フェイトウォーデン: 鍵の剣と二重の輪の盾を持つ番人。盾の輪（ShieldOuter / ShieldInner）はゲーム側が回す。"""
import numpy as np

from .kit import line, r, s, smooth, standard, t

SHIELD, FACE = (.30, 0, .55), (.78, -.62, 0)


def _knee(x, y, z):   # 盾の裏にある左ひざは、盾に含めない
    return (x < .205) & (y > -.10) & (z < .45)


def _front(h, z):   # 肩当ては、盾のすぐ後ろに重なっている。盾と一緒に切り取ると、肩に穴があく
    return h > np.where(z > .66, -.040, -.065)


def _outer(m):
    h, d = m.around(SHIELD, FACE)
    return _front(h, m.z) & ~_knee(m.x, m.y, m.z) & (np.abs(h) < .09) & (d < .33) & (d > .165) & (m.x > .14) & ((d < .272) | (np.abs(h) < .065) & (m.z < .74) | (m.x > .265)) & (m.y < .19)


def _inner(m):
    h, d = m.around(SHIELD, FACE)
    return (h > -.02) & (h < .09) & (d <= .165)


def weights(P):
    x, y, z = P.T
    n = np.array(FACE) / np.linalg.norm(FACE)
    d = P - np.array(SHIELD)
    h = d @ n
    disc = (np.abs(h) < .10) * (np.linalg.norm(d - h[:, None] * n, axis=1) < .28) * (x > .14) * ~_knee(x, y, z) * _front(h, z)
    re = line(z, [.42, .6, .7, .8, .9], [-.17, -.16, -.13, -.10, -.10])
    right = (1 - smooth(re - .02, re + .02, x)) * (y < .095) * (z > .40) * (1 - smooth(.86, .90, z))
    key = (x < np.where(z > .36, -.18, -.2)) * (z < .53) * (y < line(z, [.10, .42, .46], [-.14, -.01, .05]))
    right = np.maximum(right, key)
    left = smooth(.09, .14, x) * (z > .72) * (y < .19)
    cape = smooth(.06, .11, y) * (1 - smooth(.74, .82, z)) * (1 - disc) * (1 - right)
    leg = (1 - smooth(.38, .45, z)) * (y < .10) * (np.abs(x - .02) < .24) * (1 - (np.abs(x - .02) < .06) * (z > .25)) * (1 - disc) * (1 - key)
    lx = x > .02
    return [("Hips", np.ones(len(P))), ("Torso", smooth(.52, .62, z)), ("Head", smooth(.84, .87, z) * (np.abs(x - .02) < .075) * (y < .06)),
            ("LeftLeg", leg * lx), ("RightLeg", leg * ~lx), ("LeftShin", leg * lx * (1 - smooth(.26, .32, z))), ("RightShin", leg * ~lx * (1 - smooth(.26, .32, z))),
            ("Cape", cape), ("CapeTip", cape * (1 - smooth(.28, .50, z))), ("LeftArm", left), ("Shield", disc),
            ("RightArm", right), ("RightForearm", right * (1 - smooth(.66, .72, z))), ("Sword", right * (1 - smooth(.49, .53, z)) * (x < -.19))]


def clips():
    breath = {"Hips": t(0, 0, -.006), "Torso": s(1.01, 1.02, 1.01, (2, 0, 0)), "Head": r(-2, 0, 4), "Cape": r(-3, 0, 1), "CapeTip": r(-6, 0, 2), "RightArm": r(3, 2), "Sword": r(-3), "LeftArm": r(2, -2), "Shield": r(-2)}
    sway = {"Torso": r(-1), "Head": r(1, 0, -5), "Cape": r(3, 0, -1), "CapeTip": r(6, 0, -2), "Sword": r(3)}
    stance = {"LeftLeg": r(-16), "LeftShin": r(12), "RightLeg": r(12), "RightShin": r(6)}
    # 右腕と鍵の剣をかぶせて斬る
    wind = {"Root": t(0, .06, 0), "Torso": r(-6, 0, -26), "Head": r(2, 0, 20), "RightArm": r(-96, 40, 0), "RightForearm": r(-58), "Sword": r(-20), "LeftArm": r(-10, 0, 10), "Shield": t(-.03, -.04, .02), "Cape": r(4), "CapeTip": r(8), **stance}
    mid = {"Root": t(0, -.14, 0), "Torso": r(6, 0, 2), "Head": r(-2), "RightArm": r(-92, 14), "RightForearm": r(-16), "Sword": r(-24), "Cape": r(-14), "CapeTip": r(-14), "LeftLeg": r(-26), "LeftShin": r(16), "RightLeg": r(20)}
    cut = {"Root": t(0, -.30, 0), "Hips": t(0, 0, -.03), "Torso": r(16, 0, 34), "Head": r(-10, 0, -26), "RightArm": r(-52, -22, 0), "RightForearm": r(-6), "Sword": r(-14), "LeftArm": r(10, 0, 0), "Cape": r(-24, 0, -8), "CapeTip": r(-26, 0, -10),
           "LeftLeg": r(-34), "LeftShin": r(28), "RightLeg": r(28), "RightShin": r(8)}
    back = {"Root": t(0, -.12, 0), "Torso": r(3, 0, 8), "RightArm": r(-20), "RightForearm": r(-20), "Cape": r(8), "CapeTip": r(14), **stance}
    # 強攻撃: 剣を真上へ掲げ、錠を開けるように突き下ろす
    lift = {"Root": t(0, .07, 0), "Torso": r(-12, 0, -10), "Head": r(8, 0, 6), "RightArm": r(-150, 10, 0), "RightForearm": r(-20), "Sword": s(1.12, 1.12, 1.12, (-44, 0, 0)), "LeftArm": r(-20, -16), "Shield": t(.03, -.02, .06), "Cape": r(10), "CapeTip": r(16), **stance}
    leap = {"Root": t(0, -.18, .14), "Torso": r(-4, 0, -4), "Head": r(4), "RightArm": r(-160, 6), "RightForearm": r(-12), "Sword": s(1.16, 1.16, 1.16, (-40, 0, 0)), "LeftArm": r(-20, -24), "Cape": r(26), "CapeTip": r(24), "LeftLeg": r(-44), "LeftShin": r(56), "RightLeg": r(6), "RightShin": r(50)}
    slam = {"Root": t(0, -.36, 0), "Hips": t(0, 0, -.08), "Torso": r(30, 0, 18), "Head": r(-22, 0, -12), "RightArm": r(-74, -6, 0), "RightForearm": r(-4), "Sword": s(1.16, 1.16, 1.16, (0, 0, 0)), "LeftArm": r(20, -20), "Cape": r(-34), "CapeTip": r(-30), "LeftLeg": r(-52), "LeftShin": r(52), "RightLeg": r(30), "RightShin": r(30)}
    # 防御: 盾を正面へ出し、身を沈める
    guard = {"Hips": t(0, .03, -.05), "Torso": r(8, 0, -14), "Head": r(4, 0, 12), "LeftArm": r(-16, 10, -10), "Shield": t(-.20, -.20, .04, (0, 0, -40), (1.08, 1.08, 1.08)), "RightArm": r(16, 20), "RightForearm": r(-40), "Cape": r(4),
             "LeftLeg": r(-26), "LeftShin": r(34), "RightLeg": r(-4), "RightShin": r(24)}
    hurt = {"Root": t(0, .08, 0), "Torso": r(-14, 0, 12), "Head": r(-14), "RightArm": r(-20, 30), "RightForearm": r(-24), "LeftArm": r(-10, -20), "Shield": t(.05, .02, .02, (0, -14, 0)), "Cape": r(-14), "CapeTip": r(-20), "LeftLeg": r(-14), "RightLeg": r(8), "RightShin": r(10)}
    # 片膝をつき、剣にすがる
    droop = {"Hips": t(0, 0, -.17), "Torso": r(22, 4, 0), "Head": r(22, 8, 0), "RightArm": r(-44, 10), "RightForearm": r(-26), "Sword": r(56), "LeftArm": r(6, 6), "Shield": t(.02, -.02, -.05, (10, 26, 0)), "Cape": r(6), "CapeTip": r(26),
             "LeftLeg": r(-78), "LeftShin": r(80), "RightLeg": r(6), "RightShin": r(76)}
    droop2 = {**droop, "Torso": r(18, 4, 0), "Head": r(18, 8, 0)}
    fall = {"Hips": t(0, .03, -.12), "Torso": r(-16, -6, 0), "Head": r(-20), "RightArm": r(-40, 50), "RightForearm": r(-20), "LeftArm": r(-20, -30), "Shield": t(.08, 0, .02, (0, -30, 0)), "Cape": r(-8), "LeftLeg": r(-50), "LeftShin": r(70), "RightLeg": r(-20), "RightShin": r(64)}
    lie = {"Hips": t(0, -.10, -.30, (60, 0, 0)), "Torso": r(20, 0, 10), "Head": r(6, 0, 34), "RightArm": r(-96, 22), "RightForearm": r(-12), "Sword": r(-26), "LeftArm": r(-30, -26), "Shield": t(.10, -.10, -.02, (-30, 40, 0)), "Cape": r(-6), "CapeTip": r(4),
           "LeftLeg": r(-60, -10), "LeftShin": r(80), "RightLeg": r(-46, 8), "RightShin": r(74)}
    return standard([breath, sway], wind, mid, cut, back, lift, leap, slam, back, guard, hurt, droop, droop2, fall, lie, {**lie, "Torso": r(16, 0, 10)}, 76)


SPECS = {"fate_warden": {
    "tris": 90000, "shift": -.02, "size": 1.0, "metal": .28, "rough": .45, "lift": .60, "glow": None,
    "weights": weights, "clips": clips, "rigid": [("ShieldOuter", _outer), ("ShieldInner", _inner)],
    "bones": {"Root": ((.02, 0, 0), None), "Hips": ((.02, .02, .46), "Root"), "Torso": ((.02, .02, .54), "Hips"), "Head": ((.02, -.01, .85), "Torso"),
              "LeftArm": ((.14, .04, .80), "Torso"), "Shield": ((.20, .03, .58), "LeftArm"), "ShieldOuter": (SHIELD, "Shield"), "ShieldInner": (SHIELD, "Shield"),
              "RightArm": ((-.13, .02, .80), "Torso"), "RightForearm": ((-.19, .03, .68), "RightArm"), "Sword": ((-.23, -.05, .49), "RightForearm"),
              "Cape": ((.02, .10, .80), "Torso"), "CapeTip": ((.02, .18, .44), "Cape"),
              "LeftLeg": ((.12, .01, .43), "Hips"), "LeftShin": ((.14, .01, .30), "LeftLeg"), "RightLeg": ((-.07, .01, .43), "Hips"), "RightShin": ((-.09, .01, .30), "RightLeg")},
}}
