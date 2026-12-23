"""頭のメッシュ。目と口は同心の輪で囲み、残りは縦横の格子でつなぐ。"""
import numpy as np

from .surface import HeadSurface

AZ = np.radians([0, 5, 10, 16, 23, 30, 37, 43, 49, 56, 66, 78, 90, 105, 120, 135, 150, 165, 180])
AZ = np.concatenate([-AZ[1:-1][::-1], AZ])
EL = np.radians([-70, -61, -53, -45, -37, -29, -21, -13, -5, 3, 10, 17, 25, 34, 44, 54, 64, 74, 82])
EYE_RINGS = (.28, .54, .78, 1.0)
MOUTH_RINGS = (.35, .68, 1.0)


def _loop(i0, i1, j0, j1):
    """格子のブロックの外周。左下から反時計回り。"""
    return ([(i, j0) for i in range(i0, i1)] + [(i1, j) for j in range(j0, j1)]
            + [(i, j1) for i in range(i1, i0, -1)] + [(i0, j) for j in range(j1, j0, -1)])


def build_head(s: HeadSurface):
    """粗いメッシュ。返り値: (方位, 段, 奥行きのずれ) の頂点, 面, 面の区画名"""
    A, T, D, F, tag = [], [], [], [], []
    ni, nj = len(AZ), len(EL)
    ia = {round(float(np.degrees(a))): i for i, a in enumerate(AZ)}
    je = {round(float(np.degrees(e))): j for j, e in enumerate(EL)}
    for t in EL:
        A += list(AZ); T += [t] * ni; D += [0.] * ni
    vid = lambda i, j: j * ni + (i % ni)
    eye = {+1: (ia[10], ia[66]), -1: (ia[-66], ia[-10])}
    ej = (je[-21], je[25])
    mi, mj = (ia[-23], ia[23]), (je[-45], je[-21])

    def inside(i, j):
        return (any(a <= i < b and ej[0] <= j < ej[1] for a, b in eye.values())
                or (mi[0] <= i < mi[1] and mj[0] <= j < mj[1]))

    for j in range(nj - 1):
        for i in range(ni):
            if not inside(i, j):
                F.append([vid(i, j), vid(i + 1, j), vid(i + 1, j + 1), vid(i, j + 1)])
                tag.append('skin')
    A.append(0.); T.append(np.pi / 2); D.append(0.)
    for i in range(ni):
        F.append([vid(i, nj - 1), vid(i + 1, nj - 1), len(A) - 1]); tag.append('skin')

    def rings(loop, x, z, ks, inward, name):
        """外周から目や口の縁へ、輪を何重か入れる。角の先まで回り込むよう方位で補間する。"""
        base = [vid(i, j) for i, j in loop]
        a0, t0 = np.array([A[k] for k in base]), np.array([T[k] for k in base])
        a1, t1 = s.uv(x, z)
        n, prev = len(base), base
        for k, d, nm in [(k, 0., 'skin') for k in ks] + [(1., inward, name)]:
            cur = list(range(len(A), len(A) + n))
            A.extend(a0 * (1 - k) + a1 * k); T.extend(t0 * (1 - k) + t1 * k); D.extend([d] * n)
            for q in range(n):
                r = (q + 1) % n
                F.append([prev[q], prev[r], cur[r], cur[q]]); tag.append(nm)
            prev = cur
        return prev

    for side, (i0, i1) in eye.items():
        lp = _loop(i0, i1, *ej)
        n, m = i1 - i0, ej[1] - ej[0]
        # 下まぶた → 目尻 → 上まぶた → 目頭。四角い目なので辺ごとに割りふる
        e = np.linspace(0, 1, m + 1)
        bot = np.linspace(.10, .90, n + 1)[:-1]
        us = np.concatenate([bot, .90 + .10 * e[:-1] ** .5, np.linspace(1, 0, n + 1)[:-1], .10 * (1 - e[:-1]) ** 0 * (e[:-1]) ** 1])
        lid = np.concatenate([-np.ones(n + m), np.ones(n), -np.ones(m)])
        u = us if side > 0 else 1 - us
        x = np.where(lid > 0, s.eye_curve(side, u, 1)[0], s.eye_curve(side, u, -1)[0])
        z = np.where(lid > 0, s.eye_curve(side, u, 1)[1], s.eye_curve(side, u, -1)[1])
        rings(lp, x, z, EYE_RINGS, .030, 'rim')
    lp = _loop(*mi, *mj)
    n, m = mi[1] - mi[0], mj[1] - mj[0]
    c = np.arctan2(m, n)
    seg = ((np.pi + c, 2 * np.pi - c, n), (2 * np.pi - c, 2 * np.pi + c, m),
           (2 * np.pi + c, 3 * np.pi - c, n), (3 * np.pi - c, 3 * np.pi + c, m))
    ang = np.concatenate([np.linspace(a, b, k + 1)[:-1] for a, b, k in seg])
    cur = rings(lp, *s.mouth_curve(ang), MOUTH_RINGS, .06 if s.p.mouth_open >= .6 else .001, 'mouth')
    A.append(0.); T.append(float(np.mean([T[k] for k in cur]))); D.append(.09 if s.p.mouth_open >= .6 else .001)
    for q in range(len(cur)):
        F.append([cur[q], cur[(q + 1) % len(cur)], len(A) - 1]); tag.append('mouth')
    return np.array(A), np.array(T), np.array(D), F, tag


def ribbon(s, x, z, half, off=.006, thick=.006):
    """顔の面に沿う帯。まつ毛、二重の線、眉に使う。half は各点の (上, 下) の幅。"""
    x, z = np.asarray(x, float), np.asarray(z, float)
    d = np.gradient(np.stack([x, z], -1), axis=0)
    d /= np.linalg.norm(d, axis=1)[:, None] + 1e-9
    nrm = np.stack([-d[:, 1], d[:, 0]], -1)
    nrm *= np.where(nrm[:, 1:2] < 0, -1, 1)
    half = np.asarray(half, float)
    c = np.stack([x, z], -1)
    a, b = c + nrm * half[:, :1], c - nrm * half[:, 1:]
    m, n = (a + b) / 2, len(x)
    P = np.concatenate([s.front(a[:, 0], a[:, 1], off), s.front(m[:, 0], m[:, 1], off + thick), s.front(b[:, 0], b[:, 1], off)])
    F = []
    for i in range(n - 1):
        F += [[i, i + 1, n + i + 1, n + i], [n + i, n + i + 1, 2 * n + i + 1, 2 * n + i]]
    return P, F


def lash_parts(s, side, shut):
    """上まつ毛。まぶたの線からひさしのように前へ張り出す厚みのある帯で、目頭は二またに
    とがり、目尻は外へはね、そこから細い房が下がる。"""
    p = s.p
    w = p.eye_out - p.eye_in
    u = np.linspace(0, 1, 15)
    lid = s.front(*s.eye_curve(side, u, 1))

    def edge(k, dz, off):
        """まぶたに沿った位置 k(0=目頭 1=目尻、外側へは直線でのばす)から上へ dz、前へ off"""
        k, dz, off = np.broadcast_arrays(*(np.asarray(q, float) for q in (k, dz, off)))
        q = np.stack([np.interp(k, u, lid[:, i]) for i in range(3)], -1)
        d0, d1 = (lid[1] - lid[0]) / u[1], (lid[-1] - lid[-4]) / (u[-1] - u[-4])
        d0[2], d1[2] = 0, 0
        q = q + np.minimum(k, 0)[:, None] * d0 + np.maximum(k - 1, 0)[:, None] * d1 * .9
        t = np.stack([np.interp(k, u, np.gradient(lid[:, i])) for i in (0, 1)], -1) * side
        n = np.stack([t[:, 1], -t[:, 0], 0 * k], -1)
        n /= np.linalg.norm(n, axis=1)[:, None]
        q = q + n * off[:, None]
        q[:, 2] += dz
        return q
    h = p.lash_thick * (1 - .5 * shut)
    k = np.concatenate([np.linspace(.03, 1.06, 16)])
    top = h * np.interp(k, [0, .12, .5, 1.06], [.040, .048, .054, .056])
    m = len(k)
    P = np.concatenate([edge(k, top, .014), edge(k, top - .004, .044), edge(k, 0 * k + .012, .034), edge(k, 0 * k - .003, .012)])
    F = [[r * m + i, r * m + i + 1, (r + 1) * m + i + 1, (r + 1) * m + i] for r in range(3) for i in range(m - 1)]
    out = {'lash': (P, F)}
    # 目頭の先。帯の端からそのまま細くなる
    a = np.linspace(0, 1, 7)
    kk = k[0] + (-.13 - k[0]) * a
    hi, lo = top[0] + (.008 - top[0]) * a ** 1.3, -.003 + .011 * a
    out['inner'] = (np.concatenate([edge(kk, hi, .044 - .012 * a), edge(kk, lo, .034 - .004 * a)]),
                    [[i, i + 1, 8 + i, 7 + i] for i in range(6)])
    # 目尻は、帯の上半分と下半分がそれぞれ外へとがり、間に切れ込みが1つ入る
    a = np.linspace(0, 1, 5)
    for i, (z0, z1, out_k, zt) in enumerate(((.014, top[-1], .085, .054), (-.003, .046, .074, .010))):
        kk = k[-1] - .02 + (out_k * p.lash_wing + .02) * a
        out['spike%d' % i] = (np.concatenate([edge(kk, z1 + (h * zt - z1) * a, .042), edge(kk, z0 + (h * zt - z0) * a, .036)]),
                              [[i, i + 1, 6 + i, 5 + i] for i in range(4)])
    if shut < .5 and p.lash_tail:
        # 目尻から下がる三角の房。目に近い側がまっすぐで、外側が斜めに寄る
        ln = p.lash_tail * (1 - 2 * shut)
        a = np.linspace(0, 1, 8)
        z = h * .020 - (h * .020 + ln) * a
        inner = np.full(8, .955) + .015 * a
        outer = inner + .190 * (1 - a) ** .8 + .003
        out['tail'] = (np.concatenate([edge(inner, z, .030 - .016 * a), edge(outer, z, .030 - .016 * a)]),
                       [[i, i + 1, 9 + i, 8 + i] for i in range(7)])
    return out


def eye_parts(s, side):
    """まつ毛・二重・下まつ毛・眉。目の開き具合に追従する。"""
    p = s.p
    out = {}
    shut = max(p.blink, p.smile_eye)
    out.update(lash_parts(s, side, shut))
    k2 = np.linspace(.05, .52, 14)
    x, z = s.eye_curve(side, k2, 1)
    t = np.sin(np.linspace(0, np.pi, 14)) ** .8
    out['crease'] = ribbon(s, x, z + p.lash_thick * (.053 + .012 * np.clip(k2 * 2, 0, 1)) * (1 - .4 * shut), np.stack([.0045 * t + .0003] * 2, -1), .003, .001)
    k4 = np.linspace(0, 1, 18)
    c = p.eye_in + p.brow_in
    bz = p.brow_z + .010 * np.sin(k4 * np.pi) + p.brow_angle * (k4 - .45) * .11
    # 眉頭は太く丸く、眉尻へ細くなる
    t = p.brow_thick * (.0066 * np.minimum(k4 / .06, 1) ** .5 * (1 - k4) ** .7 + .0004)
    out['brow'] = ribbon(s, side * (c + p.brow_len * k4), bz, np.stack([t, t], -1), .006, .003)
    return out


IRIS_SQUARE = 2.4  # 瞳の角ばり。2で楕円


def eyeball(s, side, n=32, m=8):
    """白目(奥の面)と、瞳(絵を貼る板)。(頂点, 面, UV)"""
    p = s.p
    th = np.linspace(0, 2 * np.pi, n, endpoint=False)
    sq = lambda v, e: np.sign(v) * np.abs(v) ** (2 / e)

    def disc(cx, cz, rx, rz, off, bowl, e):
        ux, uz = sq(np.cos(th), e), sq(np.sin(th), e)
        P, F, UV = [s.front(cx, cz, -off - bowl)], [], [(.5, .5)]
        for r in np.linspace(0, 1, m + 1)[1:]:
            P += list(s.front(np.clip(cx + rx * r * ux, -.462, .462), cz + rz * r * uz, -off - bowl * (1 - r * r)))
            UV += list(zip(.5 + .5 * r * ux, .5 + .5 * r * uz))
        for i in range(n):
            F.append([0, 1 + i, 1 + (i + 1) % n])
        for k in range(m - 1):
            a, b = 1 + k * n, 1 + (k + 1) * n
            F += [[a + i, b + i, b + (i + 1) % n, a + (i + 1) % n] for i in range(n)]
        return np.array(P), F, UV
    w = p.eye_out - p.eye_in
    white = disc(side * (p.eye_in + w / 2), p.eye_top - p.eye_h / 2, w * .62, p.eye_h * .62, .027, .006, 4)
    iris = disc(side * (p.eye_in + w * p.iris_x), p.iris_z, p.iris_w, p.iris_h, .021, .003, IRIS_SQUARE)
    glint = disc(side * (p.eye_in + w * p.iris_x) + p.glint[0], p.iris_z + p.glint[1], p.glint[2], p.glint[3], .012, 0, 2)
    return white, iris, glint
