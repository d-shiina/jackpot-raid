"""着せ替えできる主人公の GLB を組む: python rig_hero.py 作業フォルダ いまの主人公.glb 出力.glb

骨の名前・向き・動きは「いまの主人公」から受け継ぎ、肩・指・つま先・裾の骨を足す。
部品はメッシュを分けたまま、同じ骨に付ける（Godot では部品ごとに表示を切り替えられる）。"""
import io
import json
import pickle
import struct
import sys

import numpy as np
from PIL import Image
from scipy.spatial.transform import Rotation

from charbase import garment, head, rig, sky
from charbase.body import JOINTS
from charbase.meshkit import relief

MATERIAL = dict(face='face', plaster='face', hair='hair', ear='skin', body='skin', hands='skin')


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
    for k in sorted(parts, key=lambda k: k != 'top'):       # 帯とひもは上着に付いていくので、上着が先
        a, F = parts[k]
        P = a['POSITION']
        if k in ('face', 'plaster', 'hair', 'ear'):
            W = skin.rigid(len(P), 'Head')
        elif k == 'hands':
            W = skin.digits(P, F)
        elif k == 'scarf':
            W = skin.cloth(P, F, ('Chest', 'Neck', 'Shoulder', 'UpperArm'), 30)
            for s in ('Left', 'Right'):
                skin.move(W, s + 'UpperArm', s + 'Shoulder', .6)
        elif k == 'pack':
            # 荷は胸に固定。肩ひもだけ体に沿わせる
            W = rig.follow(P, F, parts['top'][0]['POSITION'], out['top'], 8)
            m = rig.step(P[:, 2], -.022, -.008)[:, None]
            W = W * m + skin.rigid(len(P), 'Chest') * (1 - m)
        elif k == 'top':
            W = skin.cloth(P, F, ('Hips', 'Spine', 'Chest', 'Neck', 'Shoulder', 'Arm'), 12)
            W = rig.blur(P, F, skin.skirt(P, W), 6)
        elif k == 'belt':
            W = rig.follow(P, F, parts['top'][0]['POSITION'], out['top'], 10)
        elif k == 'arms':
            W = skin.cloth(P, F, ('Arm', 'Hand'))
        elif k == 'legs':
            W = skin.cloth(P, F, ('Hips', 'Leg'))
        elif k == 'boots':
            W = skin.cloth(P, F, ('LowerLeg', 'Foot', 'Toe'), 8)
        if k in ('belt', 'pack'):
            # 腰まわりの帯とひもが、近くにある腕に引っぱられないように
            low = 1 - rig.step(P[:, 1], .600, .640)[:, None] if k == 'pack' else 1
            W = W + 1e-6 * skin.rigid(len(P), 'Spine')
            W = W * (1 - low * np.array([[('Arm' in n or 'Hand' in n) for n in skin.names]]))
        if k != 'body':
            out[k] = rig.norm(W)
    return out


# 素体の部位: 名前 → それを隠す服。境目は、服の中に十分入った所で切る
BODY = dict(body_neck=(), body_torso=('top',), body_arms=('top',), body_hands=(), body_legs=('legs',), body_knees=(), body_feet=('boots',), legs_waist=('top',))


def regions(a, F):
    """素体を、服で隠れる部位ごとに分ける。面の番号を返す"""
    c = a['POSITION'][F].mean(1)
    x, y = abs(c[:, 0]), c[:, 1]
    t = np.maximum(garment.along(c, 1)[0] * (c[:, 0] > 0), garment.along(c, -1)[0] * (c[:, 0] < 0))
    limb = (x > .078) & (y > .30) & (t > -.012) & ((x > .125) | (y > .56))
    out = np.full(len(F), 'body_torso', dtype='U12')
    out[(y > .672) & (x < .06)] = 'body_neck'
    out[limb] = 'body_arms'
    out[limb & (t > .066)] = 'body_hands'
    out[~limb & (y < .468)] = 'body_legs'
    out[~limb & (y < .235)] = 'body_knees'
    out[~limb & (y < .165)] = 'body_feet'
    return {k: np.nonzero(out == k)[0] for k in BODY if k.startswith('body')}


def wrist(parts, over=.007):
    """素体の手を外す。元の手（hands）と少しだけ重ねて残し、下へ沈める"""
    a, F = parts['body']
    P = a['POSITION'].copy()
    A, B = (np.array(JOINTS[k]) for k in ('lower_arm', 'hand'))
    u = (B - A) / np.linalg.norm(B - A)
    way = lambda X: np.where(abs(X[:, 0]) > .12, (abs(X) * [1, 0, 0] + X * [0, 1, 1] - B) @ u, -1)
    H = parts['hands'][0]['POSITION']
    start = np.percentile(way(H), 1)
    t = way(P)
    P -= a['NORMAL'] * (.0008 * rig.step(t, start - .004, start))[:, None]
    parts['body'] = {**a, 'POSITION': P}, F[t[F].max(1) < start + over]


def build(work, old, target, weights=weights, regions=regions, tag='', body=BODY):
    parts = pickle.load(open(f'{work}/dressed.pkl', 'rb'))
    old = Old(old)
    rows = rig.bones(old.rest)
    names = [r[0] for r in rows]
    W = weights(parts, rows)
    if 'hands' in parts:
        wrist(parts)
    g = Writer()
    d = g.doc
    png = lambda n: g.image(n, open(f'{work}/{n}.png', 'rb').read())
    buf = io.BytesIO()
    Image.fromarray((head.FACE.draw() * 255).astype('uint8')).save(buf, 'PNG')
    flat = dict(metallicFactor=0, roughnessFactor=.7)
    d['materials'] = [
        dict(name='cloth', doubleSided=True, pbrMetallicRoughness=dict(baseColorTexture=png('cloth'), metallicRoughnessTexture=png('cloth_m')), normalTexture=png('cloth_n')),
        dict(name='skin' + tag, pbrMetallicRoughness=flat), dict(name='face' + tag, pbrMetallicRoughness=dict(baseColorTexture=g.image('face', buf.getvalue()), **flat)),
        dict(name='hair' + tag, doubleSided=True, pbrMetallicRoughness=flat),
        dict(name='inner', pbrMetallicRoughness=dict(baseColorFactor=[.50, .47, .42, 1.], metallicFactor=0, roughnessFactor=.95))]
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
    open_ = sky.openness(parts, regions(*parts['body']))
    kids = [0]
    for k, (a, F) in parts.items():
        P = a['POSITION']
        a = dict(a)
        made = a.pop('MADE', None)
        a.pop('DYE', None)
        if k == 'body':
            # あごの下の首は、いつも影の中。顎の下の面（head.under）と同じ色と暗さに着いて、つなぎ目を見せない
            s = rig.step(P[:, 1], rig.NECK[0] - .045, rig.NECK[0] - .005) * (abs(P[:, 0]) < .06)
            a['COLOR_0'] = np.c_[.5 - .42 * s, np.zeros((len(P), 2)), np.ones(len(P))]
            neck = (P[:, 1] > rig.NECK[0] - .055) & (abs(P[:, 0]) < .06)
            open_[k] = np.where(neck, np.maximum(open_[k], .70) * (1 - s) + .62 * s, open_[k])
        elif k == 'face':
            s = 2 * (1 - np.asarray(a['COLOR_0'])[:, 3])      # head.under が決めた、顎の下の影
            open_[k] = open_[k] * (1 - s) + .62 * s
        elif k not in MATERIAL:
            a['COLOR_0'] = np.c_[np.where(made, .5, relief(P, a['NORMAL'], .007)), np.zeros((len(P), 2)), np.ones(len(P))]
        a['COLOR_0'] = np.c_[np.asarray(a['COLOR_0'])[:, :3], open_[k]]
        at = {n: g.put(np.asarray(v, 'f4'), 'VEC%d' % np.shape(v)[1], 34962, n == 'POSITION') for n, v in a.items()}
        j = np.argsort(-W[k], 1)[:, :4]
        at['JOINTS_0'] = g.put(j.astype('u1'), 'VEC4', 34962)
        at['WEIGHTS_0'] = g.put(np.take_along_axis(W[k], j, 1).astype('f4'), 'VEC4', 34962)
        cut = {n: F[i] for n, i in regions(a, F).items()} if k == 'body' else {k: F}
        if k == 'legs' and 'scarf' in parts:
            # ズボンの腰まわり。上着を着ているときは隠す（深くかがむと裾を突き抜けるため）。脇のすき間から見える所は残す
            c = P[F].mean(1)
            up = (c[:, 1] > .385) & (abs(c[:, 0]) < .082 + (c[:, 1] > .470) * 9)
            cut = dict(legs=F[~up], legs_waist=F[up])
        for name, f in cut.items():
            used = dict(at)
            # 服を脱いでも、胴と脚の上は無地の肌着
            m = 'inner' if name in ('body_torso', 'body_legs') else MATERIAL.get(k, 'cloth')
            m += tag if m in ('skin', 'face', 'hair') else ''
            if m == 'inner':
                del used['COLOR_0']
            d['meshes'].append(dict(name=name, primitives=[dict(attributes=used, indices=g.put(np.asarray(f, 'u4').ravel(), 'SCALAR', 34963), material=mat.index(m))]))
            kids.append(len(d['nodes']))
            d['nodes'].append(dict(name=name, mesh=len(d['meshes']) - 1, skin=0, extras=dict(hidden_by=body.get(name, ()))))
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
