"""ランプウィスプ: 小さなランプを抱えた炎の精。3 つの灯火（Orb1〜3）はゲーム側が周りを漂わせ、回復のたびに 1 つ消す。"""
import numpy as np

from .kit import r, s, smooth, standard, t

CX = -.03


def weights(P):
    x, y, z = P.T
    hair = smooth(.72, .90, z)
    front = (1 - smooth(-.07, -.04, y)) * (z > .225) * (z < .44)
    return [("Body", np.ones(len(P))), ("Head", smooth(.435, .475, z)), ("Hair", hair), ("HairTip", smooth(.86, .97, z)),
            ("Tail", 1 - smooth(.20, .32, z)), ("TailTip", 1 - smooth(.08, .18, z)),
            ("LeftWing", smooth(.05, .09, x) * smooth(.02, .045, y) * (z > .30) * (z < .52)), ("RightWing", (1 - smooth(-.15, -.11, x)) * smooth(.02, .045, y) * (z > .30) * (z < .545)),
            ("Lamp", front)]


def clips():
    def wings(a):
        return {"LeftWing": r(0, a, a * .4), "RightWing": r(0, -a, -a * .4)}
    f1 = {"Root": t(0, 0, .03), "Body": r(2, 2, 3), "Head": r(3, 3, 4), "Hair": r(-4, -5, 0), "HairTip": r(-4, -9, 0), "Tail": r(6, 5, 0), "TailTip": r(8, 10, 0), **wings(-22)}
    f2 = {"Root": t(0, 0, .045), "Head": r(0, -2, 0), "Hair": r(3, 4, 0), "HairTip": r(4, 8, 0), "Tail": r(-3, -5, 0), "TailTip": r(-6, -12, 0), **wings(20)}
    f3 = {"Root": t(0, 0, .02), "Body": r(-2, -2, -3), "Head": r(2, -4, -4), "Hair": r(-3, 5, 0), "HairTip": r(-4, 9, 0), "Tail": r(5, -4, 0), "TailTip": r(8, -8, 0), **wings(-22)}
    # ランプをのぞきこんでから、火の粉をふりまく
    wind = {"Root": t(0, .10, .02), "Body": r(-10), "Head": r(14), "Lamp": t(0, .02, -.02), "Hair": r(8), "HairTip": r(10), "Tail": r(-14), "TailTip": r(-18), **wings(26)}
    mid = {"Root": t(0, -.12, .05), "Body": r(6), "Head": r(-4), "Lamp": t(0, -.04, .04), "Hair": r(-14), "HairTip": r(-14), "Tail": r(16), "TailTip": r(18), **wings(-20)}
    cast = {"Root": t(0, -.28, .02), "Body": r(16), "Head": r(-12), "Lamp": t(0, -.10, .05, (-14, 0, 0), (1.18, 1.18, 1.18)), "Hair": r(-22), "HairTip": r(-26), "Tail": r(26), "TailTip": r(26), **wings(-40)}
    back = {"Root": t(0, -.10, .03), "Head": r(4), "Tail": r(8), **wings(18)}
    # 強攻撃: 髪の炎を大きくふくらませ、くるりと身を縮めてからはじける
    swell = {"Root": t(0, .06, .08), "Body": r(-8), "Head": r(-10), "Hair": s(1.18, 1.18, 1.25, (4, 0, 0)), "Lamp": t(0, -.02, .05, (0, 0, 0), (1.12, 1.12, 1.12)), "Tail": r(-10), "TailTip": r(-14), **wings(38)}
    curl = {"Root": t(0, .02, .04), "Body": s(.92, .92, .92, (14, 0, 0)), "Head": r(18), "Hair": s(.9, .9, .85), "Lamp": t(0, .03, 0), "Tail": r(-40), "TailTip": r(-50), **wings(-30)}
    burst = {"Root": t(0, -.30, .08), "Body": s(1.08, 1.08, 1.08, (12, 0, 0)), "Head": r(-20), "Hair": s(1.3, 1.3, 1.35, (-14, 0, 0)), "HairTip": r(-20), "Lamp": t(0, -.14, .10, (-20, 0, 0), (1.35, 1.35, 1.35)), "Tail": r(34), "TailTip": r(30), **wings(-56)}
    guard = {"Root": t(0, .04, -.02), "Body": s(.94, .94, .94, (16, 0, 0)), "Head": r(20), "Hair": r(20), "HairTip": r(20), "Lamp": t(0, .03, .03), "Tail": r(-36), "TailTip": r(-44), "LeftWing": r(0, 10, -70), "RightWing": r(0, -10, 70)}
    hurt = {"Root": t(0, .14, .02), "Body": r(-18, 6, 8), "Head": r(-14, 8, 8), "Hair": r(24, 0, 0), "HairTip": r(28), "Lamp": t(0, 0, -.02, (14, 0, 0)), "Tail": r(-30), "TailTip": r(-30), **wings(30)}
    droop = {"Root": t(0, 0, -.07), "Body": s(.95, .95, .93, (12, 5, 0)), "Head": r(24, 10, 0), "Hair": s(.85, .85, .72, (10, 18, 0)), "HairTip": r(14, 26, 0), "Lamp": t(0, .01, -.04, (20, 0, 0)), "Tail": r(-6, -6, 0), "TailTip": r(-10, -12, 0), "LeftWing": r(0, 46, 0), "RightWing": r(0, -46, 0)}
    droop2 = {**droop, "Root": t(0, 0, -.045), "Head": r(19, 10, 0), "LeftWing": r(0, 36, 0), "RightWing": r(0, -36, 0)}
    fall = {"Root": t(0, .10, .08), "Body": r(-22, 0, 20), "Head": r(-20), "Hair": s(.9, .9, .8, (20, 0, 0)), "Tail": r(-20), "TailTip": r(-30), **wings(40)}
    lie = {"Root": t(0, .08, .10, (-74, 0, 0)), "Body": s(.9, .9, .9), "Head": r(10, 0, 20), "Hair": s(.6, .6, .35, (-10, 0, 0)), "HairTip": s(.6, .6, .5), "Tail": r(-10, 0, 10), "TailTip": r(-10), "LeftWing": r(0, 50, 0), "RightWing": r(0, -50, 0)}
    return standard([f1, f2, f3], wind, mid, cast, back, swell, curl, burst, back, guard, hurt, droop, droop2, fall, lie, {**lie, "Head": r(6, 0, 16)}, 80)


SPECS = {"lamp_wisp": {
    "tris": 20000, "shift": .03, "up": .16, "size": 1.0, "metal": .1, "rough": .55, "lift": .92, "glow": ("screen", (-1, 2, 1)),
    "weights": weights, "clips": clips, "rigid": [("Orb1", lambda m: m.near(.24, .13, .50)), ("Orb2", lambda m: m.near(-.19, .125, .24)), ("Orb3", lambda m: m.near(-.24, .13, .74))],
    "bones": {"Root": ((CX, 0, 0), None), "Body": ((CX, .02, .34), "Root"), "Head": ((-.04, .02, .455), "Body"), "Hair": ((-.02, .05, .74), "Head"), "HairTip": ((.02, .07, .88), "Hair"),
              "Tail": ((-.01, .02, .28), "Body"), "TailTip": ((.04, .04, .14), "Tail"), "LeftWing": ((.05, .03, .37), "Body"), "RightWing": ((-.11, .03, .37), "Body"), "Lamp": ((-.05, -.06, .33), "Body"),
              "Orb1": ((CX, .03, .50), "Root"), "Orb2": ((CX, .03, .24), "Root"), "Orb3": ((CX, .03, .74), "Root")},
}}
