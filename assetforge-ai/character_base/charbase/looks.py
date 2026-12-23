"""試作の2人。土台と部品は共通で、つまみ・髪の房・配色だけが違う。"""
import numpy as np

from .hair import Lock
from .ratios import FaceRatios

BASE = dict(skin='#fde3d0', skin_shade='#eab49f', blush='#f6a897', mouth='#8c2f35', white='#fffaf4',
            white_shade='#cfc3cf', lash='#2b1d28', lash_soft='#a4686a', line='#6b3a3a')


def _girl():
    L = []
    # 前髪: 中央、左右の順に外側へ重ねる
    L.append(Lock([(8, 87, .13), (8, 64, .155), (3, 40, .115), (-2, 12, .070)],
                  [(0, .02), (.35, .155), (.75, .165), (1, .12)], tips=3, cut=.24, skew=.2, gloss=(.40, .50), name='前髪'))
    for d, w in ((1, 1.), (-1, 1.1)):
        L.append(Lock([(d * 20, 87, .13), (d * 29, 64, .160), (d * 34, 38, .125), (d * 40, 0, .080)],
                      [(0, .02), (.35, .135 * w), (.7, .13 * w), (1, .05)], tips=2, cut=.34, skew=-d * .4, gloss=(.38, .47)))
        L.append(Lock([(d * 46, 87, .13), (d * 60, 62, .16), (d * 65, 30, .13), (d * 64, 0, .105)],
                      [(0, .02), (.3, .12), (.65, .12), (.9, .08), (1, .05)],
                      tail=[(.01, -d * .01, -.16), (-.05, -d * .06, -.33)], tips=2, cut=.22, skew=d * .4, gloss=(.27, .34)))
        for a, ln, o in ((90, -.38, 0), (113, -.43, .022), (137, -.40, 0), (163, -.46, .022)):
            L.append(Lock([(d * a, 87, .13), (d * a, 62, .165), (d * a, 30, .155 + o), (d * a, 0, .150 + o)],
                          [(0, .02), (.3, .125), (.6, .135), (.85, .115), (1, .07)],
                          tail=[(-.03, 0, -.23), (-.30, d * .04, ln - .02)], tips=2, cut=.20, skew=-d * .3, gloss=(.25, .32)))
    L.append(Lock([(180, 87, .13), (180, 62, .17), (180, 30, .185), (180, 0, .18)],
                  [(0, .02), (.3, .12), (.6, .14), (.85, .13), (1, .08)],
                  tail=[(-.03, 0, -.23), (-.22, 0, -.45)], tips=3, cut=.14, gloss=(.25, .32)))
    # はね毛
    L.append(Lock([(34, 62, .165), (40, 52, .18)], [(0, .03), (.5, .035), (1, .01)],
                  tail=[(.05, .05, -.06), (.11, .10, -.06)], cut=.5, thick=.02))
    L.append(Lock([(-26, 66, .165), (-36, 56, .185)], [(0, .03), (.5, .032), (1, .01)],
                  tail=[(.05, -.06, -.04), (.09, -.13, -.02)], cut=.5, thick=.02))
    return L


def _boy():
    rng = np.random.default_rng(7)
    L = []

    def tuft(a, e0, e1, off, w, out, drop, cut=.55, gloss=None):
        tw = rng.uniform(-9, 9)
        L.append(Lock([(a, 87, .17), (a, e0, max(off, .10) + .015), (a + tw * .6, (e0 + e1) / 2, off + .015), (a + tw, e1, off + .02)],
                      [(0, .025), (.4, w), (.7, w * .92), (1, .03)],
                      tail=[(out, rng.uniform(-.05, .05), drop)], tips=1, cut=cut, skew=rng.uniform(-.45, .45), gloss=gloss))
    # えり足 → 後ろ → 頭頂 の順に、上の段ほど外へはねる
    for a in np.arange(-175, 176, 25):
        if abs(a) > 78:
            tuft(a, 30, -16, .06, .14, -.03, -.16, cut=.36)
    for a in np.arange(-168, 169, 24):
        if abs(a) > 60:
            tuft(a, 52, 18, .115, .125, .10, -.05, gloss=(.42, .52))
    for a in np.arange(-160, 161, 32):
        if abs(a) > 40:
            tuft(a, 68, 40, .165, .14, .10, -.05, gloss=(.40, .50))
    # 頭頂の束。根もとを太く、短く立ち上げて輪郭をギザギザにする
    for a, e0, w, o, z, sk in ((-50, 66, .15, .06, .075, -.3), (58, 64, .15, .07, .07, .3), (-96, 64, .15, .11, .05, -.2),
                               (102, 62, .15, .11, .05, .2), (150, 62, .15, .12, .04, 0), (-146, 62, .15, .12, .04, 0),
                               (4, 72, .14, .05, .085, .35), (180, 64, .15, .12, .03, 0)):
        L.append(Lock([(a, 87, .15), (a, (e0 + 87) / 2, .185), (a, e0, .185)],
                      [(0, .04), (.45, w), (.75, w * .7), (1, .02)],
                      tail=[(o, 0, z)], tips=1, cut=.72, skew=sk, bulge=.34, thick=.05))
    # 前髪: 太さと長さをばらす
    for a, e, sk, w, g in ((-52, 8, .35, .085, 0), (-33, 20, -.35, .095, 1), (-14, 9, .4, .095, 1), (8, 19, -.35, .10, 1),
                           (27, 11, .35, .09, 1), (47, 17, -.35, .09, 0)):
        L.append(Lock([(a * .7, 87, .18), (a * .85, 66, .205), (a, 44, .140), (a + sk * 16, e, .080)],
                      [(0, .02), (.4, w * 1.3), (.65, w * 1.2), (1, .02)], tips=1, cut=.60, skew=sk, gloss=(.42, .53) if g else None))
    for d in (1, -1):
        L.append(Lock([(d * 66, 74, .10), (d * 70, 44, .11), (d * 72, 12, .08), (d * 70, -14, .035)],
                      [(0, .05), (.4, .09), (.7, .07), (1, .02)], tips=1, cut=.5, skew=-d * .4))
    return L


GIRL = dict(
    params=FaceRatios(jaw_round=1.55, eye_height=.225, eye_width=.285).params(mouth_smile=.8, eye_arch=.020),
    look=dict(BASE, iris=('#0a2a33', '#0f5f66', '#2fa79f', '#8fe6cf', '#eafff2', '#3c9c93'), glint='#ffffff', brow='#7d749c',
              hair=('#d9d2f0', '#a496cf', '#8f6fb0', '#6c4f92'), hair_tip='#b9a9e2', hair_line='#5b4a80', hair_gloss='#fbf8ff', braid=-1,
              cloth='#2f6b57', cloth_shade='#1b4140'),
    locks=_girl())
BOY = dict(
    params=FaceRatios(jaw_round=1.75, cheek_width=.97, eye_height=.195, eye_width=.270, eye_gap=.325, brow_rise=.235, nose_drop=.155)
    .params(eye_slant=.006, brow_angle=.55, brow_thick=1.9, lash_thick=.85, lash_tail=.06, mouth_smile=.8),
    look=dict(BASE, skin='#f8cfae', skin_shade='#d99678', iris=('#3a1808', '#8a420f', '#d98a26', '#ffd36a', '#fff0b8', '#b8671a'), glint='#ffffff', brow='#4a2a1c',
              hair=('#8a5638', '#5a3230', '#6b2f38', '#4b2230'), hair_tip='#6e3f2c', hair_line='#2e1717', hair_gloss='#d08a55',
              cloth='#b8473f', cloth_shade='#7c2a34', ears=True),
    locks=_boy())
