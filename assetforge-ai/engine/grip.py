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


def skin(q, near, faces, tips):
    """手の皮だけを選ぶ。どれかの指の先から、表面をたどって手首まで届く範囲（袖は、手首を回り込むので遠い）。"""
    links = [[] for _ in q]
    for a, b, c in faces[near[faces].all(1)]:
        for i, j in ((a, b), (b, c), (c, a)):
            w = float(np.linalg.norm(q[i] - q[j]))
            links[i].append((j, w))
            links[j].append((i, w))
    far = np.full(len(q), np.inf)
    todo = []
    for t in tips:
        i = int(np.argmin(np.where(near, np.linalg.norm(q - t, axis=1), 9)))
        far[i] = -np.linalg.norm(t) * 1.3           # 手首（原点）までの距離を、使いきったら終わり
        todo.append((far[i], i))
    heapq.heapify(todo)
    while todo:
        d, i = heapq.heappop(todo)
        if d > far[i]:
            continue
        for j, w in links[i]:
            if d + w < far[j]:
                far[j] = d + w
                heapq.heappush(todo, (d + w, j))
    return far < 0


def digits(q, hand, faces):
    """指 4 本（人差し指から）と親指。それぞれ、付け根側へ延ばせる直線（点と向き）と先端までの長さ。"""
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
    for isl in [f for f, _ in fingers] + [thumb]:
        p = q[isl]
        m = p.mean(0)
        d = np.linalg.svd(p - m, full_matrices=False)[2][0]
        if isl is thumb:                            # 太く短いので、根元側と先側の中心を結ぶ
            hi = p[:, 1] > np.quantile(p[:, 1], .6)
            d = unit(p[hi].mean(0) - p[p[:, 1] < top - .014].mean(0))
        d *= np.sign(d @ (m - np.array([.02, .005, .005])))
        out.append((m, d, ((p - m) @ d).max()))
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


def path(points, d, length, n=48):
    """通る点から、なめらかな曲線を長さ length ぶん作る。"""
    p = np.array([points[0], points[0] + d * .005] + list(points[1:]))   # はじめは元の向きのまま出る（皮がよじれないように）
    ext = np.vstack([p[0] - d * .005, p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(len(p) - 1):
        a, b, c, d = ext[i:i + 4]
        for t in np.linspace(0, 1, 40, endpoint=False):
            out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out = np.array(out + [p[-1]])
    at = np.r_[0, np.cumsum(np.linalg.norm(np.diff(out, axis=0), axis=1))]
    q = np.linspace(0, length, n)
    r = np.stack([np.interp(q, at, out[:, i]) for i in range(3)], 1)
    over = np.maximum(q - at[-1], 0)[:, None]
    return r + over * unit(out[-1] - out[-2]), length / (n - 1)


def grip(q, hand, faces):
    """握った形の頂点と、柄の中心（x, z）と、柄を持つ位置（y）。"""
    lines = digits(q, hand, faces)
    hand = skin(q, hand, faces, [m + d * L for m, d, L in lines])
    longest = max(m[0] + d[0] * L for m, d, L in lines[:4])
    knuckle = longest * .52                         # 指の付け根の深さ
    roots = np.array([m + d * ((knuckle - m[0]) / d[0]) for m, d, _ in lines[:4]])
    # 手のひらの幅の向きを武器の向きへそろえるための、手首のひねり
    row = roots[0] - roots[3]
    angle = np.arctan2(row[2], row[1])
    axis = roots.mean(0) * np.array([0, 1, 1])

    tm, td, tl = lines[4]

    def twist(p):
        s = np.clip((p - tm) @ td, -.03, tl)[:, None]
        inside = smooth((np.linalg.norm(p - tm - s * td, axis=1) - .013) / .006)     # 0 = 親指の上
        away = np.linalg.norm((p - axis)[:, 1:], axis=1)
        a = -angle * smooth(p[:, 0] / (knuckle * .8)) * (1 - smooth((away - .040) / .012) * (p[:, 0] < knuckle * .5) * inside)
        c, s, r = np.cos(a), np.sin(a), p - axis * smooth(p[:, :1] / knuckle)
        t = np.stack([r[:, 0], r[:, 1] * c - r[:, 2] * s, r[:, 1] * s + r[:, 2] * c], 1)
        return t + axis * smooth(p[:, :1] / knuckle)
    q = np.where(hand[:, None], twist(q), q)
    lines = digits_after(lines, twist)
    # 指の付け根。短い小指は手首寄りから曲げる
    roots = np.array([m + d * (L - np.clip((m[0] + d[0] * L - knuckle) / d[0], .028, .052)) for m, d, L in lines[:4]])
    cx, cz = knuckle + .001, roots[:, 2].mean() + WRAP
    ys = roots[:, 1].mean() + np.array([1.5, .5, -.5, -1.5]) * FINGER * 2.02
    curves, info = [], []
    for k, (m, d, L) in enumerate(lines[:4]):
        length = (m + d * L - roots[k]) @ d
        ang = np.linspace(0, np.radians(200), 14)
        pts = [roots[k]] + [np.array([cx + WRAP * np.sin(a), ys[k] + (roots[k][1] - ys[k]) * (1 - smooth(a / .9)), cz - WRAP * np.cos(a)]) for a in ang[1:]]
        curves.append(path(pts, d, length))
        info.append((roots[k], d))
    m, d, L = lines[4]
    base = m - d * (.036 - L)                       # 親指は先から .036 ぶんを曲げる（全高 1.0 が基準）
    ty = ys[0] + FINGER * 2.15
    r = WRAP + .001
    pts = [base] + [np.array([cx - r * np.cos(a), ty, cz + r * np.sin(a)]) for a in np.radians([28, 58, 88, 118])]
    curves.append(path(pts, d, .036))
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
    for _ in range(12):
        s = np.zeros_like(new)
        np.add.at(s, edges[:, 0], new[edges[:, 1]] - q[edges[:, 1]])
        np.add.at(s, edges[:, 1], new[edges[:, 0]] - q[edges[:, 0]])
        avg = q + s / np.maximum(deg, 1)[:, None]
        w = (band * .6 * (deg > 0) * smooth(q[:, 0] / .02))[:, None]
        new = new * (1 - w) + avg * w
    return new, (cx, float(ys.mean() + .004), cz)


def digits_after(lines, move):
    out = []
    for m, d, L in lines:
        a, b = move(np.array([m - d * L * .5, m + d * L]))
        out.append(((a + b) / 2 + (b - a) / 6, unit(b - a), np.linalg.norm(b - a) / 3))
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
