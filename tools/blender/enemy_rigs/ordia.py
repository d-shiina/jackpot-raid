"""オルディア（2 形態）: 天球儀の女神。両手は体から離れて浮き、輪・核・残骸・リールはゲーム側が回す。

第 1 形態は 2 本の輪（RingA に赤と青、RingB に緑の核）。最終形態は太陽・月・星の 3 つのリール（Reel1〜3）と、中央の運命核（Core）。
"""
import numpy as np

from .kit import Faces, both, copy_faces, cut_away, line, mark_faces, pair, r, s, smooth, standard, t, turn


def clips():
    """両手で世界を操る動き。2 形態で共通。"""
    f1 = {"Root": t(0, 0, .02), "Body": r(1, 0, 2), "Head": r(3, 0, 3), "LeftHand": t(.01, 0, .025, (-6, -5, 0)), "RightHand": t(-.01, 0, -.01, (5, 0, 0)), **both("Fingers", r(8))}
    f2 = {"Root": t(0, 0, .035), "Head": r(-2), "LeftHand": t(0, -.02, .01), "RightHand": t(0, -.02, .02), **both("Fingers", r(-4))}
    f3 = {"Root": t(0, 0, .015), "Body": r(-1, 0, -2), "Head": r(2, 0, -4), "LeftHand": t(.01, 0, -.01, (5, 0, 0)), "RightHand": t(-.01, 0, .025, (-6, 5, 0)), **both("Fingers", r(8))}
    # 右手を引いてから、掌で押しつぶす
    wind = {"Root": t(0, .06, .03), "Body": r(-6, 0, -12), "Head": r(4, 0, 10), "RightHand": t(-.02, .14, .22, (-44, 0, 0)), "RightFingers": r(-20), "LeftHand": t(.02, .03, -.03, (8, 0, 0))}
    mid = {"Root": t(0, -.04, .02), "Body": r(3), "RightHand": t(.10, -.30, .26, (-34, 0, 0)), "RightFingers": r(-24), "LeftHand": t(0, .02, 0)}
    palm = {"Root": t(0, -.14, .01), "Body": r(8, 0, 14), "Head": r(-4, 0, -12), "RightHand": t(.22, -.62, .06, (4, 0, 14)), "RightFingers": r(16), "LeftHand": t(.04, .06, .06, (-10, 0, 0))}
    back = {"Root": t(0, -.05, .03), "RightHand": t(.04, -.16, .05, (-6, 0, 0)), "LeftHand": t(0, 0, .01)}
    # 強攻撃: 両手を掲げて天球をそろえ、裁きを振り下ろす
    raise_ = {"Root": t(0, .05, .10), "Body": r(-9), "Head": r(-12), **both("Hand", t(-.02, -.02, .46, (-58, 0, 0))), **both("Fingers", r(-24))}
    hold = {**raise_, "Root": t(0, .03, .13), "Body": r(-12), "Head": r(-16), **both("Hand", t(-.06, -.06, .50, (-64, 0, 0)))}
    judge = {"Root": t(0, -.20, -.02), "Body": r(16), "Head": r(-8), **both("Hand", t(-.12, -.58, .02, (10, 0, -10))), **both("Fingers", r(14))}
    guard = {"Root": t(0, .04, 0), "Body": r(4), "Head": r(12), **both("Hand", t(-.20, -.20, .18, (-70, 0, -24))), **both("Fingers", r(10))}
    hurt = {"Root": t(0, .12, .02), "Body": r(-14, 3, 7), "Head": r(-16, 0, 8), "LeftHand": t(.08, .06, .08, (-26, 16, 0)), "RightHand": t(-.08, .06, .05, (-22, -18, 0)), **both("Fingers", r(-24))}
    droop = {"Root": t(0, 0, -.06), "Body": r(14, 4, 0), "Head": r(26, 6, 0), "LeftHand": t(.02, -.02, -.08, (34, 10, 0)), "RightHand": t(-.02, -.02, -.10, (38, -10, 0)), **both("Fingers", r(26))}
    droop2 = {**droop, "Root": t(0, 0, -.04), "Head": r(21, 6, 0)}
    fall = {"Root": t(0, .06, .08), "Body": r(-16), "Head": r(-26), **both("Hand", t(.08, -.04, .30, (-60, 20, 0))), **both("Fingers", r(-30))}
    lie = {"Root": t(0, .02, -.10), "Body": t(0, 0, -.04, (24, 8, 0)), "Head": r(34, 10, 0), "LeftHand": t(.04, -.04, -.12, (80, 0, 20)), "RightHand": t(-.04, -.08, -.12, (84, 0, -16)), **both("Fingers", r(30))}
    return standard([f1, f2, f3], wind, mid, palm, back, raise_, hold, judge, back, guard, hurt, droop, droop2, fall, lie, {**lie, "Head": r(29, 10, 0)}, 104)


BONES = {"Root": ((0, 0, 0), None), "Body": ((0, .05, .45), "Root"),
         **pair("Hand", .37, .05, .34, "Root"), **pair("Fingers", .40, -.17, .24, "Hand", True)}


HANDS = ("LeftHand", "LeftFingers", "RightHand", "RightFingers")


def _hands(P):
    x, y, z = P.T
    hand = (np.abs(x) > .255) * (z < .475) * (z > .12) * (y < .18)
    rows = []
    for side, m in (("Left", x > 0), ("Right", x <= 0)):
        rows += [(side + "Hand", hand * m), (side + "Fingers", hand * m * (1 - smooth(-.21, -.15, y)))]
    return rows


# ---------------------------------------------------------------- 第 1 形態

def _debris(m):
    whole = m.near(0, -.12, .5) | m.near(-.1, -.2, .36) | m.near(.2, .05, .27) | m.near(-.2, .28, .72)
    for sx in (1, -1):
        whole = whole | m.near(.40 * sx, -.15, .25) | m.near(.36 * sx, .11, .35) | m.near(.40 * sx, .0, .45)
    return ~whole & ~((abs(m.x) > .255) & (m.z > .12) & (m.z < .47) & (m.y < .17))


def _first(P):
    return [("Body", np.ones(len(P))), ("Head", smooth(.62, .67, P[:, 2]))] + _hands(P)


# ---------------------------------------------------------------- 最終形態

REELS = [(-.15, -.009, .122, .052), (0, -.002, .145, .063), (.15, -.009, .122, .052)]   # 軸の x・y、半径、幅の半分
MID = .487


def _drum(m, i):
    x, y, rad, half = REELS[i]
    d = np.hypot(m.y - y, m.z - MID)
    return (abs(m.x - x) < half) & (m.y < -.03) & (abs(d - rad) < .022) & (m.z > MID - .13) & (m.z < MID + .13)


def fix(o):
    """前の 90 度ぶんの面を 4 枚に写して、裏まである回るリールにする。"""
    for i in range(3):
        at = (REELS[i][0], REELS[i][1], MID)
        inside = lambda m: abs(np.arctan2(m.z - MID, at[1] - m.y)) < np.pi / 4
        cut_away(o, lambda m: _drum(m, i) & ~inside(m) & (m.mark == 0))
        m = Faces(o)
        hit = _drum(m, i) & inside(m) & (m.mark == 0)
        mark_faces(o, hit, i + 1)
        for k in (90, 180, 270):
            n = len(o.data.polygons)
            sel = np.zeros(n, bool)
            sel[:len(hit)] = hit
            copy_faces(o, sel, turn(at, (1, 0, 0), k))


def _core(m):
    h, d = m.around((0, -.14, .315), (0, 1, 0))
    return (np.hypot(d, h) < .072) & (m.y < -.08)


def _hand_faces(m):
    x = np.abs(m.x)
    return (x > line(m.z, [.12, .30, .34, .40, .42], [.258, .262, .289, .292, .345])) & (m.z > .12) & (m.z < .472) & (m.y < .18) & ~((x < .31) & (m.z < .28) & (m.y > -.03))


def _last(P):
    x, y, z = P.T
    shell = (np.abs(x) > .325) * (z >= .475) * (y < .16)
    return [("Body", np.ones(len(P))), ("Head", smooth(.63, .67, z) * (np.abs(x) < .12) * (y < .10)), ("LeftShell", shell * (x > 0)), ("RightShell", shell * (x <= 0))] + _hands(P)


SPECS = {
    "ordia": {
        "tris": 100000, "shift": 0.0, "up": .08, "size": 1.0, "metal": .3, "rough": .48, "lift": .86, "glow": None, "weights": _first, "clips": clips,
        "rigid": [("RingA", lambda m: m.near(-.1, -.2, .36)), ("RingB", lambda m: m.near(.2, .05, .27)), ("Halo", lambda m: m.near(-.2, .28, .72)), ("Debris", _debris)],
        "bones": {**BONES, "Head": ((0, .05, .64), "Body"), "RingA": ((0, -.03, .505), "Body"), "RingB": ((-.01, .04, .345), "Body"), "Halo": ((0, .25, .725), "Body"), "Debris": ((0, .10, .45), "Root")},
    },
    "ordia_final": {
        "tris": 110000, "shift": 0.0, "up": .08, "size": 1.08, "metal": .3, "rough": .45, "lift": .84, "glow": ("warm", (.20, .42, -.06, .13)), "weights": _last, "clips": clips, "fix": fix,
        "rigid": [("Reel1", lambda m: m.mark == 1), ("Reel2", lambda m: m.mark == 2), ("Reel3", lambda m: m.mark == 3), ("Core", _core), (HANDS, _hand_faces)],
        "bones": {**BONES, "Head": ((0, 0, .65), "Body"), "Core": ((0, -.14, .315), "Body"), "LeftShell": ((.38, .02, .62), "Root"), "RightShell": ((-.38, .02, .62), "Root"),
                  **{"Reel%d" % (i + 1): ((REELS[i][0], REELS[i][1], MID), "Body") for i in range(3)}},
    },
}
