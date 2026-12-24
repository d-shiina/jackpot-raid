"""主人公の骨。いまの骨の名前と向きはそのまま使い、肩・指・つま先・裾の骨を足す。"""
import numpy as np
import scipy.sparse as sp
from scipy.spatial import cKDTree

from .body import JOINTS

SIDES = (('Left', 1), ('Right', -1))
CORE = [('Root', None, None), ('Hips', 'Root', None), ('Spine', 'Hips', 'spine'), ('Chest', 'Spine', 'chest'), ('Neck', 'Chest', 'neck'), ('Head', 'Neck', 'head')]
HIPS = (0, .430, .012)
LIMB = [('Shoulder', 'Chest', 'shoulder'), ('UpperArm', 'Shoulder', 'upper_arm'), ('LowerArm', 'UpperArm', 'lower_arm'), ('Hand', 'LowerArm', 'hand'),
        ('UpperLeg', 'Hips', 'upper_leg'), ('LowerLeg', 'UpperLeg', 'lower_leg'), ('Foot', 'LowerLeg', 'foot'), ('Toe', 'Foot', 'toe')]
# 裾: 名前, 向き（度。左が正）
SKIRT = [('SkirtFrontLeft', 32), ('SkirtFrontRight', -32), ('SkirtLeft', 95), ('SkirtRight', -95), ('SkirtBackLeft', 148), ('SkirtBackRight', -148)]


# 指の つけ根 と 先（左手。素体の手はこの元データから写しているので、ここも同じ手の寸法）
DIGITS = {'Thumb': ((.2230, .4390, .0480), (.2125, .4070, .0720)), 'Index': ((.2510, .4240, .0440), (.2830, .3940, .0540)),
          'Middle': ((.2490, .4180, .0300), (.2740, .3760, .0285)), 'Ring': ((.2440, .4140, .0140), (.2525, .3760, .0095)),
          'Little': ((.2360, .4170, .0030), (.2265, .3890, -.0110))}
CUT = (0., .42, .72)
PALM = (.249, .418, .030)      # 手の骨の先
NECK = (.700, .728)            # この高さの間で、首から頭へ乗り換える
WAIST = dict(top=.468, r=(.070, .058), low=.350, spread=(.125, .100), z=.014, hold=(.485, .385), arm=(.505, .530))   # 裾の骨と、裾へ乗り換える高さ


def use(hips, digits, palm, neck, waist):
    """別のキャラの骨の寸法に切り替える"""
    global HIPS, DIGITS, PALM, NECK, WAIST
    HIPS, DIGITS, PALM, NECK, WAIST = hips, digits, palm, neck, waist


def unit(v):
    return v / np.linalg.norm(v)


def aim(y, x):
    """長さの向きを y、曲げる軸を x にした回転"""
    y = unit(np.asarray(y, float))
    x = np.asarray(x, float)
    x = unit(x - (x @ y) * y)
    return np.stack([x, y, np.cross(x, y)], 1)


def bones(rest):
    """rest = {名前: いまの骨の全体の回転 3x3}。返り値: [(名前, 親, 位置, 回転, 先の位置)]"""
    rows = []
    add = lambda n, p, at, R, tail: rows.append((n, p, np.array(at, float), R, np.array(tail, float)))
    ends = {'Hips': JOINTS['spine'], 'Spine': JOINTS['chest'], 'Chest': JOINTS['neck'], 'Neck': JOINTS['head'], 'Head': (0, .95, .012), 'Root': (0, .1, 0)}
    for n, p, j in CORE:
        add(n, p, JOINTS[j] if j else HIPS if p else (0, 0, 0), rest[n], ends[n])
    for s, m in SIDES:
        flip = np.array([m, 1, 1.])
        tail = dict(Shoulder='upper_arm', UpperArm='lower_arm', LowerArm='hand', Hand=PALM, UpperLeg='lower_leg', LowerLeg='foot', Foot='toe', Toe='toe_end')
        for n, p, j in LIMB:
            t = tail[n]
            t = JOINTS[t] if isinstance(t, str) else t
            at, t = np.array(JOINTS[j]) * flip, np.array(t) * flip
            R = rest.get(s + n, np.eye(3) if n == 'Shoulder' else aim(t - at, (1, 0, 0)))
            add(s + n, p if p in ('Chest', 'Hips') else s + p, at, R, t)
        for f, (a, b) in DIGITS.items():
            a, b = np.array(a), np.array(b)
            # 曲げる軸: 指の向きと、手のひらの向き（内側・下）から
            palm = unit(np.array([-.80, -.55, .05])) if f != 'Thumb' else unit(np.array([.35, -.25, -.90]))
            x = np.cross(b - a, palm)
            for k, c in enumerate(CUT):
                p0, p1 = a + (b - a) * c, a + (b - a) * (CUT[k + 1] if k < 2 else 1)
                add(f'{s}{f}{k + 1}', s + 'Hand' if k == 0 else f'{s}{f}{k}', p0 * flip, aim((b - a) * flip, x * np.array([1, m, m])), p1 * flip)
    w = WAIST
    for n, deg in SKIRT:
        o = np.array([np.sin(np.radians(deg)), 0, np.cos(np.radians(deg))])
        at = np.array([0, w['top'], w['z']]) + o * (w['r'][0], 0, w['r'][1])
        tail = np.array([0, w['low'], w['z']]) + o * (w['spread'][0], 0, w['spread'][1])
        add(n, 'Hips', at, aim(tail - at, np.cross(o, (0, 1, 0))), tail)
    return rows


def heat(V, F, rows):
    """閉じた素体に、熱の伝わり方で重みを付ける（Blender の自動ウェイト）"""
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new('b')
    S = 10.
    me.from_pydata((V * S).tolist(), [], F.tolist())
    ob = bpy.data.objects.new('b', me)
    arm = bpy.data.objects.new('a', bpy.data.armatures.new('a'))
    for o in (ob, arm):
        bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for n, _, at, _, tail in rows:
        if n in ('Root', 'Head') or n.startswith('Skirt'):
            continue
        b = arm.data.edit_bones.new(n)
        b.head, b.tail = at * S, tail * S
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.select_set(True)
    arm.select_set(True)
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    names = [r[0] for r in rows]
    W = np.zeros((len(V), len(rows)))
    col = [names.index(g.name) for g in ob.vertex_groups]
    for v in me.vertices:
        for g in v.groups:
            W[v.index, col[g.group]] = g.weight
    return W


def step(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(P, F, W, n):
    """縫い目（同じ位置の点）をまたいで、重みをならす"""
    _, inv = np.unique(np.round(P, 5), axis=0, return_inverse=True)
    inv = inv.ravel()
    f = inv[F]
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    m = inv.max() + 1
    A = sp.coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (m, m)).tocsr()
    A = sp.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
    U = np.zeros((m, W.shape[1]))
    np.add.at(U, inv, W)
    U /= np.bincount(inv)[:, None]
    for _ in range(n):
        U = .5 * U + .5 * (A @ U)
    return U[inv]


def follow(P, F, P0, W0, n):
    """下に着ている布と同じ動きをさせる"""
    d, j = cKDTree(P0).query(P, k=6)
    w = 1 / (d + .003) ** 2
    return blur(P, F, np.einsum('ij,ijk->ik', w / w.sum(1, keepdims=True), W0[j]), n)


def norm(W):
    keep = np.argsort(-W, 1)[:, :4]
    out = np.zeros_like(W)
    np.put_along_axis(out, keep, np.take_along_axis(W, keep, 1), 1)
    return out / np.maximum(out.sum(1, keepdims=True), 1e-9)


class Skin:
    def __init__(self, V, F, rows):
        self.names = [r[0] for r in rows]
        self.rows = rows
        W = heat(V, F, rows)
        lost = W.sum(1) < 1e-4
        if lost.any():
            W[lost] = W[~lost][cKDTree(V[~lost]).query(V[lost])[1]]
        W /= W.sum(1, keepdims=True)
        # 首の上は頭へ
        h = step(V[:, 1], *NECK)[:, None] * (np.abs(V[:, 0]) < .06)[:, None]
        W *= 1 - h
        W[:, self.i('Head')] += h[:, 0]
        self.V, self.F, self.W = V, F, W
        self.tree = cKDTree(V)

    def i(self, n):
        return self.names.index(n)

    def body(self):
        return norm(self.W)

    def rigid(self, n, bone):
        W = np.zeros((n, len(self.names)))
        W[:, self.i(bone)] = 1
        return W

    def move(self, W, src, dst, k=1.):
        """src の重みの k 倍を dst へ移す"""
        a = W[:, self.i(src)] * k
        W[:, self.i(src)] -= a
        W[:, self.i(dst)] += a

    def cloth(self, P, F, allow=None, n=12):
        """近くの肌の重みを写す"""
        W0 = self.W
        ok = np.ones(len(self.V), bool)
        if allow:
            c = np.array([any(k in s for k in allow) for s in self.names])
            ok = (W0 * c).sum(1) > .5
            W0 = W0 * c
        idx = np.nonzero(ok)[0]
        d, j = cKDTree(self.V[idx]).query(P, k=8)
        w = 1 / (d + .004) ** 2
        W = np.einsum('ij,ijk->ik', w / w.sum(1, keepdims=True), W0[idx[j]])
        # 左右をまたがない
        for a, b in (('Left', 1), ('Right', -1)):
            c = np.array([s.startswith(a) for s in self.names])
            W[:, c] *= step(P[:, 0] * b, -.012, .012)[:, None]
        W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
        return blur(P, F, W, n)

    def digits(self, P, F):
        """手の面に、指ごとの重みを付ける"""
        out = np.zeros((len(P), len(self.names)))
        _, first, inv = np.unique(np.round(P, 6), axis=0, return_index=True, return_inverse=True)
        inv = inv.ravel()
        for s, m in (('Left', 1), ('Right', -1)):
            mine = P[first][:, 0] * m > 0
            f = inv[F]
            f = f[mine[f].all(1)]
            used, g = np.unique(f, return_inverse=True)
            rows = [r for r in self.rows if r[0].startswith(s) and any(k in r[0] for k in ('LowerArm', 'Hand', *DIGITS))]
            W = heat(P[first][used], g.reshape(-1, 3), rows)
            lost = W.sum(1) < 1e-4
            if lost.any():
                W[lost] = W[~lost][cKDTree(P[first][used][~lost]).query(P[first][used][lost])[1]]
            full = np.zeros((len(first), len(self.names)))
            full[np.ix_(used, [self.i(r[0]) for r in rows])] = W
            out += full[inv] * (P[:, 0] * m > 0)[:, None]
        return norm(blur(P, F, out / np.maximum(out.sum(1, keepdims=True), 1e-9), 1))

    def skirt(self, P, W):
        """腰から下の布を、向きの近い裾の骨 2 本へ"""
        top, low = WAIST['hold']
        a0, a1 = WAIST['arm']
        # 裾のすぐ横に手があっても、腕には付けない
        arm = np.array([any(k in n for k in ('Arm', 'Hand', 'Shoulder')) for n in self.names])
        m = step(-P[:, 1], -a1, -a0) * (W[:, arm].sum(1))
        W = W * np.where(arm, 1 - step(-P[:, 1], -a1, -a0)[:, None], 1)
        W[:, self.i('Hips')] += m
        th = np.degrees(np.arctan2(P[:, 0] / 1.15, P[:, 2] - WAIST['z'])) % 360
        ang = np.array([d % 360 for _, d in SKIRT])
        o = np.argsort(ang)
        a = np.r_[ang[o], ang[o[0]] + 360]
        t = np.where(th < a[0], th + 360, th)
        k = np.clip(np.searchsorted(a, t, side='right') - 1, 0, len(o) - 1)
        u = step(t, a[k], a[k + 1])
        S = np.zeros_like(W)
        id_ = np.array([self.i(SKIRT[q][0]) for q in o])
        r = np.arange(len(P))
        S[r, id_[k]] += 1 - u
        S[r, id_[(k + 1) % len(o)]] += u
        m = step(-P[:, 1], -top, -low)[:, None]
        H = W * (1 - m)
        # 裾のつけ根は、脚ではなく腰に付ける
        for s in ('LeftUpperLeg', 'RightUpperLeg'):
            self.move(H, s, 'Hips')
        return H + S * m
