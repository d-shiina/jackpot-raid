"""服の下に入る素体。関節の位置と太さの表から、なめらかにつながった 1 枚の体を作る。

体は左右対称で、x ≥ 0 の側だけ計算して折り返す。手だけは元のモデルの形を写す。
座標は glTF（x = キャラの左、y = 上、z = 前）、全高 1.0。
"""
import numpy as np
from scipy.interpolate import CubicSpline, PchipInterpolator
from scipy.spatial import cKDTree

# 関節（左側）
JOINTS = {
    'hips': (0, .430, .020), 'spine': (0, .485, .022), 'chest': (0, .555, .022), 'neck': (0, .680, .012), 'head': (0, .728, .012),
    'shoulder': (.022, .645, .014), 'upper_arm': (.084, .648, .012), 'lower_arm': (.155, .560, .011), 'hand': (.219, .461, .025),
    'upper_leg': (.050, .410, .018), 'lower_leg': (.096, .232, .012), 'foot': (.115, .078, .002), 'toe': (.133, .022, .066), 'toe_end': (.146, .020, .110),
}
# 胴: 高さ, 横の半幅, 前後の中心, 前後の半幅
TRUNK = np.array([
    (.355, .030, .018, .030), (.375, .062, .018, .046), (.400, .076, .017, .057), (.430, .0775, .018, .058), (.465, .071, .021, .054),
    (.500, .0655, .023, .051), (.535, .067, .024, .052), (.570, .071, .023, .054), (.605, .0735, .020, .052), (.635, .068, .016, .044),
    (.655, .054, .013, .037), (.672, .043, .012, .035), (.690, .0350, .011, .032), (.715, .032, .010, .031), (.760, .032, .008, .031)])
# 手足: 通る点と太さ。前後のつぶしは 1 で丸、小さいほど平たい
TUBES = [
    ([(.050, .632, .013, .036), (.082, .641, .012, .0345), (.104, .619, .013, .029), (.126, .597, .014, .0252), (.142, .577, .013, .0226), (.155, .560, .011, .0216),
      (.166, .543, .013, .0238), (.178, .525, .015, .0245), (.198, .495, .020, .0218), (.215, .468, .025, .0192), (.226, .450, .029, .0186), (.236, .436, .032, .0180)], 1.),   # 腕
    ([(.044, .415, .017, .046), (.052, .385, .016, .0485), (.066, .335, .015, .045), (.082, .280, .014, .039), (.096, .232, .013, .0345), (.102, .195, .007, .0335),
      (.107, .160, .003, .0320), (.112, .115, .001, .0255), (.115, .078, .000, .0220), (.116, .055, -.002, .0230), (.117, .032, -.008, .0255)], 1.),  # 脚
    ([(.116, .052, .000, .0235), (.122, .040, .030, .0240), (.130, .029, .060, .0230), (.138, .023, .085, .0195), (.142, .020, .097, .0165)], 1.),   # 足
]


# 手の形を写し取る箱（左手）
HAND_BOX = (.195, .325, -.035), (.298, .50, .11)


def use(joints, trunk, tubes, hand_box):
    """別のキャラの体つきに切り替える"""
    global TRUNK, TUBES, HAND_BOX
    JOINTS.clear()
    JOINTS.update(joints)
    TRUNK, TUBES, HAND_BOX = np.array(trunk), tubes, hand_box


def capsule(P, a, b, r0, r1, flat):
    s = np.array([1, 1, 1 / flat], np.float32)
    q, d = (P - a) * s, (b - a) * s
    t = np.clip(q @ d / (d @ d), 0, 1)
    return np.linalg.norm(q - t[:, None] * d, axis=1) - (r0 + (r1 - r0) * t)


def soft_min(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def trunk(P):
    y = P[:, 1]
    a, c, b = [PchipInterpolator(TRUNK[:, 0], TRUNK[:, k])(np.clip(y, TRUNK[0, 0], TRUNK[-1, 0])).astype(np.float32) for k in (1, 2, 3)]
    # 角の少し張った楕円。断面が箱に近いほど胴らしい
    n = 2.3
    q = (abs(P[:, 0] / a) ** n + abs((P[:, 2] - c) / b) ** n) ** (1 / n)
    d = (q - 1) * np.minimum(a, b)
    return np.maximum(d, np.maximum(TRUNK[0, 0] - y, y - TRUNK[-1, 0]))


def tube(P, pts, flat, n=28):
    T = np.array(pts)
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(T[:, :3], axis=0), axis=1))]
    u = np.linspace(0, s[-1], n)
    X = np.c_[CubicSpline(s, T[:, :3])(u), PchipInterpolator(s, T[:, 3])(u)].astype(np.float32)
    d = np.full(len(P), .05, np.float32)
    m = .05
    near = ((P > X[:, :3].min(0) - m - .03) & (P < X[:, :3].max(0) + m + .03)).all(1)
    if near.any():
        Q, e = P[near], d[near]
        for a, b in zip(X[:-1], X[1:]):
            e = np.minimum(e, capsule(Q, a[:3], b[:3], a[3], b[3], flat))
        d[near] = e
    return d


def field(P):
    arm, leg, foot = [tube(P, *t) for t in TUBES]
    leg = soft_min(leg, foot, .012)
    d = soft_min(trunk(P), leg, .010)
    d = soft_min(d, arm, .016)
    # 足の裏は平ら
    return np.maximum(d, .003 - P[:, 1])


def hand_field(P, tri, normal):
    """手の面（三角形の頂点と法線）からの、符号つきの距離"""
    n = 6
    i, j = np.array([(i, j) for i in range(n + 1) for j in range(n + 1 - i)]).T
    B = np.stack([i, j, n - i - j], 1) / n
    X = np.einsum('pk,fkc->fpc', B, tri).reshape(-1, 3)
    N = np.repeat(normal, len(B), 0)
    d, k = cKDTree(X).query(P, 6, distance_upper_bound=.02, workers=-1)
    ok = np.isfinite(d)
    k = np.where(ok, k, 0)
    v = P[:, None] - X[k]
    d = np.where(ok, d, 1.)
    w = np.where(ok, 1 / (d + 2e-4) ** 2, 0)
    s = (np.einsum('pkc,pkc->pk', v, N[k]) * w).sum(1) / np.maximum(w.sum(1), 1e-12)
    return np.where(ok[:, 0], np.where(abs(s) < .003, s, np.sign(s) * d[:, 0]), .02)


def surface(hand=None, step=.0016):
    """hand: 左手の (三角形, 面の法線)。返り値は体全体の頂点と面"""
    from skimage.measure import marching_cubes
    lo, hi = np.array([-.006, -.004, -.075]), np.array([.300, .742, .145])
    n = np.ceil((hi - lo) / step).astype(int)
    ax = [np.arange(k, dtype=np.float32) * np.float32(step) + np.float32(l) for k, l in zip(n, lo)]
    vol = np.empty(n, np.float32)
    zz = np.stack(np.meshgrid(ax[1], ax[2], indexing='ij'), -1).reshape(-1, 2)
    for i, x in enumerate(ax[0]):
        P = np.c_[np.full(len(zz), abs(x), np.float32), zz]
        vol[i] = field(P).reshape(n[1:])
    if hand is not None:
        a, b = np.array(JOINTS['lower_arm']), np.array(JOINTS['hand'])
        axis = (b - a) / np.linalg.norm(b - a)
        box = HAND_BOX
        s = [slice(*np.searchsorted(ax[k], [box[0][k], box[1][k]])) for k in range(3)]
        P = np.stack(np.meshgrid(*[ax[k][s[k]] for k in range(3)], indexing='ij'), -1).reshape(-1, 3)
        h = hand_field(P, *hand)
        # 手首で、腕から手へ少しずつ乗り換える
        t = np.clip(((P - b) @ axis - .001) / .016, 0, 1)
        t = (t * t * (3 - 2 * t)).astype(np.float32)
        old = vol[s[0], s[1], s[2]]
        t, h = t.reshape(old.shape), h.astype(np.float32).reshape(old.shape)
        vol[s[0], s[1], s[2]] = np.where(t > 0, np.where(t < 1, old * (1 - t) + h * t, h), old)
    V, F, _, _ = marching_cubes(vol, 0., spacing=(step,) * 3)
    V = V + lo
    # 左右の面を x = 0 で合わせる
    keep = (V[F][:, :, 0] > -step * .5).all(1)
    F = F[keep]
    used, F = np.unique(F, return_inverse=True)
    V, F = V[used], F.reshape(-1, 3)
    V[abs(V[:, 0]) < step * .75, 0] = 0
    mid = V[:, 0] == 0
    k = np.where(mid, np.arange(len(V)), len(V) + np.cumsum(~mid) - 1)
    V2 = np.concatenate([V, V[~mid] * [-1, 1, 1]])
    F = np.concatenate([F, k[F][:, ::-1]])
    return V2, F[(np.diff(np.sort(F, 1), axis=1) > 0).all(1)]


def light(V, F, target=22000):
    """面の段をならして軽くする。返り値は 点・面・法線"""
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new('b')
    me.from_pydata(V.tolist(), [], F.tolist())
    me.validate()
    o = bpy.data.objects.new('b', me)
    bpy.context.collection.objects.link(o)
    s = o.modifiers.new('s', 'SMOOTH')
    s.factor, s.iterations = .5, 4
    d = o.modifiers.new('d', 'DECIMATE')
    d.ratio, d.use_symmetry, d.symmetry_axis = target / len(F), True, 'X'
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    return (np.array([v.co for v in e.vertices]), np.array([f.vertices[:] for f in e.polygons]), np.array([v.normal for v in e.vertices]))
