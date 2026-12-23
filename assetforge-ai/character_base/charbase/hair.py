"""房で作る髪。1房は、頭の丸みに沿って降りる厚みのある板で、毛先に切れ込みを入れる。"""
from dataclasses import dataclass, field

import numpy as np
from scipy.interpolate import CubicSpline, PchipInterpolator

from .surface import CENTER, HeadSurface


@dataclass
class Lock:
    """path は (方位°, 仰角°, 浮き) の列。tail は最後の点からの (外, 横, 上) のずれの列。"""
    path: list
    width: list                      # (位置0-1, 半幅) の列
    tail: list = field(default_factory=list)
    tips: int = 1                    # 毛先の数
    cut: float = .3                  # 切れ込みの深さ(長さに対する割合)
    skew: float = 0.0                # 毛先を片側へ寄せる
    bulge: float = .22               # 断面のふくらみ(半幅に対する割合)
    thick: float = .035
    gloss: tuple | None = None       # つやの帯 (始まり, 終わり)。長さに対する位置
    name: str = 'lock'


def lock_mesh(s: HeadSurface, L: Lock, nu=None, nv=26):
    nu = nu or max(8, 6 * L.tips) + 1
    q = np.array(L.path, float)
    base = s.at(np.radians(q[:, 0]), np.radians(q[:, 1]))
    c = CENTER
    out = base - c
    out /= np.linalg.norm(out, axis=1)[:, None]
    pts = base + out * q[:, 2:3]
    if L.tail:
        o = out[-1] * [1, 1, 0]
        o /= np.linalg.norm(o) + 1e-9
        side = np.array([-o[1], o[0], 0])
        for t in L.tail:
            pts = np.vstack([pts, pts[len(base) - 1] + o * t[0] + side * t[1] + [0, 0, t[2]]])
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
    cs = CubicSpline(d / d[-1], pts)
    w = np.array(L.width, float)
    wf = PchipInterpolator(w[:, 0], w[:, 1])

    def ends(u):
        if L.tips == 1:
            uc = L.skew
            r = np.where(u < uc, (uc - u) / (1 + uc), (u - uc) / (1 - uc))
        else:
            x = (u + 1) / 2 * L.tips
            r = np.abs((x - np.floor(np.minimum(x, L.tips - 1e-6))) * 2 - 1)
            r = np.clip(r - L.skew * .3, 0, 1)
        return (1 - L.cut * r ** 1.35) * (1 - .12 * np.abs(u) * (L.tips > 1))

    def surf(u, S):
        C, T = cs(S), cs(S, 1)
        T /= np.linalg.norm(T, axis=-1)[..., None] + 1e-9
        # 外向き: 頭の中心軸から離れる向きを、進行方向に直交させる
        O = C - CENTER
        O[..., 2] *= np.clip((O[..., 2]) / .5, 0, 1)
        O -= (O * T).sum(-1, keepdims=True) * T
        O /= np.linalg.norm(O, axis=-1)[..., None] + 1e-9
        B = np.cross(T, O)
        W = wf(S)[..., None]
        U = np.broadcast_to(u, S.shape)[..., None]
        return C + B * W * U + O * (W * L.bulge * (1 - U ** 2) - W * .10 * U ** 2), O

    u = np.linspace(-1, 1, nu)
    v = np.linspace(0, 1, nv) ** .9
    P0, O = surf(u, v[:, None] * ends(u)[None, :])
    tip = np.clip((1 - v[:, None] ) / .25, 0, 1)
    th = L.thick * np.sqrt(np.clip(1 - u[None, :] ** 2, 0, 1)) * tip
    P1 = P0 - O * th[..., None]
    P = np.concatenate([P0.reshape(-1, 3), P1.reshape(-1, 3)])
    F, tag = [], []
    k = nu * nv
    for j in range(nv - 1):
        for i in range(nu - 1):
            a = j * nu + i
            F.append([a, a + 1, a + nu + 1, a + nu]); tag.append('hair')
            F.append([k + a, k + a + nu, k + a + nu + 1, k + a + 1]); tag.append('hair_in')
    gloss = None
    if L.gloss:
        ug = np.linspace(-.78, .78, 15)
        zig = .5 + .5 * np.cos(ug * 9 + len(L.path) + L.path[0][0])
        s0, s1 = L.gloss
        h = (s1 - s0) * np.sqrt(np.clip(1 - (ug / .8) ** 2, 0, 1))
        a = (s0 + s1) / 2 - h * .5
        b = (s0 + s1) / 2 + h * (.12 + .5 * zig)
        g0 = np.linspace(0, 1, 5)[:, None]
        G, GO = surf(ug, a + (b - a) * g0)
        n = len(ug)
        gloss = ((G + GO * .0035).reshape(-1, 3),
                 [[j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i] for j in range(4) for i in range(n - 1)])
    return P, F, tag, gloss


@dataclass
class Shell:
    """横から後ろをひと続きに包む髪。房の境に溝を彫り、毛先だけを房に分ける。すき間が出ない。

    tufts は (境目の方位°, …)。房 i は tufts[i]〜tufts[i+1]。
    """
    tufts: list
    path: list                       # (仰角°, 浮き) の列。頭頂から下へ
    tail: list = field(default_factory=list)  # 最後の点からの (外, 上) のずれの列
    cut: float = .22
    groove: float = .035
    lengths: list | None = None      # 房ごとの長さの倍率
    skews: list | None = None
    thick: float = .03


def shell_mesh(s: HeadSurface, L: Shell, per=9, nv=30):
    P0, O0 = [], []
    v = np.linspace(0, 1, nv)
    m = len(L.tufts) - 1
    for i in range(m):
        a0, a1 = L.tufts[i], L.tufts[i + 1]
        ln = L.lengths[i % len(L.lengths)] if L.lengths else 1.
        sk = L.skews[i % len(L.skews)] if L.skews else 0.
        for u in np.linspace(-1, 1, per):
            a = np.radians((a0 + a1) / 2 + (a1 - a0) / 2 * u)
            q = np.array(L.path, float)
            b = s.at(np.full(len(q), a), np.radians(q[:, 0]))
            o = b - CENTER
            o /= np.linalg.norm(o, axis=1)[:, None]
            p = b + o * q[:, 1:2]
            h = np.array([np.sin(a), -np.cos(a), 0])
            for out, up in L.tail:
                p = np.vstack([p, p[len(b) - 1] + h * out + [0, 0, up]])
            d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
            r = (sk - u) / (1 + sk) if u < sk else (u - sk) / (1 - sk)
            # 溝は頭頂で消え、毛先ほど深い。毛先は房の境で短くなる
            S = v * ln * (1 - L.cut * r ** 1.4)
            c = PchipInterpolator(d / d[-1], p, extrapolate=True)(S)
            w = np.linspace(0, 1, nv)[:, None]
            o = c - CENTER
            o[:, 2] *= np.clip(o[:, 2] / .5, 0, 1)
            o /= np.linalg.norm(o, axis=1)[:, None] + 1e-9
            P0.append(c - o * L.groove * np.abs(u) ** 3 * np.clip(w * 2.2 - .15, 0, 1))
            O0.append(o)
    P0, O0 = np.array(P0), np.array(O0)
    nu = len(P0)
    tip = np.clip((1 - v) / .2, .05, 1)[None, :, None]
    P1 = P0 - O0 * L.thick * tip
    P = np.concatenate([P0.reshape(-1, 3), P1.reshape(-1, 3)])
    F, tag, n = [], [], nu * nv
    for i in range(nu - 1):
        for j in range(nv - 1):
            k = i * nv + j
            F += [[k, k + 1, k + nv + 1, k + nv], [n + k, n + k + nv, n + k + nv + 1, n + k + 1]]
            tag += ['hair', 'hair_in']
    return P, F, tag


@dataclass
class Panel:
    """左右のふちの線で形を決める房。ふちは 3次元の点の列で、上から毛先へ向かう。

    end は毛先の形で、(横位置 -1..1, 長さの倍率) の列。割れ目やとがりを直接描ける。
    tone='shade' は、房の裏や重なりの奥に見える影色の面。
    """
    left: list
    right: list
    end: tuple = ((-1, 1.), (1, 1.))
    bulge: float = .10
    thick: float = .02
    tone: str = 'lit'
    cast: bool = True


def panel_mesh(L: Panel, nv=30):
    def curve(p):
        p = np.asarray(p, float)
        d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
        return PchipInterpolator(d / d[-1], p, extrapolate=True)
    a, b = curve(L.left), curve(L.right)
    e = np.array(L.end, float)
    u = np.unique(np.round(np.concatenate([np.linspace(-1, 1, 13), e[:, 0]]), 5))
    S = np.linspace(0, 1, nv)[:, None] * np.interp(u, e[:, 0], e[:, 1])[None]
    k = ((u + 1) / 2)[None, :, None]
    A, B = a(S), b(S)
    P = A * (1 - k) + B * k
    O = np.cross(B - A, np.gradient(P, axis=0))
    O /= np.linalg.norm(O, axis=-1)[..., None] + 1e-9
    O[O[..., 1] > 0] *= -1
    w = np.linalg.norm(B - A, axis=-1)[..., None]
    arch = (1 - u ** 2)[None, :, None]
    P0 = P + O * w * L.bulge * arch
    P1 = P0 - O * L.thick * arch - O * 1e-4
    nu, n = len(u), len(u) * nv
    F = []
    for j in range(nv - 1):
        for i in range(nu - 1):
            q = j * nu + i
            F.append([q, q + 1, q + nu + 1, q + nu][::-1])
            F.append([n + q, n + q + 1, n + q + nu + 1, n + q + nu])
    return np.concatenate([P0.reshape(-1, 3), P1.reshape(-1, 3)]), F


def cap_mesh(s: HeadSurface, off=.012, low=-54, front=66):
    """地肌を隠す下地。生え際は前だけ高くする。"""
    a = np.radians(np.arange(-180, 180, 10))
    n = len(a)
    f = (np.cos(a) + 1) / 2
    lo = np.radians(low + (front - low) * f ** 1.1)
    P = []
    m = 9
    for t in np.linspace(0, 1, m):
        e = lo + (np.radians(88) - lo) * t
        q = s.at(a, e)
        o = q - CENTER
        o /= np.linalg.norm(o, axis=1)[:, None]
        P += list(q + o * off)
    F = []
    for j in range(m - 1):
        for i in range(n):
            F.append([j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i])
    F.append([(m - 1) * n + i for i in range(n)])
    return np.array(P), F, ['hair_in'] * len(F)


def braid_mesh(s: HeadSurface, side, n=7):
    """横に垂らす三つ編み。しずく形のふくらみを左右交互に重ねる。(編み, 留め具, 毛先)を返す。"""
    top = s.at(np.radians(side * 60), np.radians(-14)) + [side * .055, -.075, 0]
    th = np.linspace(0, 2 * np.pi, 12, endpoint=False)

    def blob(c, r, h, tilt):
        P, F = [], []
        ts = np.linspace(0, 1, 9)
        for t in ts:
            k = np.sin(np.pi * t ** .8) ** .8 * r + .0005
            x, y, z = k * np.cos(th), k * .85 * np.sin(th), np.full(12, (.5 - t) * h)
            P.append(np.stack([c[0] + x * np.cos(tilt) + z * np.sin(tilt), c[1] + y, c[2] - x * np.sin(tilt) + z * np.cos(tilt)], -1))
        for j in range(8):
            for i in range(12):
                F.append([j * 12 + i, (j + 1) * 12 + i, (j + 1) * 12 + (i + 1) % 12, j * 12 + (i + 1) % 12])
        return np.concatenate(P), F

    blobs = []
    for i in range(n):
        d = 1 if i % 2 else -1
        r = .040 * (1 - .035 * i)
        blobs.append(blob(top + [d * r * .42, 0, -.050 * i], r, .105, d * .62))
    e = top + [0, 0, -.050 * n - .004]
    return blobs, blob(e, .027, .034, 0), blob(e + [0, 0, -.062], .032, .115, 0)
