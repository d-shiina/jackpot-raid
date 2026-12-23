"""つむじから流れる、立体の毛束。

髪型は「毛先をどこに置くか」の表で決める。毛束はつむじを出て、頭からの浮きを保ちながら
毛先の向きへ進み、最後だけ頭から離れて毛先の点へ届く。断面は外へふくらんだレンズ形で、
内側は別の色にする。どの向きから見ても面があるので、横と後ろも同じやり方で作れる。
"""
from dataclasses import dataclass

import numpy as np

from .surface import CENTER, HeadSurface, _angles


@dataclass
class Tuft:
    tip: tuple                  # 毛先の座標
    width: float = .13          # いちばん太い所の半幅
    loft: float = .10           # 頭からの浮き
    start: float = .04          # つむじから毛先までのうち、生え始める位置
    bend: float = 0.            # 途中を横へふくらませる量(ラジアン)
    bulge: float = .34          # 断面のふくらみ / 半幅
    back: float = .35           # 内側のふくらみ / 外側のふくらみ
    belly: float = .52          # いちばん太い位置
    curl: float = .5            # 毛先の点へ向かい始める位置


def _unit(v):
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-9)


def tuft_mesh(s: HeadSurface, whorl, L: Tuft, nv=22, nu=7):
    """返り値は (頂点, 面, 外側の頂点の数)。whorl はつむじの向き(頭の中心から)。"""
    a, b = _unit(np.asarray(whorl, float)), _unit(np.asarray(L.tip, float) - CENTER)
    ang = np.arccos(np.clip(a @ b, -1, 1))
    axis = _unit(np.cross(a, b))
    t = np.linspace(0, 1, nv)
    k = L.start + (1 - L.start) * t
    d = (np.sin((1 - k) * ang)[:, None] * a + np.sin(k * ang)[:, None] * b) / max(np.sin(ang), 1e-6)
    d = _unit(d + axis * (L.bend * np.sin(np.pi * t))[:, None])
    r = np.linalg.norm(s.at(*_angles(d)) - CENTER, axis=1)
    rise = np.clip(t / .35, 0, 1)
    P = CENTER + d * (r + L.loft * (.35 + .65 * rise * (2 - rise)))[:, None]
    e = np.clip((t - L.curl) / (1 - L.curl), 0, 1)[:, None]
    P = P + (np.asarray(L.tip) - P[-1]) * e * e * (3 - 2 * e) ** .5
    T = _unit(np.gradient(P, axis=0))
    N = _unit(d - (d * T).sum(1, keepdims=True) * T)
    B = np.cross(T, N)
    m = L.belly
    w = np.where(t < m, .45 + .55 * np.sin(np.clip(t / m, 0, 1) * np.pi / 2), np.clip(1 - np.clip((t - m) / (1 - m), 0, 1) ** 1.7, 0, 1) ** .95)
    w = (L.width * w)[:, None, None]
    u = np.linspace(-1, 1, nu)[None, :, None]
    edge = P[:, None] + B[:, None] * u * w
    outer = edge + N[:, None] * L.bulge * w * (1 - u * u)
    inner = edge - N[:, None] * L.bulge * L.back * w * (1 - u * u)
    V = np.concatenate([outer.reshape(-1, 3), inner.reshape(-1, 3)])
    F, n = [], nv * nu
    for i in range(nv - 1):
        for j in range(nu - 1):
            q = [i * nu + j, i * nu + j + 1, (i + 1) * nu + j + 1, (i + 1) * nu + j]
            F.append(q)
            F.append([n + v for v in q[::-1]])
    return V, F, n


def ring(s: HeadSurface, z, az, lift, jitter=0., seed=0):
    """高さ z で頭を一周する毛先の点。az は度(0=正面)、lift は頭からの離れ。"""
    g = np.random.default_rng(seed)
    out = []
    for a in az:
        a = np.radians(a + g.uniform(-1, 1) * jitter)
        zz = z + g.uniform(-1, 1) * jitter * .006
        t = 0.
        for _ in range(12):
            p = s.at(a, t)
            t += (zz - p[2]) / max(np.linalg.norm(p - CENTER), .3)
            t = np.clip(t, -1.4, 1.5)
        p = s.at(a, t)
        o = _unit(np.array([np.sin(a), -np.cos(a), .15]))
        out.append(tuple(p + o * lift * (1 + g.uniform(-.25, .25))))
    return out
