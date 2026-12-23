"""フロートアイ: 二重の輪に囲まれた、浮かぶ機械の目。輪（Ring1 / Ring2）と瞳孔（Pupil）はゲーム側が動かす。"""
import numpy as np

from .kit import ball, copy_faces, mark_faces, r, s, smooth, standard, t, turn

EYE = (0, 0, .54)
AT1, UP1 = (-.02, 0, .52), (0, 1, 0)
AT2, UP2 = (.023, 0, .491), (.494, -.067, .867)


def fix(o):
    """2 本の輪は交わる所でくっついている。交わる所は 1 本目のものとし、2 本目の欠けは隣の写しで埋める。"""
    from .kit import Faces
    m = Faces(o)
    far = np.linalg.norm(m.P - np.array(EYE), axis=1) > .325
    h1, d1 = m.around(AT1, UP1)
    h2, d2 = m.around(AT2, UP2)
    second = far & (abs(h2) < .045) & (d2 > .38) & (d2 < .49)
    n = np.array(UP2) / np.linalg.norm(UP2)
    u = np.cross((0, 1, 0), n)
    u /= np.linalg.norm(u)
    w = np.cross(n, u)
    d = m.P - np.array(AT2)
    deg = np.degrees(np.arctan2(d @ w, d @ u))          # 0 と 180 が交わる所
    near = lambda c, a: np.abs((deg - c + 180) % 360 - 180) < a
    second &= ~(near(0, 9) | near(180, 9))
    first = far & ~second
    mark_faces(o, first, 1)
    mark_faces(o, second, 2)
    copy_faces(o, second & (near(20, 9.5) | near(200, 9.5)), turn(AT2, UP2, -20))


def weights(P):
    x, y, z = P.T
    lid = 1 - smooth(-.165, -.135, y)
    return [("Body", np.ones(len(P))), ("Pupil", ball(P, (0, -.14, .53), .045, .085)), ("LidUp", lid * smooth(.53, .56, z)), ("LidLow", lid * (1 - smooth(.50, .53, z)))]


def clips():
    look = {"Root": t(0, 0, .03), "Body": r(3, 0, 9), "LidUp": r(-3)}
    blink = {"Root": t(0, 0, .05), "Body": r(-2, 0, -7), "LidUp": r(30), "LidLow": r(-20)}
    rise = {"Root": t(0, 0, .01), "Body": r(1, 0, -9)}
    # 目を見開いてから、体ごと突っ込む
    wind = {"Root": t(0, .16, .08), "Body": s(1.06, 1.06, 1.06, (-16, 0, 0)), "LidUp": r(12), "LidLow": r(-8)}
    mid = {"Root": t(0, -.18, .03), "Body": s(.95, 1.12, .95, (4, 0, 0)), "LidUp": r(-14), "LidLow": r(12)}
    ram = {"Root": t(0, -.52, -.04), "Body": s(1.08, .92, 1.08, (12, 0, 0)), "LidUp": r(-18), "LidLow": r(14)}
    back = {"Root": t(0, -.16, .05), "Body": r(-8), "LidUp": r(6)}
    # 強攻撃: 照準を合わせるように目を細め、見開いた瞬間に撃つ
    aim = {"Root": t(0, .10, .10), "Body": s(.96, .96, .96, (4, 0, 0)), "LidUp": r(22), "LidLow": r(-16)}
    flash = {"Root": t(0, .06, .12), "Body": s(1.12, 1.12, 1.12, (-6, 0, 0)), "LidUp": r(-22), "LidLow": r(18)}
    kick = {"Root": t(0, .22, .08), "Body": s(1.05, .92, 1.05, (-20, 0, 0)), "LidUp": r(-18), "LidLow": r(14)}
    guard = {"Root": t(0, .04, -.02), "Body": s(.97, .97, .97, (6, 0, 0)), "LidUp": r(38), "LidLow": r(-26)}
    hurt = {"Root": t(0, .16, .04), "Body": r(-22, 10, 16), "LidUp": r(34), "LidLow": r(-20)}
    droop = {"Root": t(0, 0, -.09), "Body": r(20, 14, 0), "LidUp": r(24), "LidLow": r(-6)}
    droop2 = {"Root": t(0, 0, -.06), "Body": r(16, -10, 6), "LidUp": r(16), "LidLow": r(-4)}
    fall = {"Root": t(0, .12, .10), "Body": r(-34, 20, 10), "LidUp": r(-20), "LidLow": r(12)}
    lie = {"Root": t(0, .06, -.115), "Body": t(0, 0, -.17, (26, 26, 12)), "LidUp": r(34), "LidLow": r(-18)}
    return standard([look, blink, rise], wind, mid, ram, back, aim, flash, kick, back, guard, hurt, droop, droop2, fall, lie, {**lie, "Body": t(0, 0, -.14, (22, 30, 12))}, 88)


SPECS = {"float_eye": {
    "tris": 60000, "shift": 0.0, "up": .12, "size": .95, "metal": .4, "rough": .42, "lift": .74, "glow": ("screen", (.42, .68, -.10)),
    "weights": weights, "clips": clips, "fix": fix, "rigid": [("Ring1", lambda m: m.mark == 1), ("Ring2", lambda m: m.mark == 2)],
    "bones": {"Root": ((0, 0, 0), None), "Body": (EYE, "Root"), "Ring1": (AT1, "Body"), "Ring2": (AT2, "Body"), "Pupil": ((0, -.14, .53), "Body"), "LidUp": ((0, 0, .54), "Body"), "LidLow": ((0, 0, .52), "Body")},
}}
