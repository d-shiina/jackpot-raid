"""ミミックの擬態: ただの古いスロット台のふりをしている姿。片目だけがときどき動く。正体を現すとゲーム側が mimic に替える。"""
import numpy as np

from .kit import ball, r, s, smooth, standard, t

CX = -.085


def weights(P):
    x, y, z = P.T
    lever = np.maximum(smooth(.31, .33, x) * smooth(.36, .42, z), ball(P, (.415, .115, .735), .08, .09))
    eye = ball(P, (-.29, -.24, .375), .045, .07)
    return [("Body", np.ones(len(P))), ("Top", smooth(.70, .73, z)), ("Eye", eye), ("Lever", lever), ("LeverTip", lever * smooth(.60, .68, z))]


def clips():
    still = {"Eye": s(1, 1, .55)}
    peek = {"Eye": s(1.12, 1.12, 1.18), "Top": r(-2), "Lever": r(3)}
    crack = {"Root": t(0, .06, 0), "Body": s(1.04, 1.04, .95, (-7, 0, 0)), "Top": r(-16), "Lever": r(-24), "LeverTip": r(-20), "Eye": s(1.3, 1.3, 1.3)}
    hop = {"Root": t(0, -.24, .16), "Body": r(8), "Top": r(-22), "Lever": r(-30), "LeverTip": r(-24)}
    slam = {"Root": t(0, -.46, 0), "Body": s(1.05, 1.0, .95, (15, 0, 0)), "Top": r(4), "Lever": r(44), "LeverTip": r(30)}
    back = {"Root": t(0, -.18, .04), "Top": r(-6), "Lever": r(-12)}
    shake = {"Root": t(0, .05, 0), "Body": s(1.06, 1.06, .92, (-4, 3, 0)), "Top": r(-10), "Lever": r(50), "LeverTip": r(24), "Eye": s(1.4, 1.4, 1.4)}
    high = {"Root": t(0, -.24, .32), "Body": r(6), "Top": r(-28), "Lever": r(-36), "LeverTip": r(-30)}
    crash = {"Root": t(0, -.50, 0), "Body": s(1.12, 1.05, .86, (18, 0, 0)), "Top": r(8), "Lever": r(58), "LeverTip": r(36)}
    guard = {"Body": s(1.04, 1.04, .93), "Top": r(3), "Eye": s(1, 1, .2), "Lever": r(20)}
    hurt = {"Body": r(-12, 0, 4), "Top": r(-14), "Lever": r(-28), "LeverTip": r(-30), "Eye": s(1.3, 1.3, .4)}
    droop = {"Body": s(1.03, 1.03, .95, (8, 5, 0)), "Top": r(-10, -4), "Lever": r(50, 10), "LeverTip": r(30), "Eye": s(1, 1, .4)}
    droop2 = {**droop, "Top": r(-6, -4)}
    burst = {"Root": t(0, .05, .08), "Body": r(-10), "Top": r(-34), "Lever": r(-40)}
    wreck = {"Body": s(1.06, 1.04, .90, (12, 8, 0)), "Top": r(-30, -8), "Lever": r(72, 16), "LeverTip": r(30), "Eye": s(1, 1, .15)}
    return standard([{}, still, {}, peek, peek], crack, hop, slam, back, shake, high, crash, back, guard, hurt, droop, droop2, burst, wreck, {**wreck, "Top": r(-24, -8)}, 120)


SPECS = {"mimic_box": {
    "tris": 50000, "shift": .085, "size": 1.0, "metal": .22, "rough": .42, "lift": .84, "glow": None, "weights": weights, "clips": clips,
    "bones": {"Root": ((CX, 0, 0), None), "Body": ((CX, 0, .05), "Root"), "Top": ((CX, .17, .71), "Body"), "Eye": ((-.29, -.22, .375), "Body"), "Lever": ((.36, .08, .42), "Body"), "LeverTip": ((.40, .11, .62), "Lever")},
}}
