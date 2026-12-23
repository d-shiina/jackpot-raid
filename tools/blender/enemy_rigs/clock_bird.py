"""クロックバード: 胸が時計の怪鳥。宙に浮く。時計の針（Hands）と振り子（Pendulum）はゲーム側が動かす。"""
import numpy as np

from .kit import both, cut_away, line, pair, r, smooth, standard, t

DIAL = (0, -.33, .60)


def fix(o):   # 余分に生えた、まん中の脚を消す
    cut_away(o, lambda m: (abs(m.x) < .10) & (m.y > -.36) & (m.y < -.06) & (m.z < line(abs(m.x), [0, .10], [.36, .30])))


def _hands(m):
    h, d = m.around(DIAL, (0, 1, 0))
    return (m.y < -.328) & (d < .11)


def weights(P):
    x, y, z = P.T
    ax = abs(x)
    wing = smooth(.12, .16, ax) * smooth(.41, .46, z)
    talon = smooth(.07, .09, ax) * (1 - smooth(.40, .44, z)) * (y < .03) * (y > -.40)
    tail = smooth(.03, .08, y) * (1 - smooth(.52, .60, z)) * (1 - talon)
    rows = [("Body", np.ones(len(P))), ("Head", smooth(.71, .77, z) * (ax < .12)), ("Tail", tail), ("TailTip", tail * smooth(.16, .28, y))]
    for side, m in (("Left", x > 0), ("Right", x <= 0)):
        rows += [(side + "Leg", talon * m), (side + "Foot", talon * m * (1 - smooth(.20, .26, z))), (side + "Wing", wing * m), (side + "Tip", wing * m * smooth(.25, .35, ax))]
    return rows + [("Pendulum", (ax < .05) * (y > -.005) * (y < .065) * (1 - smooth(.39, .42, z)))]


def clips():
    up = {"Root": t(0, 0, -.03), **both("Wing", r(-6, -24, 0)), **both("Tip", r(-4, -16, 0)), "Head": r(3), "Tail": r(6), "TailTip": r(8), **both("Leg", r(10)), **both("Foot", r(8))}
    dn = {"Root": t(0, 0, .04), **both("Wing", r(6, 30, 0)), **both("Tip", r(4, 22, 0)), "Head": r(-3), "Tail": r(-5), "TailTip": r(-8), **both("Leg", r(-4))}
    wind = {"Root": t(0, .16, .12), "Body": r(-20), "Head": r(16), **both("Wing", r(-10, -46, 0)), **both("Tip", r(-10, -26, 0)), "Tail": r(-14), "TailTip": r(-16), **both("Leg", r(-26)), **both("Foot", r(-14))}
    dive = {"Root": t(0, -.24, .04), "Body": r(34), "Head": r(-24), **both("Wing", r(0, 10, 34)), **both("Tip", r(0, 16, 26)), "Tail": r(-20), "TailTip": r(-14), **both("Leg", r(-56)), **both("Foot", r(-30))}
    peck = {"Root": t(0, -.52, -.08), "Body": r(24), "Head": r(20), **both("Wing", r(0, -30, -10)), **both("Tip", r(0, -34, 0)), "Tail": r(26), "TailTip": r(22), **both("Leg", r(-70)), **both("Foot", r(10))}
    back = {"Root": t(0, -.20, .08), "Body": r(-8), **both("Wing", r(0, 24, 0)), **both("Tip", r(0, 24, 0)), "Tail": r(8)}
    # 強攻撃: 翼を時計の針のように上と横へ広げて時を止め、急降下する
    strike = {"Root": t(0, .06, .16), "Body": r(-12), "Head": r(8), "LeftWing": r(0, -62, 0), "LeftTip": r(0, -20, 0), "RightWing": r(0, -22, 0), "RightTip": r(0, -10, 0), "Tail": r(-4), **both("Leg", r(-10, -10))}
    stoop = {"Root": t(0, -.26, .16), "Body": r(58), "Head": r(-34), **both("Wing", r(0, 30, 44)), **both("Tip", r(0, 24, 30)), "Tail": r(-20), **both("Leg", r(30)), **both("Foot", r(20))}
    crash = {"Root": t(0, -.62, -.14), "Body": r(36), "Head": r(10), **both("Wing", r(10, -50, -20)), **both("Tip", r(0, -40, 0)), "Tail": r(34), "TailTip": r(30), **both("Leg", r(-60)), **both("Foot", r(-6))}
    # 防御: 翼を前で合わせて時計を隠す
    guard = {"Root": t(0, .02, -.04), "Body": r(6), "Head": r(20), **both("Wing", r(0, 14, -74)), **both("Tip", r(0, 6, -46)), "Tail": r(20), "TailTip": r(20), **both("Leg", r(-20))}
    hurt = {"Root": t(0, .12, .03), "Body": r(-26, 0, 8), "Head": r(-22), **both("Wing", r(0, -26, -30)), **both("Tip", r(0, -30, -20)), "Tail": r(30), "TailTip": r(26), **both("Leg", r(-40))}
    droop = {"Root": t(0, 0, -.15), "Body": r(12, 7, 0), "Head": r(30, 12, 0), "LeftWing": r(10, 40, 10), "RightWing": r(10, -26, -10), "LeftTip": r(0, 40), "RightTip": r(0, -34), "Tail": r(-10), "TailTip": r(-20), **both("Leg", r(-6, -10)), **both("Foot", r(14))}
    droop2 = {**droop, "Root": t(0, 0, -.12), "LeftWing": r(4, 18, 10), "RightWing": r(4, -10, -10), "Head": r(26, 12, 0)}
    fall = {"Root": t(0, .08, .10), "Body": r(-30, 14, 20), "Head": r(-30), "LeftWing": r(0, -60, -20), "RightWing": r(0, 20, 20), **both("Leg", r(-50))}
    lie = {"Root": t(0, .06, .15, (80, 0, 0)), "Head": r(-50, 0, 20), "LeftWing": r(-6, 26, 10), "RightWing": r(-6, -34, -10), "LeftTip": r(0, 16), "RightTip": r(0, -24), "Tail": r(-14), "TailTip": r(-10), **both("Leg", r(40, -10)), **both("Foot", r(30))}
    return standard([up, dn], wind, dive, peck, back, strike, stoop, crash, back, guard, hurt, droop, droop2, fall, lie, {**lie, "Root": t(0, .06, .18, (74, 0, 0))}, 48)


SPECS = {"clock_bird": {
    "tris": 80000, "shift": 0.0, "back": .10, "up": .10, "size": 1.0, "metal": .35, "rough": .42, "lift": .70, "glow": None,
    "weights": weights, "clips": clips, "fix": fix, "rigid": [("Hands", _hands)],
    "bones": {"Root": ((0, -.10, 0), None), "Body": ((0, -.10, .55), "Root"), "Head": ((0, -.18, .73), "Body"), "Hands": (DIAL, "Body"), "Pendulum": ((0, .025, .41), "Body"),
              "Tail": ((0, .03, .50), "Body"), "TailTip": ((0, .18, .38), "Tail"), **pair("Wing", .13, -.12, .64, "Body"), **pair("Tip", .28, -.15, .78, "Wing", True),
              **pair("Leg", .10, -.12, .41, "Body"), **pair("Foot", .11, -.14, .24, "Leg", True)},
}}
