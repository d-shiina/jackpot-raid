"""1 枚の絵から見える面の起伏を求め、横の図の輪郭に合わせて実寸の奥行きへ直す。

起伏の求め方（provider）は差し替えられる。どれも「大きいほど手前」の相対的な値を返す。
inflate は学習モデルを使わない方法で、輪郭の内側をふくらませる。
"""
import numpy as np

from .arrays import blur, edt, masked_blur

# 図ごとの奥行きの軸。(軸, 手前が負の側か)
AXIS = dict(front=("y", True), back=("y", False), left=("x", False), right=("x", True))
SIDE = dict(front=("left", "right"), back=("left", "right"), left=("front", "back"), right=("front", "back"))


def inflate(color, mask):
    """ポアソン方程式で輪郭の内側をふくらませる（粗い格子から順に解く）。"""
    from .arrays import bilinear
    h, w = mask.shape
    sol = None
    for s in (16, 8, 4, 2):
        hh, ww = max(4, h // s), max(4, w // s)
        v, u = np.meshgrid((np.arange(hh) + .5) * h / hh - .5, (np.arange(ww) + .5) * w / ww - .5, indexing="ij")
        m = bilinear(mask.astype(np.float32), u, v) > .5
        if sol is None:
            x = np.zeros((hh, ww), np.float32)
        else:
            ph, pw = sol.shape
            x = bilinear(sol, (u + .5) * pw / w - .5, (v + .5) * ph / h - .5)
        x = np.pad(x * m, 1)
        for _ in range(160):
            x[1:-1, 1:-1] = (x[:-2, 1:-1] + x[2:, 1:-1] + x[1:-1, :-2] + x[1:-1, 2:] + (s / 100) ** 2) / 4 * m
        sol = x[1:-1, 1:-1]
    v, u = np.meshgrid(np.arange(h), np.arange(w), indexing="ij")
    x = bilinear(sol, (u + .5) * sol.shape[1] / w - .5, (v + .5) * sol.shape[0] / h - .5)
    return np.sqrt(np.maximum(x, 0)) * mask


def _smooth1(a, ok, sigma):
    w = blur(ok.astype(np.float32)[:, None], sigma, (0,))[:, 0]
    return blur(np.where(ok, a, 0).astype(np.float32)[:, None], sigma, (0,))[:, 0] / np.maximum(w, 1e-4)


def edges(views, name):
    """この図の手前側の縁。各高さで、横の図の輪郭が示す「一番手前の位置」。"""
    from .analyze import RES
    axis, neg = AXIS[name]
    lo = views.lo[1] if axis == "y" else views.lo[0]
    e = []
    for k in SIDE[name]:
        m = views.mask[k]
        ok = m.any(1)
        i = m.argmax(1) if neg else m.shape[1] - m[:, ::-1].argmax(1)
        e.append(np.where(ok, i / RES + lo, np.nan))
    with np.errstate(all="ignore"):
        return np.nanmean(np.stack(e), 0)


def calibrate(views, name, rel, sigma=9, reach=.35):
    """相対の起伏 rel を実寸の奥行き（世界座標）へ直す。

    各高さで一番手前の点は、必ずこの図から見える。だから、行ごとの rel の最大値と、横の図の
    輪郭の縁が対応する。まず全体の倍率とずれを決め、残りを高さ方向になめらかに直す。
    """
    m = views.mask[name]
    axis, neg = AXIS[name]
    size = views.size[1] if axis == "y" else views.size[0]
    e = edges(views, name)
    s = -1.0 if neg else 1.0
    e = e * s                                       # 大きいほど手前にそろえる
    r = np.where(m, rel, -np.inf)
    k = max(1, m.shape[1] // 200)
    top = np.sort(r, 1)[:, -k]                      # 飛び値をよける
    ok = np.isfinite(top) & np.isfinite(e)
    x, y = top[ok], e[ok]
    # 頑健な直線あてはめ。奥行き全体が箱の 0.25〜1.0 倍になる範囲で
    span = float(np.percentile(rel[m], 98) - np.percentile(rel[m], 2)) + 1e-6
    best = None
    for a in np.geomspace(.2, 1.1, 24) * size / span:
        b = np.median(y - a * x)
        cost = np.minimum(np.abs(y - a * x - b), .15 * size).mean()
        if best is None or cost < best[0]:
            best = (cost, a, b)
    cost, a, b = best
    d = a * rel + b
    c = np.zeros(len(top), np.float32)
    c[ok] = y - (a * x + b)
    c = _smooth1(c, ok, sigma)
    # 縁を決めているのは行の中で一番手前の部位だけ。奥にある部位（腕や翼）へは直しを及ぼさない
    ridge = _smooth1(np.where(ok, top, 0) * a + b, ok, sigma)[:, None]
    near = np.clip(1 - (ridge - d) / (reach * size), 0, 1)
    near = near * near * (3 - 2 * near)
    return (d + c[:, None] * blur(near.astype(np.float32), 3)) * s, dict(scale=round(float(a * span / size), 3), residual=round(float(cost / size), 4))



def candidates(views, net=None, keep=False):
    """net は depthnet の出力（なければ使わない）。実寸の奥行きの候補。{名前: (図ごとの奥行き, 合わせ込みの記録)}。どれを使うかは evaluate.agreement で決める。"""
    from . import crossview
    base, info = {}, {}
    for k in views.color:
        base[k], info[k] = calibrate(views, k, inflate(views.color[k], views.mask[k]))
    out = dict(inflate=(base, info))
    mixed = dict(base)
    for k, d in crossview.sections(views).items():
        mixed[k] = base[k] + masked_blur(d - base[k], views.mask[k], 30)
    out["crossview"] = (mixed, info)
    if net is not None:
        one = {k: calibrate(views, k, net[k]) for k in views.color}
        out["net"] = ({k: x[0] for k, x in one.items()}, {k: x[1] for k, x in one.items()})
        out["netfit"] = fit(views, {k: net[k] for k in views.color}, rim=1.)
        if keep:
            for n in ("net", "netfit"):
                out[n + "+keep"] = (reconcile(views, out[n][0]), out[n][1])
    return out


# 図の画面の端（横軸の小さい側・大きい側）を手前に見る図
ENDS = dict(front=("right", "left"), back=("right", "left"), left=("front", "back"), right=("front", "back"))


def rim_targets(views, name, rels, tol=.05):
    """輪郭の縁の奥行き。

    この図の横の端にある点は、その端を正面から見る図では「一番手前の点」になる。
    その点の横の位置が、この図での縁の奥行きになる。(行, 列, 奥行き) を返す。
    """
    from .analyze import RES
    axis, neg = AXIS[name]
    lo = views.lo[1] if axis == "y" else views.lo[0]
    m = views.mask[name]
    rows = []
    for end, other in zip((0, 1), ENDS[name]):
        mo, ro = views.mask[other], rels[other]
        n = min(m.shape[0], mo.shape[0])
        span = np.percentile(ro[mo], 98) - np.percentile(ro[mo], 2)
        r = np.where(mo[:n], ro[:n], -np.inf)
        top = r.max(1)
        ok = np.isfinite(top) & m[:n].any(1)
        plateau = r >= (top - tol * span)[:, None]
        # 平らな面が続くときは、この図に近い側の端を取る
        i = plateau.argmax(1) if neg else plateau.shape[1] - 1 - plateau[:, ::-1].argmax(1)
        c = m[:n].argmax(1) + 3 if end == 0 else m.shape[1] - 1 - m[:n, ::-1].argmax(1) - 3
        z = np.flatnonzero(ok)
        good = m[z, np.clip(c[z], 0, m.shape[1] - 1)]
        z = z[good]
        rows.append(np.stack([z, c[z], (i[z] + .5) / RES + lo], 1))
    return np.concatenate(rows)


def fit(views, rels, sigma=9, reach=.35, rim=.6):
    """4 枚の起伏を、互いに矛盾しない実寸の奥行きへ直す。"""
    out, info = {}, {}
    for name, rel in rels.items():
        m = views.mask[name]
        axis, neg = AXIS[name]
        s = -1.0 if neg else 1.0
        size = views.size[1] if axis == "y" else views.size[0]
        e = edges(views, name) * s
        r = np.where(m, rel, -np.inf)
        k = max(1, m.shape[1] // 200)
        top = np.sort(r, 1)[:, -k]
        ok = np.isfinite(top) & np.isfinite(e)
        x1, y1 = top[ok], e[ok]
        t = rim_targets(views, name, rels)
        zi, ci = t[:, 0].astype(int), t[:, 1].astype(int)
        x2, y2 = rel[zi, ci], t[:, 2] * s
        span = float(np.percentile(rel[m], 98) - np.percentile(rel[m], 2)) + 1e-6
        x = np.concatenate([x1, x2]); y = np.concatenate([y1, y2])
        w = np.concatenate([np.full(len(x1), 1 / len(x1)), np.full(len(x2), rim / max(len(x2), 1))])
        best = None
        for a in np.geomspace(.15, 1.3, 40) * size / span:
            q = y - a * x
            for b in np.quantile(q, np.linspace(.1, .9, 17)):
                cost = (np.minimum(np.abs(q - b), .12 * size) * w).sum()
                if best is None or cost < best[0]:
                    best = (cost, a, b)
        cost, a, b = best
        d = a * rel + b
        c = np.zeros(len(top), np.float32)
        c[ok] = y1 - (a * x1 + b)
        c = _smooth1(c, ok, sigma)
        ridge = _smooth1(np.where(ok, top, 0) * a + b, ok, sigma)[:, None]
        near = np.clip(1 - (ridge - d) / (reach * size), 0, 1)
        near = near * near * (3 - 2 * near)
        out[name] = (d + c[:, None] * blur(near.astype(np.float32), 3)) * s
        info[name] = dict(scale=round(float(a * span / size), 3), residual=round(float(cost / size), 4))
    return out, info


def reconcile(views, depth, keep=("front", "back"), tol=.02, soft=6, amount=1.0, face=.6):
    """図どうしの矛盾を直す。

    keep の図で見えている面は、必ずそこに物がある。横の図の奥行きがその面を削り取ってしまう所では、
    横の図の奥行きを、その面が残る所まで外へ戻す。絵の側面が少し斜めから描かれていても、正面の形を壊さない。
    """
    from .analyze import PAD, RES
    from .detail import facing
    out = dict(depth)
    for t in ("front", "back", "left", "right"):
        if t in keep:
            continue
        s = 1.0 if t in ("left", "back") else -1.0          # 大きいほどこの図の手前
        m = views.mask[t]
        need = np.full(m.shape, -np.inf, np.float32)
        for k in keep:
            # 斜めの面と輪郭のきわは奥行きがあいまいなので、正面を向いた面だけを根拠にする
            zi, hi = np.nonzero(views.mask[k] & (facing(depth[k], views.mask[k], RES) > face) & (edt(views.mask[k]) > 4))
            lo = views.lo[0] if k in ("front", "back") else views.lo[1]
            h, z = (hi + .5) / RES + lo, (zi + .5) / RES - PAD
            u, v = views.grid(t, depth[k][zi, hi], z)
            u, v = np.rint(u).astype(int), np.rint(v).astype(int)
            ok = (u >= 0) & (v >= 0) & (u < m.shape[1]) & (v < m.shape[0])
            np.maximum.at(need, (v[ok], u[ok]), (h[ok] * s).astype(np.float32))
        lift = np.where(np.isfinite(need) & m, need - depth[t] * s - tol, 0)
        lift = np.maximum(lift, 0).astype(np.float32)
        if soft:
            # 飛び地にならないよう、持ち上げる量を周りへなめらかにつなぐ
            near = blur((lift > 0).astype(np.float32), soft)
            lift = np.maximum(blur(lift, soft) / np.maximum(near, 1e-3) * np.clip(near * 2, 0, 1), 0)
        out[t] = depth[t] + amount * lift * s
    return out


def fuse(views, depth, band=.15, res=110, detail_sigma=.05):
    """4 枚の奥行きの、大きな形の食い違いをならす。

    粗い体積の上で、各図が示す面までの距離を、面が図に正対しているほど重く平均する。そのなめらかな面から
    大きな形を取り直し、細かい起伏だけを元の奥行きから足す。4 枚が同じ面を指すので、削り合わせても段が出ない。
    """
    from . import volume
    from .analyze import PAD, RES
    from .arrays import bilinear
    from .detail import facing
    ax, step = volume.grids(views, res)
    sf, ss = volume.silhouettes(views, ax)
    num = np.zeros([len(a) for a in ax], np.float32); den = np.full_like(num, 1e-4)
    for k, d in depth.items():
        front = k in ("front", "back")
        h = ax[0] if front else ax[1]
        z, hh = np.meshgrid(ax[2], h, indexing="ij")
        at = views.grid(k, hh, z)
        s = bilinear(masked_blur(d, views.mask[k], 2), *at).T
        w = bilinear(blur(facing(d, views.mask[k], RES), 4), *at).T + .04
        s, w = (s[:, None, :], w[:, None, :]) if front else (s[None], w[None])
        g = (ax[1][None, :, None] if front else ax[0][:, None, None]) - s
        g = g if k in ("front", "right") else -g
        t = np.clip((band - g) / (.5 * band), 0, 1)             # 面のずっと奥は、この図からは何も言えない
        w = w * t
        num += w * np.clip(g, -band, band); den += w
    f = np.where(den > 2e-3, num / den, band).astype(np.float32)
    f = np.minimum(blur(f, 1.4, (0, 1, 2)), volume.hull(sf, ss) + .5 * step)
    out = {}
    for k, d in depth.items():
        front = k in ("front", "back")
        a = f.transpose(1, 0, 2) if front else f                # [奥行き, 横, z]
        c = ax[1] if front else ax[0]
        near_low = AXIS[k][1]
        if not near_low:
            a, c = a[::-1], c[::-1]
        i = np.argmax(a > 0, 0); hit = (a > 0).any(0); j = np.maximum(i - 1, 0)
        fi, fj = np.take_along_axis(a, i[None], 0)[0], np.take_along_axis(a, j[None], 0)[0]
        t = np.where(i > 0, fi / np.maximum(fi - fj, 1e-6), 0)
        near = c[i] + (c[j] - c[i]) * t
        m = views.mask[k]
        zz, hh = np.meshgrid((np.arange(m.shape[0]) + .5) / RES, (np.arange(m.shape[1]) + .5) / RES, indexing="ij")

        h = ax[0] if front else ax[1]
        lo = views.lo[0] if front else views.lo[1]
        u, v = (zz - PAD - ax[2][0]) / step, (hh + lo - h[0]) / step
        ok = (bilinear(hit.astype(np.float32), u, v) > .99) & m
        big = bilinear(np.where(hit, near, 0).astype(np.float32), u, v)
        if ok.sum() < 50:
            out[k] = d; continue
        sig = detail_sigma * RES
        shift = masked_blur(big - d, ok, sig)                   # 大きな形のずれだけを直す
        far = blur(ok.astype(np.float32), sig) > 1e-3
        out[k] = np.where(m & far, d + shift, d).astype(np.float32)
    return out


def within(views, name, d, rows=6, soft=.007):
    """横の図の輪郭より外へ出た奥行きを、輪郭のすぐ内側へなめらかに収める。

    外へ出たままだと、輪郭の 1 行ごとの細かい段がそのまま面に伸びて、横すじになる。
    """
    s = -1.0 if AXIS[name][1] else 1.0
    e = edges(views, name) * s
    ok = np.isfinite(e)
    if not ok.any():
        return d
    e = np.interp(np.arange(len(e)), np.flatnonzero(ok), e[ok])
    p = np.pad(e, rows, mode="edge")
    low = np.min([p[i:i + len(e)] for i in range(2 * rows + 1)], 0)
    lim = blur(low[:, None].astype(np.float32), rows * .7, (0,))
    x = (lim - d * s) / soft                                    # 正なら内側
    return ((lim - soft * np.where(x > 20, x, np.log1p(np.exp(np.clip(x, -30, 20))))) * s).astype(np.float32)
