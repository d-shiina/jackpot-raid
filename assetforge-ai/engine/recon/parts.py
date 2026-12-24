"""絵の中で見分けた部品を、体とは別の閉じた立体にする。回る部品（円筒）は、体にくぼみを空けて差し込む。

個体の種類は知らない。受け取るのは「部品ごとの、図の中の輪郭」と「回る軸」だけ。
体の側は、部品に隠れていた所を、まわりの輪郭と奥行きからなめらかに補う。
"""
from dataclasses import dataclass, field
from types import SimpleNamespace

import numpy as np

from . import detail, mesh, texture, volume
from .analyze import PAD, RES, Views, _bleed
from .arrays import bilinear, blur, edt, label, masked_blur
from .relief import AXIS

FRONTAL, LATERAL = ("front", "back"), ("left", "right")


@dataclass
class Part:
    name: str
    masks: dict                     # 図ごとの、見えている画素
    parent: str = ""
    spin: str = ""                  # 回る軸（x / y / z）。なければ固定
    form: str = "round"             # round: 丸い断面  box: 角ばった断面
    stops: int = 3                  # 回る部品の、1 周あたりの絵柄の数
    pivot: np.ndarray = None
    extra: dict = field(default_factory=dict)


def _pool(a, s, h, w):
    v, u = np.arange(h) * s, np.arange(w) * s
    return np.add.reduceat(np.add.reduceat(a, v, 0), u, 1)


def harmonic(value, known, area, rounds=90):
    """area の中を、known の値からなめらかに補う（ラプラス方程式を粗い格子から解く）。known でも area でもない所は壁。"""
    if not area.any():
        return np.where(known, value, 0).astype(np.float32)
    ys, xs = np.flatnonzero(area.any(1)), np.flatnonzero(area.any(0))
    a, b, c, d = max(0, ys[0] - 2), ys[-1] + 3, max(0, xs[0] - 2), xs[-1] + 3
    V, K, A = value[a:b, c:d].astype(np.float32), known[a:b, c:d], area[a:b, c:d]
    H, W = V.shape
    x = None
    for s in (32, 16, 8, 4, 2, 1):
        h, w = -(-H // s), -(-W // s)
        k = _pool(K.astype(np.float32), s, h, w); t = _pool(A.astype(np.float32), s, h, w)
        kv = _pool(np.where(K, V, 0), s, h, w) / np.maximum(k, 1e-6)
        fix, act = k > 0, (k > 0) | (t > 0)
        if x is None:
            x = np.full((h, w), kv[fix].mean() if fix.any() else 0, np.float32)
        else:
            x = x[np.minimum(np.arange(h) // 2, x.shape[0] - 1)][:, np.minimum(np.arange(w) // 2, x.shape[1] - 1)]
        x = np.where(fix, kv, x)
        p = np.pad(act.astype(np.float32), 1)
        n = p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:]
        free = act & ~fix & (n > 0)
        for _ in range(rounds):
            q = np.pad(x * act, 1)
            m = (q[:-2, 1:-1] + q[2:, 1:-1] + q[1:-1, :-2] + q[1:-1, 2:]) / np.maximum(n, 1)
            x = np.where(free, m, x)
    out = np.where(known, value, 0).astype(np.float32)
    out[a:b, c:d] = np.where(A, x, out[a:b, c:d])
    return out


def grow(m, r):
    """r 画素だけ太らせる（負なら細らせる）。"""
    if r <= 0:
        return edt(m) > -r
    p = int(r) + 2                  # 画像の外を「部品」と取り違えないよう、余白を足す
    return edt(np.pad(~m, p, constant_values=True))[p:-p, p:-p] <= r


def close(m, r):
    p = int(r) + 3
    return grow(grow(np.pad(m, p), r), -r)[p:-p, p:-p] | m


def split(views, masks, spec):
    """画素の持ち主を決める。小さい部品が大きい部品に勝つ（under の付いた部品は、いつも下になる）。(部品の一覧, 体の Views, 体が見えている画素の Views, 開口部) を返す。"""
    rows = {p["name"]: p for p in spec["parts"]}
    parts = {n: Part(n, {}, p.get("parent", ""), p.get("spin", ""), p.get("form", "round"), int(p.get("stops", 3))) for n, p in rows.items()}
    own, whole, opening = {}, {}, {}
    for k, vm in views.mask.items():
        here = sorted(((close(m, 5) & vm, n) for (n, q), m in masks.items() if q == k), key=lambda t: (not rows.get(t[1], {}).get("under"), -t[0].sum()))
        lab = np.zeros(vm.shape, np.int32)
        names = [""] + [n for _, n in here]
        for i, (m, _) in enumerate(here, 1):
            lab[m] = i
        taken = lab > 0
        # 部品の後ろに体があるか: 体の画素を 1、地を 0 として、部品の下を補う
        thin = np.isin(lab, [i for i, n in enumerate(names) if n in parts and parts[n].form == "card"])
        own[k] = vm & ~grow(taken, 1.5)
        behind = harmonic(own[k].astype(np.float32), own[k] | ~vm, vm & ~own[k])
        body = own[k] | (behind > np.where(grow(thin, 2), .7, .55))
        # 補った所のとげと切れはしは落とす
        soft = grow(grow(body, -6), 6)
        body = np.where(vm & ~own[k], soft & body, body)
        n_, area_ = label(body)
        big = area_ >= .04 * body.sum(); big[0] = False
        whole[k] = big[n_]
        own[k] &= whole[k]
        hole = np.zeros_like(vm)
        for i, n in enumerate(names):
            if not i:
                continue
            m = lab == i
            if n == "opening" or (n in parts and parts[n].spin):
                hole |= m
            if n in parts:
                # 小さい部品に隠れた分を補う（腕の上に爪が重なる所など）
                # あわせて、となりの部品や体の側へ少し食い込ませ、つなぎ目のすき間をなくす
                if not parts[n].spin and parts[n].form != "card":
                    m = m | (grow(m, max(3, .3 * float(edt(m).max()))) & vm & np.isin(lab, [0] + [j for j, q in enumerate(names) if q == parts[n].parent and j]))
                over = grow(here[i - 1][0], 3) & taken & ~m & np.isin(lab, np.arange(i + 1, len(names)))
                if over.any():
                    f = harmonic(m.astype(np.float32), m | ~(m | over), over)
                    m = m | (f > .5)
                parts[n].masks[k] = m
        if hole.any():
            opening[k] = close(hole, .055 * RES) & vm
            own[k] &= ~grow(opening[k], 1.5)
    parts = [p for p in parts.values() if p.masks]
    mk = lambda ms: Views(views.color, ms, views.lo, views.size, views.report, views.place, views.sheet)
    return parts, mk(whole), mk(own), opening


def _box(m):
    ys, xs = np.flatnonzero(m.any(1)), np.flatnonzero(m.any(0))
    return xs[0], xs[-1] + 1, ys[0], ys[-1] + 1


def _world(views, k, b):
    lo = views.lo[0] if k in FRONTAL else views.lo[1]
    return b[0] / RES + lo, b[1] / RES + lo, b[2] / RES - PAD, b[3] / RES - PAD


def enclosed(views, k, m):
    """部品の輪郭のうち、地ではなく本体に接している割合。"""
    ring = grow(m, 3) & ~m
    return float(views.mask[k][ring].mean()) if ring.any() else 0.


def anchor(views, parts, base, sigma=.16, limit=.15):
    """同じ部品が正面と側面の両方に写っていれば、位置が 1 点に決まる。その点に合うよう、図ごとの奥行きをなめらかにずらす。"""
    out, log = {}, []
    for k, d in base.items():
        near_low = AXIS[k][1]
        num, den = np.zeros_like(d), np.full(d.shape, .15, np.float32)
        zz, hh = np.meshgrid(np.arange(d.shape[0]), np.arange(d.shape[1]), indexing="ij")
        for p in parts:
            other = [q for q in (LATERAL if k in FRONTAL else FRONTAL) if q in p.masks]
            if k not in p.masks or not other or p.spin or enclosed(views, k, p.masks[k]) < .8:
                continue
            want = np.mean([_world(views, q, _box(p.masks[q]))[0 if near_low else 1] for q in other])
            m = p.masks[k]
            r = want - float(np.percentile(d[m], 20 if near_low else 80))
            if abs(r) > limit:      # 大きすぎるずれは、図によって見えている範囲が違うだけ
                continue
            b = _box(m)
            w = np.exp(-.5 * (((zz - (b[2] + b[3]) / 2) ** 2 + (hh - (b[0] + b[1]) / 2) ** 2) / (sigma * RES) ** 2))
            num += w * r; den += w
            log.append([p.name, k, round(float(r), 3)])
        out[k] = (d + num / den).astype(np.float32)
    return out, log


def widen(views, whole, own, base, least=.05):
    """側面の図で部品に隠れた体の輪郭を、正面と背面に見えている体の奥行きで広げる（翼に隠れた尾など）。広げるのは部品の下だけ。"""
    masks = dict(whole.mask)
    for k in LATERAL:
        if k not in masks:
            continue
        m, hidden = masks[k].copy(), views.mask[k] & ~own.mask[k]
        at = (np.arange(m.shape[1]) + .5) / RES + views.lo[1]
        for f in FRONTAL:
            if f not in base:
                continue
            seen = grow(own.mask[f], -3)
            rows = np.flatnonzero(seen.sum(1) >= least * RES)
            if not len(rows):
                continue
            low = AXIS[f][1]
            far = np.array([np.percentile(base[f][z][seen[z]], 25 if low else 75) for z in rows])
            far = np.array([np.median(far[max(0, i - 6):i + 7]) for i in range(len(far))])
            for z, y in zip(rows, far):
                got = np.flatnonzero(m[z])
                if len(got):
                    m[z] |= hidden[z] & ((at >= y) & (at <= at[got[-1]]) if low else (at <= y) & (at >= at[got[0]]))
        masks[k] = close(m, 4) & views.mask[k]
    return Views(whole.color, masks, whole.lo, whole.size, whole.report, whole.place, whole.sheet)


def under(whole, own, base):
    """部品をどけた後の、体の表面の奥行き。"""
    return {k: harmonic(base[k], own.mask[k], whole.mask[k] & ~own.mask[k]) for k in base}


class Look:
    """部品 1 つ分の、図ごとの絵。部品の箱の中の位置（0..1）で読む。"""

    def __init__(self, views, seg, table, part, groove, form, bevel, use):
        self.use, self.maps, self.high, self.box = list(use), {}, {}, {}
        for k in self.use:
            b = _box(part.masks[k])
            a0, a1, c0, c1 = max(0, b[2] - 8), b[3] + 8, max(0, b[0] - 8), b[1] + 8
            m = part.masks[k][a0:a1, c0:c1]
            one = SimpleNamespace(color={k: views.color[k][a0:a1, c0:c1]}, mask={k: m})
            s = {k: seg[k][a0:a1, c0:c1]}
            flat = texture.flatten_light(one, s)[k]
            core = grow(m, -2)
            core = core if core.sum() > 30 else m
            col = np.concatenate([_bleed(flat, core), _bleed(table[s[k]], core)], 2)
            self.maps[k] = col
            self.high[k] = detail.height(one, k, s, groove, form, bevel)
            self.box[k] = (b[0] - c0, b[1] - c0, b[2] - a0, b[3] - a0)

    def at(self, k, img, h, z):
        x0, x1, z0, z1 = self.box[k]
        return bilinear(img[k], x0 + h * (x1 - x0) - .5, z0 + z * (z1 - z0) - .5)

    def weights(self, nor, power=5):
        w = {}
        for k in self.use:
            dx, dy = texture.DIR[k]
            w[k] = np.clip((nor[:, 0] * dx + nor[:, 1] * dy + .3) / 1.3, 1e-3, 1) ** power
        t = sum(w.values())
        return {k: x / t for k, x in w.items()}

    def read(self, img, lo, size, pos, nor):
        q = (pos - lo) / size
        w = self.weights(nor)
        out = 0
        for k in self.use:
            v = self.at(k, img, q[:, 0] if k in FRONTAL else q[:, 1], q[:, 2])
            out = out + v * (w[k][:, None] if v.ndim == 2 else w[k])
        return out


def solid(views, seg, table, part, base, below, opening, opt, cells=100):
    """below(図の名前) は、親（体や台座）のできあがった面の奥行き。
    部品 1 つを閉じた立体にする。正面と側面の輪郭があれば両方に合わせ、片方しかなければ太さを推定する。"""
    boxes = {k: _world(views, k, _box(m)) for k, m in part.masks.items()}
    lead = [k for k in ("front", "back", "left", "right") if k in boxes]
    tall = max(boxes[k][3] - boxes[k][2] for k in lead)
    use = [k for k in lead if boxes[k][3] - boxes[k][2] > .68 * tall]
    F, S = [k for k in use if k in FRONTAL], [k for k in use if k in LATERAL]
    mean = lambda ks, i: float(np.mean([boxes[k][i] for k in ks]))
    ref = [k for k in ("front",) if k in use] or F or S
    z0, z1 = mean(ref, 2), mean(ref, 3)
    span = {}
    for ks, name in ((F, "x"), (S, "y")):
        if ks:
            span[name] = mean(ks, 0), mean(ks, 1)
    if len(span) == 1:
        have = F or S
        k = have[0]
        m = part.masks[k]
        thick = 2 * float(edt(m).max()) / RES * part.extra.get("thick", 1.)
        near = float(np.median(base[k][m]))
        # 体に貼り付いた部品（宝石など）は、体の面から少し出す
        near += (-1 if AXIS[k][1] else 1) * (.3 * thick if enclosed(views, k, m) > .8 else 0)
        span["y" if F else "x"] = (near, near + thick) if AXIS[k][1] else (near - thick, near)
    lo = np.array([span["x"][0], span["y"][0], z0])
    size = np.maximum(np.array([span["x"][1], span["y"][1], z1]) - lo, 4 / RES)
    step = float(size.max() / cells)
    ax = [np.arange(-3, int(np.ceil(s / step)) + 4) * step + l for s, l in zip(size, lo)]

    def outline(ks, i):
        g = np.meshgrid(ax[i], ax[2], indexing="ij")
        h, z = (g[0] - lo[i]) / size[i], (g[1] - lo[2]) / size[2]
        if not ks:      # 見えない側は、箱いっぱいの帯とみなす
            return np.minimum(h, 1 - h).astype(np.float32) * size[i]
        d = 0
        for k in ks:
            b = _box(part.masks[k])
            m = np.pad(part.masks[k][b[2]:b[3], b[0]:b[1]], 12)
            sd = blur((edt(m) - edt(~m)).astype(np.float32), 1.2) / RES
            d = d + bilinear(sd, 12 + h * (b[1] - b[0]) - .5, 12 + z * (b[3] - b[2]) - .5)
        d = d / len(ks)
        out = np.maximum(np.maximum(-h, h - 1) * size[i], np.maximum(-z, z - 1) * size[2])
        return np.where(out > 0, np.minimum(d, -out), d).astype(np.float32)

    lead = next((k for k in FRONTAL + LATERAL if k in use), None)
    flush = part.form == "round" and all(enclosed(views, k, part.masks[k]) > .85 for k in use) and not (lead in opening and (grow(part.masks[lead], 3) & opening[lead]).any())
    if flush:       # 体の面にはまった部品（目・宝石）。面の傾きに沿わせて、ふくらみだけを出す
        i, j = (0, 1) if F else (1, 0)
        sd = outline(F or S, i)
        r = np.maximum(volume.medial(sd, step), step)
        bulge = np.sqrt(np.clip(1 - np.clip(1 - sd / r, 0, 1) ** 2, 0, 1)) * r * .8
        g = np.meshgrid(ax[i], ax[2], indexing="ij")
        s = -1 if AXIS[lead][1] else 1
        surf = bilinear(masked_blur(below(lead), grow(part.masks[lead], 6), 4), *views.grid(lead, g[0], g[1])) + .006 * s
        lo[j], size[j] = float(surf[sd > 0].min() - r.max()), float(np.ptp(surf[sd > 0]) + 2 * r.max())
        ax[j] = np.arange(-3, int(np.ceil(size[j] / step)) + 4) * step + lo[j]
        D = (ax[j][None] - surf[..., None]) * s            # [横, z, 奥行き] 面からどれだけ手前か
        deep = np.where(sd[..., None] > 0, np.minimum(bulge[..., None] - D, D + .5 * r[..., None]), sd[..., None])
        f = np.minimum(deep, sd[..., None]).astype(np.float32)
        f = f.transpose(0, 2, 1) if i == 0 else f.transpose(2, 0, 1)
    else:
        f = volume.round_field(outline(F, 0), outline(S, 1), step, 7. if part.form == "box" else 2.3)
    v, q = mesh.surface_nets(f, [a[0] for a in ax], step)
    e, deg = mesh.adjacency(len(v), q)
    v = mesh.smooth(v, e, deg, 8)
    look = Look(views, seg, table, part, opt["groove"], opt["form"], opt["bevel"], use)
    n = mesh.normals(v, q)
    v = v + n * look.read(look.high, lo, size, v, n)[:, None]
    v = mesh.smooth(v, e, deg, 2)
    return v.astype(np.float32), q, lambda p, nn: look.read(look.maps, lo, size, p, nn)


def card(views, part, base):
    """花や草のような薄い物。図の向きごとに 1 枚の板を立て、絵で切り抜く。(頂点, 四角形, uv, [縦, 横, RGBA]) を返す。"""
    boxes = {k: _world(views, k, _box(m)) for k, m in part.masks.items()}
    f = next((k for k in FRONTAL if k in boxes), None)
    s = next((k for k in LATERAL if k in boxes), None)
    mid = {}
    for k, name in ((f, "x"), (s, "y")):
        if k:
            mid[name] = (boxes[k][0] + boxes[k][1]) / 2
    for k, name in ((f, "y"), (s, "x")):
        if k and name not in mid:
            mid[name] = float(np.median(base[k][part.masks[k]]))
    vs, uvs, ims, n = [], [], [], [k for k in (f, s) if k]
    H = max(_box(part.masks[k])[3] - _box(part.masks[k])[2] for k in n) + 4
    for k in n:
        b = _box(part.masks[k])
        a, c = max(0, b[2] - 2), max(0, b[0] - 2)
        m = part.masks[k][a:b[3] + 2, c:b[1] + 2]
        rgb = _bleed(views.color[k][a:b[3] + 2, c:b[1] + 2], grow(m, -1) if grow(m, -1).sum() > 20 else m)
        im = np.concatenate([rgb, blur(m.astype(np.float32), .6)[..., None]], 2)
        ims.append(np.pad(im, ((0, H + 2 - im.shape[0]), (0, 2), (0, 0))))
        h0, h1, z0, z1 = _world(views, k, (c, c + im.shape[1], a, a + im.shape[0]))
        q = [(h0, z0), (h1, z0), (h1, z1), (h0, z1)]
        vs += [(h, mid["y"], z) if k in FRONTAL else (mid["x"], h, z) for h, z in q]
        uvs.append((im.shape[1], im.shape[0]))
    atlas = np.concatenate(ims, 1)
    uv, x = [], 0
    for (w, h), im in zip(uvs, ims):
        W, HH = atlas.shape[1], atlas.shape[0]
        uv.append([(x / W, 0), ((x + w) / W, 0), ((x + w) / W, h / HH), (x / W, h / HH)]); x += im.shape[1]
    return np.array(vs, np.float32), np.arange(4 * len(n)).reshape(-1, 4), np.array(uv, np.float32), atlas


def rotors(views, seg, table, parts, base, opt):
    """回る部品。見えている弧から円筒の半径と軸を求め、見えている絵柄を 1 周分くり返す。同じ軸の部品は半径と軸をそろえる。"""
    out, cut = [], []
    for axis in ("x", "y"):
        group = [p for p in parts if p.spin == axis]
        if not group:
            continue
        ks = FRONTAL if axis == "x" else LATERAL
        k = max(ks, key=lambda k: sum(p.masks[k].sum() for p in group if k in p.masks))
        group = [p for p in group if k in p.masks]
        spans = []
        for p in group:
            m = p.masks[k]
            b = _box(m)
            rows, cols = m[b[2]:b[3]], m[:, b[0]:b[1]]
            c = [np.flatnonzero(cols[:, i]) for i in range(cols.shape[1] // 5, max(cols.shape[1] * 4 // 5, 1))]
            r = [np.flatnonzero(q) for q in rows[len(rows) // 4:len(rows) * 3 // 4] if q.any()]
            spans.append((np.median([q[0] for q in r if len(q)]), np.median([q[-1] + 1 for q in r if len(q)]),
                          np.percentile([q[0] for q in c if len(q)], 15), np.percentile([q[-1] + 1 for q in c if len(q)], 85)))
        spans = np.array(spans)
        lo = views.lo[0] if axis == "x" else views.lo[1]
        zlo, zhi = spans[:, 2].min() / RES - PAD, spans[:, 3].max() / RES - PAD
        zc, R = (zlo + zhi) / 2, (zhi - zlo) / 2 * 1.05
        neg = AXIS[k][1]
        near = float(np.median(np.concatenate([base[k][p.masks[k]] for p in group])))
        dc = near + R if neg else near - R
        strips = []
        for p, s in zip(group, spans):
            strips.append(_strip(views, seg, table, p, k, s, zc, R, opt))
        # 牙などに隠れて見えない所は、同じ軸のほかの部品の同じ位置から借りる
        W = min(c.shape[1] for c, _, _ in strips)
        fit = lambda a: a[:, np.minimum((np.arange(W) + .5) / W * a.shape[1], a.shape[1] - 1).astype(int)]
        strips = [(fit(c), fit(h), fit(o)) for c, h, o in strips]
        count = sum(o for _, _, o in strips)
        avg = sum(c * o[..., None] for c, _, o in strips) / np.maximum(count, 1)[..., None]
        havg = sum(h * o for _, h, o in strips) / np.maximum(count, 1)
        for p, s, (c, h, o) in zip(group, spans, strips):
            a0, a1 = s[0] / RES + lo + .004, s[1] / RES + lo - .004
            c = np.where(o[..., None], c, np.where(count[..., None] > 0, avg, 0))
            c = _bleed(c, o | (count > 0))
            h = np.where(o, h, np.where(count > 0, havg, 0))
            v, q, uv = _drum(a0, a1, R, h, p.stops)
            swap = (lambda v: v) if axis == "x" else (lambda v: v[:, [1, 0, 2]])
            c3 = np.array([(a0 + a1) / 2, dc, zc])
            v = v * np.array([1, 1 if neg else -1, 1])
            if not neg:
                q = q[:, ::-1]; uv = uv[:, ::-1]
            if axis == "y":
                q = q[:, ::-1]; uv = uv[:, ::-1]
            p.pivot = swap(c3[None])[0]
            out.append((p, swap(v).astype(np.float32), q, uv, c, h, R))
        cut.append(dict(axis=axis, view=k, a=(spans[:, 0].min() / RES + lo, spans[:, 1].max() / RES + lo), depth=dc, z=zc, R=R))
    return out, cut


def _strip(views, seg, table, p, k, s, zc, R, opt, px=320):
    """見えている弧を平らに延ばした、絵柄 1 つ分の帯。行は角度（下から上）、列は軸の向き。(色と材質, 高さ, 見えている所)"""
    m = p.masks[k]
    one = SimpleNamespace(color={k: views.color[k]}, mask={k: m})
    core = grow(m, -2)
    flat = texture.flatten_light(one, seg, .8)[k]
    maps = np.concatenate([flat, table[seg[k]]], 2)
    high = detail.height(one, k, seg, opt["groove"], opt["form"], opt["bevel"])
    t = ((np.arange(px) + .5) / px - .5) * 2 * np.pi / p.stops
    z = zc + R * np.sin(np.clip(t, -np.pi / 2, np.pi / 2))
    w = max(24, int((s[1] - s[0]) / RES / (2 * np.pi * R / p.stops) * px))
    u = s[0] + (np.arange(w) + .5) / w * (s[1] - s[0]) - .5
    vv, uu = np.meshgrid((z + PAD) * RES - .5, u, indexing="ij")
    return bilinear(maps, uu, vv), bilinear(high, uu, vv), (bilinear(core.astype(np.float32), uu, vv) > .5) & (np.cos(t) > .25)[:, None]


def _drum(a0, a1, R, h, stops, around=132, along=18):
    """軸が x の円筒（中心が原点、手前が −y）。側面は絵の高さで彫り、両端はふたで閉じる。"""
    around = around // stops * stops
    half = (a1 - a0) / 2
    t = np.arange(around) / around * 2 * np.pi
    x = np.linspace(-1, 1, along)
    rows = ((t / (2 * np.pi) * stops + .5) % 1) * h.shape[0] - .5
    vv, uu = np.meshgrid(np.clip(rows, 0, h.shape[0] - 1), (x + 1) / 2 * h.shape[1] - .5, indexing="ij")
    r = R + bilinear(h, uu, vv) - .012 * np.clip((np.abs(x) - .9) / .1, 0, 1)[None] ** 2
    v = np.stack([np.broadcast_to(x[None] * half, r.shape), -r * np.cos(t)[:, None], r * np.sin(t)[:, None]], 2).reshape(-1, 3)
    i, j = np.meshgrid(np.arange(around), np.arange(along - 1), indexing="ij")
    i, j = i.ravel(), j.ravel()
    k = (i + 1) % around
    q = np.stack([i * along + j, i * along + j + 1, k * along + j + 1, k * along + j], 1)
    f = lambda i, j: np.stack([j / (along - 1), i / around * stops + .5], 1)
    uv = np.stack([f(i, j), f(i, j + 1), f(i + 1, j + 1), f(i + 1, j)], 1)
    # ふた: 縁の内側へ 2 段で閉じる（軸の穴のように少しくぼませる）
    n = len(v)
    faces, uvs, extra = [q], [uv], []
    for side, col in ((-1, 0), (1, along - 1)):
        rim = np.arange(around) * along + col
        for r1, dx in ((.82, 0.), (.74, -.02), (.18, -.02)):
            ring = n + sum(len(e) for e in extra) + np.arange(around)
            extra.append(np.stack([np.full(around, side * (half + dx)), -R * r1 * np.cos(t), R * r1 * np.sin(t)], 1))
            a, b = np.arange(around), (np.arange(around) + 1) % around
            g = np.stack([rim[a], rim[b], ring[b], ring[a]], 1)
            faces.append(g if side < 0 else g[:, ::-1])
            c = np.stack([np.full(around, .03 if side < 0 else .97), a / around * stops + .5], 1)
            uvs.append(np.repeat(c[:, None], 4, 1)); rim = ring
        mid = n + sum(len(e) for e in extra)
        extra.append(np.array([[side * (half - .02), 0, 0]]))
        a = np.arange(0, around, 2); b, c2 = a + 1, (a + 2) % around
        g = np.stack([rim[a], rim[b], rim[c2], np.full(len(a), mid)], 1)
        faces.append(g if side < 0 else g[:, ::-1])
        uvs.append(np.repeat(np.stack([np.full(len(a), .03 if side < 0 else .97), a / around * stops + .5], 1)[:, None], 4, 1))
    return np.concatenate([v] + extra), np.concatenate(faces).astype(np.int32), np.concatenate(uvs).astype(np.float32)


def cavity(f, ax, views, cuts, opening, clear=.022):
    """体に、回る部品が収まるくぼみと、図で見えている開口部を空ける。"""
    X, Y, Z = ax[0][:, None, None], ax[1][None, :, None], ax[2][None, None, :]
    for c in cuts:
        A, D = (X, Y) if c["axis"] == "x" else (Y, X)
        a0, a1 = c["a"]
        if c["view"] in opening:
            b = _world(views, c["view"], _box(opening[c["view"]]))
            a0, a1 = min(a0, b[0]), max(a1, b[1])
        drum = np.minimum(c["R"] + clear - np.hypot(D - c["depth"], Z - c["z"]), np.minimum(A - a0, a1 - A) + clear)
        f = np.minimum(f, -drum)
        for k, m in opening.items():
            if k != c["view"]:      # 横の図は斜めから描かれがちなので、正面として見える図の口だけを開ける
                continue
            sd = blur((edt(m) - edt(~m)).astype(np.float32), 1.5) / RES
            h = ax[0] if k in FRONTAL else ax[1]
            z, hh = np.meshgrid(ax[2], h, indexing="ij")
            s = bilinear(sd, *views.grid(k, hh, z)).T
            s = s[:, None, :] if k in FRONTAL else s[None, :, :]
            depth = Y if k in FRONTAL else X
            at = c["depth"]
            toward = at - depth if AXIS[k][1] else depth - at
            f = np.minimum(f, -np.minimum(s, toward))
    return f.astype(np.float32)
