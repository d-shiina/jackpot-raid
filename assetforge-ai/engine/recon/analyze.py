"""参考画像の解析: 背景の除去、4 つの図の切り分け、どれがどの向きかの判定、位置と縮尺の合わせ込み。"""
from dataclasses import dataclass, field

import numpy as np

from .arrays import bilinear, blur, edt, iou, label

RES = 256          # 1 単位あたりの画素
PAD = .06          # まわりの余白（単位）


@dataclass
class Views:
    """世界座標にそろえた 4 方向の絵。front/back の横軸は x、left/right の横軸は y。どれも [z, 横, RGB]。"""
    color: dict
    mask: dict
    lo: np.ndarray      # (x0, y0) 画像の左端の座標
    size: tuple         # (幅 x, 奥行き y, 高さ z) 単位
    report: dict = field(default_factory=dict)
    place: dict = field(default_factory=dict)       # 図ごとの、元の画像での枠 (下, 上, 左, 右)（下から数えた画素）
    sheet: tuple = (0, 0)                           # 元の画像の (高さ, 幅)

    def locate(self, px, py, view=None):
        """元の画像の画素（左上が原点）を、(図の名前, 横の画素, z の画素) へ。どの図でもなければ None。view を渡すと、その図の枠からはみ出した点も同じ換算で返す。"""
        y = self.sheet[0] - 1 - py
        for k, (a, b, c, d) in self.place.items():
            if k == view or view is None and a <= y < b and c <= px < d:
                t = (px - c + .5) / (d - c)
                full = self.size[0] if k in ("front", "back") else self.size[1]
                t = 1 - t if k in ("back", "right") else t
                return k, int((t * full + PAD) * RES), int(((y - a + .5) / (b - a) * self.size[2] + PAD) * RES)
        return None

    def grid(self, name, h, z):
        """世界座標（横, 高さ）を、画像の画素の位置へ。"""
        x0 = self.lo[0] if name in ("front", "back") else self.lo[1]
        return (h - x0) * RES - .5, (z + PAD) * RES - .5


def foreground(img):
    """外周につながる地の色を背景とする。囲まれた地（輪の穴など）も抜く。"""
    h, w = img.shape[:2]
    b = max(2, min(h, w) // 100)
    edge = np.concatenate([img[:b].reshape(-1, 3), img[-b:].reshape(-1, 3), img[:, :b].reshape(-1, 3), img[:, -b:].reshape(-1, 3)])
    bg = np.median(edge, 0)
    noise = float(np.percentile(np.abs(edge - bg).max(1), 98))
    tol = float(np.clip(noise * 1.6, .022, .10))
    diff = np.abs(img - bg).max(2)
    # 地の色のまま少し暗いだけの、なだらかな所は、絵の縁のにじみか床の影。外周につながる分だけ背景にする
    k = (img * bg).sum(2) / max(float((bg * bg).sum()), 1e-6)
    tint = np.abs(img - k[..., None] * bg).max(2)
    soft = blur(img.mean(2), 1.0)
    slope = np.hypot(*np.gradient(soft))
    flat = (diff < tol) | ((tint < .028) & (k > .45) & (k < 1.04) & (slope < .02))
    lab, area = label(flat)
    likely = (tint < .085) & (k > .42) & (k < 1.04) & (slope < .05)     # 床の影らしい所。足もとだけで使う
    rim = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    back = np.isin(lab, rim[rim > 0])
    holes = []
    mean = np.bincount(lab.ravel(), diff.ravel()) / np.maximum(area, 1)
    for i in np.flatnonzero(area > h * w * 6e-5):
        if i and i not in rim and mean[i] < tol * .75:
            holes.append(i)
    back |= np.isin(lab, holes)
    mask = blur((~back).astype(np.float32), max(1.0, h / 900)) > .5     # 縁のごみと 1 画素のとげを落とす
    lab, area = label(mask)
    keep = area >= max(24, area[1:].max() * 4e-4) if len(area) > 1 else area > 0
    keep[0] = False
    return keep[lab], likely, tint, k, dict(background=bg.round(3).tolist(), tolerance=round(tol, 4), holes=len(holes))


def split(mask):
    """2×2・1×4・4×1 の並びのうち、図と図のすき間が一番広く取れるものを選ぶ。"""
    def cuts(occ, n):
        L = len(occ)
        runs, a = [], None
        for i, v in enumerate(np.append(occ, True)):
            if not v and a is None:
                a = i
            elif v and a is not None:
                runs.append((a, i)); a = None
        got, gap = [0], L
        for k in range(1, n):
            want = L * k / n
            near = [r for r in runs if r[0] > 0 and r[1] < L and abs((r[0] + r[1]) / 2 - want) < L / n * .45]
            if not near:
                return None, 0
            r = max(near, key=lambda r: (r[1] - r[0]) - .5 * abs((r[0] + r[1]) / 2 - want))
            got.append((r[0] + r[1]) // 2); gap = min(gap, r[1] - r[0])
        return got + [L], gap

    best = None
    H, W = mask.shape
    for rows, cols in ((2, 2), (1, 4), (4, 1)):
        ys, g1 = cuts(mask.any(1), rows)
        if ys is None:
            continue
        boxes, gap = [], g1 if rows > 1 else 10 ** 6
        for r in reversed(range(rows)):         # 上の段から（配列は下から上）
            xs, g2 = cuts(mask[ys[r]:ys[r + 1]].any(0), cols)
            if xs is None:
                break
            gap = min(gap, g2 if cols > 1 else 10 ** 6)
            boxes += [(ys[r], ys[r + 1], xs[c], xs[c + 1]) for c in range(cols)]
        if len(boxes) == 4 and all(mask[a:b, c:d].any() for a, b, c, d in boxes) and (best is None or gap > best[0]):
            best = (gap, boxes, f"{rows}x{cols}")
    if best is None:
        raise ValueError("4 つの図に切り分けられません（図どうしが離れた 2×2 か 1 列の並びが必要です）")
    return best[1], best[2]


def without_floor(m, likely):
    """足もと（下から 1 割）に外側から食い込む、床の影を落とす。"""
    ys = np.flatnonzero(m.any(1))
    top = ys[0] + max(3, (ys[-1] - ys[0]) // 10)
    zone = ~m | likely
    zone[top:] = ~m[top:]
    lab, _ = label(np.pad(zone, 1, constant_values=True))
    out = m & (lab[1:-1, 1:-1] != lab[0, 0])
    if out.sum() < m.sum() - max(20, m.sum() * 2e-4):
        # 影があった図では、足もとに残った横に薄い切れはしも落とす
        n = max(3, (ys[-1] - ys[0]) * 3 // 100)
        run = np.zeros(m.shape[1], np.int32)
        up = np.zeros(m.shape, np.int32); dn = np.zeros(m.shape, np.int32)
        for y in range(top + n):
            run = (run + 1) * out[y]; up[y] = run
        run = np.zeros(m.shape[1], np.int32)
        for y in range(min(top + n, len(m)) - 1, -1, -1):
            run = (run + 1) * out[y]; dn[y] = run
        thin = out & (up + dn - 1 < n); thin[top:] = False
        out &= ~thin
    lab, area = label(out)
    keep = area >= max(24, area[1:].max() * 1e-3); keep[0] = False
    out = keep[lab]
    # 影ではなく本体まで削ってしまうときは、何もしない
    return out if out[:top].sum() > m[:top].sum() * .25 else m


def without_caption(m):
    """図の下に離れて置かれた、低い文字の列を落とす。"""
    ys = np.flatnonzero(m.any(1))
    occ = m[ys[0]:ys[-1] + 1].any(1)
    H = len(occ)
    gaps = np.flatnonzero(~occ[:H // 5])
    if len(gaps) and gaps[-1] < H * .16 and m[ys[0]:ys[0] + gaps[-1]].sum() < m.sum() * .02:
        m = m.copy(); m[:ys[0] + gaps[-1] + 1] = False
    return m


def without_plate(m, tint, k):
    """足もとに横へ広がった影の板を落とす。すぐ上の、本体だけの行の幅からはみ出した分と、地の色のまま暗いだけの底の行を捨てる。"""
    ys = np.flatnonzero(m.any(1))
    lo, H = ys[0], ys[-1] - ys[0] + 1
    top = lo + max(6, H * 7 // 100)
    wide = m[lo:top].sum(1)
    base = wide[len(wide) // 3:].min()
    clean = lo + int(np.flatnonzero(wide <= base * 1.06)[0]) if base else lo
    out = m.copy()
    if clean > lo and wide[:clean - lo].max() > base * 1.12:
        ok = blur(m[clean][None].astype(np.float32), 2.0, (1,))[0] > .05
        out[lo:clean] &= ok
    for y in range(lo, top):
        q = out[y]
        if q.any() and not (tint[y, q].mean() < .08 and k[y, q].mean() > .55):
            break
        out[y] = False
    # 足と足のあいだに残った、薄い横板
    r = max(2, H // 90)
    foot = np.pad(out[:top + 2 * r + 2], r + 2)
    foot[:lo + r + 2] = False                                  # 底の行も縁として扱う
    slim = edt(~(edt(foot) > r)) <= r
    out[lo:top] &= slim[r + 2:-r - 2, r + 2:-r - 2][lo:top]
    return out if out.sum() > m.sum() * .9 else m


def crop(img, mask, box, likely, tint, k):
    a, b, c, d = box
    m = without_floor(without_caption(mask[a:b, c:d]), likely[a:b, c:d])
    m = without_plate(m, tint[a:b, c:d], k[a:b, c:d])
    mask = mask.copy(); mask[a:b, c:d] = m
    ys, xs = np.flatnonzero(m.any(1)), np.flatnonzero(m.any(0))
    a, b, c, d = a + ys[0], a + ys[-1] + 1, c + xs[0], c + xs[-1] + 1
    return img[a:b, c:d], mask[a:b, c:d], (a, b, c, d)


def _norm(m, n=128):
    """高さをそろえた比較用の小さなマスク。横は中央合わせ。"""
    h, w = m.shape
    k = h / n
    v, u = np.meshgrid((np.arange(n) + .5) * k - .5, (np.arange(2 * n) - n + .5) * k + w / 2 - .5, indexing="ij")
    out = bilinear(m.astype(np.float32), u, v) > .5
    return out & (u >= 0) & (u <= w - 1)


def assign(crops, order=None):
    """正面と背面、左右の側面は、互いに鏡写しの輪郭になる。それを使って組を決める。

    1 枚目を正面とみなす。側面の向きは、前の縁の色が正面、後ろの縁の色が背面に近い方を選ぶ。
    """
    if order:
        return list(order), dict(pairing="指定")
    small = [_norm(c[1]) for c in crops]
    score = {}
    for i in range(1, 4):
        a, b = [j for j in range(1, 4) if j != i]
        score[i] = (iou(small[0], small[i][:, ::-1]) + iou(small[a], small[b][:, ::-1])) / 2
    best = max(score.values())
    # 差がないとき（柱のような形）は、よくある並び（3 枚目が背面）を優先する
    back = 2 if score[2] > best - .01 else max(score, key=score.get)
    sides = [j for j in range(1, 4) if j != back]
    n = 96

    def rows(c, part):
        img, m = c[:2]
        h, w = m.shape
        out = np.full((n, 3), np.nan, np.float32)
        for i in range(n):
            y = int((i + .5) * h / n)
            xs = np.flatnonzero(m[y])
            if len(xs) < 6:
                continue
            k = max(3, len(xs) * 3 // 10)
            s = dict(all=xs, lo=xs[:k], hi=xs[-k:])[part]
            out[i] = img[y, s].mean(0)
        return out

    f, bk = rows(crops[0], "all"), rows(crops[back], "all")
    vote = 0.0
    for j, sign in zip(sides, (1, -1)):
        lo, hi = rows(crops[j], "lo"), rows(crops[j], "hi")
        d = lambda p, q: float(np.nanmean(np.abs(p - q).sum(1)))
        vote += sign * ((d(hi, f) + d(lo, bk)) - (d(lo, f) + d(hi, bk)))   # 正なら、低い側（画面の左）が前
    first_faces_left = vote >= 0
    names = [""] * 4
    names[0], names[back] = "front", "back"
    # 画面の左を向いた図は、カメラが +x（キャラクターの左側）にある
    names[sides[0]], names[sides[1]] = ("left", "right") if first_faces_left else ("right", "left")
    return names, dict(pair_iou={str(k): round(v, 3) for k, v in score.items()}, facing_vote=round(vote, 4))


def analyze(img, order=None):
    """img: [上から下, 横, RGB] 0..1（sRGB のまま）。"""
    img = img[::-1, :, :3].astype(np.float32)
    mask, likely, tint, k0, rep = foreground(img)
    boxes, layout = split(mask)
    crops = [crop(img, mask, b, likely, tint, k0) for b in boxes]
    names, how = assign(crops, order)
    place = {k: c[2] for k, c in zip(names, crops)}
    named = {k: c[:2] for k, c in zip(names, crops)}
    # 画面の右が、正面では +x の向き、背面では -x、left では +y、right では -y
    flip = dict(front=False, back=True, left=False, right=True)
    named = {k: (c[:, ::-1], m[:, ::-1]) if flip[k] else (c, m) for k, (c, m) in named.items()}
    # 高さをそろえ、向かい合う 2 枚の横幅の差も半分ずつ吸収する
    asp = {k: m.shape[1] / m.shape[0] for k, (_, m) in named.items()}
    w = (asp["front"] * asp["back"]) ** .5
    d = (asp["left"] * asp["right"]) ** .5
    k = 2 / max(w, d, 1)
    W, D, H = w * k, d * k, k
    lo = np.array([-W / 2 - PAD, -D / 2 - PAD])
    nz = int(np.ceil((H + 2 * PAD) * RES))
    color, masks = {}, {}
    for name, (c, m) in named.items():
        full = W if name in ("front", "back") else D
        n = int(np.ceil((full + 2 * PAD) * RES))
        h, ww = m.shape
        # 縮小で細部がつぶれないよう、元の画素が細かいときは先にぼかす
        step = h / (H * RES)
        inner = edt(m) > 1.2
        cc = _bleed(c, inner if inner.any() else m)
        mm = m.astype(np.float32)
        if step > 1.2:
            cc, mm = blur(cc, step * .4), blur(mm, step * .4)
        z = ((np.arange(nz) + .5) / RES - PAD) / H * h - .5
        x = ((np.arange(n) + .5) / RES - PAD) / full * ww - .5
        v, u = np.meshgrid(z, x, indexing="ij")
        inside = (u > -.5) & (u < ww - .5) & (v > -.5) & (v < h - .5)
        color[name] = np.clip(bilinear(cc, u, v), 0, 1).astype(np.float32)
        masks[name] = (bilinear(mm, u, v) > .5) & inside
    agree = dict(front_back=round(iou(masks["front"], masks["back"]), 4), left_right=round(iou(masks["left"], masks["right"]), 4))
    rep.update(layout=layout, order=names, aspect={a: round(b, 4) for a, b in asp.items()}, agreement=agree, **how)
    return Views(color, masks, lo, (W, D, H), rep, place, img.shape[:2])


def _bleed(c, m):
    """輪郭の外へ、すぐ内側の色を広げる（縁の線と地の色を拾わないため）。"""
    c, w = c * m[..., None], m.astype(np.float32)
    out, have = c.copy(), m.copy()
    s = 1.5
    while not have.all() and s < 200:
        ww = blur(w, s)
        cc = blur(c, s) / np.maximum(ww, 1e-6)[..., None]
        new = ~have & (ww > 1e-3)
        out[new] = cc[new]
        have |= new
        s *= 2
    return out
