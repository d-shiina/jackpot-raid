"""頭の曲面。座標は正面が -Y、上が +Z、あご先がおよそ z=0、目の高さの半幅がおよそ 0.5。

形は「要の点」の表で決まる。点は眉間、鼻筋、頬のかど、あご、頭の後ろなど、顔の骨組みに
あたる場所で、頭の中心から見た向きごとの距離として滑らかにつなぐ。どの点を動かしても
面が折り重ならず、面の流れ(topology.py)の頂点の数と順番も変わらないので、
比率のつまみをそのままシェイプキーにできる。
"""
from dataclasses import dataclass, replace

import numpy as np
from scipy.interpolate import RBFInterpolator

CENTER = np.array([0., -.02, .50])


@dataclass(frozen=True)
class HeadParams:
    """顔のつまみ。"""
    marks: tuple = ()        # 面が通る要の点 (x>=0, y, z)。左右対称に使う
    smooth: float = 1e-3     # 大きいほど点のばらつきをならす
    nose: float = .012       # 鼻先の小さな突起
    nose_z: float = .320
    ridge: float = .0        # 鼻筋から口の上まで通る、正中の折れ目の高さ
    ridge_w: float = .10     # 折れ目のすその広さ
    ridge_top: float = .47   # ここから上へ消えていく
    ridge_low: float = .20   # ここから下へ消えていく
    eye_in: float = .172     # 目頭のx
    eye_out: float = .440    # 目尻のx
    eye_top: float = .568
    eye_h: float = .226
    eye_slant: float = .0  # 目尻側の上下
    eye_arch: float = .004
    eye_square: float = 3.0  # 下まぶたの角ばり
    iris_w: float = .100     # 半幅
    iris_h: float = .108
    iris_x: float = .45      # 目の中での横位置
    iris_z: float = .462
    lash_thick: float = 1.0
    lash_wing: float = .5   # 目尻の外へのはね
    lash_tail: float = .100  # 目尻から下がるまつ毛
    brow_z: float = .757
    brow_in: float = .042    # 目頭から眉頭まで
    brow_len: float = .215
    glint: tuple = (-.068, -.036, .024, .0075)  # 瞳の外にかかる光。(横, 縦, 半幅, 半高)
    pupil: tuple = (.29, .42)  # 瞳孔の大きさ(瞳に対する割合)
    brow_angle: float = .0   # +で怒り眉
    brow_thick: float = 1.0
    mouth_z: float = .153
    # 表情
    blink: float = 0.0
    smile_eye: float = 0.0
    mouth_w: float = .036
    mouth_open: float = 0.0
    mouth_smile: float = .0
    mouth_wave: float = 0.0

    def but(self, **kw):
        return replace(self, **kw)


def _dirs(a, t):
    return np.stack([np.sin(a) * np.cos(t), -np.cos(a) * np.cos(t), np.sin(t)], -1)


def _angles(v):
    return np.arctan2(v[..., 0], -v[..., 1]), np.arctan2(v[..., 2], np.hypot(v[..., 0], v[..., 1]))


class HeadSurface:
    def __init__(self, p: HeadParams):
        self.p = p
        m = np.array(p.marks, float)
        v = np.concatenate([m, m[m[:, 0] > 1e-6] * [-1, 1, 1]]) - CENTER
        r = np.linalg.norm(v, axis=1)
        self._r = RBFInterpolator(v / r[:, None], np.log(r), kernel='thin_plate_spline', smoothing=p.smooth, degree=1)

    def _at(self, a, t):
        d = _dirs(a, t)
        P = CENTER + d * np.exp(self._r(d.reshape(-1, 3))).reshape(d.shape[:-1])[..., None]
        q = np.clip(1 - np.hypot(P[..., 0] / .030, (P[..., 2] - self.p.nose_z) / .026), 0, 1) * (P[..., 1] < CENTER[1])
        P[..., 1] -= self.p.nose * q * q * (3 - 2 * q) + self._ridge(P)
        return P

    def _ridge(self, P):
        """正中の折れ目。丸い山ではなく、x=0 で面の向きが変わる。"""
        p, z = self.p, P[..., 2]
        ease = lambda k: (lambda c: c * c * (3 - 2 * c))(np.clip(k, 0, 1))
        rise = ease((p.ridge_top - z) / max(p.ridge_top - p.nose_z, 1e-3)) * ease((z - p.ridge_low) / max(p.nose_z - p.ridge_low, 1e-3))
        return p.ridge * rise * np.exp(-np.abs(P[..., 0]) / p.ridge_w) * (P[..., 1] < CENTER[1])

    def at(self, a, t, off=0.0):
        """方位 a(0=正面, +がx+側) と仰角 t(ともにラジアン) → 座標。off だけ外へ浮かせる。"""
        a, t = np.broadcast_arrays(np.asarray(a, float), np.asarray(t, float))
        P = self._at(a, t)
        if np.any(off):
            h = 4e-3
            u = self._at(a + h, t) - self._at(a - h, t)
            v = self._at(a, np.minimum(t + h, 1.57)) - self._at(a, np.maximum(t - h, -1.57))
            n = np.cross(u, v)
            n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-12
            P = P + n * np.asarray(off, float)[..., None]
        return P

    def uv(self, x, z):
        """正面から見た (x, z) → (a, t)。奥行きを、面に乗るまで動かして探す。"""
        x, z = np.broadcast_arrays(np.asarray(x, float), np.asarray(z, float))
        v = np.stack([x, np.full_like(x, -.45), z - CENTER[2]], -1)
        for _ in range(16):
            n = np.linalg.norm(v, axis=-1)
            r = np.exp(self._r((v / n[..., None]).reshape(-1, 3))).reshape(n.shape)
            # 奥行きの成分が小さい横向きの所ほど大きく動かす
            step = (r - n) * n / np.maximum(-v[..., 1], .22)
            v[..., 1] = np.clip(v[..., 1] - step * .8, -1.2, -.03)
        return _angles(v)

    def project(self, P):
        """曲面の近くにある点を、曲面の上へ戻す。"""
        return self.at(*_angles(np.asarray(P, float) - CENTER))

    def front(self, x, z, off=0.0):
        return self.at(*self.uv(x, z), off)

    def eye_curve(self, side, u, lid):
        """まぶたの線。u: 0=目頭 1=目尻。lid: +1=上 -1=下。(x, z)を返す。"""
        p = self.p
        u = np.asarray(u, float)
        c = 2 * u - 1
        top = p.eye_top + p.eye_arch * (1 - c * c) + p.eye_slant * c
        bowl = np.clip(1 - np.abs(c) ** p.eye_square, 0, 1) ** (1 / (p.eye_square * .82))
        low = top - p.eye_h * bowl
        arc = 1 - c * c
        shut = p.eye_top - p.eye_h * .52 + p.eye_slant * c + arc * (-.035 + p.smile_eye * .095)
        k = max(p.blink, p.smile_eye)
        z = top * (1 - k) + (shut + .003 * arc) * k if lid > 0 else low * (1 - k) + shut * k
        return side * (p.eye_in + (p.eye_out - p.eye_in) * u), z

    def mouth_curve(self, th):
        """口の輪郭。th: 0=右の口角から反時計回り。(x, z)"""
        p = self.p
        c, s = np.cos(th), np.sin(th)
        o = p.mouth_open
        w = p.mouth_w * (1 + .35 * o)
        curve = p.mouth_smile * .012 * (c ** 2 - .5) * (1 - .4 * o) + p.mouth_wave * .006 * (np.cos(c * np.pi) * .5 + .5)
        h = np.where(s > 0, .0020 + .010 * o, .0020 + .056 * o)
        return w * c, p.mouth_z + curve + h * np.sign(s) * np.abs(s) ** .8
