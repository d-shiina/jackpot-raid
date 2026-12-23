"""頭の肌を、中心からの距離の地図として作り直す。

元のモデルの肌の点はそのまま通り、目・まゆ・絆創膏・髪の下のような使えない所は、まわりからなめらかに張る。
座標は glTF（x = キャラの左、y = 上、z = 前）、全高 1.0。
"""
import numpy as np
import scipy.sparse as sp
from scipy import ndimage
from scipy.sparse.linalg import spsolve

CENTER = np.array([0., .835, -.004])
NA, NE = 256, 160            # 横（向き）と縦（高さの角度）
FACE_Y = (.738, .134)        # 顔の画像の下端の高さと、縦の長さ


def angles(P):
    d = P - CENTER
    r = np.linalg.norm(d, axis=1)
    return np.arctan2(d[:, 0], d[:, 2]), np.arcsin(np.clip(d[:, 1] / r, -1, 1)), r


def index(az, el):
    return (az / (2 * np.pi) + .5) * NA, (el / np.pi + .5) * NE - .5


def usable(P):
    """元の形をそのまま使ってよい肌。目・まゆ・絆創膏・耳のまわりは外す"""
    x, y, z = abs(P[:, 0]), P[:, 1], P[:, 2]
    eye = ((x - .047) / .036) ** 2 + ((y - .806) / .028) ** 2 < 1
    brow = (x > .006) & (x < .080) & (y > .822) & (y < .856)
    plaster = (x < .030) & (y > .772 - .1 * x) & (y < .799)
    ear = (x > .072) & (z < .036)
    return ~((eye | brow | plaster) & (z > .04)) & ~ear


def solve(P, weight, lid, stiff=2.0):
    """P: 使える肌の点、weight: 点の重み、lid: 髪の表面の点（肌はこれより内側に入る）"""
    az, el, r = angles(P)
    i, j = index(az, el)
    k = (np.floor(j).astype(int).clip(0, NE - 1)) * NA + np.floor(i).astype(int) % NA
    n = NA * NE
    w = np.bincount(k, weight, n)
    v = np.bincount(k, weight * r, n) / np.maximum(w, 1e-12)
    w = np.minimum(w / np.median(w[w > 0]), 1.) * 4
    # 髪の下は、髪の表面の内側をなめらかに通す
    az, el, h = angles(lid)
    i, j = index(az, el)
    q = np.floor(j).astype(int).clip(0, NE - 1), np.floor(i).astype(int) % NA
    low = np.full((NE, NA), np.inf)
    np.minimum.at(low, q, h)
    known = np.isfinite(low)
    low = low[tuple(ndimage.distance_transform_edt(~known, return_distances=False, return_indices=True))]
    low = ndimage.minimum_filter(low, 9, mode=('nearest', 'wrap'))
    low = ndimage.gaussian_filter(low, 9, mode=('nearest', 'wrap')) * .955
    prior = np.where(known & (w.reshape(NE, NA) == 0), .02, 0).ravel()
    # 曲がりをならす力。横の間隔は、上下の端ほど詰まる
    I = np.arange(n).reshape(NE, NA)
    e = (np.arange(NE) + .5) / NE * np.pi - np.pi / 2
    c = np.maximum(np.cos(e), .06)
    sx, sy = 2 * np.pi / NA, np.pi / NE
    rows, cols, vals = [], [], []

    def link(a, b, g):
        rows.extend([a, a]); cols.extend([b, a]); vals.extend([g, -g])
    gx = np.repeat((sy * sy / (sx * c) ** 2)[:, None], NA, 1)
    gx = np.minimum(gx, 12)
    link(I.ravel(), np.roll(I, 1, 1).ravel(), gx.ravel()); link(I.ravel(), np.roll(I, -1, 1).ravel(), gx.ravel())
    one = np.ones((NE - 1) * NA)
    link(I[1:].ravel(), I[:-1].ravel(), one); link(I[:-1].ravel(), I[1:].ravel(), one)
    turn = np.roll(I, NA // 2, 1)   # 真上と真下は、反対側の列につながる
    link(I[0], turn[0], np.ones(NA)); link(I[-1], turn[-1], np.ones(NA))
    L = sp.coo_matrix((np.concatenate(vals), (np.concatenate(rows), np.concatenate(cols))), (n, n)).tocsr()
    A = sp.diags(w + prior) + stiff * (L.T @ L)
    return spsolve(A.tocsc(), w * v + prior * low.ravel()).reshape(NE, NA)


def sample(R, P):
    az, el, r = angles(P)
    i, j = index(az, el)
    R = np.concatenate([R[:, -2:], R, R[:, :2]], 1)
    return ndimage.map_coordinates(R, [j, i - .5 + 2], order=3, mode='nearest'), r


def point(R, az, el):
    d = np.stack([np.sin(az) * np.cos(el), np.sin(el), np.cos(az) * np.cos(el)], -1).reshape(-1, 3)
    r, _ = sample(R, CENTER + d)
    return CENTER + d * r[:, None]


def mesh(R, na=132, ne=92):
    """前ほど細かい網。返り値は 頂点・法線・UV・面"""
    s = np.linspace(-1, 1, na + 1)
    az = np.pi * (s * .45 + s ** 3 * .55)
    t = np.linspace(-1, 1, ne + 1)
    el = np.pi / 2 * np.interp(t, [-1, -.80, .45, 1], [-1, -.62, .16, 1]) * .9995
    A, E = np.meshgrid(az, el)
    P = point(R, A.ravel(), E.ravel())
    h = 1.2e-2
    a = point(R, A.ravel() + h, E.ravel()) - point(R, A.ravel() - h, E.ravel())
    b = point(R, A.ravel(), np.minimum(E.ravel() + h, np.pi / 2)) - point(R, A.ravel(), np.maximum(E.ravel() - h, -np.pi / 2))
    N = np.cross(a, b)
    N /= np.maximum(np.linalg.norm(N, axis=1), 1e-15)[:, None]
    pole = abs(E.ravel()) > 1.5
    N[pole] = [0, 1, 0] * np.sign(E.ravel()[pole])[:, None]
    I = np.arange(len(P)).reshape(ne + 1, na + 1)
    q = np.stack([I[:-1, :-1], I[:-1, 1:], I[1:, 1:], I[1:, :-1]], -1).reshape(-1, 4)
    return P, N, face_uv(P), np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])


def face_uv(P):
    """顔の画像の座標（glTF の向き）。横は向き、縦は高さ。顔の外は 0〜1 をはみ出す"""
    return np.stack([np.degrees(np.arctan2(P[:, 0], P[:, 2])) / 130 + .5, 1 - (P[:, 1] - FACE_Y[0]) / FACE_Y[1]], 1)
