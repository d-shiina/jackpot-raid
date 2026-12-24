"""まわりにどれだけふさがれているか（やわらかい影）を、頂点ごとに求める。

前髪の下、髪の束の重なり、耳のつけ根、えりの内側のように、動いても変わらない影だけを焼く。
腕と胴のように動きで離れる組み合わせは、互いに影を落とさない。"""
import numpy as np
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh
from scipy.spatial import cKDTree

HEAD = ('face', 'plaster', 'ear', 'hair')
CORE = ('scarf', 'top', 'belt', 'pack')
# 部品 → 影を落としてくる相手
BY = {**{k: HEAD[:1] + HEAD[2:] + ('scarf',) for k in HEAD}, **{k: CORE for k in CORE}, 'arms': ('arms', 'top'), 'hands': ('hands',), 'legs': ('legs', 'top', 'boots'), 'boots': ('boots', 'legs'),
      'body': HEAD[:1] + HEAD[2:] + ('scarf', 'arms')}
# 魔法使いの少女
MAGE = {'hat': ('hat',), 'cape': ('cape', 'hair', 'top'), 'tie': ('hair', 'tie'), 'book': ('book', 'belt', 'top'), 'top': ('top', 'cape', 'belt', 'book'), 'belt': ('belt', 'top', 'book'),
        **{k: ('face', 'ear', 'hair', 'hat', 'cape') for k in ('face', 'ear', 'hair')}, 'body': ('face', 'hair', 'cape', 'top')}
REACH = dict(face=.050, plaster=.02, ear=.045, hair=.040, body=.05, hands=.012)


def dome(n):
    """上向きの半球を、傾きの余弦の重みで均等に覆う向き"""
    i = np.arange(n) + .5
    r, t = np.sqrt(i / n), i * np.pi * (3 - np.sqrt(5))
    return np.stack([r * np.cos(t), r * np.sin(t), np.sqrt(1 - r * r)], 1)


def scene(meshes):
    s = rtcore_scene.EmbreeScene()
    P, F, at = [], [], 0
    for p, f in meshes:
        P.append(p); F.append(f + at); at += len(p)
    TriangleMesh(s, np.concatenate(P).astype(np.float32), np.concatenate(F).astype(np.int32))
    return s


def openness(parts, body, rays=96):
    """部品 → 頂点ごとの 0（ふさがれている）〜1（開けている）"""
    P, F = parts['body'][0]['POSITION'], parts['body'][1]
    bare = np.concatenate([F[body[k]] for k in ('body_neck', 'body_hands', 'body_knees') if k in body])
    solid = {k: (a['POSITION'], f) for k, (a, f) in parts.items() if k != 'body'}
    out, made = {}, {}
    by = {**BY, **MAGE} if 'hat' in parts else BY
    D = dome(rays)
    for k, (a, f) in parts.items():
        who = tuple(n for n in by[k] if n in solid)
        if who not in made:
            made[who] = scene([solid[n] for n in who] + ([(P, bare)] if 'scarf' in who or 'cape' in who else []))
        n = np.asarray(a['NORMAL'], float)
        x = np.where(abs(n[:, :1]) < .7, [[1., 0, 0]], [[0, 1., 0]])
        u = np.cross(n, x); u /= np.maximum(np.linalg.norm(u, axis=1), 1e-9)[:, None]
        v = np.cross(n, u)
        far = REACH.get(k, .035)
        o = (a['POSITION'] + n * 6e-4).astype(np.float32)
        s, near = np.zeros(len(o)), np.zeros(len(o))
        for d in D:
            q = (u * d[0] + v * d[1] + n * d[2]).astype(np.float32)
            t = np.minimum(made[who].run(o, q, query='DISTANCE'), 1.)
            s += np.clip(1 - t / far, 0, 1)
            near += t < .003
        s = 1 - s / rays
        # ほかの部品の中に埋まった点は真っ暗になる。見える面へにじまないよう、近くの見える点の値で置き換える
        lost = near > rays * .55
        i = cKDTree(a['POSITION'][~lost]).query(a['POSITION'], 6)[1]
        s = np.where(lost, s[~lost][i].mean(1), s)
        if k == 'face':
            i = cKDTree(a['POSITION']).query(a['POSITION'], 9)[1]
            s = s[i].mean(1)
        out[k] = s
    return out
