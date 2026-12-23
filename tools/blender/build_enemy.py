"""Tripo Studio の敵の GLB を、骨と動きの付いたゲーム用 GLB にする。

使い方: python3 tools/blender/build_enemy.py <入力.glb> <敵の id> [出力.glb]

- 骨は敵ごとに ENEMIES か `enemy_rigs/` に書く（新しい敵は `enemy_rigs/` に 1 体 1 ファイル。書き方は `enemy_rigs/kit.py`）。どの骨も真上を向くので、動きの値はそのまま世界の軸（X 横・Y 奥行き・Z 高さ）で読める。
- ウェイトは「どの範囲がどの骨に付くか」を上から順に重ねる（あとの行が優先）。境目は最後にならす。
- 動き: idle, attack, heavy, guard, hit, broken, down（30fps）。当たる瞬間は attack が 0.5 秒、heavy が 0.8 秒（Boss3D と同じ）。
- `Charge` という骨には動きを付けない。溜まり具合（蓄積・満腹度）に合わせてゲーム側が大きさを変える。
前は Blender で -Y、書き出すと +Z。足元が原点、全高 1.0。ENEMIES の数値は、受け取ったモデルの元の座標で書く。
"""
import math
import os
import sys
import tempfile

import bpy
import bmesh  # bpy を読み込んだあとでないと使えない
import numpy as np
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_character import load_mesh, new_image, pixels, smooth, uv_mask  # noqa: E402
from enemy_rigs import SPECS  # noqa: E402
from enemy_rigs.kit import Faces, ball, band, r, s, t  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")


# ---------------------------------------------------------------- ウェイトの範囲

def mosslim_weights(P):
    x, y, z = P.T
    leaf = smooth(.70, .735, z) * (abs(y) < .20) * (1 - ball(P, (.135, -.135, .69), .045, .055)) * (1 - ball(P, (.06, 0, .66), .06, .07))
    big = 1 - smooth(.03, .06, x - .45 * (z - .72))
    return [
        ("Body", np.ones(len(P))),
        ("Head", smooth(.40, .56, z)),
        ("LeftArm", ball(P, (.315, -.03, .325), .085, .13)),
        ("RightArm", ball(P, (-.315, -.03, .325), .085, .13)),
        ("LeftLeg", (1 - smooth(.07, .14, z)) * (x > 0)),
        ("RightLeg", (1 - smooth(.07, .14, z)) * (x <= 0)),
        ("Flower", np.maximum(ball(P, (.135, -.135, .69), .038, .05), ball(P, (.178, -.145, .627), .036, .048))),
        ("Charge", leaf * (1 - smooth(.72, .76, z))),
        ("BigLeaf", leaf * big * smooth(.715, .76, z)),
        ("BigLeafTip", leaf * big * smooth(.10, .26, -x)),
        ("SmallLeaf", leaf * (1 - big) * smooth(.715, .75, z)),
        ("SmallLeafTip", leaf * (1 - big) * smooth(.17, .26, x)),
    ]


def mimic_weights(P):
    x, y, z = P.T   # 胴の中心は x = -0.065（レバーのぶん右へ張り出している）
    bx = x + .065
    tongue = (1 - smooth(-.275, -.215, y)) * band(z, .33, .53, .01) * band(x, -.36, .05, .02)
    lever = np.maximum(smooth(.315, .345, x) * smooth(.33, .38, z), ball(P, (.40, .11, .785), .085, .095))
    return [
        ("Body", np.ones(len(P))),
        ("Lid", np.where(y < -.03, smooth(.625, .66, z), smooth(.52, .76, z))),
        ("LeftLeg", (1 - smooth(.17, .215, z)) * (bx > 0)),
        ("RightLeg", (1 - smooth(.17, .215, z)) * (bx <= 0)),
        ("LeftFoot", (1 - smooth(.10, .15, z)) * (bx > 0)),
        ("RightFoot", (1 - smooth(.10, .15, z)) * (bx <= 0)),
        ("Tongue", tongue),
        ("TongueTip", tongue * (1 - smooth(-.35, -.29, y))),
        ("Lever", lever),
        ("LeverTip", lever * smooth(.62, .72, z)),
    ]


def mol_weights(P):
    x, y, z = P.T
    ax = abs(x)
    # 脇の下から下は腕と胴が離れている（すき間は、前では x = .24、後ろでは .285）。上は肩へなだらかに渡す
    gap = np.interp(y, [-.05, .03], [.24, .285])
    low = (ax > gap) * (y < np.interp(z, [.27, .30, .36], [.045, .085, .13])) * (z > .045)
    line = np.interp(z, [.33, .40, .52, .62], [.225, .235, .20, .22])
    high = smooth(line - .015, line + .06, ax) * (1 - smooth(.52, .60, z)) * (1 - smooth(.10, .16, y))
    arm = np.where(z < .325, low, high)
    fore = arm * (1 - smooth(.25, .33, z))
    hand = arm * (1 - smooth(.17, .22, z))
    leg = (1 - smooth(.08, .16, z)) * (1 - smooth(.23, .27, ax) * (z > .05))
    belly = (1 - smooth(-.24, -.08, y)) * (1 - smooth(.20, .30, ax)) * band(z, .17, .37, .07)
    head = (1 - smooth(-.20, -.10, y)) * (1 - smooth(.10, .17, ax)) * smooth(.45, .53, z) * (1 - smooth(.66, .72, z))
    rows = [
        ("Body", np.ones(len(P))),
        ("Chest", smooth(.34, .50, z)),
        ("Charge", belly),
        ("Belly", belly * smooth(.3, .8, belly)),
        ("Head", head),
    ]
    for side, m in (("Left", x > 0), ("Right", x <= 0)):
        rows += [(side + "Leg", leg * m), (side + "Arm", arm * m), (side + "Forearm", fore * m), (side + "Hand", hand * m)]
    return rows


# ---------------------------------------------------------------- 動き
# 姿勢 = {骨: (回転 (度), 移動, 大きさ)}。回転 X+ は前へ倒す。前は -Y。省いた項目は動かさない。

def mosslim_clips():
    rest = {}
    breath = {"Body": s(1.02, 1.02, .97), "Head": s(1, 1, .985, (1, 0, 1.5)), "LeftArm": r(0, -7), "RightArm": r(0, 7),
              "BigLeaf": r(0, -5), "SmallLeaf": r(0, 6), "BigLeafTip": r(0, -6), "SmallLeafTip": r(0, 6)}
    crouch = {"Root": t(0, .07, 0), "Body": s(1.10, 1.10, .82, (-9, 0, 0)), "LeftArm": r(25, -14), "RightArm": r(25, 14),
              "BigLeaf": r(-6, 14), "SmallLeaf": r(-6, -14), "BigLeafTip": r(0, 10), "SmallLeafTip": r(0, -10)}
    leap = {"Root": t(0, -.22, .16), "Body": s(.93, .93, 1.12, (14, 0, 0)), "LeftArm": r(-60, -20), "RightArm": r(-60, 20),
            "LeftLeg": r(30), "RightLeg": r(30), "BigLeaf": r(-14, -10), "SmallLeaf": r(-14, 10), "BigLeafTip": r(-16, -12), "SmallLeafTip": r(-16, 12)}
    bump = {"Root": t(0, -.50, .03), "Body": s(1.12, .88, .98, (24, 0, 0)), "LeftArm": r(-85, -24), "RightArm": r(-85, 24),
            "LeftLeg": r(18), "RightLeg": r(18), "BigLeaf": r(20, 6), "SmallLeaf": r(20, -6), "BigLeafTip": r(24, 8), "SmallLeafTip": r(24, -8)}
    back = {"Root": t(0, -.20, .09), "Body": s(.97, .97, 1.05, (-4, 0, 0)), "LeftArm": r(-20, -12), "RightArm": r(-20, 12)}
    land = {"Body": s(1.06, 1.06, .90), "LeftArm": r(6, -10), "RightArm": r(6, 10), "BigLeaf": r(0, 8), "SmallLeaf": r(0, -8)}
    # 強攻撃: 花が満開になり、双葉が伸びきってから飛びかかる。当てたあとは双葉がしおれる
    bloom = {"Root": t(0, .06, 0), "Body": s(1.16, 1.16, .76, (-6, 0, 0)), "LeftArm": r(-10, -46), "RightArm": r(-10, 46),
             "Flower": s(1.9, 1.9, 1.9), "BigLeaf": s(1.22, 1.22, 1.22, (0, 6, 0)), "SmallLeaf": s(1.30, 1.30, 1.30, (0, -6, 0))}
    high = {"Root": t(0, -.26, .42), "Body": s(.90, .90, 1.18, (4, 0, 0)), "LeftArm": r(-20, -110), "RightArm": r(-20, 110),
            "LeftLeg": r(24), "RightLeg": r(24), "Flower": s(1.9, 1.9, 1.9), "BigLeaf": s(1.2, 1.2, 1.2, (0, -22, 0)), "SmallLeaf": s(1.25, 1.25, 1.25, (0, 22, 0)),
            "BigLeafTip": r(0, -20), "SmallLeafTip": r(0, 20)}
    slam = {"Root": t(0, -.52, 0), "Body": s(1.28, 1.22, .66, (14, 0, 0)), "LeftArm": r(-50, -30), "RightArm": r(-50, 30), "Flower": s(1.5, 1.5, 1.5),
            "BigLeaf": r(10, -30), "SmallLeaf": r(10, 30), "BigLeafTip": r(10, -40), "SmallLeafTip": r(10, 40)}
    wilt = {"Root": t(0, -.18, .07), "BigLeaf": r(0, -34), "SmallLeaf": r(0, 36), "BigLeafTip": r(0, -46), "SmallLeafTip": r(0, 46), "Head": r(6)}
    wilt2 = {"BigLeaf": r(0, -26), "SmallLeaf": r(0, 28), "BigLeafTip": r(0, -36), "SmallLeafTip": r(0, 36), "Head": r(6)}
    guard = {"Body": s(1.10, 1.10, .86, (10, 0, 0)), "LeftArm": r(-100, 30), "RightArm": r(-100, -30), "Head": r(8),
             "BigLeaf": r(30, -6), "SmallLeaf": r(30, 6), "BigLeafTip": r(34), "SmallLeafTip": r(34)}
    hurt = {"Body": s(1.10, .86, .95, (-14, 0, 0)), "Head": r(-10), "LeftArm": r(-40, -50), "RightArm": r(-40, 50),
            "BigLeaf": r(26, 10), "SmallLeaf": r(26, -10), "BigLeafTip": r(26, 10), "SmallLeafTip": r(26, -10)}
    droop = {"Body": s(1.10, 1.10, .80, (12, 0, 5)), "Head": r(14, 0, 4), "LeftArm": r(-14, 10), "RightArm": r(-14, -10),
             "BigLeaf": r(16, -40), "SmallLeaf": r(16, 44), "BigLeafTip": r(10, -48), "SmallLeafTip": r(10, 48)}
    droop2 = {**droop, "Body": s(1.08, 1.08, .83, (10, 0, 5)), "Head": r(11, 0, 4)}
    fly = {"Root": t(0, .10, .10, (-30, 0, 0)), "Body": s(.96, .96, 1.06), "LeftArm": r(-50, -70), "RightArm": r(-50, 70), "BigLeaf": r(20), "SmallLeaf": r(20)}
    flat = {"Root": t(0, .02, .16, (-84, 0, 0)), "Body": s(1.10, .90, 1.02), "LeftArm": r(-10, -60), "RightArm": r(-10, 60), "LeftLeg": r(-22), "RightLeg": r(-22),
            "BigLeaf": r(-20, -30), "SmallLeaf": r(-20, 30), "BigLeafTip": r(-20, -40), "SmallLeafTip": r(-20, 40)}
    flat2 = {**flat, "Root": t(0, .02, .20, (-78, 0, 0))}
    return {
        "idle": (True, [(0, rest), (30, breath), (60, rest)]),
        "attack": (False, [(0, rest), (8, crouch), (12, leap), (15, bump), (18, bump), (23, back), (28, land), (34, rest)]),
        "heavy": (False, [(0, rest), (11, bloom), (15, bloom), (20, high), (24, slam), (27, slam), (31, wilt), (36, wilt2), (44, rest)]),
        "guard": (False, [(0, rest), (6, guard), (24, guard), (34, rest)]),
        "hit": (False, [(0, rest), (3, hurt), (7, hurt), (13, land), (18, rest)]),
        "broken": (True, [(0, droop), (30, droop2), (60, droop)]),
        "down": (False, [(0, rest), (5, fly), (13, flat), (18, flat2), (23, flat), (36, flat)]),
    }


def mimic_clips():
    rest = {}
    chew = {"Body": s(1.015, 1.015, .98), "Lid": r(-7), "Tongue": r(4, 0, 4), "TongueTip": r(6, 0, 8), "Lever": r(8, -4), "LeverTip": r(12, -8)}
    chew2 = {"Lid": r(-1), "Tongue": r(-3, 0, -4), "TongueTip": r(-5, 0, -8), "Lever": r(-6, 4), "LeverTip": r(-12, 8)}
    open_ = {"Root": t(0, .09, 0), "Body": s(1.05, 1.05, .92, (-10, 0, 0)), "Lid": r(-26), "Tongue": r(-10, 0, 10), "TongueTip": r(-16, 0, 12), "Lever": r(-24), "LeverTip": r(-26)}
    leap = {"Root": t(0, -.26, .16), "Body": s(.96, .96, 1.07, (10, 0, 0)), "Lid": r(-34), "Tongue": r(-12), "TongueTip": r(-14), "Lever": r(-30), "LeverTip": r(-40),
            "LeftLeg": r(26), "RightLeg": r(26)}
    bite = {"Root": t(0, -.52, .02), "Body": s(1.06, 1.0, .95, (17, 0, 0)), "Lid": r(9), "Tongue": r(8), "TongueTip": r(16), "Lever": r(46), "LeverTip": r(40)}
    gnaw = {"Root": t(0, -.50, .02), "Body": s(1.03, 1.0, .98, (14, 0, 0)), "Lid": r(-4), "Lever": r(20), "LeverTip": r(10)}
    back = {"Root": t(0, -.20, .08), "Body": r(-4), "Lid": r(-10), "Lever": r(-16), "LeverTip": r(-20)}
    # 強攻撃: レバーがひとりでに倒れ、口が開ききってから、跳びかかってかみ砕く
    pull = {"Root": t(0, .04, 0), "Body": r(-2, 3), "Lid": r(2), "Lever": r(58), "LeverTip": r(26)}
    rattle = {"Root": t(0, .07, 0), "Body": s(1.09, 1.09, .88, (-6, -3, 0)), "Lid": r(-12), "Lever": r(-20), "LeverTip": r(-34)}
    gape = {"Root": t(0, .02, .03), "Body": s(1.03, 1.03, 1.0, (-14, 0, 0)), "Lid": r(-40), "Tongue": ((-8, 0, 0), None, (1, 1.35, 1)), "TongueTip": r(-10, 0, 14), "Lever": r(-34), "LeverTip": r(-44)}
    pounce = {"Root": t(0, -.30, .30), "Body": s(.94, .94, 1.10, (12, 0, 0)), "Lid": r(-44), "Tongue": ((-12, 0, 0), None, (1, 1.4, 1)), "Lever": r(-40), "LeverTip": r(-50), "LeftLeg": r(30), "RightLeg": r(30)}
    crunch = {"Root": t(0, -.56, 0), "Body": s(1.14, 1.06, .84, (20, 0, 0)), "Lid": r(12), "Tongue": r(14), "TongueTip": r(20), "Lever": r(64), "LeverTip": r(50)}
    guard = {"Body": s(1.08, 1.08, .84, (6, 0, 0)), "Lid": r(10), "Tongue": ((10, 0, 0), (0, .10, .02), (.85, .6, .85)), "Lever": r(30, 0), "LeverTip": r(50)}
    hurt = {"Body": s(1.06, .94, .97, (-14, 0, 5)), "Lid": r(-24), "Tongue": r(-20, 0, 18), "TongueTip": r(-24, 0, 20), "Lever": r(-34, 14), "LeverTip": r(-44, 18)}
    land = {"Body": s(1.05, 1.05, .93), "Lid": r(4), "Lever": r(18), "LeverTip": r(22)}
    droop = {"Root": t(0, 0, -.03), "Body": s(1.05, 1.05, .90, (13, 4, 0)), "Lid": r(-18, -5), "Tongue": r(26), "TongueTip": r(36), "Lever": r(62, 14), "LeverTip": r(44, 10)}
    droop2 = {**droop, "Lid": r(-13, -5), "Body": s(1.04, 1.04, .925, (11, 4, 0))}
    burst = {"Root": t(0, .06, .10), "Body": s(.94, .94, 1.10, (-12, 0, 0)), "Lid": r(-48), "Tongue": ((-10, 0, 0), None, (1, 1.4, 1)), "Lever": r(-50), "LeverTip": r(-50)}
    wreck = {"Root": t(0, .02, -.05), "Body": s(1.10, 1.06, .84, (15, 9, 0)), "Lid": r(-44, -9), "Tongue": r(34), "TongueTip": r(40), "Lever": r(84, 22), "LeverTip": r(44, 10),
             "LeftLeg": r(-10, -16), "RightLeg": r(-10, 16)}
    wreck2 = {**wreck, "Lid": r(-32, -9)}
    return {
        "idle": (True, [(0, rest), (15, chew), (30, rest), (45, chew2), (60, rest)]),
        "attack": (False, [(0, rest), (8, open_), (12, leap), (15, bite), (17, bite), (19, gnaw), (22, bite), (27, back), (31, land), (35, rest)]),
        "heavy": (False, [(0, rest), (6, pull), (10, rattle), (15, gape), (18, gape), (21, pounce), (24, crunch), (28, crunch), (33, back), (38, land), (43, rest)]),
        "guard": (False, [(0, rest), (6, guard), (24, guard), (34, rest)]),
        "hit": (False, [(0, rest), (3, hurt), (7, hurt), (13, land), (18, rest)]),
        "broken": (True, [(0, droop), (30, droop2), (60, droop)]),
        "down": (False, [(0, rest), (6, burst), (10, burst), (16, wreck), (20, wreck2), (24, wreck), (36, wreck)]),
    }


def mol_clips():
    rest = {}
    breath = {"Body": s(1.015, 1.02, .985), "Chest": r(2), "Belly": s(1.05, 1.06, 1.05), "Head": r(-3, 0, 3), "LeftArm": r(3, -3), "RightArm": r(3, 3)}
    raise_ = {"Root": t(0, .05, 0), "Body": r(-6, 0, 10), "Chest": r(-6, 0, 12), "Head": r(4, 0, -14), "RightArm": r(-118, 22, 0), "RightForearm": r(-18), "RightHand": r(24),
              "LeftArm": r(14, -8), "LeftForearm": r(-10)}
    swipe = {"Root": t(0, -.24, 0), "Body": r(9, 0, -12), "Chest": r(14, 0, -18), "Head": r(-10, 0, 16), "RightArm": r(-46, -20, 0), "RightForearm": r(-14), "RightHand": r(-24),
             "LeftArm": r(26, -14), "LeftForearm": r(-16)}
    # 強攻撃: 反り返って腹をふくらませ、両腕で抱え込みながら腹の口をぶつける
    swell = {"Root": t(0, .08, 0), "Body": s(1.03, 1.03, 1.0, (-9, 0, 0)), "Chest": r(-13), "Head": r(-14), "Belly": s(1.22, 1.34, 1.26), "LeftArm": r(-40, -46), "RightArm": r(-40, 46),
             "LeftForearm": r(-24, -10), "RightForearm": r(-24, 10), "LeftHand": r(26), "RightHand": r(26)}
    tremble = {**swell, "Body": s(1.05, 1.05, 1.02, (-12, 0, 0)), "Belly": s(1.30, 1.46, 1.34)}
    devour = {"Root": t(0, -.34, 0), "Body": s(1.05, 1.02, .95, (14, 0, 0)), "Chest": r(16), "Head": r(-18), "Belly": s(1.18, 1.40, 1.12), "LeftArm": r(-58, 20), "RightArm": r(-58, -20),
              "LeftForearm": r(-20, 14), "RightForearm": r(-20, -14), "LeftHand": r(-18), "RightHand": r(-18)}
    settle = {"Body": s(1.02, 1.02, .97, (3, 0, 0)), "Chest": r(4), "LeftArm": r(6), "RightArm": r(6)}
    guard = {"Body": s(1.03, 1.03, .94, (9, 0, 0)), "Chest": r(14), "Head": r(8), "LeftArm": r(-54, 26), "RightArm": r(-54, -26), "LeftForearm": r(-26, 22), "RightForearm": r(-26, -22), "Belly": s(.94, .9, .94)}
    hurt = {"Body": r(-7), "Chest": r(-10), "Head": r(-16), "Belly": s(1.08, .86, 1.04), "LeftArm": r(-22, -20), "RightArm": r(-22, 20), "LeftForearm": r(-18), "RightForearm": r(-18)}
    droop = {"Root": t(0, 0, -.015), "Body": s(1.03, 1.03, .93, (10, 0, 0)), "Chest": r(17), "Head": r(20, 0, 6), "LeftArm": r(-16, -8), "RightArm": r(-16, 8), "LeftHand": r(20), "RightHand": r(20), "Belly": s(.96, .92, .95)}
    droop2 = {**droop, "Chest": r(14), "Belly": s(1.03, 1.02, 1.02)}
    roar = {"Body": r(-9), "Chest": r(-14), "Head": r(-22), "LeftArm": r(-50, -50), "RightArm": r(-50, 50), "LeftForearm": r(-20), "RightForearm": r(-20), "Belly": s(1.2, 1.2, 1.2)}
    fall = {"Root": t(0, -.10, -.03), "Body": s(1.10, 1.06, .80, (24, 0, 0)), "Chest": r(26), "Head": r(14, 0, 14), "LeftArm": r(-50, -40), "RightArm": r(-50, 40), "LeftForearm": r(-26), "RightForearm": r(-26),
            "LeftHand": r(-20), "RightHand": r(-20), "Belly": s(.9, .72, .88)}
    fall2 = {**fall, "Body": s(1.07, 1.04, .84, (21, 0, 0))}
    return {
        "idle": (True, [(0, rest), (35, breath), (70, rest)]),
        "attack": (False, [(0, rest), (8, raise_), (11, raise_), (15, swipe), (20, swipe), (27, settle), (34, rest)]),
        "heavy": (False, [(0, rest), (12, swell), (20, tremble), (24, devour), (29, devour), (37, settle), (44, rest)]),
        "guard": (False, [(0, rest), (6, guard), (24, guard), (34, rest)]),
        "hit": (False, [(0, rest), (3, hurt), (7, hurt), (13, settle), (18, rest)]),
        "broken": (True, [(0, droop), (30, droop2), (60, droop)]),
        "down": (False, [(0, rest), (7, roar), (14, roar), (24, fall), (28, fall2), (32, fall), (42, fall)]),
    }


# ---------------------------------------------------------------- 敵の定義
# bones: 名前 → (付け根, 親)。glow: 発光させる範囲 (z の下, z の上, y の上限)（色の条件は "warm" = 明るい暖色、"screen" = 明るい所すべて）。

ENEMIES = {
    "mosslim": {
        "tris": 20000, "shift": 0.0, "size": 1.0, "metal": 0.0, "rough": .70, "lift": .88, "glow": None,
        "weights": mosslim_weights, "clips": mosslim_clips,
        "bones": {"Root": ((0, 0, 0), None), "Body": ((0, 0, .10), "Root"), "Head": ((0, 0, .44), "Body"),
                  "LeftArm": ((.24, -.02, .40), "Body"), "RightArm": ((-.24, -.02, .40), "Body"),
                  "LeftLeg": ((.13, 0, .13), "Root"), "RightLeg": ((-.13, 0, .13), "Root"), "Flower": ((.15, -.12, .65), "Head"),
                  "Charge": ((.043, 0, .70), "Head"), "BigLeaf": ((.035, 0, .74), "Charge"), "BigLeafTip": ((-.16, 0, .90), "BigLeaf"),
                  "SmallLeaf": ((.07, 0, .74), "Charge"), "SmallLeafTip": ((.20, 0, .83), "SmallLeaf")},
    },
    "mimic": {
        "tris": 20000, "shift": .065, "size": 1.0, "metal": .22, "rough": .42, "lift": .84, "glow": ("screen", (.47, .64, -.02)),
        "weights": mimic_weights, "clips": mimic_clips,
        "bones": {"Root": ((-.065, 0, 0), None), "Body": ((-.065, .03, .19), "Root"), "Lid": ((-.065, .26, .70), "Body"),
                  "Tongue": ((-.15, -.19, .45), "Body"), "TongueTip": ((-.18, -.31, .46), "Tongue"),
                  "Lever": ((.33, .11, .55), "Body"), "LeverTip": ((.45, .11, .65), "Lever"),
                  "LeftLeg": ((.20, .05, .20), "Root"), "RightLeg": ((-.33, .05, .20), "Root"),
                  "LeftFoot": ((.21, .03, .10), "LeftLeg"), "RightFoot": ((-.33, .03, .10), "RightLeg")},
    },
    "mol": {
        "tris": 60000, "shift": 0.0, "size": 1 / .79533, "metal": .35, "rough": .60, "lift": .76, "glow": ("warm", (.17, .38, -.20)),
        "weights": mol_weights, "clips": mol_clips,
        "bones": {"Root": ((0, 0, 0), None), "Body": ((0, .04, .12), "Root"), "Chest": ((0, .04, .38), "Body"), "Head": ((0, -.16, .55), "Chest"),
                  "Charge": ((0, -.12, .27), "Body"), "Belly": ((0, -.12, .27), "Charge"),
                  "LeftArm": ((.27, -.02, .50), "Chest"), "RightArm": ((-.27, -.02, .50), "Chest"),
                  "LeftForearm": ((.37, -.06, .30), "LeftArm"), "RightForearm": ((-.37, -.06, .30), "RightArm"),
                  "LeftHand": ((.39, -.11, .20), "LeftForearm"), "RightHand": ((-.39, -.11, .20), "RightForearm"),
                  "LeftLeg": ((.20, 0, .14), "Root"), "RightLeg": ((-.20, 0, .14), "Root")},
    },
}


ENEMIES.update(SPECS)


# ---------------------------------------------------------------- 組み立て

def place(c):
    """元の座標 → ゲームの座標（中心を原点へ、浮かせる、大きさ）。"""
    return Matrix.Scale(c["size"], 4) @ Matrix.Translation((c["shift"], c.get("back", 0), c.get("up", 0)))


def cut_rigid(o, c):
    """rigid の部品を体から切り離し、頂点に「どの部品か」（1 から）を残す。切り離すので、回しても体が引きずられない。"""
    m = Faces(o)
    label = np.zeros(len(o.data.polygons), int)
    for i, (bone, mask) in enumerate(c["rigid"]):
        hit = np.asarray(mask(m), bool)
        label[hit] = i + 1
        print("切り離した部品", bone, hit.sum(), "面")
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    part = bm.verts.layers.int.new("rigid")
    bmesh.ops.split_edges(bm, edges=[e for e in bm.edges if len({int(label[f.index]) for f in e.link_faces}) > 1])
    bm.faces.ensure_lookup_table()
    for f in bm.faces:
        for v in f.verts:
            v[part] = int(label[f.index])
    bm.to_mesh(o.data)
    bm.free()


def build_armature(c):
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (at, parent) in c["bones"].items():
        b = arm.data.edit_bones.new(name)
        p = place(c) @ Vector(at)
        if name == "Root":   # 浮いている敵も、倒れる・跳ねるときの支点は床に置く
            p.z = 0
        b.head, b.tail = p, p + Vector((0, 0, .08))
        b.parent = arm.data.edit_bones[parent] if parent else None
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def skin(o, arm, c):
    P = np.array([v.co[:] for v in o.data.vertices])
    names = list(c["bones"])
    M = np.zeros((len(P), len(names)))
    for bone, m in c["weights"](P):
        m = np.asarray(m, float)[:, None]
        M *= 1 - m
        M[:, names.index(bone)] += m[:, 0]
    # 境目の段差をならす
    E = np.array([e.vertices[:] for e in o.data.edges])
    cnt = np.bincount(E.ravel(), minlength=len(P))[:, None]
    for _ in range(3):
        acc = np.zeros_like(M)
        np.add.at(acc, E[:, 0], M[E[:, 1]])
        np.add.at(acc, E[:, 1], M[E[:, 0]])
        M = .5 * M + .5 * acc / np.maximum(cnt, 1)
    if "rigid" in c:
        part = np.empty(len(P), int)
        o.data.attributes["rigid"].data.foreach_get("value", part)
        for i, (bone, _mask) in enumerate(c["rigid"]):
            hit = part == i + 1
            if isinstance(bone, str):
                M[hit] = np.eye(len(names))[names.index(bone)]
                continue
            only = [names.index(b) for b in bone]   # この部品はこの骨だけ、ほかはこの骨以外
            M[np.ix_(hit, [k for k in range(len(names)) if k not in only])] = 0
            M[np.ix_(~hit, only)] = 0
            M[hit & (M.sum(1) < 1e-4), only[0]] = 1
            M[~hit & (M.sum(1) < 1e-4), names.index("Body")] = 1
        o.data.attributes.remove(o.data.attributes["rigid"])
    np.put_along_axis(M, np.argsort(M, 1)[:, :-4], 0.0, 1)   # 1 頂点 4 本まで
    M[M < .01] = 0
    M /= M.sum(1, keepdims=True)
    for i, n in enumerate(names):
        if not M[:, i].any():
            if n != "Root":
                print("頂点の付かない骨:", n)
            continue
        g = o.vertex_groups.new(name=n)
        for v in np.nonzero(M[:, i])[0]:
            g.add([int(v)], float(M[v, i]), "REPLACE")
    # 全高 1.0・中心を原点へ（骨と同じ変換）
    o.data.transform(place(c))
    o.parent = arm
    o.modifiers.new("Armature", "ARMATURE").object = arm


def build_material(o, eid, c, tmp, tex=2048):
    by = {}
    for im in bpy.data.images:
        for k in ("basecolor", "normal", "rm"):
            if im.name.split(".")[0].endswith(k):
                by[k] = im
    for im in by.values():
        im.scale(tex, tex)
    base, rm = pixels(by["basecolor"]), pixels(by["rm"])
    if c.get("lift"):   # 暗い広間で形がつぶれないよう、暗い所だけ持ち上げる
        base[..., :3] = np.clip(base[..., :3], 0, 1) ** c["lift"]
        by["basecolor"].pixels.foreach_set(base.ravel())
        by["basecolor"].update()
    orm = np.ones_like(rm)
    orm[..., 1] = np.clip(rm[..., 1], c["rough"], 1.0)
    orm[..., 2] = np.clip(rm[..., 2], 0, c["metal"])
    mat = bpy.data.materials.new("enemy_" + eid)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]

    def tex_node(im):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = im
        return n

    by["basecolor"].name = "basecolor"
    by["normal"].name = "normal"
    nt.links.new(tex_node(by["basecolor"]).outputs[0], bsdf.inputs["Base Color"])
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex_node(new_image("orm", orm, tmp, True)).outputs[0], sep.inputs[0])
    nt.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex_node(by["normal"]).outputs[0], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])
    if c["glow"]:
        kind, box = c["glow"]
        rr, g, b = base[..., 0], base[..., 1], base[..., 2]
        mask = uv_mask(o, box, base.shape[0]).astype(np.float32)
        if kind == "warm":
            mask *= smooth(.45, .75, rr) * smooth(.22, .42, g) * smooth(.10, .28, rr - b)
        else:
            mask *= smooth(.45, .80, base[..., :3].max(-1))
        emi = np.ones_like(base)
        emi[..., :3] = base[..., :3] * mask[..., None]
        print("発光の割合 %.4f" % (mask > .5).mean())
        nt.links.new(tex_node(new_image("glow", emi, tmp, False)).outputs[0], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 1.0
    o.data.materials.clear()
    o.data.materials.append(mat)


def bake(arm, c):
    bpy.context.scene.render.fps = 30
    arm.animation_data_create()
    rest = {b.name: b.matrix_local.to_3x3() for b in arm.data.bones}
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for name, (_loop, keys) in c["clips"]().items():
        act = bpy.data.actions.new(name)
        arm.animation_data.action = act
        used = {b for _, p in keys for b in p}
        assert "Charge" not in used and used <= set(rest), used - set(rest)
        for f, p in keys:
            for n in rest:
                if n == "Charge":
                    continue
                rot, loc, size = p.get(n, ((0, 0, 0), None, None))
                R = rest[n]
                pb = arm.pose.bones[n]
                pb.rotation_quaternion = (R.inverted() @ Euler([math.radians(v) for v in rot], "XYZ").to_matrix() @ R).to_quaternion()
                pb.location = R.inverted() @ Vector(loc or (0, 0, 0))
                sx, sy, sz = size or (1, 1, 1)
                pb.scale = (sx, sz, sy)   # 真上を向く骨の軸は (X, Z, Y)
                for path in ("rotation_quaternion", "location", "scale"):
                    pb.keyframe_insert(path, frame=f)
        tr = arm.animation_data.nla_tracks.new()
        tr.name = name
        tr.strips.new(name, 0, act)
        tr.mute = True
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix()


def main():
    src, eid = sys.argv[1:3]
    dst = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "assets", "models", "enemies", eid + ".glb")
    c = ENEMIES[eid]
    o = load_mesh(src, c["tris"], c.get("fix"), (lambda o: cut_rigid(o, c)) if "rigid" in c else None)
    os.makedirs(os.path.dirname(os.path.abspath(dst)), exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        build_material(o, eid, c, tmp)
        arm = build_armature(c)
        skin(o, arm, c)
        bake(arm, c)
        bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=95, export_image_quality=95,
                                  export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_yup=True,
                                  export_tangents=False, export_def_bones=False)
        if os.environ.get("SAVE_BLEND"):
            bpy.ops.file.pack_all()
            bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.environ["SAVE_BLEND"]))
    print("書き出し", dst, os.path.getsize(dst) // 1024, "KB 三角形", len(o.data.polygons))


if __name__ == "__main__":
    main()
