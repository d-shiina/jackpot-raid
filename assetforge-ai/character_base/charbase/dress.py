"""服の色を貼り直す。元の画像は「どこが何の素材か」を読むだけに使い、色と柄は新しく描く。

素材の境目は面の上でならしてから引くので、にじみやギザギザが残らない。
縁の柄（下の線と、かぎ形の線）は、縁からの距離と、縁に沿った長さで式から描く。
"""
import sys

import numba as nb
import numpy as np
import scipy.sparse as sp
from scipy import ndimage
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

from . import brush, garment
from .split import PARTS, hsv

# 素材: 色（sRGB）, 粗さ, 金属
STUFF = dict(
    canvas=((219, 208, 192), .85, 0), green=((70, 84, 70), .85, 0), trim=((180, 151, 104), .60, .35), red=((174, 81, 72), .88, 0),
    brown=((84, 68, 60), .80, 0), gold=((132, 104, 64), .38, 1), dim=((88, 68, 45), .50, .8), gem=((48, 176, 172), .12, 0),
    leather=((134, 104, 66), .70, 0), cuff=((120, 100, 74), .80, 0), sole=((78, 63, 55), .85, 0),
    tights=((66, 58, 56), .80, 0), stitch=((206, 128, 76), .85, 0))
NAMES = list(STUFF)
S = NAMES.index


@nb.njit(cache=True)
def raster(uv, F, n):
    """UV の上の各点が、どの面のどこか"""
    tri = np.full((n, n), -1, np.int32)
    bary = np.zeros((n, n, 2), np.float32)
    for f in range(len(F)):
        ax, ay = uv[F[f, 0]] * n - .5
        bx, by = uv[F[f, 1]] * n - .5
        cx, cy = uv[F[f, 2]] * n - .5
        d = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
        if abs(d) < 1e-9:
            continue
        for j in range(max(0, int(np.floor(min(ay, by, cy)))), min(n - 1, int(np.ceil(max(ay, by, cy)))) + 1):
            for i in range(max(0, int(np.floor(min(ax, bx, cx)))), min(n - 1, int(np.ceil(max(ax, bx, cx)))) + 1):
                v = ((i - ax) * (cy - ay) - (cx - ax) * (j - ay)) / d
                w = ((bx - ax) * (j - ay) - (i - ax) * (by - ay)) / d
                if v >= -1e-4 and w >= -1e-4 and v + w <= 1.0001:
                    tri[j, i] = f
                    bary[j, i, 0], bary[j, i, 1] = v, w
    return tri, bary


def read(part, c, n, col, metal):
    """元の面ごとの素材。-1 は読めない所（まわりから決まる）"""
    h, s, v = hsv(col)
    cyan = (h > 158) & (h < 198) & (v > .5) & (s > .32)
    white = (s < .33) & (v > .48)
    green = (h > 95) & (h < 190) & (s > .22) & (v < .46)
    dark = v < .37
    gold = (h > 25) & (h < 60) & (s > .40) & (v >= .33) & (v < .75)
    k = np.full(len(c), -1)
    x, y, z = c.T
    if part == 'scarf':
        k[:] = S('red')
    elif part == 'belt':
        k[:] = S('brown')
    elif part == 'top':
        k[white] = S('canvas')
        k[green] = S('green')
        k[(gold | dark) & (x < -.024) & (x > -.056) & (y > .625) & (y < .665) & (z > .07)] = S('brown')   # 留め具の横の結び目
    elif part == 'legs':
        k[:] = S('green')
        k[(y < .236)] = np.where(dark, S('brown'), S('cuff'))[y < .236]
    elif part == 'arms':
        k[white], k[dark & (h < 60)], k[gold] = S('canvas'), S('brown'), S('gold')
        k[cyan] = S('gem')
        k[x > 0] = S('green')
    elif part == 'boots':
        k[white], k[dark], k[gold] = S('canvas'), S('brown'), S('gold')
        k[y < .014] = S('sole')
    elif part == 'pack':
        k[white], k[dark], k[gold] = S('canvas'), S('brown'), S('leather')
        cap = abs(x) > .134
        k[cap & (gold | dark)] = S('gold')
        k[(np.hypot(x, y - BUCKLE[1]) < BUCKLE[2]) & (z < -.13) & ~cyan] = S('gold')
        k[cyan] = S('gem')
    return k


BUCKLE = (0, .690, .040)
BROOCH = (.0017, .630, .0375, .0165)


def specks(k, F, least=150):
    """ほかの素材の中にぽつんとある小さな島を消す"""
    m = np.nonzero(k >= 0)[0]
    G = F[m] + (k[m].astype(np.int64) * (F.max() + 1))[:, None]
    u, inv = np.unique(G, return_inverse=True)
    G = inv.reshape(-1, 3)
    e = np.concatenate([G[:, [0, 1]], G[:, [1, 2]]])
    lab = connected_components(sp.coo_matrix((np.ones(len(e)), e.T), (len(u),) * 2), directed=False)[1][G[:, 0]]
    k = k.copy()
    k[m[np.bincount(lab)[lab] < least]] = -1
    return k


def spread(k, F, n, rounds):
    """素材の割合を面の上でならす"""
    f = np.repeat(np.arange(len(F)), 3)
    used, inv = np.unique(F, return_inverse=True)
    inv = inv.ravel()
    B = sp.coo_matrix((np.ones(F.size, np.float32), (inv, f)), (len(used), len(F))).tocsr()
    H = np.zeros((len(F), len(NAMES)), np.float32)
    ok = k >= 0
    H[ok, k[ok]] = 1
    w = ok.astype(np.float32)[:, None]
    B1 = B.T.tocsr()
    for i in range(rounds):
        a, b = B @ H, B @ w
        H, w = B1 @ a, B1 @ b
        m = np.maximum(w.max(1, keepdims=True), 1e-20)
        t = 1 / np.maximum(w, 1e-9)
        H, w = H * t, np.minimum(w * 1e6, 1)
    return H / np.maximum(H.sum(1, keepdims=True), 1e-9)


# ---- 縁の柄 ----
LINE = (.0098, .0142)          # 下の線: 縁からの距離
KEY = (.0200, .0350, .0036)    # かぎ形: 下, 上, 線の太さ
BAND = .0430                   # 緑の帯の幅
PITCH = .0300


def key(s, d):
    """かぎ形の線までの距離（中なら負）。s: 縁に沿った長さ"""
    a, b, w = KEY
    q = np.mod(s, PITCH)
    lo, hi, h = a + w / 2, b - w / 2, w / 2
    P = [(0, hi), (.0105, hi), (.0105, lo + .0045), (.0165, lo + .0045), (.0165, lo), (.0255, lo), (.0255, hi), (PITCH, hi)]
    out = np.full(s.shape, 9., np.float32)
    for (x0, y0), (x1, y1) in zip(P[:-1], P[1:]):
        dx = np.maximum(np.maximum(min(x0, x1) - q, q - max(x0, x1)), 0)
        dy = np.maximum(np.maximum(min(y0, y1) - d, d - max(y0, y1)), 0)
        out = np.minimum(out, np.maximum(dx, dy))
    return out - h


class Hems:
    """上着の縁の線を、元の点から測る"""
    A, B = np.array([.092, .655, .012]), np.array([.222, .462, .020])

    def __init__(self, c, n):
        self.u = (self.B - self.A) / np.linalg.norm(self.B - self.A)
        self.e1 = np.cross(self.u, [0, 0, 1.])
        self.e1 /= np.linalg.norm(self.e1)
        self.e2 = np.cross(self.u, self.e1)
        th, r = self.round(c)
        self.deg = np.arange(-180, 180, 2.)
        m = (c[:, 1] < .42)
        self.skirt = self.edge(th[m], c[m, 1], 1)
        flap = abs(abs(self.deg) - 95) < 16
        self.skirt[flap] = .3505
        self.end = {s: garment.ends(c, n, s) for s in (1, -1)}

    def round(self, c):
        return np.degrees(np.arctan2(c[:, 0], c[:, 2] - .025)), np.hypot(c[:, 0], c[:, 2] - .025)

    def along(self, c, n, side):
        q = c * [side, 1, 1] - self.A
        a, b = q @ self.e1, q @ self.e2
        N = n * [side, 1, 1]
        return q @ self.u, np.degrees(np.arctan2(b, a)), np.hypot(a, b), (N @ self.e1) * a + (N @ self.e2) * b > 0

    def edge(self, deg, v, pc):
        i = ((deg + 180) / 2).astype(int) % 180
        out = np.array([np.percentile(v[i == k], pc) if (i == k).sum() > 5 else np.nan for k in range(180)])
        ok = np.isfinite(out)
        out = np.interp(np.arange(180), np.nonzero(ok)[0], out[ok])
        return ndimage.gaussian_filter1d(ndimage.median_filter(out, 5, mode='nearest'), 1.2, mode='nearest')

    def at(self, deg, table):
        return np.interp(deg, np.r_[self.deg, 180], np.r_[table, table[0]])

    def low(self, deg):
        """裾の下の縁の高さ"""
        return self.at((deg + 180) % 360 - 180, self.skirt)

    def measure(self, P, N, cape):
        """点ごとの (縁からの距離, 縁に沿った長さ, 帯を緑にするか)。縁の無い所の距離は 9"""
        d = np.full(len(P), 9., np.float32)
        s = np.zeros(len(P), np.float32)
        band = np.zeros(len(P), bool)
        th, r = self.round(P)
        m = P[:, 1] < .43
        d[m] = P[m, 1] - self.at(th[m], self.skirt)
        flap = abs(abs(th) - 95) < 17
        s[m] = np.where(flap, (abs(th) - 95) * np.sign(th) * np.pi / 180 * .135 + .013, np.radians(np.where(abs(th) > 110, th - 180 * np.sign(th), th)) * .105 + .013)[m]
        band[m] = True
        for side in (1, -1):
            w, ph, rr, out = self.along(P, N, side)
            m = (P[:, 0] * side > .082) & (P[:, 1] > .5) & (rr < .10) & out
            if side == 1:
                m &= ~cape | ((rr < .064) & (abs(self.end[side] - w) < .034))      # 肩かけの下から出た袖口
            e = self.end[side] - w
            # 腕の前側から測った長さ
            a = np.radians(np.mod(ph + 46, 360)) * .047 + .004
            d[m], s[m] = e[m], a[m]
            band[m] = True
        # 肩かけの前の辺と、そこから後ろへ回る辺
        e, t, _ = garment.cape_edge(P)
        use = cape & (e < d) & (P[:, 2] > .0) & (P[:, 1] < .605)
        d[use], s[use] = e[use], t[use] + .004
        band[use] = True
        return d, s, band


class Gems:
    """宝石のふちを、読み取った面のかたまりから形に当てはめる。pack は円、arms は角の丸い四角"""

    def __init__(self, part, c, n, k, area):
        m = np.nonzero(k == S('gem'))[0]
        t = cKDTree(c[m])
        g = connected_components(t.sparse_distance_matrix(t, .0022), directed=False)[1]
        self.round = part == 'pack'
        self.all = []
        for i in np.unique(g):
            q = m[g == i]
            if area[q].sum() < 2.5e-5:
                continue
            o = np.average(c[q], axis=0, weights=area[q])
            N = np.average(n[q], axis=0, weights=area[q])
            N /= np.linalg.norm(N)
            if self.round:
                u = np.cross(N, [0, 1., .01])
            else:
                u = np.array([-.559, -.829, 0])
                u = u - (u @ N) * N
            u /= np.linalg.norm(u)
            v = np.cross(N, u)
            a, b = (c[q] - o) @ u, (c[q] - o) @ v
            lo, hi = np.percentile(np.c_[a, b], [4, 96], 0)
            o = o + u * (lo[0] + hi[0]) / 2 + v * (lo[1] + hi[1]) / 2
            self.all.append((o, N, u, v, (hi - lo) / 2 + .0004))
        print('宝石', part, len(self.all), [np.round(x[4], 4).tolist() for x in self.all])

    def edge(self, P):
        """宝石のふちまでの距離（中なら負）"""
        d = np.full(len(P), 9.)
        for o, N, u, v, h in self.all:
            q = P - o
            near = abs(q @ N) < .012
            a, b = abs(q @ u), abs(q @ v)
            if self.round:
                e = np.hypot(a, b) - h.mean()
            else:
                r = .0022
                x, y = a - h[0] + r, b - h[1] + r
                e = np.hypot(np.maximum(x, 0), np.maximum(y, 0)) + np.minimum(np.maximum(x, y), 0) - r
            d = np.where(near, np.minimum(d, e), d)
        return d


def hard(x, width):
    """x < 0 で 1。境目は width の幅だけなめらかに"""
    return np.clip(.5 - x / width, 0, 1)


def colour(part, P, N, prob, hems, gems, px, cape=None):
    """点の素材の割合 (n, 素材)"""
    top2 = np.sort(prob, 1)[:, -2:]
    W = np.clip((prob - top2.mean(1, keepdims=True)) * 14 + .5, 0, 1)

    def put(name, a):
        nonlocal W
        W = W * (1 - a[:, None])
        W[:, S(name)] += a
    trimmed = np.zeros(len(P))         # 柄を描き直した所。元の絵の凹凸は写さない
    if part == 'top':
        d, s, band = hems.measure(P, N, cape)
        skirt = P[:, 1] < .43
        W[skirt] = 0
        W[skirt, S('canvas')] = 1
        put('green', band * hard(d - BAND, px))
        on = W[:, S('green')]
        trimmed = W[:, S('green')] * hard(d - BAND - .003, .003)
        put('trim', on * np.maximum(hard(abs(d - np.mean(LINE)) - (LINE[1] - LINE[0]) / 2, px), hard(key(s, d), px)))
        x, y, R, r = BROOCH
        q = np.hypot(P[:, 0] - x, P[:, 1] - y)
        front = (P[:, 2] > .085) & (q < R + .006)
        m = front * 1.
        put('gold', m * hard(q - R - .003, px))
        put('dim', m * hard(abs(q - (r + .0065)) - .0045, px))
        put('gem', m * hard(q - r, px))
    if part == 'pack':
        x = P[:, 0]
        put('canvas', (P[:, 1] > .63) * hard(abs(abs(x) - .1165) - .0160, px))
        strap = np.minimum(abs(x + .0472) - .0106, abs(x - .0508) - .0104)
        flat = (P[:, 2] < -.07) & (np.hypot(x, P[:, 1] - BUCKLE[1]) > BUCKLE[2])
        W[flat & (abs(x) < .095)] *= np.eye(len(NAMES))[S('leather')]
        W[flat & (abs(x) < .095), S('leather')] = 1
        put('brown', flat * hard(strap, px))
        q = np.hypot(P[:, 0], P[:, 1] - BUCKLE[1])
        put('dim', (P[:, 2] < -.13) * hard(abs(q - .0240) - .0040, px))
    if gems:
        put('gem', hard(gems.edge(P), px))
    return W / np.maximum(W.sum(1, keepdims=True), 1e-6), trimmed


def unwrap(parts, size=4096):
    """全部の布の部品を、1 枚の画像に重ならないように開く。返り値は 部品 → (元の点の番号, UV, 面)"""
    import xatlas
    at = xatlas.Atlas()
    for P, F in parts.values():
        at.add_mesh(P.astype(np.float32), F.astype(np.uint32))
    c, q = xatlas.ChartOptions(), xatlas.PackOptions()
    c.max_cost, c.normal_deviation_weight, c.roundness_weight, c.straightness_weight, c.normal_seam_weight = 16., .7, .01, 1., 0.
    q.resolution, q.padding, q.bilinear, q.rotate_charts = size, 6, True, True
    at.generate(c, q)
    print('開いた枚数', at.chart_count, '使った割合', round(float(at.utilization), 2), at.width, at.height)
    out = {}
    for i, k in enumerate(parts):
        v, f, uv = at[i]
        out[k] = v.astype(int), uv, f.astype(int)
    return out


def tidy(prob, c, n, r, rounds=2):
    """境目の線をなめらかにする: 半径 r でぼかして、いちばん多い素材に決め直す、をくり返す"""
    from .meshkit import near
    use = np.nonzero(prob.sum(0) > 0)[0]
    F_edge = prob.max(1) < .999
    if not F_edge.any():          # 0 と 1 だけのときは、となりと違う所を境目とみなす
        lab = prob.argmax(1)
        k = cKDTree(c).query(c, 7, workers=-1)[1]
        F_edge = (lab[k] != lab[:, None]).any(1)
    near_edge = F_edge
    e = cKDTree(c[near_edge]).query(c, distance_upper_bound=r * 4)[0] < np.inf if near_edge.any() else near_edge
    k = np.nonzero(e)[0]
    if not len(k):
        return prob
    i, j, w = near(c[k], n[k], r)
    A = sp.coo_matrix((w, (i, j)), (len(k), len(k))).tocsr()
    A = sp.diags(1 / np.asarray(A.sum(1)).ravel()) @ A
    x = prob[k][:, use]
    for t in range(rounds):
        x = A @ x
        if t < rounds - 1:
            x = np.eye(len(use), dtype=np.float32)[x.argmax(1)]
    prob = prob.copy()
    prob[np.ix_(k, use)] = x
    return prob


def sort(im, seen, kinds, thin=(), keep=None, wide=None):
    """元の色の画像を、素材ごとの割合の画像にする。

    seen: 色の見本と素材。境目のにじみは、少しぼかして多い方に決め直すことで消す。
    thin: 境目のにじみが細い線に見えやすい素材（keep のそばを除いて、細い所を となりへ入れる）。
    返り値の終わりの 2 枚は、素材 wide が近くにある度合いと、境目からの遠さ"""
    small = np.stack([ndimage.gaussian_filter(im[..., k].astype(np.float32), .8) for k in range(3)], -1)
    best = np.full(im.shape[:2], 1e9, np.float32)
    kind = np.zeros(im.shape[:2], np.uint8)
    for c, name in seen:
        d = (small - np.array(c, np.float32)) ** 2 @ np.array([1., 1., 1.3], np.float32)
        m = d < best
        best[m], kind[m] = d[m], kinds.index(name)
    blur = lambda m, s: ndimage.gaussian_filter(m.astype(np.float32), s)
    top, win = np.zeros(kind.shape, np.float32), kind
    for k in range(len(kinds)):
        v = blur(kind == k, 2.6)
        win, top = np.where(v > top, k, win).astype(np.uint8), np.maximum(top, v)
    kind = win
    if thin:
        ball = np.hypot(*np.mgrid[-3:4, -3:4]) <= 4
        lost = np.zeros(kind.shape, bool)
        for name in thin:
            m = kind == kinds.index(name)
            lost |= m & ~ndimage.binary_opening(m, ball)
        if keep:
            lost &= blur(kind == kinds.index(keep), 6) < .15
        kind = kind[tuple(ndimage.distance_transform_edt(lost, return_distances=False, return_indices=True))]
    sure = np.zeros(kind.shape, np.float32)
    out = []
    for k in range(len(kinds)):
        m = kind == k
        sure = np.maximum(sure, blur(m, 4.))
        out.append(np.uint8(np.round(blur(m, .9) * 255)))
    out.append(np.uint8(blur(kind == kinds.index(wide), 12) * 255) if wide else out[0])
    return np.stack(out + [np.uint8(sure * 255)], -1)


def grain(part, x, lum, base, seen):
    """元の絵の明暗をどれだけ重ねるか"""
    plain = 1 - x[:, S('trim')] - x[:, S('gem')]
    if part == 'top':
        plain = plain * np.where((lum > base * 1.12) & (x[:, S('green')] > .3), 0, 1)   # 古い柄は写さない
    return plain * (.45 if part == 'top' else .8)


RADIUS = dict(arms=.0030, pack=.0036, boots=.0038)      # 素材の境目をならす半径


def paint(parts, raw, source, size=4096, wear=None, touch=0.):
    """parts: 部品 → dict(POSITION, NORMAL, TANGENT, TEXCOORD_0) と面。
    touch: 大きな筆むらの強さ 0〜1。
    wear: 色と柄の決まりを持つモジュール（省くと少年）。返り値は 色 と（粗さ・金属・宝石）と 細かい凹凸 の画像"""
    own = wear is None
    wear = wear or sys.modules[__name__]
    C, M, B = (np.zeros((size, size, 3), np.uint8) for _ in range(3))
    done = np.zeros((size, size), bool)
    tone = (np.array([v[0] for v in wear.STUFF.values()], np.float32) / 255) ** 2.2
    look = np.array([(v[1], v[2], k == 'gem') for k, v in wear.STUFF.items()], np.float32)
    for part, (a, F) in parts.items():
        m = raw['lab'] == wear.PARTS.index(part)
        c, n = raw['c'][m], raw['n'][m]
        F0 = raw['F'][m]
        if own and part == 'top':
            # 隠れていた所との境目では、元の凹凸をだんだん消す
            whole = np.clip((cKDTree(raw['c'][~m]).query(raw['c'], workers=-1)[0] - .003) / .009, 0, 1)
        else:
            whole = np.ones(len(m))
        gems = None
        if own:
            k = read(part, c, n, raw['col'][m], raw['metal'][m])
            if part in ('arms', 'pack'):
                q = raw['Q'][F0]
                gems = Gems(part, c, n, k, np.linalg.norm(np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]), axis=1) / 2)
                k[k == S('gem')] = S('gold')
            prob = spread(specks(k, F0), F0, 0, 6)
            prob = tidy(prob, c, n, RADIUS.get(part, .0032), 3)
        hems = (Hems(c, n) if part == 'top' else None) if own else wear.hems(part, c, n)
        tri, bary = raster(a['TEXCOORD_0'].astype(np.float64), F, size)
        done |= tri >= 0
        J, I = np.nonzero(tri >= 0)
        tree = cKDTree(np.c_[c, n * .010])
        told = [[] for _ in range(5)]
        for q in range(0, len(J), 600000):
            j, i = J[q:q + 600000], I[q:q + 600000]
            f, b = F[tri[j, i]], bary[j, i]
            w = np.c_[1 - b.sum(1), b].astype(np.float64)
            P, N, T = (np.einsum('nk,nkc->nc', w, a[x][f][..., :3]) for x in ('POSITION', 'NORMAL', 'TANGENT'))
            N /= np.linalg.norm(N, axis=1)[:, None]
            if own:
                e, kk = tree.query(np.c_[P, N * .010], 8, workers=-1)
                g = np.exp(-(e / np.maximum(e[:, 3:4], .0012)) ** 2) + 1e-9
                pr = (prob[kk] * g[..., None]).sum(1) / g.sum(1)[:, None]
                dye = a['DYE'][f].max(1)
                cape, dye = dye >= 100, np.where(dye >= 100, dye - 100, dye)      # 100 以上は肩かけ
                pr[dye >= 0] = np.eye(len(NAMES), dtype=pr.dtype)[dye[dye >= 0]]
                x, trimmed = colour(part, P, N, pr, hems, gems, .00055, cape)
            c1, rm, n1, dist, src = source.sample(P, N)
            if not own:
                x, trimmed = wear.stuff(part, P, N, source.seen, hems, .00055)
                dye = a['DYE'][f].max(1)
                x[dye >= 0] = np.eye(len(NAMES), dtype=x.dtype)[dye[dye >= 0]]
            # 作り足した面には、元の凹凸が無い。ほかの部位の面からも写さない
            hit = np.clip(2 - dist / .003, 0, 1) * (1 - trimmed) * (1 - (w * a['MADE'][f]).sum(1)) * m[src] * whole[src]
            hit = hit[:, None]
            # 素材の色に、元の絵の明暗（縫い目・くぼみ）だけを重ねる
            flat = (x @ tone)
            lum = c1 @ np.array([.3, .59, .11], np.float32)
            base = (x * wear.MEAN).sum(1)
            line = np.clip((lum / np.maximum(base, .05)) ** 1.0, .55, 1.12)
            line = 1 + (line - 1) * wear.grain(part, x, lum, base, source.seen) * hit[:, 0]
            col = np.clip(flat * line[:, None] ** 2.2, 0, 1) ** (1 / 2.2)
            C[j, i] = np.round(col * 255)
            for t, v in zip(told, (P, N, col, line, x.argmax(1))):
                t.append(v.astype(np.float32))
            M[j, i] = np.round((x @ look) * 255)
            n1 = n1 * hit + N * (1 - hit)
            T -= (T * N).sum(1)[:, None] * N
            T /= np.maximum(np.linalg.norm(T, axis=1), 1e-12)[:, None]
            bit = np.cross(N, T) * a['TANGENT'][f[:, 0], 3:]
            v = np.stack([(n1 * T).sum(1), (n1 * bit).sum(1), np.maximum((n1 * N).sum(1), .1)], 1)
            v /= np.linalg.norm(v, axis=1)[:, None]
            B[j, i] = np.round((v * .5 + .5) * 255)
        if not own and touch:
            # 敵と背景にそろえて、大きな筆の跡にまとめる。元の細かい明暗は少しだけ残す
            P, N, col, line, kind = (np.concatenate(t) for t in told)
            kind = kind.astype(int)
            k = brush.tone(P, N, c, n, line, kind) - 1
            k *= touch * wear.BRUSH[kind][:, None]
            col = col / line[:, None] * (1 + (line[:, None] - 1) * (1 - .5 * touch)) * (1 + k)
            C[J, I] = np.round(np.clip(col, 0, 1) * 255)
        print('色', part, len(J))
    k = tuple(ndimage.distance_transform_edt(~done, return_distances=False, return_indices=True))
    return C[k], M[k], B[k]


# 元の絵での、素材ごとのふつうの明るさ
MEAN = np.array([dict(canvas=.82, green=.31, trim=.60, red=.40, brown=.235, gold=.42, dim=.28, gem=.72, leather=.42, cuff=.36, sole=.22, tights=.19, stitch=.50)[k] for k in NAMES], np.float32)
