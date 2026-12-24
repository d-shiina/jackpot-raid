"""4 方向の輪郭から、内側が正の場を作る。

hull    見える輪郭だけで削る（Visual Hull）。断面は四角くなる。
round   左右の輪郭までの距離を合成して、断面を丸める。
local   部位ごとの太さから、図では見えない奥行きを推定する。
"""
import numpy as np

from .arrays import bilinear, blur, edt


def grids(views, n):
    """一番長い辺を n 分割する格子。"""
    step = 2 / n
    W, D, H = views.size
    ax = []
    for lo, L in ((-W / 2, W), (-D / 2, D), (0, H)):
        k = int(np.ceil(L / step)) + 4
        ax.append(lo + (np.arange(k) - 2 + .5) * step)
    return ax, step


def silhouettes(views, ax):
    """向かい合う 2 枚を合わせた、正面 [x, z] と側面 [y, z] の符号付き距離（単位）。内側が正。"""
    from .analyze import RES
    out = []
    for a, b, h in (("front", "back", ax[0]), ("left", "right", ax[1])):
        d = []
        for k in (a, b):
            m = views.mask[k]
            d.append((edt(m) - edt(~m)) / RES)
        sd = blur((d[0] + d[1]) / 2, 1.6)        # 画素の階段をならす
        z, hh = np.meshgrid(ax[2], h, indexing="ij")
        u, v = views.grid(a, hh, z)
        out.append(bilinear(sd, u, v).T.astype(np.float32))
    return out


def hull(sf, ss):
    return np.minimum(sf[:, None, :], ss[None, :, :])


def medial(sd, step):
    """各点が属する部位の太さ（その点を含む最大の内接円の半径）。"""
    m = sd > 0
    d = np.where(m, sd, 0)
    r = d.copy()
    # 大きい円から順に塗る。半径を段階に分ける
    top = float(d.max())
    ii, jj = np.meshgrid(np.arange(d.shape[0]), np.arange(d.shape[1]), indexing="ij")
    levels = np.geomspace(max(step, top / 60), top, 26)
    for q in levels:
        core = d >= q * .97
        if not core.any():
            continue
        near = edt(~core) * step
        hit = m & (near <= q)
        r[hit] = np.maximum(r[hit], q)
    return blur(r, 1.0) * m


def round_field(sf, ss, step, p=2.4):
    """断面を超楕円で丸める。u, v は輪郭で 1、部位の中心で 0。"""
    def norm(sd):
        r = np.maximum(medial(sd, step), step)
        return np.clip(1 - sd / r, 0, 4), r
    u, rf = norm(sf)
    v, rs = norm(ss)
    g = (u[:, None, :] ** p + v[None, :, :] ** p) ** (1 / p)
    # 距離に近い目盛りへ戻す
    return (1 - g) * np.minimum(rf[:, None, :], rs[None, :, :])


def carve(sf, ss, views, depth, ax, core=None, ease=.003):
    """輪郭と、4 方向の見える面の奥行きで削る。depth[name] は世界座標の奥行き。

    core（丸い断面のひと回り内側の場）があれば、横の図の奥行きはそこより深くは削らない。
    正面・背面と横の奥行きが食い違うと断面がひし形にやせるので、横の側を控えめにする。
    """
    # 奥行きの図で決まる面に、輪郭の側の段が重ならないよう、輪郭は ease だけゆるめる
    f = hull(sf, ss) + ease
    zz = ax[2]
    for name, d in depth.items():
        side = name in ("front", "back")
        h = ax[0] if side else ax[1]
        z, hh = np.meshgrid(zz, h, indexing="ij")
        u, v = views.grid(name, hh, z)
        s = bilinear(d, u, v).T.astype(np.float32)
        if side:
            g = ax[1][None, :, None] - s[:, None, :]
        else:
            g = ax[0][:, None, None] - s[None, :, :]
        g = g if name in ("front", "right") else -g
        if core is not None and not side:
            g = np.maximum(g, core)
        f = np.minimum(f, g)
    return f
