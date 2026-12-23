"""キャラの GLB に、右手で柄を握る形（シェイプキー「grip」）を足す。指の骨がないモデル用。

    blender -b --factory-startup --python grip.py -- 入力.glb 出力.glb

元の形・骨・動き・塗りには触れず、頂点の差分だけを書き足す。最後に、柄の中心と向き（手の骨の座標）を JSON で表示する。
座標は手の骨が基準: x = 指先の方向、y = 親指側（武器の刃先の方向）、z = 手のひらが向く方向。
"""
import heapq
import json
import struct
import sys

import numpy as np

KINDS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
TYPES = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}
HANDLE = .0125          # 柄の半径
FINGER = .0072          # 指の半径
WRAP = HANDLE + FINGER
THUMB = .036            # 親指の、曲げる長さ


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def unit(v):
    return v / np.linalg.norm(v)


def turn(a, b):
    """a を b へ向ける最小の回転。"""
    v, c = np.cross(a, b), float(a @ b)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


class Glb:
    def __init__(self, path):
        d = open(path, "rb").read()
        n = struct.unpack("<I", d[12:16])[0]
        self.doc, self.bin = json.loads(d[20:20 + n]), bytearray(d[28 + n:])

    def read(self, i):
        a = self.doc["accessors"][i]
        v = self.doc["bufferViews"][a["bufferView"]]
        assert "byteStride" not in v
        k = KINDS[a["type"]]
        return np.frombuffer(bytes(self.bin), TYPES[a["componentType"]], a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k)

    def add(self, x):
        x = x.astype("<f4")
        self.bin += b"\0" * (-len(self.bin) % 4)
        self.doc["bufferViews"].append({"buffer": 0, "byteOffset": len(self.bin), "byteLength": x.nbytes, "target": 34962})
        self.bin += x.tobytes()
        self.doc["accessors"].append({"bufferView": len(self.doc["bufferViews"]) - 1, "componentType": 5126, "count": len(x), "type": "VEC3",
                                      "min": x.min(0).tolist(), "max": x.max(0).tolist()})
        return len(self.doc["accessors"]) - 1

    def save(self, path):
        self.bin += b"\0" * (-len(self.bin) % 4)
        self.doc["buffers"][0]["byteLength"] = len(self.bin)
        j = json.dumps(self.doc, ensure_ascii=False, separators=(",", ":")).encode()
        j += b" " * (-len(j) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(self.bin)) + struct.pack("<II", len(j), 0x4E4F534A) + j
                    + struct.pack("<II", len(self.bin), 0x004E4942) + self.bin)


def islands(keep, faces):
    """keep の頂点だけでつながった島。大きい順。"""
    p = np.arange(len(keep))

    def root(i):
        while p[i] != i:
            p[i] = p[p[i]]
            i = p[i]
        return i
    for t in faces[keep[faces].all(1)]:
        for q in t[1:]:
            p[root(q)] = root(t[0])
    r = np.array([root(i) for i in range(len(keep))])
    out = [np.flatnonzero(keep & (r == k)) for k in np.unique(r[keep])]
    return sorted([o for o in out if len(o) > 8], key=len, reverse=True)


def walk(q, near, faces, starts):
    """表面をたどった距離。starts は (頂点, はじめの値)。"""
    links = [[] for _ in q]
    for a, b, c in faces[near[faces].all(1)]:
        for i, j in ((a, b), (b, c), (c, a)):
            w = float(np.linalg.norm(q[i] - q[j]))
            links[i].append((j, w))
            links[j].append((i, w))
    far = np.full(len(q), np.inf)
    todo = []
    for i, d in starts:
        far[i] = d
        todo.append((d, i))
    heapq.heapify(todo)
    while todo:
        d, i = heapq.heappop(todo)
        if d > far[i]:
            continue
        for j, w in links[i]:
            if d + w < far[j]:
                far[j] = d + w
                heapq.heappush(todo, (d + w, j))
    return far


def skin(q, near, faces, tips):
    """手の皮だけを選ぶ。どれかの指の先から、表面をたどって手首まで届く範囲（袖は、手首を回り込むので遠い）。"""
    at = [int(np.argmin(np.where(near, np.linalg.norm(q - t, axis=1), 9))) for t in tips]
    return walk(q, near, faces, [(i, -np.linalg.norm(q[i]) * 1.3) for i in at]) < 0     # 手首（原点）までの距離を、使いきったら終わり


def digits(q, hand, faces):
    """指 4 本（人差し指から）と親指。それぞれ、付け根・先への向き・長さ。"""
    found = []                                      # 切る深さを変えながら、分かれた島を集める
    for cut in np.arange(.036, .085, .002):
        for isl in islands(hand & (q[:, 0] > cut), faces):
            wide = np.ptp(q[isl], 0)
            if wide[1] < .030 and wide[0] > .010:
                found.append((cut, isl))
    fingers = []
    for cut, isl in sorted(found, key=lambda x: x[0]):   # 浅いところで分かれた、長い島を優先
        tip = q[isl][np.argmax(q[isl][:, 0])]
        if all(np.linalg.norm(tip - t) > .004 for _, t in fingers):
            fingers.append((isl, tip))
    fingers = sorted(fingers, key=lambda x: -x[1][1])
    assert len(fingers) == 4, [t.tolist() for _, t in fingers]
    top = q[hand & (q[:, 0] < .058)][:, 1].max()    # 親指は、いちばん前へ出ている 2cm ぶん
    thumb = max(islands(hand & (q[:, 1] > top - .020) & (q[:, 0] < .058), faces), key=lambda i: q[i][:, 1].max())
    out = []
    for tip in [t for _, t in fingers] + [q[thumb][np.argmax(q[thumb][:, 1])]]:
        # 指先から表面をたどり、等しい距離の輪の中心をつなぐと、指の芯になる
        far = walk(q, hand, faces, [(int(np.argmin(np.linalg.norm(q - tip, axis=1))), 0.0)])
        core = []
        for s in np.arange(.010, .050, .002):
            ring = q[np.abs(far - s) < .004]
            if len(ring) < 5:
                continue
            c = (ring.min(0) + ring.max(0)) / 2
            if np.linalg.norm(ring - c, axis=1).max() > .0135:     # 手のひらまで広がった
                break
            core.append(c)
        core = np.array(core)
        d = unit(core[:2].mean(0) - core[-3:].mean(0))
        end = core.mean(0) + d * ((tip - core.mean(0)) @ d)
        L = float(np.clip(s + .003, .030, .046))
        out.append((end - d * L, d, L))
    return out


def follow(rest, d, s, curve):
    """直線 rest + d*s に沿う点を、曲線 curve（一定間隔 step の折れ線、始点は s=0）へ巻き付ける。"""
    pts, step = curve
    tan = np.diff(pts, axis=0)
    tan /= np.linalg.norm(tan, axis=1, keepdims=True)
    rot = [turn(d, tan[0])]
    for a, b in zip(tan[:-1], tan[1:]):
        rot.append(turn(a, b) @ rot[-1])
    return pts, np.array(rot), step


def bend(p, base, d, curve):
    pts, rot, step = follow(base, d, None, curve)
    s = (p - base) @ d
    off = p - base - s[:, None] * d
    x = np.clip(s / step, 0, len(rot) - 1.001)
    i = x.astype(int)
    k = (x - i)[:, None]
    mid = pts[i] * (1 - k) + pts[i + 1] * k + np.maximum(s - (len(rot) - 1) * step, 0)[:, None] * (rot[-1] @ d)
    a, b = np.einsum("nij,nj->ni", rot[i], off), np.einsum("nij,nj->ni", rot[np.minimum(i + 1, len(rot) - 1)], off)
    return mid + a * (1 - k) + b * k, s


def sweep(base, tan, length):
    """向きの列 tan をたどってできる曲線。向きが連続なので、途中で折れない。"""
    step = length / (len(tan) - 1)
    mid = (tan[1:] + tan[:-1]) / 2
    return np.vstack([base, base + np.cumsum(mid / np.linalg.norm(mid, axis=1, keepdims=True) * step, axis=0)]), step


def curls(base, d, length, n=40):
    """指 1 本の、曲がり方の候補。付け根では元の向きのまま、少しずつ手のひら側へ巻く。"""
    s = np.linspace(0, length, n)
    out = []
    for r in np.linspace(.011, .034, 24):
        for wait in (0.0, .003, .006, .009):
            ramp = .008                             # 曲がり始めをなだらかにする長さ
            t = np.maximum(s - wait, 0)
            turned = np.where(t < ramp, t * t / (2 * ramp), t - ramp / 2) / r
            first = np.arctan2(d[2], d[0])
            for back in np.radians([0, 15, 30, 45, 60, 75]):        # はじめから内へ倒れている指（小指）は、付け根で起こしてから巻く
                if back and first - back < -.2:
                    continue
                out.append(turned_curve(base, d, s, length, first - back * smooth(s / .014) + turned))
    return out


def turned_curve(base, d, s, length, th):
    side = d[1] * (1 - .8 * smooth(s / (length * .9)))      # 開いた指を、だんだん閉じる
    flat = np.sqrt(1 - side ** 2)
    return sweep(base, np.stack([np.cos(th) * flat, side, np.sin(th) * flat], 1), length)


def gap(pts, c):
    return np.hypot(pts[..., 0] - c[0], pts[..., 2] - c[1])


def fit(roots, lines, knuckle):
    """指 4 本が無理なく触れる柄の位置と、それぞれの曲がり方。"""
    options = []
    for r, (m, d, L) in zip(roots, lines):
        options.append(curls(r, d, (m + d * L - r) @ d))
    pts = [np.array([c[0] for c in o]) for o in options]
    best = None
    for cx in knuckle + np.arange(-.014, .012, .002):
        for cz in roots[:, 2].mean() + WRAP + np.arange(-.004, .010, .002):
            cost, pick = 0, []
            for p in pts:
                e = gap(p, (cx, cz)) - WRAP
                e = (np.where(e < 0, e * 2.5, e)[:, 10:] ** 2).mean(1)       # めり込みは、すき間より重く見る
                pick.append(int(np.argmin(e)))
                cost += e.min()
            if best is None or cost < best[0]:
                best = (cost, (cx, cz), pick)
    print("すき間 (mm / 全高 1m)", round(float(np.sqrt(best[0] / 4)) * 1000, 2))
    return best[1], [o[i] for o, i in zip(options, best[2])]


def press(base, d, length, c, index):
    """親指。人差し指をよけて、反対側から柄に添える向きを探す。"""
    k = smooth(np.linspace(0, 1, 40) / .8)
    best = None
    for a in np.linspace(-np.pi, np.pi, 48, endpoint=False):
        side = unit(np.cross(d, [0.3, 0.5, 0.8]))
        side = np.cos(a) * side + np.sin(a) * np.cross(d, side)
        for ang in np.radians(np.arange(0, 80, 5)):
            tan = np.cos(ang * k)[:, None] * d + np.sin(ang * k)[:, None] * side
            curve = sweep(base, tan, length)
            e = gap(curve[0], c) - WRAP - .0015
            near = np.linalg.norm(curve[0][:, None] - index[None], axis=2).min()
            cost = (np.where(e < 0, e * 4, 0) ** 2).mean() + (e[-14:] ** 2).mean() + 4 * max(0, .015 - near) ** 2 + (ang * .0012) ** 2
            if best is None or cost < best[0]:
                best = (cost, curve)
    return best[1]


def grip(q, hand, faces):
    """握った形の頂点と、柄の中心（x, z）と、柄を持つ位置（y）。"""
    lines = digits(q, hand, faces)
    hand = skin(q, hand, faces, [m + d * L for m, d, L in lines])
    roots = np.array([m for m, _, _ in lines[:4]])
    knuckle = roots[:, 0].mean()
    # 手のひらの幅の向きを武器の向きへそろえるための、手首のひねり
    row = roots[0] - roots[3]
    angle = np.arctan2(row[2], row[1])
    axis = roots.mean(0) * np.array([0, 1, 1])

    tm, td, tl = lines[4]

    def twist(p):
        s = np.clip((p - tm) @ td, -.01, tl)[:, None]
        inside = smooth((np.linalg.norm(p - tm - s * td, axis=1) - .013) / .006)     # 0 = 親指の上
        away = np.linalg.norm((p - axis)[:, 1:], axis=1)
        a = -angle * smooth(p[:, 0] / (knuckle * .8)) * (1 - smooth((away - .040) / .012) * (p[:, 0] < knuckle * .5) * inside)
        c, s, r = np.cos(a), np.sin(a), p - axis * smooth(p[:, :1] / knuckle)
        t = np.stack([r[:, 0], r[:, 1] * c - r[:, 2] * s, r[:, 1] * s + r[:, 2] * c], 1)
        return t + axis * smooth(p[:, :1] / knuckle)
    q = np.where(hand[:, None], twist(q), q)
    lines = digits_after(lines, twist)
    roots = np.array([m for m, _, _ in lines[:4]])
    (cx, cz), curves = fit(roots, lines, knuckle)
    info = [(r, d) for r, (_, d, _) in zip(roots, lines)]
    m, d, L = lines[4]
    base = m - d * (THUMB - L)
    curves.append(press(base, d, THUMB, (cx, cz), curves[0][0]))
    info.append((base, d))
    # いちばん近い指に付ける
    dist = []
    for k, ((b, d), (m, _, L)) in enumerate(zip(info, lines)):
        s = np.clip((q - b) @ d, 0, None)
        dist.append(np.linalg.norm(q - b - s[:, None] * d, axis=1) + (.002 if k == 4 else 0))
    near = np.argmin(dist, 0)
    skin_w = 1 - smooth((np.min(dist, 0) - .015) / .007)     # 指から遠い袖口は動かさない
    new = q.copy()
    band = np.zeros(len(q))
    for k, (b, d) in enumerate(info):
        p, s = bend(q, b, d, curves[k])
        on = hand & (near == k) & (s > 0)
        new[on] = q[on] + (p[on] - q[on]) * skin_w[on, None]
        band = np.where(hand & (near == k), 1 - smooth((s - .004) / .010), band)
    # 付け根の皮をならす
    edges = np.vstack([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    edges = edges[hand[edges].all(1)]
    deg = np.bincount(edges.ravel(), minlength=len(q)).astype(float)
    for _ in range(5):
        s = np.zeros_like(new)
        np.add.at(s, edges[:, 0], new[edges[:, 1]] - q[edges[:, 1]])
        np.add.at(s, edges[:, 1], new[edges[:, 0]] - q[edges[:, 0]])
        avg = q + s / np.maximum(deg, 1)[:, None]
        w = (band * .6 * (deg > 0) * smooth(q[:, 0] / .02))[:, None]
        new = new * (1 - w) + avg * w
    return new, (cx, float(roots[:, 1].mean() + .004), cz)


def digits_after(lines, move):
    out = []
    for m, d, L in lines:
        a, b = move(np.array([m, m + d * L]))
        out.append((a, unit(b - a), float(np.linalg.norm(b - a))))
    return out


def normals(p, faces):
    n = np.zeros_like(p)
    c = np.cross(p[faces[:, 1]] - p[faces[:, 0]], p[faces[:, 2]] - p[faces[:, 0]])
    for i in range(3):
        np.add.at(n, faces[:, i], c)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def main(src, dst):
    g = Glb(src)
    doc = g.doc
    skin = doc["skins"][0]
    bone = [doc["nodes"][i]["name"] for i in skin["joints"]].index("RightHand")
    rest = np.linalg.inv(g.read(skin["inverseBindMatrices"])[bone].reshape(4, 4).T.astype(float))
    x = unit(rest[:3, 1])
    y = unit(np.array([0, 0, 1.0]) - x * x[2])
    z = np.cross(y, x)
    z *= np.sign(z[0])                              # 右手の手のひらは体の側（+X）を向く
    frame = np.stack([x, y, z])
    prims = doc["meshes"][0]["primitives"]
    done = None
    for p in prims:
        at = p["attributes"]
        pos, nor = g.read(at["POSITION"]).astype(float), g.read(at["NORMAL"]).astype(float)
        weight = (g.read(at["WEIGHTS_0"]) * (g.read(at["JOINTS_0"]) == bone)).sum(1)
        dp, dn = np.zeros_like(pos), np.zeros_like(nor)
        if (weight > .3).sum() > 200:
            u, inv = np.unique(np.round(pos, 5), axis=0, return_inverse=True)
            inv = inv.ravel()
            first = np.zeros(len(u), int)
            first[inv] = np.arange(len(pos))
            faces = inv[g.read(p["indices"]).reshape(-1, 3)]
            q = (pos[first] - rest[:3, 3]) @ frame.T
            new, done = grip(q, weight[first] > .3, faces)
            delta = (new - q) @ frame
            dn0 = normals(q @ frame + delta, faces) - normals(q @ frame, faces)
            moved = np.linalg.norm(delta, axis=1) > 1e-7
            dp = np.where(moved[:, None], delta, 0)[inv]
            out = nor + np.where(moved[:, None], dn0, 0)[inv]
            dn = out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9) - nor
        p["targets"] = [{"POSITION": g.add(dp), "NORMAL": g.add(dn)}]
    assert done, "右手が見つからない"
    doc["meshes"][0]["weights"] = [0.0]
    doc["meshes"][0].setdefault("extras", {})["targetNames"] = ["grip"]
    g.save(dst)
    world = rest[:3, 3] + np.array(done) @ frame
    print("GRIP", json.dumps({"model": [round(float(v), 4) for v in world], "tip": [round(float(v), 4) for v in y]}))


a = sys.argv[sys.argv.index("--") + 1:]
main(a[0], a[1])
