"""できている少年の GLB を土台に、髪・肌・顔を専用のシェーダーで塗れる形に作り替える。

色・陰・つやは画像に焼かない。画像に残すのは、手で描いた目・まゆ・口と、服の模様だけ。
材質の名前（Godot 側はこの名前でシェーダーを選ぶ）:
  hair  TANGENT = 毛の流れ、COLOR = (溝 0〜.5〜峰 1, 毛筋の濃淡, 毛先 0〜1)
  skin  耳・首・額。COLOR = (くぼみ 0〜.5〜出っ張り 1, 髪の下の奥, 0)
  face  顔の正面。画像は目・まゆ・口の層（透明度つき）
使い方: python refine_hero.py いまの.glb 輪郭のもと.glb 出力.glb
"""
import copy
import sys

import numpy as np
import scipy.sparse as sp
from PIL import Image
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

from charbase import facepaint
from charbase.glb import Glb

WHORL = np.array([.028, .965, .0])


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=1), 1e-12)[:, None]


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def weld(P):
    return np.unique(np.round(P, 6), axis=0, return_inverse=True)[1].ravel()


def true_normals(P, F, w):
    f = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    n = np.stack([np.bincount(w[F].ravel(), np.repeat(f[:, a], 3), w.max() + 1) for a in range(3)], 1)
    return unit(n)[w]


def near(P, n, r):
    """半径 r の中の、同じ側を向いた点どうしの組"""
    t = cKDTree(P)
    d = t.sparse_distance_matrix(t, r * 2, output_type='coo_matrix')
    d = sp.coo_matrix((np.r_[d.data, np.zeros(len(P))], (np.r_[d.row, np.arange(len(P))], np.r_[d.col, np.arange(len(P))])), d.shape)
    ok = (n[d.row] * n[d.col]).sum(1) > 0
    return d.row[ok], d.col[ok], np.exp(-(d.data[ok] / r) ** 2)


def mix(i, j, w, x):
    s = np.bincount(i, w, len(x))
    return np.stack([np.bincount(i, w * x[j, k], len(x)) for k in range(x.shape[1])], 1) / s[:, None]


def relief(P, n, r):
    """まわりの平均の位置からの出っ張り。溝 0・平ら .5・峰 1"""
    i, j, w = near(P, n, r)
    h = ((P - mix(i, j, w, P)) * n).sum(1)
    return np.clip(.5 + h / (r * .40), 0, 1)


def strands(P, n):
    """毛の流れ: まわりで法線がいちばん変わらない向き。つむじから外へ向ける"""
    i, j, w = near(P, n, .007)
    d = n[j] - n[i]
    C = np.zeros((len(P), 3, 3))
    for a in range(3):
        for b in range(3):
            C[:, a, b] = np.bincount(i, w * d[:, a] * d[:, b], len(P))
    C += n[:, :, None] * n[:, None] * (np.trace(C, axis1=1, axis2=2)[:, None, None] + 1e-6) * 10
    t = np.linalg.eigh(C)[1][:, :, 0]
    out = P - WHORL + [0, -.03, 0]
    out = unit(out - (out * n).sum(1)[:, None] * n)
    t *= np.where((t * out).sum(1) < 0, -1, 1)[:, None]
    t = unit(t + out * .35)
    for _ in range(3):
        t = mix(i, j, w, t)
        t = unit(t - (t * n).sum(1)[:, None] * n)
    return t


def streaks(P, n, t):
    """流れに沿って長くのびた、細い濃淡"""
    x = np.random.default_rng(4).normal(size=(len(P), 1))
    i, j, _ = near(P, n, .007)
    d = P[j] - P[i]
    along = (d * t[i]).sum(1)
    across = (d ** 2).sum(1) - along ** 2
    w = np.exp(-(along / .012) ** 2 - np.maximum(across, 0) / .0014 ** 2)
    for _ in range(4):
        x = mix(i, j, w, x)
    x = x[:, 0] - mix(*near(P, n, .010), x)[:, 0]
    return np.clip(.5 + x / x.std() * .18, 0, 1)


def is_skin(c):
    r, g, b = c.T
    return (r > .55) & (r - g > .09) & (r - g < .34) & (g - b > .04) & (g - b < .34) & (b > .22)


def largest(pick, F, w, least=60):
    """離れ小島になった小さな面の集まりを外す"""
    f = np.nonzero(pick)[0]
    e = np.concatenate([w[F[f][:, [0, 1]]], w[F[f][:, [1, 2]]]])
    lab = connected_components(sp.coo_matrix((np.ones(len(e)), e.T), (w.max() + 1,) * 2), directed=False)[1][w[F[f][:, 0]]]
    out = np.zeros_like(pick)
    out[f] = np.bincount(lab)[lab] >= least
    return out


class Part:
    def __init__(self, g, prim):
        self.a = {k: g.get(v) for k, v in prim['attributes'].items()}
        self.F = g.get(prim['indices']).astype(int).reshape(-1, 3)

    def take(self, faces):
        q = copy.copy(self)
        used, inv = np.unique(self.F[faces], return_inverse=True)
        q.a, q.F = {k: v[used] for k, v in self.a.items()}, inv.reshape(-1, 3)
        return q

    def join(self, o):
        q = copy.copy(self)
        q.F = np.concatenate([self.F, o.F + len(self.a['POSITION'])])
        q.a = {k: np.concatenate([self.a[k], o.a[k]]) for k in self.a}
        return q

    def write(self, g, material):
        kinds = {1: 'SCALAR', 2: 'VEC2', 3: 'VEC3', 4: 'VEC4'}
        at = {}
        for k, v in self.a.items():
            v = v if v.dtype == np.uint8 else v.astype(np.float32)
            at[k] = g.add(v, kinds[v.shape[1]])
        kind = np.uint16 if len(self.a['POSITION']) < 65536 else np.uint32
        return dict(attributes=at, indices=g.add(self.F.ravel().astype(kind), 'SCALAR', 34963), material=material)


def main(now, shape, out):
    g, s = Glb(now), Glb(shape)
    for p in g.prims():   # 輪郭
        for k in ('POSITION', 'NORMAL'):
            g.put(p['attributes'][k], s.get(p['attributes'][k]))
    whole, under, face = (Part(g, p) for p in g.prims())
    P, F = whole.a['POSITION'].astype(float), whole.F
    w = weld(P)
    e = np.concatenate([w[F[:, [0, 1]]], w[F[:, [1, 2]]]])
    lab = connected_components(sp.coo_matrix((np.ones(len(e)), e.T), (w.max() + 1,) * 2), directed=False)[1][w]
    hairy = lab == lab[np.argmax(P[:, 1])]
    is_hair = hairy[F].all(1)
    img = np.asarray(g.image('basecolor'), float) / 255
    size = len(img)
    uv = (whole.a['TEXCOORD_0'][F].mean(1) % 1 * size).astype(int)
    c = P[F].mean(1)
    bare = ~is_hair & (c[:, 1] > .69) & (c[:, 2] > -.055) & (np.hypot(c[:, 0], c[:, 2]) < .16) & is_skin(img[uv[:, 1], uv[:, 0]])
    bare = largest(bare, F, w)
    print('髪', is_hair.sum(), '肌', bare.sum(), '残り', (~is_hair & ~bare).sum())
    hair, skin, body = whole.take(is_hair), whole.take(bare), whole.take(~is_hair & ~bare)

    P, N = hair.a['POSITION'].astype(float), hair.a['NORMAL'].astype(float)
    n = true_normals(P, hair.F, weld(P))
    n = np.where(((n * N).sum(1) > .1)[:, None], n, N)   # 裏と表が接する縁は、もとの向きのまま
    N = unit(n * .7 + N * .3)
    N = unit(mix(*near(P, n, .0022), N))
    t = strands(P, N)
    up = smooth(.02, .15, np.linalg.norm(P - WHORL, axis=1))
    hair.a['NORMAL'] = N
    hair.a['TANGENT'] = np.c_[t, np.ones(len(t))]
    hair.a['COLOR_0'] = np.c_[relief(P, n, .006), streaks(P, N, t), up, np.ones(len(P))]

    # 額・頭皮と、耳・首
    tex = np.asarray(g.image('skin_under_hair'), float) / 255
    q = (np.clip(under.a['TEXCOORD_0'], 0, .999) * len(tex)).astype(int)
    deep = 1 - smooth(.42, .62, tex[q[:, 1], q[:, 0]].mean(1))
    P = skin.a['POSITION'].astype(float)
    skin.a['COLOR_0'] = np.c_[relief(P, skin.a['NORMAL'].astype(float), .006), np.zeros((len(P), 2)), np.ones(len(P))]
    under.a['COLOR_0'] = np.c_[np.full(len(deep), .5), deep, np.zeros(len(deep)), np.ones(len(deep))]
    skin = skin.join(under)

    m = g.doc['materials']
    plain = dict(metallicFactor=0, roughnessFactor=.7)
    m[1] = dict(name='skin', pbrMetallicRoughness=dict(baseColorFactor=[.86, .53, .33, 1], **plain))
    m.append(dict(name='hair', pbrMetallicRoughness=dict(baseColorFactor=[.10, .048, .032, 1], **plain)))
    g.doc['textures'] = [t for i, t in enumerate(g.doc['textures']) if i != 4]
    m[2]['pbrMetallicRoughness']['baseColorTexture']['index'] = 4
    g.doc['images'] = [i for i in g.doc['images'] if i['name'] != 'skin_under_hair']
    for t in g.doc['textures']:
        t['source'] -= t['source'] > 4
    g.doc['meshes'][0]['primitives'] = [body.write(g, 0), skin.write(g, 1), face.write(g, 2), hair.write(g, 3)]
    g.set_layer('face', Image.fromarray((facepaint.draw() * 255).astype('uint8')))
    g.save(out)


if __name__ == '__main__':
    main(*sys.argv[1:])
