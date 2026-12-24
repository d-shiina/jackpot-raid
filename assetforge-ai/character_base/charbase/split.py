"""ひと続きの服のメッシュを、色と場所の決まりで部位に分ける。

確かな面を種にして、色の段差と折れ目を通りにくい壁とみなし、いちばん近い種の部位に入れる。
座標は glTF（x = キャラの左、y = 上、z = 前）、全高 1.0。
"""
import numpy as np
import scipy.sparse as sp
from scipy.sparse.csgraph import connected_components, dijkstra

PARTS = ['skin', 'scarf', 'top', 'belt', 'arms', 'legs', 'boots', 'pack', 'hair', 'head']


def hsv(c):
    mx, mn = c.max(1), c.min(1)
    r, g, b = c.T
    h = np.degrees(np.arctan2(np.sqrt(3) * (g - b), 2 * r - g - b)) % 360
    return h, (mx - mn) / np.maximum(mx, 1e-3), mx


class Faces:
    def __init__(self, P, F, w, uv, img):
        self.P, self.F, self.w = P, F, w
        n = len(img)
        B = np.array([(1, 1, 1), (4, 1, 1), (1, 4, 1), (1, 1, 4)], float)
        B /= B.sum(1, keepdims=True)
        at = (np.einsum('pk,fkc->fpc', B, uv[F]) % 1 * n).astype(int)
        self.c = np.median(img[at[..., 1], at[..., 0]], 1)
        self.at = P[F].mean(1)
        f = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
        self.area = np.linalg.norm(f, axis=1) / 2
        self.n = f / np.maximum(np.linalg.norm(f, axis=1), 1e-15)[:, None]
        e = np.sort(np.stack([w[F[:, [0, 1]]], w[F[:, [1, 2]]], w[F[:, [2, 0]]]], 1).reshape(-1, 2), 1)
        key = e[:, 0].astype(np.int64) * (w.max() + 1) + e[:, 1]
        o = np.argsort(key, kind='stable')
        same = key[o][1:] == key[o][:-1]
        self.a, self.b = o[:-1][same] // 3, o[1:][same] // 3

    def cost(self):
        a, b = self.a, self.b
        d = self.at[b] - self.at[a]
        far = np.linalg.norm(d, axis=1)
        valley = np.maximum(((self.n[a] - self.n[b]) * d).sum(1) / np.maximum(far, 1e-9), 0)
        step = np.linalg.norm(self.c[a] - self.c[b], axis=1)
        return far + .05 * np.maximum(valley - .12, 0) + .16 * np.maximum(step - .035, 0)

    def grow(self, seed):
        """seed: 面ごとの部位の番号。-1 は未定"""
        n = len(self.F)
        c = self.cost()
        g = sp.coo_matrix((np.r_[c, c], (np.r_[self.a, self.b], np.r_[self.b, self.a])), (n, n)).tocsr()
        s = np.nonzero(seed >= 0)[0]
        _, _, src = dijkstra(g, indices=s, min_only=True, return_predecessors=True)
        out = np.where(src >= 0, seed[np.maximum(src, 0)], -1)
        return out

    def tidy(self, lab, least=.00035):
        """小さな飛び地を、まわりの部位に入れる"""
        for _ in range(4):
            same = lab[self.a] == lab[self.b]
            n = len(lab)
            k = connected_components(sp.coo_matrix((np.ones(same.sum()), (self.a[same], self.b[same])), (n, n)), directed=False)[1]
            small = np.bincount(k, self.area)[k] < least
            if not small.any():
                break
            v = np.zeros((k.max() + 1, lab.max() + 1))
            for a, b in ((self.a, self.b), (self.b, self.a)):
                m = ~same & small[a] & ~small[b]
                np.add.at(v, (k[a[m]], lab[b[m]]), 1)
            hit = small & (v[k].sum(1) > 0)
            lab = np.where(hit, v[k].argmax(1), lab)
        return lab


def boy(f):
    """少年の探索者の、部位ごとの確かな面"""
    x, y, z = f.at.T
    ax = abs(x)
    h, s, v = hsv(f.c)
    white = (s < .30) & (v > .50)
    red = ((h < 14) | (h > 345)) & (s > .5) & (v > .35)
    green = (h > 100) & (h < 185) & (s > .25) & (v < .45)
    cyan = (h > 160) & (h < 195) & (v > .6) & (s > .35)
    skin = (h > 12) & (h < 36) & (s > .18) & (s < .55) & (v > .72)
    dark = (h > 5) & (h < 45) & (v < .36)
    gold = (h > 30) & (h < 58) & (s > .45) & (v > .33) & (v < .75)
    # 腕に沿った位置（肩 0、手首 1）
    A, B = np.array([.092, .655]), np.array([.222, .462])
    q = np.stack([ax, y], 1) - A
    t = q @ (B - A) / ((B - A) @ (B - A))
    off = abs(q @ np.array([B[1] - A[1], A[0] - B[0]])) / np.linalg.norm(B - A)
    arm = (t > .1) & (off < .075) & (ax > .12) & (y > .33)
    lab = np.full(len(x), -1)

    def put(name, m):
        lab[m & (lab < 0)] = PARTS.index(name)
    put('skin', skin & ((t > .92) & (ax > .2) & (y < .49)))
    put('skin', skin & arm & (t > .30) & (t < .62))
    # 頭。目・まゆ・絆創膏も頭に入れる
    top = y > np.where(z > .0, .735, .765)
    put('head', skin & (y > .775) & (np.hypot(x, z) < .15))
    put('head', skin & (y > .725) & (z > .03) & (ax < .085))
    put('head', (ax > .012) & (ax < .072) & (y > .782) & (y < .838) & (z > .085))
    put('hair', dark & ~skin & (y > .85))
    put('hair', dark & top & ((z < .03) | (ax > .085)))
    put('skin', skin & (y > .66) & (y < .725) & (ax < .05) & (z > -.03))
    put('arms', arm & (t > .62) & (t < .97) & ~skin)
    put('pack', (np.hypot(y - .687, z + .100) < .060) & (((ax > .095) & (z < -.036)) | (z < -.075)))
    put('pack', white & (z < -.020) & (y > .650) & (ax > .088))
    put('scarf', red & (y > .57))
    put('boots', (y < .185))
    trim = (h > 28) & (h < 55) & (s > .22) & (s < .55) & (v > .45)
    put('top', trim & (y > np.where(abs(z - .012) > .062, .330, .362)) & (y < .40) & (ax < .16) & (t < .8))
    put('top', (green | trim) & (y > .368) & (y < .42) & (ax > .128) & (ax < .16) & ((t < .75) | (y < .40)))
    put('legs', (y > .205) & (y < .31) & (ax < .17))
    put('pack', (z < -.075) & (y > .445) & (ax < .165))
    put('pack', (z < -.02) & (y > .60) & (ax > .115) & (ax < .165) & (gold | cyan) & (y > .61))
    put('pack', white & (z < -.035) & (y > .60) & (ax > .095))
    put('pack', dark & (y > .575) & (y < .68) & (x < -.050) & (x > -.13))
    put('pack', dark & (y > .575) & (y < .68) & (x > .035) & (x < .13) & (z < .0))
    put('belt', dark & (y > .39) & (y < .550) & (ax < .13))
    put('top', dark & (y > .575) & (y < .66) & (x > -.050) & (x < .035) & (z > .05))
    put('belt', dark & (y > .375) & (y < .47) & (z > .03) & (x > -.01) & (x < .075))
    put('top', (white | green) & (y > .37) & (y < .69) & (t < .45) & (z > np.where(y > .58, -.03, -.05)))
    put('top', (white) & (y > .37) & (y < .45))
    put('top', (gold | cyan) & (z > .03) & (y > .56) & (y < .66) & (ax < .07))
    put('legs', green & (y < .345) & (y > .30) & (ax < .10) & (z < .06) & (z > -.05))
    return lab
