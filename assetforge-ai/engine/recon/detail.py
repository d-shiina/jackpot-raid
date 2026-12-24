"""絵の線と陰から、彫りの高さを作る。色の違い（地の色）と陰を分けてから使う。"""
import numpy as np

from .arrays import blur, masked_blur


def lab(c):
    """sRGB 0..1 → CIE Lab（L は 0..1、a・b は同じ縮尺）。"""
    l = np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
    m = np.array([[.4124, .3576, .1805], [.2126, .7152, .0722], [.0193, .1192, .9505]], np.float32)
    x = (l @ m.T) / np.array([.9505, 1, 1.089], np.float32)
    f = np.where(x > .008856, np.cbrt(np.maximum(x, 1e-9)), 7.787 * x + 16 / 116)
    return np.stack([1.16 * f[..., 1] - .16, 5 * (f[..., 0] - f[..., 1]), 2 * (f[..., 1] - f[..., 2])], -1).astype(np.float32)


def clusters(views, k=9, seed=0):
    """4 枚に共通の色の区分。明るさは弱めに見て、陰で分かれにくくする。(番号の図, 中心) を返す。"""
    feats = {n: lab(masked_blur(views.color[n], views.mask[n], 1.5)) * np.array([.35, 1, 1], np.float32) for n in views.color}
    x = np.concatenate([feats[n][views.mask[n]] for n in feats])
    rng = np.random.default_rng(seed)
    s = x[rng.choice(len(x), min(len(x), 24000), replace=False)]
    c = [s[0]]
    for _ in range(k - 1):
        d = np.min([((s - q) ** 2).sum(1) for q in c], 0)
        c.append(s[np.argmax(d * rng.random(len(d)) ** .15)])
    c = np.array(c)
    for _ in range(25):
        j = ((s[:, None] - c[None]) ** 2).sum(2).argmin(1)
        c = np.array([s[j == i].mean(0) if (j == i).any() else c[i] for i in range(k)])
    return {n: ((f[..., None, :] - c) ** 2).sum(-1).argmin(-1) for n, f in feats.items()}, c


def shading(color, mask, seg):
    """区分ごとの明るさの平均を引いた、陰だけの明るさ（対数）。"""
    L = np.log(np.maximum(lab(color)[..., 0], .04))
    out = np.zeros_like(L)
    for i in np.unique(seg[mask]):
        s = (seg == i) & mask
        out[s] = L[s] - np.median(L[s])
    return out


def _extreme(a, r, fn):
    """正方形の窓の最大・最小（分離して計算）。"""
    for ax in (0, 1):
        a = np.moveaxis(a, ax, 0)
        p = np.pad(a, ((r, r), (0, 0)), mode="edge")
        o = a.copy()
        for i in range(2 * r + 1):
            o = fn(o, p[i:i + a.shape[0]])
        a = np.moveaxis(o, 0, ax)
    return a


def grooves(s, mask, radii=(2, 4, 7)):
    """細くて暗い線の深さ（0..1）。黒い帽子変換を太さごとに求めて合わせる。"""
    out = np.zeros_like(s)
    t = np.where(mask, s, 0)
    for r in radii:
        close = _extreme(_extreme(t, r, np.maximum), r, np.minimum)
        out = np.maximum(out, np.clip((close - t - .10) / .55, 0, 1))
    return out


def guided(a, mask, sigma, eps):
    """縁を残したまま、面の中のむらをならす（自分自身を手本にしたガイド付きフィルタ）。"""
    mean = masked_blur(a, mask, sigma)
    var = np.maximum(masked_blur(a * a, mask, sigma) - mean * mean, 0)
    k = var / (var + eps)
    return masked_blur(k, mask, sigma) * a + masked_blur((1 - k) * mean, mask, sigma)


def strong_lines(g, low=.16, high=.42, length=16):
    """はっきりした長い線だけを残す。濃い所につながる薄い所は残し、しみ・点・短い筆あとは捨てる。"""
    from .arrays import label
    lab_, area = label(g > low)
    n = len(area)
    if n < 2:
        return np.zeros_like(g)
    ys, xs = np.nonzero(lab_)
    i = lab_[ys, xs]
    peak = np.zeros(n); np.maximum.at(peak, i, g[ys, xs])
    box = np.zeros((n, 4)); box[:, :2] = 1e9
    np.minimum.at(box[:, 0], i, ys); np.minimum.at(box[:, 1], i, xs)
    np.maximum.at(box[:, 2], i, ys); np.maximum.at(box[:, 3], i, xs)
    ext = np.hypot(box[:, 2] - box[:, 0], box[:, 3] - box[:, 1])
    keep = (peak > high) & (ext >= length); keep[0] = False
    return g * keep[lab_]


def height(views, name, seg, groove=.016, form=.006, bevel=.008):
    """彫りの高さ（単位）。

    線     はっきりした長い線を溝にする。
    面取り 線に囲まれた面（羽 1 枚、石 1 個）の縁を落とし、中は平らに保つ。
    起伏   むらをならした陰から、面より大きいゆるい盛り上がりだけを拾う。
    """
    from .arrays import edt
    m = views.mask[name]
    s = shading(views.color[name], m, seg[name])
    clean = guided(s, m, 3, .012)
    g = strong_lines(grooves(blur(clean, .6), m))
    near = edt(g < .3) / 9.0
    t = np.clip(near, 0, 1)
    edge = 1 - np.sqrt(np.clip(1 - (1 - t) ** 2, 0, 1))          # 1 = 線の上、0 = 面の中
    wide = guided(clean, m, 7, .05)
    band = np.tanh((masked_blur(wide, m, 5) - masked_blur(wide, m, 26)) / .4)
    h = form * band - groove * blur(np.clip(g * 1.5, 0, 1), .9) - bevel * blur(edge.astype(np.float32), .8)
    return h * np.clip((edt(m) - 2) / 5, 0, 1)      # 輪郭の線は彫らない


def facing(depth, mask, res):
    """粗い奥行きの傾きから、面がこの図を向いている度合い（0..1）。"""
    d = masked_blur(depth, mask, 4)
    gz, gh = np.gradient(d)
    c = 1 / np.sqrt(1 + (gz * res) ** 2 + (gh * res) ** 2)
    t = np.clip((c - .35) / .35, 0, 1)
    return t * t * (3 - 2 * t)
