"""魔法使いの少女の GLB を組む: python rig_mage.py 作業フォルダ いまの少女.glb 出力.glb"""
import sys

import numpy as np
import scipy.sparse as sp
from scipy.sparse.csgraph import connected_components

from charbase import garment, mage, rig
from rig_hero import build

BODY = dict(body_neck=(), body_torso=('top',), body_arms=('top',), body_hands=(), body_legs=('legs',), body_feet=('boots',))


def sleeve(P, F, side, cut=.045):
    """肩の下で布を輪切りにして、袖口につながっている側の点"""
    w = np.unique(np.round(P, 5), axis=0, return_inverse=True)[1].ravel()
    t, r, _ = garment.along(P, side)
    ring = (abs(t - cut) < .006) & (P[:, 0] * side > .05) & (r < .09) & (P[:, 1] > .47)
    ring = np.bincount(w, ring)[w] > 0
    e = np.concatenate([F[:, :2], F[:, 1:]])
    e = w[e[~ring[e].any(1)]]
    k = connected_components(sp.coo_matrix((np.ones(len(e)), e.T), (w.max() + 1,) * 2), directed=False)[1][w]
    i = np.argmin(np.linalg.norm(P - [.215 * side, .47, .02], axis=1))
    return (k == k[i]) | (ring & (t > cut))


def weights(parts, rows):
    a, F = parts['body']
    skin = rig.Skin(a['POSITION'], F, rows)
    out = dict(body=skin.body())
    order = ['top', 'cape', 'belt', 'book']
    for k in order + [k for k in parts if k not in order]:
        a, F = parts[k]
        P = a['POSITION']
        y = P[:, 1]
        if k in ('face', 'ear', 'hat'):
            W = skin.rigid(len(P), 'Head')
        elif k == 'hands':
            W = skin.digits(P, F)
        elif k in ('hair', 'tie'):
            # 三つ編みの先と、えりにかかる毛先は、少しだけ胸に付いていく
            low = .55 * (1 - rig.step(y, .600, .720)) * rig.step(P[:, 2], -.02, .05)
            W = skin.rigid(len(P), 'Head') * (1 - low)[:, None] + skin.rigid(len(P), 'Chest') * low[:, None]
        elif k == 'top':
            W = skin.skirt(P, skin.cloth(P, F, ('Hips', 'Spine', 'Chest', 'Neck', 'Shoulder', 'UpperArm'), 14))
            # 広い袖口は腰や裾のすぐ横にあるので、袖ごと先に見分けて、腕だけに付ける
            for s, m in (('Left', 1), ('Right', -1)):
                i = sleeve(P, F, m)
                W[i] = skin.cloth(P, F, (s + 'Shoulder', s + 'UpperArm', s + 'LowerArm'), 6)[i]
            W = rig.blur(P, F, W, 8)
        elif k == 'cape':
            W = skin.cloth(P, F, ('Chest', 'Neck', 'Shoulder', 'UpperArm'), 40)
            for s in ('Left', 'Right'):
                skin.move(W, s + 'UpperArm', s + 'Shoulder', .35)
        elif k == 'belt':
            W = rig.follow(P, F, parts['top'][0]['POSITION'], out['top'], 10)
        elif k == 'book':
            # 本は形が変わらないように、まん中あたりの裾の重みを全体に使う
            W = rig.follow(P, F, parts['top'][0]['POSITION'], out['top'], 4)
            W = np.repeat(W[y < .44].mean(0)[None], len(P), 0)
        elif k == 'legs':
            W = skin.cloth(P, F, ('Hips', 'Leg', 'Foot'))
        elif k == 'boots':
            W = skin.cloth(P, F, ('LowerLeg', 'Foot', 'Toe'), 8)
        if k in ('belt', 'book'):
            W = W + 1e-6 * skin.rigid(len(P), 'Spine')
            W = W * (1 - np.array([[('Arm' in n or 'Hand' in n) for n in skin.names]]))
        if k != 'body':
            out[k] = rig.norm(W)
    return out


def regions(a, F):
    """素体を、服で隠れる部位ごとに分ける"""
    c = a['POSITION'][F].mean(1)
    x, y = abs(c[:, 0]), c[:, 1]
    t = np.maximum(garment.along(c, 1)[0] * (c[:, 0] > 0), garment.along(c, -1)[0] * (c[:, 0] < 0))
    limb = (x > .070) & (y > .30) & (t > -.012) & ((x > .125) | (y > .53))
    out = np.full(len(F), 'body_torso', dtype='U12')
    out[(y > .645) & (x < .05)] = 'body_neck'
    out[limb] = 'body_arms'
    out[limb & (t > .120)] = 'body_hands'
    out[~limb & (y < .455)] = 'body_legs'
    out[~limb & (y < .150)] = 'body_feet'
    return {k: np.nonzero(out == k)[0] for k in BODY}


if __name__ == '__main__':
    mage.become()
    build(*sys.argv[1:4], weights, regions, '_mage', BODY)
