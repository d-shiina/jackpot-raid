"""低ポリゴンの UV へ、4 方向の絵を投影して質感を作る（元の色・粗さ・金属・発光）。"""
import numpy as np

from .arrays import bilinear, blur, masked_blur
from . import detail

DIR = dict(front=(0, -1), back=(0, 1), left=(1, 0), right=(-1, 0))


def raster(uv, tris_uv, attrs, px):
    """UV 上の各画素に、三角形の属性（位置・法線など）を割り当てる。"""
    out = np.zeros((px, px, attrs.shape[2]), np.float32)
    hit = np.zeros((px, px), bool)
    p = uv[tris_uv] * px - .5
    lo = np.maximum(np.floor(p.min(1)).astype(int) - 1, 0)
    hi = np.minimum(np.ceil(p.max(1)).astype(int) + 2, px)
    a, b, c = p[:, 0], p[:, 1], p[:, 2]
    den = (b[:, 1] - c[:, 1]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 1] - c[:, 1])
    size = (hi - lo).max(1)
    ok = np.abs(den) > 1e-9
    # 同じ大きさの箱ごとにまとめて計算する
    for s in np.unique(np.ceil(np.log2(np.maximum(size, 2)))):
        n = int(2 ** s)
        idx = np.flatnonzero(ok & (np.ceil(np.log2(np.maximum(size, 2))) == s))
        gy, gx = np.meshgrid(np.arange(n), np.arange(n), indexing="ij")
        for k in range(0, len(idx), max(1, 4_000_000 // (n * n))):
            i = idx[k:k + max(1, 4_000_000 // (n * n))]
            x = lo[i, 0][:, None] + gx.ravel()[None]
            y = lo[i, 1][:, None] + gy.ravel()[None]
            w0 = ((b[i, 1] - c[i, 1])[:, None] * (x - c[i, 0][:, None]) + (c[i, 0] - b[i, 0])[:, None] * (y - c[i, 1][:, None])) / den[i][:, None]
            w1 = ((c[i, 1] - a[i, 1])[:, None] * (x - c[i, 0][:, None]) + (a[i, 0] - c[i, 0])[:, None] * (y - c[i, 1][:, None])) / den[i][:, None]
            w2 = 1 - w0 - w1
            m = (w0 >= -.02) & (w1 >= -.02) & (w2 >= -.02) & (x < px) & (y < px)
            r, q = np.nonzero(m)
            t = i[r]
            out[y[r, q], x[r, q]] = w0[r, q][:, None] * attrs[t, 0] + w1[r, q][:, None] * attrs[t, 1] + w2[r, q][:, None] * attrs[t, 2]
            hit[y[r, q], x[r, q]] = True
    return out, hit


def weights(views, depth, pos, nor, power=7, eps=.03):
    """各点を、どの図から色を取るか。面の向きと、手前に隠すものがないかで決める。合計 1、残りが「どこからも見えない」。"""
    w = {}
    for k, (dx, dy) in DIR.items():
        h = pos[:, 0] if k in ("front", "back") else pos[:, 1]
        away = pos[:, 1] if k in ("front", "back") else pos[:, 0]
        u, v = views.grid(k, h, pos[:, 2])
        d = bilinear(depth[k], u, v)
        gap = np.abs(away - d)
        inside = bilinear(views.mask[k].astype(np.float32), u, v)
        c = np.clip(nor[:, 0] * dx + nor[:, 1] * dy, 0, 1)
        w[k] = c ** power * np.clip(1.6 - gap / eps, 0, 1) * np.clip(inside * 2 - .8, 0, 1)
    # 同じ所が正面（背面）の絵にも写っているなら、横の絵は使わない。目や口が横の絵からもう一度写るのを防ぐ
    own = np.maximum(*(np.clip((np.clip(nor[:, 1] * DIR[k][1], 0, 1) - .3) / .25, 0, 1) * (w[k] > 1e-5) for k in ("front", "back")))
    for k in ("left", "right"):
        w[k] = w[k] * (1 - own)
    total = sum(w.values())
    seen = np.clip(total / .0004, 0, 1)      # 上を向いた面も、見えていれば引き延ばして使う
    return {k: x / np.maximum(total, 1e-8) * seen for k, x in w.items()}, seen


def sample(views, maps, w, pos):
    out = 0
    for k, x in w.items():
        h = pos[:, 0] if k in ("front", "back") else pos[:, 1]
        u, v = views.grid(k, h, pos[:, 2])
        out = out + bilinear(maps[k], u, v) * x[:, None]
    return out


def flatten_light(views, seg, amount=.45):
    """絵に描かれた大きな陰をやわらげる（光はゲーム側で当てるため）。線と細かい塗りは残す。"""
    out = {}
    for k, c in views.color.items():
        m = views.mask[k]
        s = detail.shading(c, m, seg[k])
        low = masked_blur(np.clip(s, -1.2, .6), m, 9)
        out[k] = np.clip(c * np.exp(-amount * low)[..., None], 0, 1)
    return out


def grow(col, seen, edges, soft=60):
    """見えない頂点へ、見える頂点の値を外側から 1 列ずつ広げ、広げた所だけをなめらかにする。"""
    n, k = len(col), col.shape[1]
    known = seen > .25
    fill = np.where(known[:, None], col / np.maximum(seen, 1e-6)[:, None], 0)
    a, b = edges[:, 0], edges[:, 1]

    def around(w):
        t = np.bincount(a, w[b], n) + np.bincount(b, w[a], n)
        s = np.stack([np.bincount(a, (fill[:, c] * w)[b], n) + np.bincount(b, (fill[:, c] * w)[a], n) for c in range(k)], 1)
        return s / np.maximum(t, 1e-9)[:, None], t

    have = known.copy()
    while not have.all():
        s, t = around(have.astype(np.float32))
        new = ~have & (t > 0)
        if not new.any():
            break
        fill[new] = s[new]; have |= new
    if not have.all():
        fill[~have] = fill[have].mean(0) if have.any() else .5
    for _ in range(soft):
        s, _t = around(np.ones(n, np.float32))
        fill = np.where(known[:, None], fill, s)
    return fill


def classify(views, seg, centers):
    """色の区分ごとに材質を推定する。(名前, 粗さ, 金属, 発光) の一覧。絵から読める手がかりだけの推定で、確実ではない。"""
    kinds = []
    total = sum(m.sum() for m in views.mask.values())
    for i in range(len(centers)):
        inside = {k: (seg[k] == i) & views.mask[k] for k in seg}
        px = np.concatenate([detail.lab(views.color[k][m]) for k, m in inside.items()])
        if len(px) < 50:
            kinds.append(dict(kind="matte", rough=.85, metal=0., glow=0., share=0.)); continue
        # まとまり: 同じ区分の点が隣どうし固まっている割合。散らばった色むらを金属や宝石と見なさない
        solid = np.mean(np.concatenate([blur(m.astype(np.float32), 4)[m] for m in inside.values()]))
        L, a, b = px.mean(0)
        chroma, hue = float(np.hypot(a, b)), float(np.degrees(np.arctan2(b, a)) % 360)
        spread, bright, share = float(px[:, 0].std()), float(np.percentile(px[:, 0], 95)), len(px) / total
        if 60 < hue < 100 and chroma > .42 and L > .45 and solid > .5:
            kind, r, m, g = "gold", .42, .75, 0.
        elif chroma > .28 and bright > .72 and share < .05 and solid > .5 and not 20 < hue < 125:
            kind, r, m, g = "gem", .2, 0., .6
        elif 100 <= hue < 150 and chroma > .14:
            kind, r, m, g = "plant", .92, 0., 0.
        else:
            kind, r, m, g = "matte", .84, 0., 0.
        kinds.append(dict(kind=kind, rough=r, metal=m, glow=g, share=round(share, 3), hue=round(hue), chroma=round(chroma, 2), L=round(float(L), 2), solid=round(float(solid), 2)))
    return kinds


def spread_fill(img, hit, rounds=6):
    """UV の島の外へ色を延ばす（縮小表示で地の色がにじまないため）。"""
    from .analyze import _bleed
    out, have = img.copy(), hit.copy()
    for _ in range(rounds):
        acc, n = np.zeros_like(out), np.zeros(have.shape, np.float32)
        for ax, d in ((0, 1), (0, -1), (1, 1), (1, -1)):
            s = np.roll(have, d, ax)
            acc += np.roll(out, d, ax) * s[..., None]; n += s
        new = ~have & (n > 0)
        out[new] = acc[new] / n[new][:, None]
        have |= new
    return out
