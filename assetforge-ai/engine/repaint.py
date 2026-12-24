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


def zone(hue, width, s0, s1, v0, v1, cols, power, groove=.35):
    """元の絵のこの色の所（色相の中心と幅、彩度と明るさの範囲）を、cols の 4 色（濃い順）へ power だけ寄せる。"""
    return hue, width, s0, s1, v0, v1, cols, power, groove


STONE = [[.30, .39, .38], [.66, .60, .48], [.74, .68, .54], [.90, .84, .69]]
CLEAN = [[.67, .54, .37], [.72, .59, .42], [.75, .62, .45], [.79, .67, .50]]      # 汚れて見えないよう、色の差を小さくした石
BONE = [[.44, .41, .36], [.76, .70, .58], [.84, .79, .66], [.96, .92, .80]]
RED = [[.30, .09, .11], [.62, .16, .13], [.74, .24, .16], [.92, .46, .30]]
GOLD = [[.36, .24, .15], [.68, .46, .18], [.82, .60, .25], [.97, .84, .50]]
RUST = [[.24, .24, .24], [.46, .33, .25], [.58, .42, .29], [.76, .60, .42]]
NAVY = [[.08, .12, .23], [.12, .20, .36], [.15, .28, .44], [.28, .47, .60]]
PLUM = [[.17, .14, .27], [.29, .23, .42], [.38, .31, .53], [.58, .50, .72]]
MOSS = [[.09, .16, .16], [.15, .25, .23], [.20, .33, .28], [.38, .50, .40]]
FUR = [[.19, .15, .17], [.33, .24, .23], [.43, .32, .27], [.62, .48, .36]]
COAL = [[.12, .15, .19], [.23, .26, .30], [.31, .34, .37], [.50, .53, .53]]
LEAF = ramp("leaf")

reds = zone(4, 15, .55, 1, .22, 1.1, RED, .72, .2)
golds = zone(41, 12, .42, 1, .46, 1.1, GOLD, .72, .3)
creams = zone(38, 26, .06, .40, .60, 1.1, BONE, .80, .1)
leaves = zone(94, 36, .30, 1, .16, 1.1, LEAF, .72, 0)
rusts = zone(22, 13, .28, .95, .10, .62, RUST, .70, .5)

LOOK = {
    "mosslim": {"smooth": 14, "relief": 1.0, "wide": 40, "radius": 11, "eyewhite": True, "zones": [zone(32, 24, .16, .62, .20, 1.1, CLEAN, .92, 0), leaves, zone(0, 18, .55, 1, .25, 1.1, ramp("madder"), .45, 0)]},
    "lamp_wisp": {"smooth": 14, "relief": 0, "radius": 9, "cavity": .30, "edge": .35, "eyes": .56, "zones": [zone(215, 50, .06, 1, .42, 1.1, [[.44, .70, .88], [.52, .86, .93], [.70, .95, .94], [.95, 1.0, .96]], .62, 0)]},
    "gear_rat": {"zones": [reds, golds, zone(18, 16, .22, .92, .05, .66, RUST, .72, .4)]},
    "moss_crab": {"smooth": 3, "eyewhite": True, "zones": [zone(8, 14, .52, 1, .25, 1.1, RED, .70, .1), zone(38, 22, .10, .52, .35, 1.1, STONE, .85, .6), zone(84, 34, .32, 1, .10, 1.1, LEAF, .72, 0)]},
    "clock_bird": {"zones": [zone(232, 26, .25, 1, .10, 1.1, NAVY, .80, 0), golds, creams]},
    "float_eye": {"cavity": .5, "zones": [zone(285, 70, .0, .34, .08, .62, COAL, .72, 0), zone(272, 24, .34, 1, .16, 1.1, PLUM, .55, 0)]},
    "mimic": {"eyewhite": True, "zones": [reds, golds, creams]},
    "mimic_box": {"zones": [reds, zone(37, 13, .45, 1, .42, 1.1, GOLD, .72, .3), creams]},
    "scrap_golem": {"zones": [zone(26, 16, .22, .95, .08, .66, RUST, .74, .6), golds]},
    "odds_eater": {"smooth": 3, "zones": [zone(28, 60, .0, .55, .04, .42, COAL, .80, 0), zone(28, 22, .12, .55, .42, .95, STONE, .70, 0), zone(42, 12, .60, 1, .60, 1.1, GOLD, .35, 0)]},
    "time_executor": {"zones": [zone(268, 34, .10, 1, .06, .62, PLUM, .75, 0), zone(25, 200, .0, .22, .55, 1.1, BONE, .80, .4)]},
    "fate_warden": {"zones": [zone(90, 60, .06, 1, .04, .42, MOSS, .80, 0), zone(46, 24, .06, .27, .45, 1.1, BONE, .72, .2), zone(44, 16, .30, .9, .26, 1.1, GOLD, .75, .2)]},
    "mol": {"smooth": 5, "zones": [zone(12, 26, .12, .80, .06, .46, FUR, .78, 0), golds, zone(26, 14, .35, .90, .36, .66, RUST, .60, .3)]},
    "mol_second": {"smooth": 5, "zones": [zone(12, 26, .12, .80, .06, .46, FUR, .78, 0), golds, zone(26, 14, .35, .90, .36, .66, RUST, .60, .3)]},
    "ordia": {"zones": [zone(40, 16, .06, .42, .45, 1.1, BONE, .78, .15), golds]},
    "ordia_final": {"zones": [zone(36, 18, .05, .38, .50, 1.1, BONE, .78, .15), golds, zone(235, 40, .15, 1, .05, .55, NAVY, .75, 0)]},
}[eid]
LOOK.setdefault("radius", 7)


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

# 形から: 赤=くぼみ、緑=縁、青=大きな筆むら。形は変わらないので、2 回目からは焼いた物を使う
cache = os.path.join(os.path.dirname(out), f"mask{size}.npy")


def bake():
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
    return px.reshape(size, size, 4)[:, :, :3].copy()


if os.path.exists(cache):
    b = np.load(cache).astype(np.float32)
else:
    b = bake()
    np.save(cache, b.astype(np.float16))
fine = kuwahara(a, max(2, LOOK["radius"] // 3))
flat = kuwahara(kuwahara(a, LOOK["radius"] * size // 2048), LOOK["radius"] * size // 2048)
lum0 = a @ np.array([.30, .59, .11], np.float32)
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
first = None                                                  # 1 つめの zone（体の地の色）
for c, wd, s0, s1, v0, v1, cols, power, cut in LOOK["zones"]:
    dh = np.abs((hue - c + 180) % 360 - 180)
    m = step(wd * 1.25, wd * .85, dh) * step(s0 * .7, s0 + .02, sat) * step(s1 + .12, s1, sat) * step(v0 - .06, v0 + .06, hi) * step(v1 + .06, v1 - .06, hi)
    m *= 1 - step(.80, .88, hi) * step(.34, .24, sat) * bool(LOOK.get("eyewhite"))   # 白目は塗らない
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
    groove = step(.022, .060, around - box(lum, 4 * size // 2048)) * step(.5, .9, box(m, 4 * size // 2048)) * cut     # 彫った線は、緑青のたまった溝として残す
    col += (np.array(PAINT["trim"]["base"], np.float32) * .85 - col) * groove[..., None]
    first = m if first is None else first
    k = (m * power)[..., None]
    res = res * (1 - k) + col * k
    keep = np.minimum(keep, 1 - m)
# 白目は明るく、まわりに濃い縁を描く
if LOOK.get("eyewhite"):
    white = step(.80, .88, hi) * step(.34, .24, sat) * step(24, 16, np.abs(hue - 36))
    white = step(.35, .65, box(white, 5 * size // 2048))
    ring = step(.03, .25, box(white, 9 * size // 2048)) * (1 - white)
    res += (np.array([.20, .24, .22], np.float32) - res) * (ring * .75 * step(.30, .45, lum))[..., None]
    res += (np.array([1.12, 1.08, 1.0], np.float32) - res) * white[..., None]
    keep = np.minimum(keep, 1 - np.maximum(white, ring))
# 目・口・小さな模様は、細かいまま残す
k = (keep * .9)[..., None]
res = res * (1 - k) + fine * k
# 彫りの線。元の絵の、まわりより暗い所と明るい所を残す
if "wide" in LOOK:                                            # 幅の広い彫り。同じ材質の中だけで比べ、ざらつきは無視する
    wide = LOOK["wide"] * size // 2048
    inside = step(.5, .9, first)
    soft = box(kuwahara(a, 8 * size // 2048) @ np.array([.30, .59, .11], np.float32) * inside, 3) / np.maximum(box(inside, 3), .05)
    near = soft / np.maximum(box(box(lum0 * inside, wide), wide) / np.maximum(box(box(inside, wide), wide), .02), .05)
    line = 1 - step(.03, .28, 1 - near) * .42 * step(.6, 1, box(inside, 4)) * LOOK["relief"]
else:
    near = np.clip(box(lum0, 1) / np.maximum(box(lum0, 14 * size // 2048), .02), .45, 1.35)
    line = near ** LOOK.get("relief", .75)
res = np.clip(res * line[..., None], 0, 1)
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
        for _ in range(LOOK.get("smooth", 1)):
            v = v + np.stack([np.bincount(E[:, 0], v[E[:, 1], k], c) + np.bincount(E[:, 1], v[E[:, 0], k], c) for k in range(3)], 1)
            v /= np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-6)
        ok = (v * first).sum(1, keepdims=True) > .2                       # 薄い葉の表と裏は混ぜない
        N[:] = np.where(ok, v, first)[weld].astype(np.float32)
open(os.path.join(os.path.dirname(out), "model.glb"), "wb").write(raw)
print("塗り直した", eid)
