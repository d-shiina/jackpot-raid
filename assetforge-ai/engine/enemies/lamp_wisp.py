"""ランプウィスプ。笠（Cap）・受け皿（Body）・中の火（Flame）が別々に動く。

倒れると中の火が消えて、空のランプだけが床に転がる。まわりのともしび（Orb1〜3）はゲーム側が回し、回復のたびに 1 つ消す。
"""
from math import pi, sin

import numpy as np

from .kit import both, r, s, smooth, t, timetable

GROUP = "wisp"
SIZE, UP = .150, .75        # 作ったときの単位 → 全高 1、床からの浮き
BONES = {
    "Root": ((0, 0, 0), None), "Body": ((0, 0, 1.60), "Root"), "Cap": ((0, 0, 3.05), "Body"), "Flame": ((0, 0, 1.45), "Body"),
    "LeftEye": ((.40, -1.0, 2.20), "Flame"), "RightEye": ((-.40, -1.0, 2.20), "Flame"),
    "Plume": ((0, 0, 4.15), "Cap"), "PlumeTip": ((.12, .04, 5.05), "Plume"),
    "Tail": ((0, 0, 1.05), "Body"), "TailTip": ((.15, .13, .10), "Tail"),
    "LeftHand": ((1.50, -.55, 1.55), "Body"), "RightHand": ((-1.50, -.55, 1.55), "Body"),
    "Orb1": ((0, 0, 3.75), "Root"), "Orb2": ((0, 0, 3.35), "Root"), "Orb3": ((0, 0, .85), "Root"),
}
# 部品の写し: 元の部品 → [(骨, 置く位置)]
COPIES = {"wisp_orb": [("Orb1", (2.25, .5, 3.75)), ("Orb2", (-2.2, -.6, 3.35)), ("Orb3", (-1.6, 1.5, .85))]}


def weights(node, P):
    """頂点の座標 → [(骨, 重み)]。合計はあとで 1 にそろえる。"""
    x, y, z = P.T
    one = np.ones(len(P))
    if node == "wisp_lamp":
        c = smooth(1.70, 2.72, z)
        return [("Cap", c), ("Body", 1 - c)]
    if node == "wisp_flame":
        top = (z > 4.0) * one
        low = (z < 1.175) * one
        tip = smooth(4.6, 5.7, z)
        end = np.maximum(smooth(.55, -.05, z), smooth(-.05, -.35, x)) * low
        return [("PlumeTip", top * tip), ("Plume", top * (1 - tip)), ("TailTip", end), ("Tail", low - end), ("Flame", 1 - np.maximum(top, low))]
    if node == "wisp_face":
        eye = (np.abs(x) > .19) * (np.abs(x) < .588) * (z > 1.915) * one
        return [("LeftEye", eye * (x > 0)), ("RightEye", eye * (x < 0)), ("Flame", 1 - eye)]
    return [("LeftHand" if node == "wisp_hand_l" else "RightHand", one)]


def _eyes(open_=1.0, slant=0.0, wide=1.0):
    """open_: 開き具合。slant: 目じりが上がる角度（怒り）。"""
    return both("Eye", s(wide, 1, open_, (0, slant, 0)))


def _idle(f):
    w = 2 * pi * f / 80
    blink = 1 - .92 * max(0, 1 - abs(f - 52) / 3)
    return {"Root": t(0, 0, .018 * sin(w)), "Body": r(1.5 * sin(w + .6), 3 * sin(w + 1.1), 4 * sin(w)), "Cap": t(0, 0, .005 * sin(w - .9), (1.5 * sin(w - .5), -2.5 * sin(w + .6), 0)),
            "Flame": s(1 + .012 * sin(2 * w), None, 1 - .015 * sin(2 * w)), "Plume": r(0, -5 * sin(w + .4), 0), "PlumeTip": r(0, -9 * sin(w - .2), 0),
            "Tail": r(5 * sin(w + 2), 7 * sin(w - .6), 0), "TailTip": r(0, 13 * sin(w - 1.3), 0),
            "LeftHand": t(0, 0, .016 * sin(w - 1), (0, 8 * sin(w - 1.4), 0)), "RightHand": t(0, 0, .016 * sin(w - 1.8), (0, 8 * sin(w - 2.2), 0)), **_eyes(blink)}


def clips():
    idle = [(f, _idle(f)) for f in sorted({*range(0, 81, 5), 49, 52})]
    angry = _eyes(.80, 14)
    # 攻撃: 身を引いて手の火をためてから、飛びこんで両手を突き出す
    wind = {"Root": t(0, .09, .03), "Body": r(-16), "Cap": t(0, 0, -.008, (9, 0, 0)), "Plume": s(.86, None, .80, (10, 0, 0)), "PlumeTip": r(12), "Tail": r(-22), "TailTip": r(-16),
            **both("Hand", t(.02, .10, .05, (0, 14, 0), 1.25)), **angry}
    mid = {"Root": t(0, -.12, .05), "Body": r(8), "Cap": r(-4), "Plume": r(-26), "PlumeTip": r(-24), "Tail": r(26), "TailTip": r(16), **both("Hand", t(.02, -.06, .08, (30, 0, 0), 1.3)), **angry}
    cast = {"Root": t(0, -.30, .02), "Body": r(20), "Cap": t(0, .01, .018, (-10, 0, 0)), "Flame": s(1.07), "Plume": s(1.12, None, 1.18, (-38, 0, 0)), "PlumeTip": r(-30), "Tail": r(38), "TailTip": r(24),
            **both("Hand", t(.035, -.15, .095, (72, 0, 0), 1.5)), **angry}
    back = {"Root": t(0, -.10, .03), "Body": r(4), "Cap": r(3), "Tail": r(12), "Plume": r(8), **both("Hand", t(0, -.04, .02, (14, 0, 0), 1.1)), **_eyes(.9, 6)}
    # 強攻撃: 笠の中へ縮こまって火をため、笠を跳ね上げて大きく噴き出す
    charge = {"Root": t(0, .05, -.05), "Body": s(.94, None, .88, (-6, 0, 0)), "Cap": t(0, 0, -.072, (6, 0, 0)), "Flame": s(.95, None, .84), "Plume": s(.55, None, .38), "PlumeTip": s(.7), "Tail": r(-24), "TailTip": r(-30),
              **both("Hand", t(-.05, -.02, .02, (0, -10, 0), .85)), **_eyes(.45, 16)}
    burst = {"Root": t(0, -.10, .12), "Body": s(1.04, None, 1.06, (-10, 0, 0)), "Cap": t(0, .02, .085, (-18, 0, 0)), "Flame": s(1.12, None, 1.18), "Plume": s(1.40, None, 1.50, (-8, 0, 0)), "PlumeTip": s(1.1), "Tail": r(16), "TailTip": r(14),
             **both("Hand", t(.07, .02, .12, (0, 26, 0), 1.6)), **_eyes(1.12, 12, 1.05)}
    slam = {"Root": t(0, -.34, .03), "Body": s(1.05, None, 1.02, (26, 0, 0)), "Cap": t(0, .02, .060, (-20, 0, 0)), "Flame": s(1.14, None, 1.14), "Plume": s(1.45, None, 1.55, (-46, 0, 0)), "PlumeTip": r(-26), "Tail": r(44), "TailTip": r(26),
            **both("Hand", t(.06, -.16, .12, (74, 0, 0), 1.75)), **_eyes(.85, 16)}
    spent = {"Root": t(0, -.10, -.01), "Body": r(10), "Cap": t(0, 0, -.012, (10, 0, 0)), "Plume": s(.7, None, .62, (6, 0, 0)), "Tail": r(10), **both("Hand", t(0, 0, -.03, (10, 0, 0), .9)), **_eyes(.5)}
    # 防御: 笠を目深にかぶり、手の火を前で合わせる
    guard = {"Root": t(0, .05, -.03), "Body": s(.97, None, .94, (8, 0, 0)), "Cap": t(0, -.008, -.078, (12, 0, 0)), "Flame": s(.96, None, .90), "Plume": s(.8, None, .6), "Tail": r(-26), "TailTip": r(-26),
             **both("Hand", t(-.135, -.085, .035, (0, -12, 0), 1.45)), **_eyes(.55, 10)}
    hurt = {"Root": t(0, .16, .03), "Body": r(-24, 8, 6), "Cap": t(.01, .01, .050, (-14, 12, 0)), "Flame": s(1.05, None, .90), "Plume": s(.9, None, .75, (40, 10, 0)), "PlumeTip": r(30), "Tail": r(-34), "TailTip": r(-26),
            **both("Hand", t(.05, -.10, .06, (-30, 24, 0), .9)), **_eyes(.14, -8, 1.15)}
    # 崩れ: 火が弱り、笠がずり落ちて、手も下がる
    droop = {"Root": t(0, 0, -.085), "Body": r(12, 7, 0), "Cap": t(.012, -.010, -.050, (8, 10, 0)), "Flame": s(.95, None, .86), "Plume": s(.50, None, .34, (0, -14, 0)), "PlumeTip": s(.7), "Tail": s(.8, None, .8, (-14, 10, 0)), "TailTip": r(0, 20, 0),
             **both("Hand", t(-.02, -.01, -.075, (0, 26, 0), .72)), **_eyes(.34, -12)}
    droop2 = {**droop, "Root": t(0, 0, -.070), "Body": r(9, 4, 0), "Plume": s(.58, None, .44, (0, 10, 0)), "TailTip": r(0, 4, 0), **both("Hand", t(-.02, -.01, -.062, (0, 20, 0), .76))}
    # 撃破: ひと吹き燃え上がって火が消え、空のランプが床へ落ちて転がる
    gone = s(.001)
    fall = {"Root": t(0, .10, .10), "Body": r(-20, 6, 0), "Cap": t(0, 0, .055, (-10, 8, 0)), "Flame": s(.8, None, .9), "Plume": s(1.1, None, 1.5, (14, 0, 0)), "Tail": s(.7), "TailTip": s(.7), **both("Hand", t(.05, 0, .10, (0, 30, 0), .6)), **_eyes(.12, -10, 1.15)}
    lie = {"Root": t(0, .08, 0), "Body": t(.03, 0, -.200, (-14, 62, 10)), "Cap": t(.006, 0, -.010, (0, 5, 0)), "Flame": gone, "Plume": gone, "Tail": gone, **both("Hand", t(0, 0, -.05, (0, 0, 0), .001))}
    lie2 = {**lie, "Body": t(.03, 0, -.185, (-14, 54, 10))}
    return timetable(idle, wind, mid, cast, back, charge, burst, slam, spent, guard, hurt, droop, droop2, fall, lie, lie2)
