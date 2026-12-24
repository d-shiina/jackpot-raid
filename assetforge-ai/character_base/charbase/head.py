"""頭の肌を、中心からの距離の地図として作り直す。

元のモデルの肌の点はそのまま通り、目・まゆ・絆創膏・髪の下のような使えない所は、まわりからなめらかに張る。
座標は glTF（x = キャラの左、y = 上、z = 前）、全高 1.0。
"""
import os

import numpy as np
import scipy.sparse as sp
from scipy import ndimage
from scipy.sparse.linalg import spsolve

from . import facepaint

CENTER = np.array([0., .835, -.004])
EYES = (.047, .806, .036, .028)      # 目の まん中（横, 高さ）と、外す範囲の半径
EARS = (.066, .014, .796, .026, .040)  # 耳の箱: 横の下限, 奥行きと高さのまん中, その半分の大きさ
FACE = facepaint
NA, NE = 256, 160            # 横（向き）と縦（高さの角度）
FACE_Y = (.738, .134)        # 顔の画像の下端の高さと、縦の長さ


def use(face, center, face_y, eyes, ears):
    """別のキャラの頭に切り替える。face は顔の絵の寸法を持つモジュール"""
    global FACE, CENTER, FACE_Y, EYES, EARS
    FACE, CENTER, FACE_Y, EYES, EARS = face, np.array(center, float), face_y, eyes, ears


def angles(P):
    d = P - CENTER
    r = np.linalg.norm(d, axis=1)
    return np.arctan2(d[:, 0], d[:, 2]), np.arcsin(np.clip(d[:, 1] / r, -1, 1)), r


def index(az, el):
    return (az / (2 * np.pi) + .5) * NA, (el / np.pi + .5) * NE - .5


def ear_zone(P):
    """耳を囲む箱の中心からの遠さ。1 より小さい所が耳"""
    x, z, y, rz, ry = EARS
    return np.where(abs(P[:, 0]) > x - .006, np.maximum(abs(P[:, 2] - z) / rz, abs(P[:, 1] - y) / ry), 9.)


def brows(P, wide=26):
    """盛り上がったまゆと、そのふち"""
    u = face_uv(P) * [2048, 1024]
    a, b = np.array(FACE.BROW_TOP), np.array(FACE.BROW_LOW[::-1])
    out = np.zeros(len(P), bool)
    for x in (u[:, 0], 2 * FACE.MIRROR - u[:, 0]):
        x = x - FACE.O[0]
        out |= (x > a[0, 0] - wide) & (x < a[-1, 0] + wide) & (u[:, 1] > np.interp(x, *a.T) - wide) & (u[:, 1] < np.interp(x, *b.T) + wide)
    return out & (P[:, 2] > .02)


def usable(P):
    """元の形をそのまま使ってよい肌。目・まゆ・絆創膏・耳のまわりは外す"""
    x, y, z = abs(P[:, 0]), P[:, 1], P[:, 2]
    eye = ((x - EYES[0]) / EYES[2]) ** 2 + ((y - EYES[1]) / EYES[3]) ** 2 < 1
    brow = brows(P)
    ear = (x > EARS[0]) & (ear_zone(P) < .88)
    return ~((eye | brow) & (z > .04)) & ~ear & ~rim(P)


def taped(P):
    """絆創膏の、まん中の線からの近さ。(横の位置 -1〜1, 縦の位置 -1〜1)"""
    u = face_uv(P) * [2048, 1024]
    t = (u[:, 0] - FACE.TAPE_X) / FACE.TAPE_HALF
    top, low = FACE.tape_edges(t)
    return t, (2 * u[:, 1] - top - low) / (low - top)


def rim(P):
    """元のモデルの、絆創膏のふち。段になっているので使わない"""
    if not hasattr(FACE, 'TAPE_X'):
        return np.zeros(len(P), bool)
    t, v = taped(P)
    out = (abs(t) < 1.10) & (abs(v) < 1.30)
    return out & ~((abs(t) < .84) & (abs(v) < .66)) & (P[:, 2] > .04)


def peel(P, thick=.0014):
    """元のモデルの絆創膏の面を、下の肌の高さへ下げる"""
    if not hasattr(FACE, 'TAPE_X'):
        return P
    t, v = taped(P)
    on = (abs(t) < .84) & (abs(v) < .66) & (P[:, 2] > .04)
    d = P - CENTER
    return P - d / np.linalg.norm(d, axis=1)[:, None] * (on * thick)[:, None]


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


def borrow_jaw(R, high=.780, low=.752):
    """少女の頬から顎の形（jaw.npy。少年の目の高さと横幅に合わせてある）に差し替える。目・鼻・口の所は元のまま"""
    J = np.load(os.path.join(os.path.dirname(__file__), 'jaw.npy'))
    az, el = (np.arange(NA) + .5) / NA * 2 * np.pi - np.pi, (np.arange(NE) + .5) / NE * np.pi - np.pi / 2
    A, E = np.meshgrid(az, el)
    J = np.concatenate([J, J[:, :1]], 1)
    at = [((E + np.pi / 2) / np.pi * 80 - .5).clip(0, len(J) - 1).ravel(), ((np.arange(NA)[None] + .5) / 2 + 0 * E).ravel()]
    J = ndimage.map_coordinates(J, at, order=1).reshape(NE, NA)
    J = ndimage.gaussian_filter(J, 1.2, mode=('nearest', 'wrap'))
    y = CENTER[1] + R * np.sin(E)
    front = np.exp(-(A / .55) ** 4) * .012          # 口のまわりは、もう少し下から
    ear = np.clip((abs(A) - .75) / .5, 0, 1) * .024      # 耳たぶの下は、元の面とのつなぎ目が出ないように下から
    t = np.clip((high - front - ear - y) / (high - low), 0, 1)
    R = R + (J - R) * (t * t * (3 - 2 * t))
    # 耳の下から顎の付け根は、段やくぼみが残らないように広くならす
    side = np.clip((abs(A) - .60) / .40, 0, 1) * np.clip((.792 - y) / .018, 0, 1)
    side = side * side * (3 - 2 * side) * np.clip((1.75 - abs(A)) / .40, 0, 1)      # 耳の後ろは、髪から肌が出ないように元のまま
    for _ in range(3):
        R = R + (ndimage.gaussian_filter(R, (6, 9), mode=('nearest', 'wrap')) - R) * side
    return R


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
    uv = face_uv(P)
    # あごの線を、絵の輪郭まで持ち上げる
    front = np.clip((P[:, 2] + .01) / .04, 0, 1)
    P[:, 0] *= 1 - (1 - np.interp(P[:, 1], *FACE.JAW)) * front
    P[:, 1] += np.interp(P[:, 1], *FACE.CHIN) * front
    # あごの下へ回る面の向きを起こす。丸い玉のような濃い陰の帯を作らない
    low = np.clip(-N[:, 1] / .8, 0, 1) * front
    N = N + np.stack([0 * low, low * .55, low * .12], 1)
    N /= np.linalg.norm(N, axis=1)[:, None]
    return P, N, uv, np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])


def under(P, N, neck_y, na=132, ne=92):
    """顎の下を作り直す。元のモデルの顎の下は、首の跡が残って波打っているので、顎の線から首の付け根まで 1 本の曲線で結ぶ。
    neck_y は首の付け根の高さ。返り値は 頂点・法線・（影の濃さ, 開け具合）。影は、上を向いたときに顎の線を見せる"""
    n = na + 1
    G = P.reshape(ne + 1, n, 3).copy()
    az = np.pi * ((s := np.linspace(-1, 1, n)) * .45 + s ** 3 * .55)
    C = np.array([CENTER[0], CENTER[2]])
    rho = np.linalg.norm(G[:, :, [0, 2]] - C, axis=2)
    y = G[:, :, 1]
    slope = np.gradient(y, axis=0) / np.maximum(np.gradient(rho, axis=0), 1e-6)     # 下へ向かって回り込む所の傾き
    J = np.zeros((n, 2))
    for i in range(n):
        k = ne // 2
        while k > 4 and not (rho[k, i] > .04 and np.gradient(rho[:, i])[k] > 0 and slope[k, i] < 1.0 and y[k, i] < CENTER[1] - .04):
            k -= 1
        J[i] = rho[k, i], y[k, i]
    J = ndimage.gaussian_filter1d(np.r_[J[:-1], J[:1]], 5, axis=0, mode='wrap')
    root = .030
    w = 1 - np.clip((abs(az) - 1.35) / .75, 0, 1)
    w = w * w * (3 - 2 * w)
    shade = np.zeros_like(y)
    for i in range(n):
        r0, y0 = J[i]
        t = np.clip((r0 - rho[:, i]) / (r0 - root), 0, 1)
        lead = -.40 * (r0 - root)                 # 顎の先は、少し下へ回ってから首へ向かう
        rise = neck_y - y0
        curve = y0 + rise * t * t * (3 - 2 * t) + lead * t * (1 - t) ** 2
        low = (rho[:, i] < r0) & (y[:, i] < y0 + .01)
        y[:, i] = np.where(low, y[:, i] + (curve - y[:, i]) * w[i], y[:, i])
        shade[:, i] = np.where(low, np.clip((r0 - rho[:, i] - .002) / .016, 0, 1), 0) * w[i]
    # 首の中に隠れる、まん中の点。後ろの列も同じ高さに集めて、すき間を作らない
    t = np.clip((rho - .020) / .025, 0, 1)
    y += (neck_y - y) * (1 - t * t * (3 - 2 * t)) * (1 - w) * (y < neck_y)
    # 顎の線の角を、少しだけ丸める
    soft = ndimage.gaussian_filter(y, (1.0, 1.2), mode='nearest')
    near = np.exp(-((rho - J[None, :, 0]) / .010) ** 2) * (y < J[None, :, 1] + .012) * w
    y += (soft - y) * near
    V = G.reshape(-1, 3)
    a = np.gradient(G, axis=1).reshape(-1, 3)
    b = np.gradient(G, axis=0).reshape(-1, 3)
    M = np.cross(a, b)
    M /= np.maximum(np.linalg.norm(M, axis=1), 1e-12)[:, None]
    M = np.where((M * (V - CENTER)).sum(1)[:, None] < 0, -M, M)
    M[:n] = [0, -1, 0]
    moved = np.clip(np.linalg.norm(V - P, axis=1) / .0008, 0, 1)
    moved = ndimage.maximum_filter(moved.reshape(-1, n), 3).ravel()
    N = N + (M - N) * moved[:, None]
    # 影の中は向きをそろえて、1 枚の面として落ち着かせる
    flat = shade.ravel()[:, None] * .92
    N = N * (1 - flat) + np.array([0, -1, .10]) * flat
    N /= np.linalg.norm(N, axis=1)[:, None]
    # 首と同じ暗さの 1 つの影にする。明るさに差があると、もう 1 つの顎に見える
    return V, N, np.stack([shade.ravel(), 1 - .50 * shade.ravel()], 1)


def face_uv(P):
    """顔の画像の座標（glTF の向き）。横は向き、縦は高さ。顔の外は 0〜1 をはみ出す"""
    return np.stack([np.degrees(np.arctan2(P[:, 0], P[:, 2])) / 130 + .5, 1 - (P[:, 1] - FACE_Y[0]) / FACE_Y[1]], 1)


def on_face(R, u):
    """顔の画像の画素 → 立体の点"""
    az = np.radians((u[:, 0] / 2048 - .5) * 130)
    y = FACE_Y[0] + (1 - u[:, 1] / 1024) * FACE_Y[1] - CENTER[1]
    r = np.full(len(u), .12)
    for _ in range(10):
        el = np.arcsin(np.clip(y / r, -1, 1))
        d = np.stack([np.sin(az) * np.cos(el), np.sin(el), np.cos(az) * np.cos(el)], -1)
        r = sample(R, CENTER + d)[0]
    return CENTER + d * r[:, None]


def tape(R, thick=.0013, na=48, nb=22):
    """鼻の絆創膏。角の丸い帯を顔に沿わせ、ふちを丸めて少し厚みをつける。返り値は 頂点・法線・UV・面"""
    ease = lambda n: np.sin(np.linspace(-1, 1, n) * np.pi / 2)
    A, B = np.meshgrid(ease(na), ease(nb))
    a, b = A.ravel(), B.ravel()
    corner = np.clip((abs(b) - .22) / .78, 0, 1)
    t = a * (1 - .24 * (1 - np.sqrt(1 - corner ** 2)))
    top, low = FACE.tape_edges(t)
    u = np.stack([FACE.TAPE_X + t * FACE.TAPE_HALF, (top + low) / 2 + b * (low - top) / 2], 1)
    P = on_face(R, u)
    gx, gy = np.array([2., 0]), np.array([0, 2.])
    N = np.cross(on_face(R, u + gx) - on_face(R, u - gx), on_face(R, u - gy) - on_face(R, u + gy))
    N /= np.linalg.norm(N, axis=1)[:, None]
    edge = np.maximum(abs(a) ** 8, abs(b) ** 5)
    pad = 1 / (1 + np.exp((abs(u[:, 0] - FACE.TAPE_X) - FACE.PAD_HALF) / 3))
    P = P + N * (thick * (1.25 * np.sqrt(np.maximum(1 - edge, 0)) - .25) + .0003 * pad)[:, None]
    I = np.arange(na * nb).reshape(nb, na)
    q = np.stack([I[:-1, :-1], I[1:, :-1], I[1:, 1:], I[:-1, 1:]], -1).reshape(-1, 4)
    F = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
    f = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    n = np.stack([np.bincount(F.ravel(), np.repeat(f[:, k], 3), len(P)) for k in range(3)], 1)
    n /= np.maximum(np.linalg.norm(n, axis=1), 1e-15)[:, None]
    if (n * N).sum() < 0:
        n, F = -n, F[:, ::-1]
    return P, n, (u - FACE.TAPE_MOVE)[:, ::-1] / [2048, 1024], F
