"""2D 輪郭の生成と加工（bpy に依存しない。通常の Python でテストできる）。

輪郭は (x, z) の並びで、反時計回りを正とする。
"""
from math import atan2, ceil, cos, hypot, pi, sin


def area(poly):
    return 0.5 * sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1]))


def ccw(poly):
    return list(poly) if area(poly) > 0 else list(reversed(poly))


def offset(poly, d, closed=True, limit=2.5):
    """輪郭を法線方向へ d だけずらす（反時計回りなら正で外側）。角は留め継ぎ。"""
    n, out = len(poly), []
    for i, (x, z) in enumerate(poly):
        prev = poly[i - 1] if (closed or i) else None
        nxt = poly[(i + 1) % n] if (closed or i < n - 1) else None
        normals = []
        for a, b in ((prev, (x, z)), ((x, z), nxt)):
            if a is None or b is None:
                continue
            dx, dz = b[0] - a[0], b[1] - a[1]
            length = hypot(dx, dz)
            if length > 1e-9:
                normals.append((dz / length, -dx / length))
        if not normals:
            out.append((x, z))
            continue
        nx = sum(v[0] for v in normals) / len(normals)
        nz = sum(v[1] for v in normals) / len(normals)
        sq = nx * nx + nz * nz
        k = min(1.0 / sq if sq > 1e-6 else limit, limit)
        out.append((x + nx * k * d, z + nz * k * d))
    return out


def circle(r, seg=48, cx=0.0, cz=0.0, start=0.0):
    return [(cx + r * cos(start + 2 * pi * i / seg), cz + r * sin(start + 2 * pi * i / seg)) for i in range(seg)]


def ngon(r, sides, cx=0.0, cz=0.0, rot=0.0):
    return circle(r, sides, cx, cz, rot)


def rect(w, h, cx=0.0, cz=0.0):
    return [(cx - w / 2, cz - h / 2), (cx + w / 2, cz - h / 2), (cx + w / 2, cz + h / 2), (cx - w / 2, cz + h / 2)]


def rrect(w, h, r, seg=5, cx=0.0, cz=0.0):
    out = []
    for qx, qz, a0 in ((1, -1, -pi / 2), (1, 1, 0), (-1, 1, pi / 2), (-1, -1, pi)):
        ox, oz = cx + qx * (w / 2 - r), cz + qz * (h / 2 - r)
        out += [(ox + r * cos(a0 + pi / 2 * i / seg), oz + r * sin(a0 + pi / 2 * i / seg)) for i in range(seg + 1)]
    return out


def chamfer_rect(w, h, c, cx=0.0, cz=0.0):
    x, z = w / 2, h / 2
    pts = [(x - c, -z), (x, -z + c), (x, z - c), (x - c, z), (-x + c, z), (-x, z - c), (-x, -z + c), (-x + c, -z)]
    return [(cx + a, cz + b) for a, b in pts]


def arch(w, h, seg=20, cx=0.0, z0=0.0, pointed=0.0):
    """下が平らで上が円弧の窓。pointed > 0 で尖頭アーチになる。"""
    half = w / 2
    r = half * (1 + pointed)
    a1 = pi if not pointed else None
    pts = [(cx - half, z0), (cx + half, z0)]
    rise = half if not pointed else (r * r - (r - half) ** 2) ** 0.5
    spring = z0 + h - rise
    if a1:
        pts += [(cx + half * cos(pi * i / seg), spring + half * sin(pi * i / seg)) for i in range(seg + 1)]
        return pts
    top = atan2(rise, r - half)
    k = seg // 2
    right = [(cx + half - r + r * cos(top * i / k), spring + r * sin(top * i / k)) for i in range(k + 1)]
    pts += right
    pts += [(2 * cx - x, z) for x, z in reversed(right[:-1])]
    return pts


def gear(teeth, r_out, depth, duty=0.5, taper=0.7, cx=0.0, cz=0.0, rot=0.0):
    pts, step = [], 2 * pi / teeth
    r_in = r_out - depth
    for i in range(teeth):
        a = rot + i * step
        half, tip = step * duty / 2, step * duty / 2 * taper
        for r, da in ((r_in, -half), (r_out, -tip), (r_out, tip), (r_in, half)):
            pts.append((cx + r * cos(a + da), cz + r * sin(a + da)))
        pts.append((cx + r_in * cos(a + step / 2), cz + r_in * sin(a + step / 2)))
    return pts


def spoke_holes(count, r_in, r_out, spoke, seg=8, cx=0.0, cz=0.0, rot=0.0):
    """歯車や輪の肉抜き。spoke は腕の幅。"""
    holes = []
    for i in range(count):
        a0, a1 = rot + 2 * pi * i / count, rot + 2 * pi * (i + 1) / count
        go, gi = spoke / 2 / r_out, spoke / 2 / r_in
        outer = [a0 + go + (a1 - a0 - 2 * go) * k / seg for k in range(seg + 1)]
        inner = [a0 + gi + (a1 - a0 - 2 * gi) * k / seg for k in range(seg + 1)]
        holes.append([(cx + r_out * cos(a), cz + r_out * sin(a)) for a in outer]
                     + [(cx + r_in * cos(a), cz + r_in * sin(a)) for a in reversed(inner)])
    return holes


def ring_sector(r_in, r_out, a0, a1, seg=24, cx=0.0, cz=0.0):
    k = [a0 + (a1 - a0) * i / seg for i in range(seg + 1)]
    return ([(cx + r_out * cos(a), cz + r_out * sin(a)) for a in k]
            + [(cx + r_in * cos(a), cz + r_in * sin(a)) for a in reversed(k)])


def spline(points, per=8, closed=False):
    """Catmull-Rom。次元は問わない。"""
    n, out = len(points), []
    segs = n if closed else n - 1
    for i in range(segs):
        if closed:
            p = [points[(i + k) % n] for k in (-1, 0, 1, 2)]
        else:
            p = [points[max(0, min(n - 1, i + k))] for k in (-1, 0, 1, 2)]
        for j in range(per):
            t = j / per
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                                    + (3 * b - a - 3 * c + d) * t ** 3) for a, b, c, d in zip(*p)))
    if not closed:
        out.append(tuple(points[-1]))
    return out


def spiral(cx, cz, r0, r1, a0, turns, seg=28):
    """r0 から r1 へ巻き込む渦。turns は負で時計回り。"""
    out = []
    for i in range(seg + 1):
        t = i / seg
        r = r0 * (r1 / r0) ** t
        a = a0 + 2 * pi * turns * t
        out.append((cx + r * cos(a), cz + r * sin(a)))
    return out


def resample(points, spacing, closed=False):
    pts = list(points) + ([points[0]] if closed else [])
    lens = [hypot(*(b - a for a, b in zip(p, q))) for p, q in zip(pts, pts[1:])]
    total = sum(lens)
    count = max(1, ceil(total / spacing - 1e-6))
    out, step, i, acc = [], total / count, 0, 0.0
    for k in range(count + (0 if closed else 1)):
        target = min(k * step, total)
        while i < len(lens) - 1 and acc + lens[i] < target - 1e-12:
            acc += lens[i]
            i += 1
        t = (target - acc) / lens[i] if lens[i] else 0
        out.append(tuple(a + (b - a) * t for a, b in zip(pts[i], pts[i + 1])))
    return out
