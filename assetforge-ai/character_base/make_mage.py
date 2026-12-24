"""魔法使いの少女: Tripo の元データから、着せ替えできる部品を作る。

  python make_mage.py 元.glb 作業フォルダ [head]
作業フォルダに parts.pkl と raw.npz を書く。次は dress_hero.py（mage）、rig_mage.py。
部品: face, ear, hair, body（素体）, hat, cape, top（ローブと袖）, belt, book, tie, legs, boots
"""
import pickle
import sys
import time

import numpy as np
from scipy.spatial import cKDTree

from charbase import body, dress, head, mage, mageface, split
from charbase.glb import Glb
from charbase.meshkit import Part, smooth, unit, weld
from make_hero import crown, hands, raw_cloth, share

I = mage.PARTS.index
WANT = dict(hair=42000, ear=3000, hat=15000, cape=15000, top=38000, belt=9000, book=6000, tie=700, legs=6000, boots=17000)
CLOTH = ('hat', 'cape', 'top', 'belt', 'book', 'tie', 'legs', 'boots')


def main(src, work, only=None):
    t0 = time.time()
    mage.become()
    g = Glb(src)
    p = Part(g, g.prims()[0])
    P = p.a['POSITION'].astype(float)
    w = weld(P)
    first = np.unique(w, return_index=True)[1]
    Q, F, uv = P[first], w[p.F], p.a['TEXCOORD_0'].astype(float)
    Nn = unit(np.stack([np.bincount(w, p.a['NORMAL'][:, k].astype(float), len(Q)) for k in range(3)], 1))
    name = lambda k: next(i['name'] for i in g.doc['images'] if k in i['name'])
    f = split.Faces(P, p.F, w, uv, np.float32(g.image(name('basecolor'))) / 255)
    lab = f.tidy(mage.settle(f, f.tidy(f.grow(mage.girl(f)))))
    X = Q[F]
    c, fn, area = X.mean(1), f.n, f.area * 2

    # 顔
    d = unit(c - head.CENTER)
    hairy = lab == I('hair')
    ok = (lab == I('head')) & head.usable(c) & ((fn * d).sum(1) > .6)
    for _ in range(2):
        R = head.solve(c[ok], area[ok], c[hairy])
        r, q = head.sample(R, c)
        ok &= abs(q - r) < .0015
    h = q - r
    brow = head.brows(c) & (h < .0045)
    u = head.face_uv(c) * [2048, 1024]
    side = np.minimum(abs(u[:, 0] - 390), abs(u[:, 0] - (2 * mageface.MIRROR - 390)))
    brow |= (side < 130) & (abs(u[:, 1] - 480) < 125) & (h < .0050) & (c[:, 2] > .03)      # まつ毛の盛り上がり
    lab[brow & hairy] = I('head')

    # 部位の境目を、立体の近さでならす
    H = np.eye(len(mage.PARTS), dtype=np.float32)[lab]
    soft = ~np.isin(lab, [I('hair'), I('head')])
    H[soft] = dress.tidy(H[soft], c[soft], fn[soft], .0024, 3)
    new = H.argmax(1)
    lab = np.where(soft & np.isin(new, [I('hair'), I('head')]), lab, new)
    Hv = share(lab, F, len(Q), len(mage.PARTS))
    print('切り分け', round(time.time() - t0, 1))

    out = {}
    R = head.round_jaw(R, .6805, .7105, .092, head.ROUND_GIRL)
    V, N, U, T = head.mesh(R)
    N, chin = head.chin_shade(V, N, .7105)
    V = V - unit(V - head.CENTER) * (.010 * (1 - smooth(.88, 1.06, head.ear_zone(V))) * np.maximum(smooth(.741, .756, V[:, 1]), smooth(.010, -.006, V[:, 2])))[:, None]
    up = smooth(.800, .835, V[:, 1])           # 帽子の下
    out['face'] = (dict(POSITION=V, NORMAL=N, TEXCOORD_0=U, COLOR_0=np.c_[.5 - .42 * chin[:, 0], np.maximum(up, smooth(.0, -.03, V[:, 2])), np.zeros(len(V)), chin[:, 1]]), T)
    out.update(crown(Q, F, Nn, c, R, lab == I('hair'), lab == I('head'), brow, WANT))
    # 耳たぶの下に残った、元の頬と顎の切れはしは、顔の中へ沈める
    e, T = out['ear']
    P = e['POSITION']
    low = (1 - smooth(.003, .009, cKDTree(out['face'][0]['POSITION']).query(P)[0])) * (1 - smooth(.758, .774, P[:, 1]))
    e['POSITION'] = P - unit(P - head.CENTER) * (.007 * low)[:, None]
    out['hands'] = hands(Q, F, Nn, (lab == I('skin')) & (abs(c[:, 0]) > .15))
    if only == 'head':
        old = pickle.load(open(work + '/dressed.pkl', 'rb'))
        pickle.dump({**old, **out}, open(work + '/dressed.pkl', 'wb'))
        return print('頭', round(time.time() - t0, 1))

    # 素体。手は元の形を写す
    m = (lab == I('skin')) & (c[:, 0] > .15)
    V, T, N = body.light(*body.surface((X[m], fn[m])))
    out['body'] = dict(POSITION=V, NORMAL=N), T
    print('素体', round(time.time() - t0, 1))

    # 服
    for k in CLOTH:
        out[k] = raw_cloth(Q, F, Nn, lab, Hv, I(k), WANT[k])
    for k, (a, T) in out.items():
        print(k, len(T), len(a['POSITION']))
    np.save(work + '/R.npy', R)
    np.savez(work + '/raw.npz', c=c, n=fn, col=f.c, lab=lab, F=F, Q=Q, metal=np.zeros(len(c)))
    pickle.dump(out, open(work + '/parts.pkl', 'wb'))
    print(round(time.time() - t0, 1))


if __name__ == '__main__':
    main(*sys.argv[1:])
