"""敵の定義で使う部品。座標はすべて受け取ったモデルの元の座標（前は -Y、足元が z = 0）。

定義（SPECS の値）:
  tris     残す三角形の数
  shift    左右の中心のずれを戻す量　　up: 浮かせる高さ（元の座標）　　size: 倍率
  metal / rough / lift   金属の上限・粗さの下限・暗い所の持ち上げ（1 より小さいほど明るい）
  glow     None か (色の条件, (z の下, z の上, y の上限[, 左右の幅の半分]))
  bones    名前 → (付け根, 親)。どの骨も真上を向く
  weights  P（頂点の座標）→ [(骨, 0〜1)]。あとの行が優先
  rigid    [(骨, m → 面の真偽)]。体から切り離して、1 本の骨だけに付ける部品（回る歯車や輪）。m は Faces
           骨を組で書くと、切り離すだけで、ウェイトはその組の中で weights のとおりに付く（体から離れた手など）
  fix      間引く前のモデルへの手直し（省ける）
  clips    動き
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def band(v, a, b, soft):
    """a〜b で 1、外側 soft の幅で 0 になる。"""
    return smooth(a - soft, a, v) * (1 - smooth(b, b + soft, v))


def ball(P, center, inner, outer, stretch=(1, 1, 1)):
    d = np.linalg.norm((P - np.array(center)) / np.array(stretch), axis=1)
    return 1 - smooth(inner, outer, d)


def line(v, at, to):
    """高さなどに応じて変わる境目。"""
    return np.interp(v, at, to)


# ---------------------------------------------------------------- 姿勢。{骨: (回転 (度), 移動, 大きさ)}。回転 X+ は前へ倒す

def r(x=0, y=0, z=0):
    return ((x, y, z), None, None)


def t(x=0, y=0, z=0, rot=(0, 0, 0), s=None):
    return (rot, (x, y, z), s)


def s(x=1, y=1, z=1, rot=(0, 0, 0)):
    return (rot, None, (x, y, z))


def both(name, pose):
    """左右の対。pose は左のぶん。右は鏡写しにする。"""
    (x, y, z), loc, size = pose
    return {"Left" + name: pose, "Right" + name: ((x, -y, -z), (-loc[0], loc[1], loc[2]) if loc else None, size)}


def pair(name, x, y, z, parent, own=False):
    """左右の対の骨の定義。own = 親も左右の対。"""
    return {side + name: ((x * m, y, z), side + parent if own else parent) for side, m in (("Left", 1), ("Right", -1))}


def standard(idle, wind, mid, strike, after, charge, burst, slam, spent, guard, hurt, droop, droop2, fall, lie, lie2, period=60):
    """どの敵も同じ時刻表で動く（当たる瞬間は attack 15 コマ、heavy 24 コマ。EnemyRig3D.IMPACT と合わせる）。"""
    rest = {}
    n = len(idle)
    return {
        "idle": (True, [(0, rest)] + [(period * (i + 1) // (n + 1), p) for i, p in enumerate(idle)] + [(period, rest)]),
        "attack": (False, [(0, rest), (8, wind), (12, mid), (15, strike), (18, strike), (26, after), (34, rest)]),
        "heavy": (False, [(0, rest), (11, charge), (17, charge), (21, burst), (24, slam), (28, slam), (36, spent), (44, rest)]),
        "guard": (False, [(0, rest), (6, guard), (24, guard), (34, rest)]),
        "hit": (False, [(0, rest), (3, hurt), (7, hurt), (18, rest)]),
        "broken": (True, [(0, droop), (30, droop2), (60, droop)]),
        "down": (False, [(0, rest), (6, fall), (16, lie), (20, lie2), (24, lie), (38, lie)]),
    }


# ---------------------------------------------------------------- 切り離す部品

class Faces:
    """面の中心。rigid の条件を書くための入れ物。"""

    def __init__(self, o):
        n = len(o.data.polygons)
        c = np.empty(n * 3)
        o.data.polygons.foreach_get("center", c)
        self.P = c.reshape(-1, 3)
        self.x, self.y, self.z = self.P.T
        self._o = o
        self.mark = np.empty(n, int)   # complete_wheel が付けた印（1 から）
        o.data.polygons.foreach_get("material_index", self.mark)
        self._part = None

    def around(self, center, normal):
        """中心からの (軸方向の距離, 半径)。"""
        n = np.array(normal, float) / np.linalg.norm(normal)
        d = self.P - np.array(center)
        h = d @ n
        return h, np.linalg.norm(d - h[:, None] * n, axis=1)

    def near(self, *point):
        """point にいちばん近い、つながったひとかたまり。"""
        if self._part is None:
            me = self._o.data
            e = np.empty(len(me.edges) * 2, int)
            me.edges.foreach_get("vertices", e)
            e = e.reshape(-1, 2)
            lab = np.arange(len(me.vertices))
            while True:   # 小さい番号を隣へ広げる
                low = np.minimum(lab[e[:, 0]], lab[e[:, 1]])
                new = lab.copy()
                np.minimum.at(new, e[:, 0], low)
                np.minimum.at(new, e[:, 1], low)
                new = new[new]
                if (new == lab).all():
                    break
                lab = new
            start = np.empty(len(me.polygons), int)
            me.polygons.foreach_get("loop_start", start)
            loop = np.empty(len(me.loops), int)
            me.loops.foreach_get("vertex_index", loop)
            self._part = lab[loop[start]]
        i = np.linalg.norm(self.P - np.array(point), axis=1).argmin()
        return self._part == self._part[i]


def _select(o, mask):
    for seq in (o.data.vertices, o.data.edges):
        seq.foreach_set("select", np.zeros(len(seq), bool))
    o.data.polygons.foreach_set("select", np.asarray(mask, bool))
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")


def cut_away(o, mask):
    """面を消す（mask は Faces → 真偽）。"""
    _select(o, mask(Faces(o)))
    bpy.ops.mesh.delete(type="FACE")
    bpy.ops.object.mode_set(mode="OBJECT")


def copy_faces(o, hit, matrix):
    """面を写して、matrix で動かす。"""
    _select(o, hit)
    bpy.ops.mesh.duplicate()
    bpy.ops.object.mode_set(mode="OBJECT")
    for v in o.data.vertices:
        if v.select:
            v.co = matrix @ v.co


def turn(center, axis, degrees):
    c = Vector(center)
    return Matrix.Translation(c) @ Matrix.Rotation(math.radians(degrees), 4, Vector(axis).normalized()) @ Matrix.Translation(-c)


def mark_faces(o, hit, mark):
    """面に印（Faces.mark）を付ける。"""
    while len(o.data.materials) <= mark:
        o.data.materials.append(None)
    index = np.empty(len(o.data.polygons), int)
    o.data.polygons.foreach_get("material_index", index)
    index[np.asarray(hit, bool)] = mark
    o.data.polygons.foreach_set("material_index", index)


def complete_wheel(o, mask, center, axis, remove=None, mark=1):
    """半分しか見えていない歯車を、見えている半分を 180 度回した写しで丸くする。remove は先に消す面。
    できた歯車には印（Faces.mark）が付くので、rigid の条件に使える。"""
    if remove:
        cut_away(o, remove)
    hit = np.asarray(mask(Faces(o)), bool)
    mark_faces(o, hit, mark)
    copy_faces(o, hit, turn(center, axis, 180))
