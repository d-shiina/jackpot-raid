"""元の敵のモデルの形・骨・動きを変えずに、塗りだけを石の番人の画風で描き直す。

blender -b --factory-startup --python repaint.py -- <敵の id> 元.glb 出力.png [大きさ]
写真のような細かい質感を大きな筆の面にまとめ（桑原フィルター）、色を遺跡の色へ寄せ、くぼみに冷たい色、縁に明るい色を置く。
"""
import json
import os
import sys

import bpy
import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
from afengine.materials import Graph  # noqa: E402

eid, src, out = sys.argv[sys.argv.index("--") + 1:][:3]
size = int((sys.argv[sys.argv.index("--") + 1:] + ["2048"])[3])
PAINT = json.load(open(os.path.join(here, "specs/ruin/ruin_wind.json")))["paint"]


def ramp(name):
    p = PAINT[name]
    return [p["dark"], p["base"], p["warm"], p["light"]]


# 色の寄せ先。(色相の中心, 幅, 彩度の下限, 上限, 明るさの下限, 塗りの 4 色, 効き)
LOOK = {
    "mosslim": {"radius": 11, "zones": [
        (32, 24, .16, .62, .20, [[.30, .39, .38], [.66, .60, .48], [.74, .68, .54], [.90, .84, .69]], .90),
        (94, 36, .30, 1.0, .16, ramp("leaf"), .72, 0),
        (0, 18, .55, 1.0, .25, ramp("madder"), .45)]},
    "lamp_wisp": {"radius": 9, "cavity": .30, "edge": .35, "white": 0.0, "eyes": .56, "groove": .0, "zones": [
        (215, 50, .06, 1.0, .42, [[.44, .70, .88], [.52, .86, .93], [.70, .95, .94], [.95, 1.0, .96]], .62)]},
}[eid]


def box(a, r):
    """r の四角の平均（積分画像）。"""
    p = np.pad(a, ((r + 1, r), (r + 1, r)) + ((0, 0),) * (a.ndim - 2), "edge").cumsum(0, dtype=np.float64).cumsum(1)
    k = 2 * r + 1
    return ((p[k:, k:] - p[:-k, k:] - p[k:, :-k] + p[:-k, :-k]) / (k * k)).astype(np.float32)


def kuwahara(a, r):
    """まわり 4 つの面のうち、いちばん静かな面の色にする。境目を残して、中を平らにする。"""
    h = max(1, r // 2)
    m, sq = box(a, h), box((a * a).sum(2), h)
    var = sq - (m * m).sum(2)
    best, bv = None, None
    for dy in (-h, h):
        for dx in (-h, h):
            mm, vv = np.roll(m, (dy, dx), (0, 1)), np.roll(var, (dy, dx), (0, 1))
            if best is None:
                best, bv = mm.copy(), vv.copy()
            else:
                k = vv < bv
                best[k], bv[k] = mm[k], vv[k]
    return best


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ob = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.polygons))
for m in list(ob.modifiers):
    ob.modifiers.remove(m)
mat = ob.data.materials[0]
node = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].links[0].from_node
while node.type != "TEX_IMAGE":
    node = next(i for i in node.inputs if i.links).links[0].from_node
im = node.image
im.scale(size, size)
px = np.empty(size * size * 4, np.float32)
im.pixels.foreach_get(px)
a = px.reshape(size, size, 4)[:, :, :3].copy()

# 形から: 赤=くぼみ、緑=縁、青=大きな筆むら
ob.data.materials.clear()
w = bpy.data.materials.new("mask")
w.use_nodes = True
w.node_tree.nodes.clear()
g = Graph(w.node_tree)
pos = g.n("ShaderNodeTexCoord").outputs["Object"]
ao = g.n("ShaderNodeAmbientOcclusion", samples=16, only_local=True, i={"Distance": .05}).outputs["AO"]
bev = g.n("ShaderNodeBevel", samples=8, i={"Radius": .008}).outputs[0]
geo = g.n("ShaderNodeNewGeometry").outputs["Normal"]
edge = g.math("SUBTRACT", 1.0, g.n("ShaderNodeVectorMath", operation="DOT_PRODUCT", i={0: geo, 1: bev}).outputs["Value"])
big = g.noise(pos, 7.0, 3, .5, .8)
mix = g.n("ShaderNodeCombineColor", i={0: g.math("SUBTRACT", 1.0, ao), 1: g.math("MULTIPLY", edge, 4.0), 2: big}).outputs[0]
g.n("ShaderNodeOutputMaterial", i={"Surface": g.n("ShaderNodeEmission", i={"Color": mix}).outputs[0]})
target = bpy.data.images.new("bake", size, size, alpha=False, float_buffer=True)
target.colorspace_settings.name = "Non-Color"
t = w.node_tree.nodes.new("ShaderNodeTexImage")
t.image = target
w.node_tree.nodes.active = t
ob.data.materials.append(w)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 4
sc.render.bake.margin = 12
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = ob
ob.select_set(True)
bpy.ops.object.bake(type="EMIT")
target.pixels.foreach_get(px)
b = px.reshape(size, size, 4)[:, :, :3].copy()

fine = kuwahara(a, max(2, LOOK["radius"] // 3))
flat = kuwahara(kuwahara(a, LOOK["radius"] * size // 2048), LOOK["radius"] * size // 2048)
hi, lo = flat.max(2), flat.min(2)
sat = (hi - lo) / np.maximum(hi, 1e-4)
d = np.maximum(hi - lo, 1e-5)
R, Gc, B = (flat[:, :, i] for i in range(3))
hue = np.where(hi == R, ((Gc - B) / d) % 6, np.where(hi == Gc, (B - R) / d + 2, (R - Gc) / d + 4)) * 60
lum = flat @ np.array([.30, .59, .11], np.float32)
calm = box(box(lum, 9 * size // 2048), 9 * size // 2048)      # 面の中の濃淡は、大きなまとまりだけを使う
patch = step(.47, .53, b[:, :, 2])
res = flat.copy()
keep = np.ones_like(lum)
for c, wd, s0, s1, v0, cols, power, *cut in LOOK["zones"]:
    dh = np.abs((hue - c + 180) % 360 - 180)
    m = step(wd * 1.25, wd * .85, dh) * step(s0 * .7, s0 + .02, sat) * step(s1 + .12, s1, sat) * step(v0 - .06, v0 + .06, hi)
    m *= 1 - step(.80, .88, hi) * step(.34, .24, sat) * LOOK.get("white", 1.0)   # 白目は塗らない
    if m.sum() < 10:
        continue
    q = np.sort(lum[m > .5])[::97]
    p0, p1 = q[int(len(q) * .04)], q[int(len(q) * .96)]
    x = np.clip((calm * .7 + lum * .3 - p0) / max(p1 - p0, .05), 0, 1) + (patch - .5) * .10
    cols = np.array(cols, np.float32)
    col = cols[0] + (cols[1] - cols[0]) * step(.10, .30, x)[..., None]      # 4 色を、境目の見える段で移る
    col += (cols[2] - col) * step(.46, .58, x)[..., None]
    col += (cols[3] - col) * (step(.84, .94, x) * .7)[..., None]
    wide = 34 * size // 2048
    around = box(lum * m, wide) / np.maximum(box(m, wide), .05)       # 同じ材質の中だけで、まわりより暗い所を探す
    groove = step(.022, .060, around - box(lum, 4 * size // 2048)) * step(.5, .9, box(m, 4 * size // 2048)) * (cut[0] if cut else LOOK.get("groove", .8))     # 彫った線は、緑青のたまった溝として残す
    col += (np.array(PAINT["trim"]["base"], np.float32) * .85 - col) * groove[..., None]
    k = (m * power)[..., None]
    res = res * (1 - k) + col * k
    keep = np.minimum(keep, 1 - m)
# 白目は明るく、まわりに濃い縁を描く
if LOOK.get("white", 1.0):
    white = step(.80, .88, hi) * step(.34, .24, sat) * step(24, 16, np.abs(hue - 36))
    white = step(.35, .65, box(white, 5 * size // 2048))
    ring = step(.03, .25, box(white, 9 * size // 2048)) * (1 - white)
    res += (np.array([.20, .24, .22], np.float32) - res) * (ring * .75 * step(.30, .45, lum))[..., None]
    res += (np.array([1.0, .98, .92], np.float32) - res) * white[..., None]
    keep = np.minimum(keep, 1 - np.maximum(white, ring))
# 目・口・小さな模様は、細かいまま残す
k = (keep * .9)[..., None]
res = res * (1 - k) + fine * k
cav = step(.30, .85, b[:, :, 0]) * LOOK.get("cavity", .75) * (1 - .7 * keep)
res = res * (1 - cav[..., None]) + res * np.array([.36, .50, .56], np.float32) * cav[..., None]
e = step(.10, .45, b[:, :, 1]) * (1 - step(.2, .5, b[:, :, 0])) * LOOK.get("edge", .5) * (1 - keep)
res = res + (np.minimum(res * 1.28 + .06, 1) - res) * e[..., None]
if "eyes" in LOOK:                                            # 目と口は、元の絵をそのまま残す
    ink = step(LOOK["eyes"], LOOK["eyes"] - .08, a @ np.array([.30, .59, .11], np.float32)) * step(.12, .2, sat)
    ink = step(.25, .50, box(ink, 13 * size // 2048))[..., None]
    res += (a - res) * ink
px[:] = np.dstack([np.clip(res, 0, 1), np.ones((size, size), np.float32)]).ravel()
o = bpy.data.images.new("out", size, size, alpha=False)
o.pixels.foreach_set(px)
o.filepath_raw, o.file_format = out, "PNG"
o.save()

# 面の向きをなめらかにする。細かいでこぼこで、段の陰がちぎれないように（形・骨・動きは元のまま）
raw = bytearray(open(src, "rb").read())
n = int.from_bytes(raw[12:16], "little")
doc = json.loads(raw[20:20 + n])
base = 28 + n


def view(i, dtype, width):
    ac = doc["accessors"][i]
    bv = doc["bufferViews"][ac["bufferView"]]
    assert "byteStride" not in bv or bv["byteStride"] == np.dtype(dtype).itemsize * width
    return np.frombuffer(raw, dtype, ac["count"] * width, base + bv.get("byteOffset", 0) + ac.get("byteOffset", 0)).reshape(-1, width)


for mesh in doc["meshes"]:
    for pr in mesh["primitives"]:
        P, N = view(pr["attributes"]["POSITION"], np.float32, 3), view(pr["attributes"]["NORMAL"], np.float32, 3)
        F = view(pr["indices"], {5123: np.uint16, 5125: np.uint32}[doc["accessors"][pr["indices"]]["componentType"]], 1).reshape(-1, 3).astype(np.int64)
        _, weld = np.unique(np.round(P, 5), axis=0, return_inverse=True)
        weld = weld.ravel()
        F, c = weld[F], weld.max() + 1
        E = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
        v = np.stack([np.bincount(weld, N[:, k], c) for k in range(3)], 1)
        first = v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-6)
        v = first.copy()
        for _ in range(LOOK.get("smooth", 14)):
            v = v + np.stack([np.bincount(E[:, 0], v[E[:, 1], k], c) + np.bincount(E[:, 1], v[E[:, 0], k], c) for k in range(3)], 1)
            v /= np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-6)
        ok = (v * first).sum(1, keepdims=True) > .2                       # 薄い葉の表と裏は混ぜない
        N[:] = np.where(ok, v, first)[weld].astype(np.float32)
open(os.path.join(os.path.dirname(out), "model.glb"), "wb").write(raw)
print("塗り直した", eid)
