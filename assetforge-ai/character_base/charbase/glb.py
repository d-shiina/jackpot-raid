"""GLB の頂点と画像だけを書き換える。骨・ウェイト・動きのバイト列には触らない。"""
import io
import json
import struct

import numpy as np
from PIL import Image

KIND = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}


class Glb:
    def __init__(self, path):
        raw = open(path, 'rb').read()
        n = struct.unpack('<I', raw[12:16])[0]
        self.doc = json.loads(raw[20:20 + n])
        body = raw[28 + n:]
        self.views = [bytearray(body[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]) for v in self.doc['bufferViews']]

    def prims(self, mesh=0):
        return self.doc['meshes'][mesh]['primitives']

    def _at(self, i):
        a = self.doc['accessors'][i]
        assert 'sparse' not in a and 'byteStride' not in self.doc['bufferViews'][a['bufferView']]
        return a, a.get('byteOffset', 0), KIND[a['componentType']], WIDTH[a['type']]

    def get(self, i):
        a, at, kind, w = self._at(i)
        x = np.frombuffer(self.views[a['bufferView']], kind, a['count'] * w, at)
        return x.reshape(-1, w).copy() if w > 1 else x.copy()

    def put(self, i, x):
        a, at, kind, w = self._at(i)
        x = np.asarray(x, kind)
        assert x.size == a['count'] * w
        b = x.tobytes()
        self.views[a['bufferView']][at:at + len(b)] = b
        if 'min' in a:
            y = x.reshape(-1, w)
            a['min'], a['max'] = y.min(0).tolist(), y.max(0).tolist()

    def add(self, x, kind, target=34962):
        """新しい配列を足して、その番号を返す"""
        x = np.asarray(x)
        comp = {v: k for k, v in KIND.items()}[x.dtype.type]
        self.views.append(bytearray(x.tobytes()))
        self.doc['bufferViews'].append(dict(buffer=0, target=target))
        a = dict(bufferView=len(self.views) - 1, componentType=comp, count=len(x), type=kind)
        if comp == 5126:
            a['min'], a['max'] = x.reshape(len(x), -1).min(0).tolist(), x.reshape(len(x), -1).max(0).tolist()
        self.doc['accessors'].append(a)
        return len(self.doc['accessors']) - 1

    def _drop_unused(self):
        """どこからも使われなくなった配列を捨てて、番号を詰める"""
        d = self.doc
        spots = [(p['attributes'], k) for m in d['meshes'] for p in m['primitives'] for k in p['attributes']]
        spots += [(p, 'indices') for m in d['meshes'] for p in m['primitives']]
        spots += [(s, k) for a in d.get('animations', ()) for s in a['samplers'] for k in ('input', 'output')]
        spots += [(s, 'inverseBindMatrices') for s in d.get('skins', ()) if 'inverseBindMatrices' in s]
        keep = sorted({o[k] for o, k in spots})
        for o, k in spots:
            o[k] = keep.index(o[k])
        d['accessors'] = [d['accessors'][i] for i in keep]
        spots = [(a, 'bufferView') for a in d['accessors']] + [(i, 'bufferView') for i in d.get('images', ())]
        keep = sorted({o[k] for o, k in spots})
        for o, k in spots:
            o[k] = keep.index(o[k])
        d['bufferViews'] = [d['bufferViews'][i] for i in keep]
        self.views = [self.views[i] for i in keep]

    def _image(self, name):
        return next(i for i in self.doc['images'] if i['name'] == name)

    def image(self, name):
        return Image.open(io.BytesIO(bytes(self.views[self._image(name)['bufferView']]))).convert('RGB')

    def set_image(self, name, im, quality=95):
        out = io.BytesIO()
        im.convert('RGB').save(out, 'JPEG', quality=quality, subsampling=0)
        self._put_image(name, out, 'image/jpeg')

    def set_layer(self, name, im):
        """透明度つきの画像"""
        out = io.BytesIO()
        im.convert('RGBA').save(out, 'PNG')
        self._put_image(name, out, 'image/png')

    def _put_image(self, name, out, mime):
        i = self._image(name)
        i['mimeType'] = mime
        self.views[i['bufferView']] = bytearray(out.getvalue())

    def save(self, path):
        self._drop_unused()
        body = bytearray()
        for v, b in zip(self.doc['bufferViews'], self.views):
            body += b'\0' * (-len(body) % 4)
            v['byteOffset'], v['byteLength'] = len(body), len(b)
            body += b
        body += b'\0' * (-len(body) % 4)
        self.doc['buffers'][0]['byteLength'] = len(body)
        head = json.dumps(self.doc, separators=(',', ':')).encode()
        head += b' ' * (-len(head) % 4)
        with open(path, 'wb') as f:
            f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(head) + len(body)))
            f.write(struct.pack('<II', len(head), 0x4E4F534A) + head + struct.pack('<II', len(body), 0x004E4942) + body)
