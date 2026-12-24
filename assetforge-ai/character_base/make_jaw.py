"""少女の頬から顎の形を、少年の頭の向きと距離の地図に直して charbase/jaw.npy に書く: python make_jaw.py 少女の作業フォルダ/R.npy"""
import os
import sys

import numpy as np
from scipy.spatial import cKDTree

from charbase import head, mage

CENTER = head.CENTER.copy()
EYE, LIFT, FORWARD = .806, .041, .0157       # 少年の目の高さ、少女との目の高さの差、口もとの前後の差
WIDE = [-.052, -.040, -.028], [1., .93, .866]     # 目からの高さ → 横幅の割合。頬の上は少年の幅、口から下は少女の幅のまま

if __name__ == '__main__':
    R = np.load(sys.argv[1])
    mage.become()
    a, e = np.meshgrid(np.linspace(-np.pi, np.pi, 513), np.linspace(-np.pi / 2 + 1e-3, .3, 300))
    P = head.point(R, a.ravel(), e.ravel())
    P[:, 1] += LIFT
    P[:, 0] *= np.interp(P[:, 1] - EYE, *WIDE)
    P[:, 2] += FORWARD * np.clip(P[:, 2] / .08, 0, 1) ** 1.5
    d = P - CENTER
    r = np.linalg.norm(d, axis=1)
    A, E = np.meshgrid(np.arange(128) / 128 * 2 * np.pi - np.pi, ((np.arange(80) + .5) / 80 * np.pi - np.pi / 2)[:44])
    D = np.stack([np.sin(A) * np.cos(E), np.sin(E), np.cos(A) * np.cos(E)], -1).reshape(-1, 3)
    q, i = cKDTree(d / r[:, None]).query(D, 12)
    w = np.exp(-(q / np.maximum(q[:, 5:6], 1e-4)) ** 2)
    out = ((r[i] * w).sum(1) / w.sum(1)).reshape(A.shape)
    np.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'charbase', 'jaw.npy'), out.astype(np.float32))
