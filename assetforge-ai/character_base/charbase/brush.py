"""面を、向きのそろった大きな筆の跡に分け、跡ごとに 1 つの明るさにまとめる。敵と背景の塗りに合わせるための仕上げ。"""
import numpy as np
from scipy.spatial import cKDTree

SWEEP = np.array([.45, -1., .20]) / np.linalg.norm([.45, -1., .20])      # 筆を動かす向き
# 明るさの段: (ここから上, 色の倍率)。暗い方は青緑、明るい方は黄みへ寄せる
STEPS = [(.0, (.76, .82, .85)), (.24, (.91, .93, .94)), (.42, (1., 1., 1.)), (.68, (1.07, 1.05, 1.01)), (.90, (1.16, 1.12, 1.04))]


def seeds(c, n, size, rng):
    """size ごとに 1 つ、跡の中心を面の上に置く"""
    q = np.floor((c + rng.random(3) * size) / size).astype(np.int64)
    order = rng.permutation(len(c))
    k = order[np.unique(q[order], axis=0, return_index=True)[1]]
    return c[k], n[k]


def dabs(P, N, c, n, size, rng, long=2.4):
    """点ごとの、いちばん上に乗っている跡の番号と、跡の中心・向き"""
    sc, sn = seeds(c, n, size, rng)
    lean = rng.normal(0, .35, (len(sc), 3)) + SWEEP
    lean -= (lean * sn).sum(1)[:, None] * sn
    lean /= np.maximum(np.linalg.norm(lean, axis=1), 1e-9)[:, None]
    top = rng.random(len(sc)) * .7
    out = np.empty(len(P), np.int64)
    tree = cKDTree(np.c_[sc, sn * size * .8])
    k = min(12, len(sc))
    for a in range(0, len(P), 400000):
        p, m = P[a:a + 400000], N[a:a + 400000]
        w = p * 2 * np.pi / size
        p = p + size * .10 * np.sin(np.c_[w[:, 1] * .9 + 1, w[:, 2] * 1.1, w[:, 0] * .8 + 2])      # 跡のふちを手描きらしく揺らす
        i = tree.query(np.c_[p, m * size * .8], k, workers=-1)[1].reshape(len(p), -1)
        v = p[:, None] - sc[i]
        t = (v * lean[i]).sum(-1)
        side = np.maximum((v * v).sum(-1) - t * t, 0)
        d = np.sqrt(side + (t / long) ** 2) / size + (1 - (m[:, None] * sn[i]).sum(-1)) * .8 + top[i]
        out[a:a + 400000] = i[np.arange(len(p)), d.argmin(1)]
    return out, sc, sn


def form(c, n, at, an, size):
    """跡の中心ごとの、くぼみ（負）と出っ張り（正）。光の当たる上向きの面も少し明るくする"""
    q = np.floor(c / (size * .4)).astype(np.int64)
    c = c[np.unique(q, axis=0, return_index=True)[1]]
    i = cKDTree(c).query(at, min(40, len(c)), workers=-1)[1]
    v = c[i] - at[:, None]
    bend = -(v.mean(1) * an).sum(1) / np.sqrt((v * v).sum(-1).mean(1))
    return np.clip(bend * 1.5, -.35, .30) + .07 * an[:, 1]


def tone(P, N, c, n, light, group, size=.017, seed=3, spread=.12):
    """点ごとの色の倍率 (n, 3)。light: 元の絵の明暗（1 がふつう）、group: 素材の番号。跡は素材をまたがない。
    明暗は形（くぼみ・出っ張り・上向き）に従わせる。でたらめに散らすと、汚れに見える"""
    rng = np.random.default_rng(seed)
    v = np.zeros(len(P))
    for s, share in ((size, .55), (size * .5, .45)):
        i, sc, sn = dabs(P, N, c, n, s, rng)
        shape = form(c, n, sc, sn, size) + (rng.random(len(sc)) - .5) * spread
        _, key = np.unique(i * 64 + group, return_inverse=True)
        mean = np.bincount(key, light) / np.bincount(key)
        v += share * (mean[key] + shape[i])
    x = np.clip(.52 + (v - 1) * 1.5, 0, 1)
    out = np.ones((len(P), 3)) * STEPS[0][1]
    for at, col in STEPS[1:]:
        t = np.clip((x - at) / .02 + .5, 0, 1)[:, None]
        out += (np.array(col) - out) * t
    return out
