"""少年の探索者の服の、素材の読み方と色。模様は元の画像の位置のまま、色だけを承認済みの絵に合わせる。"""
import numpy as np

from . import dress, garment
from .dress import NAMES, S, sort
from .meshkit import smooth
from .split import PARTS  # noqa: F401  dress.paint が使う

CLOTH = ('scarf', 'top', 'belt', 'arms', 'legs', 'boots', 'pack')
STUFF = {**dress.STUFF, **dict(
    canvas=((211, 199, 178), .85, 0), gold=((140, 110, 62), .38, 1), leather=((132, 102, 62), .60, .25), brown=((88, 71, 61), .80, 0))}
MEAN = np.array([dict(canvas=.80, green=.225, trim=.60, red=.33, brown=.20, gold=.40, dim=.28, gem=.70, leather=.38, cuff=.35, sole=.20).get(k, .5) for k in NAMES], np.float32)
SEEN = [((219, 202, 174), 'white'), ((201, 184, 156), 'white'), ((182, 165, 136), 'white'), ((50, 62, 42), 'green'), ((38, 54, 34), 'green'), ((155, 61, 50), 'red'), ((132, 54, 44), 'red'),
        ((116, 93, 50), 'gold'), ((136, 112, 64), 'gold'), ((101, 79, 40), 'gold'), ((166, 148, 106), 'pale'), ((63, 49, 30), 'dark'), ((74, 58, 38), 'dark'), ((79, 200, 192), 'gem'), ((84, 135, 113), 'gem')]
KINDS = ['white', 'green', 'red', 'gold', 'pale', 'dark', 'gem']
BRUSH = np.array([dict(gem=0, canvas=.42, red=.65, trim=.5, stitch=.5, dim=.6).get(k, 1) for k in NAMES], np.float32)      # 筆むらの効き


def bank(im):
    return sort(im, SEEN, KINDS, ('pale', 'gold'), None, 'green')


def stuff(part, P, N, seen, hems, px):
    """点の素材の割合 (n, 素材)。seen: 元の画像から読んだ割合。場所で、使ってよい素材を決める"""
    x, y, z = P.T
    q = dict(zip(KINDS, seen.T))
    metal = q['gold'] + q['pale']
    by_green = smooth(.03, .10, seen[:, -2])
    W = np.zeros((len(P), len(NAMES)), np.float32)

    def put(name, a):
        W[:, S(name)] += a
    trimmed = np.zeros(len(P))
    if part == 'scarf':
        put('canvas', q['white'])
        put('green', q['green'] * (y < .66))
        put('red', 1 - W.sum(1))
    elif part == 'top':
        # 色は白と緑だけを画像から読み、縁の帯とかぎ形の線、留め具は式で描く
        dark = q['dark'] + metal + q['gem']
        put('green', q['green'] + dark * by_green)
        lost = smooth(.62, .80, seen[:, -2])       # 緑の布の中の小さな白い点
        put('green', q['white'] * lost)
        put('canvas', q['white'] * (1 - lost) + dark * (1 - by_green))
        put('red', q['red'] * (y > .55))
        W /= np.maximum(W.sum(1, keepdims=True), 1e-6)
        e, _, _ = garment.cape_edge(P)
        cape = (e > -.002) & (y > .50) & (x > -.03) & (z > -.02) & (W[:, S('green')] > .3)
        left = (e > -.002) & (y > .50) & (x > .06)      # 左の袖と肩に白い所は無い
        cape |= left & (z > -.02)
        W[left, S('green')] += W[left, S('canvas')]
        W[(cape & (x > .03)) | left, S('canvas')] = 0
        knot = (x < -.024) & (x > -.062) & (y > .622) & (y < .668) & (z > .06)
        W, trimmed = dress.colour('top', P, N, W, hems, None, px, cape)
        ring = np.hypot(x - .0017, y - .630) < .0405
        k = knot & ~ring & (dark + q['green'] > .5)
        W[k] = 0
        W[k, S('brown')] = 1
    elif part == 'belt':
        put('brown', 1)
    elif part == 'arms':
        left = x > 0
        put('green', left * 1.)
        put('gem', q['gem'] * ~left)
        put('canvas', q['white'] * ~left)
        put('gold', metal * ~left)
        put('brown', (q['dark'] + q['green'] + q['red']) * ~left)
    elif part == 'legs':
        cuff = y < .238
        put('cuff', (metal + q['white']) * cuff)
        put('brown', q['dark'] * cuff * (y < .222))
        put('green', 1 - W.sum(1))
    elif part == 'boots':
        low = y < .040
        put('canvas', q['white'])
        put('gold', metal)
        put('sole', (q['dark'] + q['green']) * low)
        put('brown', 1 - W.sum(1))
    elif part == 'pack':
        put('canvas', q['white'])
        put('gem', q['gem'])
        ring = (np.hypot(x, y - .690) < .041) & (z < -.12)
        cap = (abs(x) > .130) & (y > .60)
        put('gold', metal * (ring | cap))
        put('leather', metal * ~(ring | cap))
        put('brown', 1 - W.sum(1))
    return W / np.maximum(W.sum(1, keepdims=True), 1e-6), trimmed


def hems(part, c, n):
    return dress.Hems(c, n) if part == 'top' else None


def grain(part, x, lum, base, seen):
    """元の絵の明暗をどれだけ重ねるか"""
    return np.where(x[:, S('gem')] > .5, .9, .42) * (1 - .6 * x[:, S('trim')]) * smooth(.80, .99, seen[:, -1])
