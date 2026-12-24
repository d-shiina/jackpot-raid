"""姿勢を書くための道具。姿勢は {骨: (回転 (度), 移動, 大きさ)}。

座標は Blender（正面 -Y、上 +Z）。回転 X+ は前へ倒す。移動は全高 1 の単位。
動きの時刻表は、ゲームの EnemyRig3D.IMPACT（attack 15 コマ、heavy 24 コマで当たる）に合わせる。
"""
from math import degrees, radians

import numpy as np
from mathutils import Euler, Vector


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def r(x=0, y=0, z=0):
    return ((x, y, z), None, None)


def t(x=0, y=0, z=0, rot=(0, 0, 0), s=None):
    return (rot, (x, y, z), (s, s, s) if isinstance(s, (int, float)) else s)


def s(x=1, y=None, z=None, rot=(0, 0, 0)):
    y = x if y is None else y
    return (rot, None, (x, y, x if z is None else z))


def both(name, pose):
    """左右の対。pose は左（+X）のぶん。"""
    (x, y, z), loc, size = pose
    return {"Left" + name: pose, "Right" + name: ((x, -y, -z), (-loc[0], loc[1], loc[2]) if loc else None, size)}


def carry(pose, body, child, at, to):
    """つぶれる体に乗った、硬い部品の姿勢。child は body の子にせず（つぶれないように）、体の動きから位置と向きだけを受け取る。

    at / to: 体と部品の付け根（全高 1 の単位）。child の姿勢は、体に乗った位置からのずれとして書く。
    """
    turn = lambda v: Euler([radians(q) for q in v], "XYZ").to_matrix()
    rot, loc, size = pose.get(body, ((0, 0, 0), None, None))
    own, off, big = pose.get(child, ((0, 0, 0), None, None))
    B, H, arm = turn(rot), Vector(to), Vector(to) - Vector(at)
    p = Vector(at) + Vector(loc or (0, 0, 0)) + B @ Vector([a * k for a, k in zip(arm, size or (1, 1, 1))])
    return {**pose, child: (tuple(degrees(q) for q in (B @ turn(own)).to_euler("XYZ")), tuple(p - H + Vector(off or (0, 0, 0))), big)}


def timetable(idle, wind, mid, strike, after, charge, burst, slam, spent, guard, hurt, droop, droop2, fall, lie, lie2):
    """idle は (コマ, 姿勢) の並び。はじめと終わりは同じ姿勢にする。"""
    rest = idle[0][1]
    return {
        "idle": idle,
        "attack": [(0, rest), (8, wind), (12, mid), (15, strike), (18, strike), (26, after), (34, rest)],
        "heavy": [(0, rest), (11, charge), (17, charge), (21, burst), (24, slam), (28, slam), (36, spent), (44, rest)],
        "guard": [(0, rest), (6, guard), (24, guard), (34, rest)],
        "hit": [(0, rest), (3, hurt), (7, hurt), (18, rest)],
        "broken": [(0, droop), (30, droop2), (60, droop)],
        "down": [(0, rest), (6, fall), (16, lie), (20, lie2), (24, lie), (38, lie)],
    }
