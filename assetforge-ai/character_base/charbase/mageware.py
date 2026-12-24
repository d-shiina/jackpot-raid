"""魔法使いの少女の服の、素材の読み方と色。模様は元の画像の位置のまま、色だけを承認済みの絵に合わせる。"""
import numpy as np

from . import dress
from .dress import NAMES, S, sort
from .meshkit import smooth
from .mage import PARTS  # noqa: F401  PARTS は dress.paint が使う

CLOTH = ('hat', 'cape', 'top', 'belt', 'book', 'tie', 'legs', 'boots')
STUFF = {**dress.STUFF, **dict(
    canvas=((232, 221, 206), .85, 0), green=((66, 92, 82), .85, 0), trim=((168, 134, 66), .55, .45), red=((190, 88, 68), .88, 0),
    brown=((112, 84, 60), .75, 0), gold=((150, 114, 54), .38, 1), sole=((74, 60, 52), .85, 0), tights=((70, 61, 59), .80, 0), stitch=((204, 124, 72), .85, 0))}
MEAN = np.array([dict(canvas=.73, green=.205, trim=.55, red=.29, brown=.28, gold=.46, gem=.60, sole=.135, tights=.185, stitch=.42).get(k, .5) for k in NAMES], np.float32)
# 元の画像の色の見本 → 素材
SEEN = [((196, 181, 158), 'white'), ((170, 155, 132), 'white'), ((37, 57, 47), 'green'), ((60, 72, 58), 'green'), ((150, 127, 76), 'gold'), ((168, 144, 88), 'gold'), ((122, 101, 56), 'gold'),
        ((59, 180, 184), 'gem'), ((120, 200, 200), 'gem'), ((127, 50, 31), 'red'), ((85, 43, 29), 'red'), ((102, 78, 45), 'brown'), ((47, 35, 22), 'dark'), ((52, 48, 40), 'dark')]
KINDS = ['white', 'green', 'gold', 'gem', 'red', 'brown', 'dark']
BRUSH = np.array([dict(gem=0, canvas=.42, trim=.5, stitch=.5, dim=.6).get(k, 1) for k in NAMES], np.float32)      # 筆むらの効き


def bank(im):
    return sort(im, SEEN, KINDS, ('gold',), 'red', 'green')


def stuff(part, P, N, seen, hems, px):
    """点の素材の割合 (n, 素材)。seen: 元の画像から読んだ割合。場所で、使ってよい素材を決める"""
    x, y, z = P.T
    q = dict(zip(KINDS, seen.T))
    # 帯のきわと背中のひだには、緑の帯から離れた金のにじみがある。そこだけ白へ戻す
    stray = (part == 'top') & (abs(x) < .10) & (((y > .488) & (y < .548)) | ((z < 0) & (y > .36) & (y < .50)))
    by_green = np.where(stray, smooth(.02, .08, seen[:, -2]), 1)
    W = np.zeros((len(P), len(NAMES)), np.float32)

    def put(name, a):
        W[:, S(name)] += a
    if part in ('hat', 'cape', 'top', 'book'):
        o, r = dict(hat=((.003, .927), .044), cape=((-.003, .628), .034), top=((.177, .533), .040), book=((0, 0), 9))[part]
        near = np.hypot(x - o[0], y - o[1]) < r
        if part in ('hat', 'cape'):
            near &= z > .05
        metal = q['gold'] + q['brown'] + q['red']
        put('trim', metal * ~near * by_green)
        put('canvas', metal * ~near * (1 - by_green))
        put('gold', (metal + q['dark'] * (part == 'book')) * near)
        put('gem', q['gem'] * near)
        put('green', q['gem'] * ~near + q['green'] + q['dark'] * (part != 'book'))
        put('canvas', q['white'])
    elif part == 'belt':
        put('stitch', (q['gold'] + q['white']) * (y < .43))
        put('red', 1 - W.sum(1))
    elif part == 'boots':
        low = y < .036
        buckle = (np.hypot(np.where(x > 0, x - .1050, x + .1125), y - .105) < .0225) & (z > .02)
        put('canvas', q['white'])
        put('gold', (1 - q['white']) * buckle)
        put('sole', (q['dark'] + q['green']) * low * ~buckle)
        put('brown', (1 - W.sum(1)))
    else:
        put(dict(tie='gold', legs='tights')[part], 1)
    return W / np.maximum(W.sum(1, keepdims=True), 1e-6), np.zeros(len(P))


def hems(part, c, n):
    return None


def grain(part, x, lum, base, seen):
    """元の絵の明暗をどれだけ重ねるか"""
    return np.where(x[:, S('gem')] > .5, .9, .55) * (1 - .6 * x[:, S('trim')]) * smooth(.80, .99, seen[:, -1])
