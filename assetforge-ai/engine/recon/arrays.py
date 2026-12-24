"""画像と体積の基本の計算（numpy だけ）。"""
import numpy as np


def blur(a, sigma, axes=(0, 1)):
    """ガウスぼかし。端は端の値を延ばす。"""
    if sigma <= 0:
        return a
    r = max(1, int(sigma * 3 + .5))
    k = np.exp(-.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k = (k / k.sum()).astype(np.float32)
    for ax in axes:
        a = np.moveaxis(a, ax, 0)
        n = a.shape[0]
        p = np.concatenate([np.repeat(a[:1], r, 0), a, np.repeat(a[-1:], r, 0)]).astype(np.float32)
        out = np.zeros(a.shape, np.float32)
        for i, w in enumerate(k):
            out += w * p[i:i + n]
        a = np.moveaxis(out, 0, ax)
    return a


def masked_blur(a, mask, sigma):
    """mask の中だけの値で平均する。"""
    m = mask.astype(np.float32)
    w = blur(m, sigma)
    if a.ndim == 3:
        return blur(a * m[..., None], sigma) / np.maximum(w, 1e-5)[..., None]
    return blur(a * m, sigma) / np.maximum(w, 1e-5)


def edt(mask, border=False):
    """mask の内側の点から、外側までのユークリッド距離（画素）。2 次元。画像の外は外側とみなす（border=True なら内側とみなす）。"""
    m = np.pad(mask, 1, constant_values=border)
    h, w = m.shape
    big = float(h + w)
    d = np.where(m, big, 0).astype(np.float32)
    for y in range(1, h):
        d[y] = np.minimum(d[y], d[y - 1] + 1)
    for y in range(h - 2, -1, -1):
        d[y] = np.minimum(d[y], d[y + 1] + 1)
    g = d * d
    off = (np.arange(w)[:, None] - np.arange(w)[None]).astype(np.float32) ** 2
    out = np.empty_like(g)
    for y in range(h):
        out[y] = (off + g[y][None]).min(1) if m[y].any() else 0
    return np.sqrt(out)[1:-1, 1:-1]


def label(mask):
    """4 連結の成分に番号を付ける。0 は外側。(番号の配列, 面積の配列) を返す。"""
    h, w = mask.shape
    lab = np.zeros((h, w), np.int32)
    parent = [0]

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    prev = []
    for y in range(h):
        row = np.concatenate([[0], mask[y].astype(np.int8), [0]])
        e = np.flatnonzero(np.diff(row))
        runs, j = [], 0
        for a, b in zip(e[::2], e[1::2]):
            me = 0
            while j < len(prev) and prev[j][1] <= a:
                j += 1
            k = j
            while k < len(prev) and prev[k][0] < b:
                r = find(prev[k][2])
                if not me:
                    me = r
                elif r != me:
                    parent[max(r, me)] = min(r, me)
                    me = min(r, me)
                k += 1
            if not me:
                me = len(parent)
                parent.append(me)
            lab[y, a:b] = me
            runs.append((a, b, me))
        prev = runs
    root = np.array([find(i) for i in range(len(parent))])
    _, dense = np.unique(root, return_inverse=True)
    lab = dense[lab]
    return lab, np.bincount(lab.ravel())


def bilinear(img, u, v):
    """img[v, u] を小数の位置で読む。外は端の値。"""
    h, w = img.shape[:2]
    u = np.clip(u, 0, w - 1.001)
    v = np.clip(v, 0, h - 1.001)
    i, j = u.astype(np.int32), v.astype(np.int32)
    fu, fv = u - i, v - j
    if img.ndim == 3:
        fu, fv = fu[..., None], fv[..., None]
    return ((img[j, i] * (1 - fu) + img[j, i + 1] * fu) * (1 - fv)
            + (img[j + 1, i] * (1 - fu) + img[j + 1, i + 1] * fu) * fv)


def iou(a, b):
    return float((a & b).sum() / max(1, (a | b).sum()))
