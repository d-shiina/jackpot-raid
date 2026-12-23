"""着せ替えできる主人公の GLB を組む: python rig_hero.py 作業フォルダ いまの主人公.glb 出力.glb

骨の名前・向き・動きは「いまの主人公」から受け継ぎ、肩・指・つま先・裾の骨を足す。
部品はメッシュを分けたまま、同じ骨に付ける（Godot では部品ごとに表示を切り替えられる）。"""
import io
import json
import pickle
import struct
import sys

import numpy as np
import scipy.sparse as sp
from PIL import Image
from scipy.sparse.csgraph import connected_components
from scipy.spatial.transform import Rotation

from charbase import facepaint, rig
from charbase.meshkit import relief

MATERIAL = dict(face='face', hair='hair', ear='skin', body='skin')


class Writer:
    def __init__(self):
        self.bin = bytearray()
        self.doc = dict(asset=dict(version='2.0'), accessors=[], bufferViews=[], nodes=[], meshes=[], images=[], textures=[], samplers=[dict(magFilter=9729, minFilter=9987)], materials=[], animations=[])

    def view(self, raw, target=None):
        self.bin += b'\0' * (-len(self.bin) % 4)
        v = dict(buffer=0, byteOffset=len(self.bin), byteLength=len(raw))
        if target:
            v['target'] = target
        self.bin += raw
        self.doc['bufferViews'].append(v)
        return len(self.doc['bufferViews']) - 1

    def put(self, a, kind, target=None, bounds=False):
        a = np.ascontiguousarray(a)
        code = {'float32': 5126, 'uint32': 5125, 'uint8': 5121}[a.dtype.name]
        c = dict(bufferView=self.view(a.tobytes(), target), componentType=code, count=len(a), type=kind)
        if bounds:
            c['min'], c['max'] = np.atleast_1d(a.min(0)).tolist(), np.atleast_1d(a.max(0)).tolist()
        self.doc['accessors'].append(c)
        return len(self.doc['accessors']) - 1

    def image(self, name, png):
        self.doc['images'].append(dict(name=name, mimeType='image/png', bufferView=self.view(png)))
        self.doc['textures'].append(dict(source=len(self.doc['images']) - 1, sampler=0))
        return dict(index=len(self.doc['textures']) - 1)

    def save(self, path):
        self.bin += b'\0' * (-len(self.bin) % 4)
        self.doc['buffers'] = [dict(byteLength=len(self.bin))]
        j = json.dumps(self.doc, ensure_ascii=False).encode()
        j += b' ' * (-len(j) % 4)
        with open(path, 'wb') as f:
            f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(j) + len(self.bin)) + struct.pack('<II', len(j), 0x4E4F534A) + j + struct.pack('<II', len(self.bin), 0x004E4942) + self.bin)


class Old:
    """いまの主人公の、骨の向きと動き"""

    def __init__(self, path):
        b = open(path, 'rb').read()
        n = struct.unpack('<I', b[12:16])[0]
        self.doc, self.bin = json.loads(b[20:20 + n]), b[28 + n:]
        nodes = self.doc['nodes']
        up = {c: i for i, x in enumerate(nodes) for c in x.get('children', [])}

        def turn(i):
            R = Rotation.from_quat(nodes[i].get('rotation', [0, 0, 0, 1])).as_matrix()
            return turn(up[i]) @ R if i in up else R

        self.joint = {i: nodes[i]['name'] for i in self.doc['skins'][0]['joints']}
        self.rest = {n: turn(i) for i, n in self.joint.items()}

    def read(self, i):
        a = self.doc['accessors'][i]
        v = self.doc['bufferViews'][a['bufferView']]
        k = dict(SCALAR=1, VEC3=3, VEC4=4)[a['type']]
        return np.frombuffer(self.bin, '<f4', a['count'] * k, v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, k)


def weights(parts, rows):
    a, F = parts['body']
    skin = rig.Skin(a['POSITION'], F, rows)
    out = dict(body=skin.body())
    for k, (a, F) in parts.items():
        P = a['POSITION']
        if k in ('face', 'hair', 'ear'):
            W = skin.rigid(len(P), 'Head')
        elif k == 'scarf':
            W = skin.cloth(P, F, ('Chest', 'Neck', 'Shoulder', 'UpperArm'), 30)
            for s in ('Left', 'Right'):
                skin.move(W, s + 'UpperArm', s + 'Shoulder', .6)
        elif k == 'pack':
            # 荷は胸に固定。肩ひもだけ体に沿わせる
            W = skin.cloth(P, F, ('Spine', 'Chest', 'Shoulder'), 30)
            m = rig.step(P[:, 2], -.045, -.005)[:, None]
            W = W * m + skin.rigid(len(P), 'Chest') * (1 - m)
        elif k in ('top', 'belt'):
            W = skin.cloth(P, F, ('Hips', 'Spine', 'Chest', 'Neck', 'Shoulder', 'Arm') if k == 'top' else ('Hips', 'Spine'), 12)
            W = rig.blur(P, F, skin.skirt(P, W), 6)
        elif k == 'arms':
            W = skin.cloth(P, F, ('Arm', 'Hand'))
        elif k == 'legs':
            W = skin.cloth(P, F, ('Hips', 'Leg'))
        elif k == 'boots':
            W = skin.cloth(P, F, ('LowerLeg', 'Foot', 'Toe'), 8)
        if k != 'body':
            out[k] = rig.norm(W)
    return out


def crumbs(P, F, least):
    """離れ小島になった切れはし"""
    _, w = np.unique(np.round(P, 5), axis=0, return_inverse=True)
    f = w.ravel()[F]
    e = np.concatenate([f[:, :2], f[:, 1:]])
    k = connected_components(sp.coo_matrix((np.ones(len(e)), e.T), (w.max() + 1,) * 2), directed=False)[1][f[:, 0]]
    return np.bincount(k)[k] < least


def build(work, old, target):
    parts = pickle.load(open(f'{work}/dressed.pkl', 'rb'))
    old = Old(old)
    rows = rig.bones(old.rest)
    names = [r[0] for r in rows]
    W = weights(parts, rows)
    a, F = parts['belt']
    parts['belt'] = a, F[~crumbs(a['POSITION'], F, 200)]
    g = Writer()
    d = g.doc
    png = lambda n: g.image(n, open(f'{work}/{n}.png', 'rb').read())
    buf = io.BytesIO()
    Image.fromarray((facepaint.draw() * 255).astype('uint8')).save(buf, 'PNG')
    flat = dict(metallicFactor=0, roughnessFactor=.7)
    d['materials'] = [
        dict(name='cloth', doubleSided=True, pbrMetallicRoughness=dict(baseColorTexture=png('cloth'), metallicRoughnessTexture=png('cloth_m')), normalTexture=png('cloth_n')),
        dict(name='skin', pbrMetallicRoughness=flat), dict(name='face', pbrMetallicRoughness=dict(baseColorTexture=g.image('face', buf.getvalue()), **flat)),
        dict(name='hair', doubleSided=True, pbrMetallicRoughness=flat)]
    mat = [m['name'] for m in d['materials']]
    # 骨
    for n, p, at, R, _ in rows:
        T = at
        Q = R
        if p:
            q = names.index(p)
            T, Q = rows[q][3].T @ (at - rows[q][2]), rows[q][3].T @ R
            d['nodes'][q].setdefault('children', []).append(len(d['nodes']))
        d['nodes'].append(dict(name=n, translation=T.tolist(), rotation=Rotation.from_matrix(Q).as_quat().tolist()))
    inv = np.tile(np.eye(4), (len(rows), 1, 1))
    for i, (_, _, at, R, _) in enumerate(rows):
        inv[i, :3, :3], inv[i, :3, 3] = R.T, -R.T @ at
    d['skins'] = [dict(name='Rig', joints=list(range(len(rows))), skeleton=0, inverseBindMatrices=g.put(inv.transpose(0, 2, 1).reshape(-1, 16).astype('f4'), 'MAT4'))]
    # 部品
    kids = [0]
    for k, (a, F) in parts.items():
        P = a['POSITION']
        a = dict(a)
        made = a.pop('MADE', None)
        a.pop('DYE', None)
        if k == 'body':
            a['COLOR_0'] = np.tile([.5, 0, 0, 1.], (len(P), 1))
        elif k not in MATERIAL:
            a['COLOR_0'] = np.c_[np.where(made, .5, relief(P, a['NORMAL'], .007)), np.zeros((len(P), 2)), np.ones(len(P))]
        at = {n: g.put(np.asarray(v, 'f4'), 'VEC%d' % np.shape(v)[1], 34962, n == 'POSITION') for n, v in a.items()}
        j = np.argsort(-W[k], 1)[:, :4]
        at['JOINTS_0'] = g.put(j.astype('u1'), 'VEC4', 34962)
        at['WEIGHTS_0'] = g.put(np.take_along_axis(W[k], j, 1).astype('f4'), 'VEC4', 34962)
        d['meshes'].append(dict(name=k, primitives=[dict(attributes=at, indices=g.put(np.asarray(F, 'u4').ravel(), 'SCALAR', 34963), material=mat.index(MATERIAL.get(k, 'cloth')))]))
        kids.append(len(d['nodes']))
        d['nodes'].append(dict(name=k, mesh=len(d['meshes']) - 1, skin=0))
    d['nodes'].append(dict(name='Rig', children=kids))
    d['scenes'], d['scene'] = [dict(name='Scene', nodes=[len(d['nodes']) - 1])], 0
    # 動き: 回転と、腰の移動だけ
    for a in old.doc['animations']:
        ch, sm = [], []
        for c in a['channels']:
            n, path = old.joint.get(c['target']['node']), c['target']['path']
            if n is None or not (path == 'rotation' or (path == 'translation' and n == 'Hips')):
                continue
            s = a['samplers'][c['sampler']]
            v = old.read(s['output'])
            ch.append(dict(sampler=len(sm), target=dict(node=names.index(n), path=path)))
            sm.append(dict(input=g.put(old.read(s['input']).ravel(), 'SCALAR', bounds=True), output=g.put(v, 'VEC%d' % v.shape[1]), interpolation=s.get('interpolation', 'LINEAR')))
        d['animations'].append(dict(name=a['name'], channels=ch, samplers=sm))
    g.save(target)
    return parts, rows, W


if __name__ == '__main__':
    build(*sys.argv[1:4])
