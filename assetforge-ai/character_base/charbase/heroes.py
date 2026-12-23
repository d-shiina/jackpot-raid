"""主人公の頭。顔の比率と毛先の位置は、承認済みの正面の絵から測った値。"""
import numpy as np

from .ratios import FaceRatios
from .surface import CENTER
from .tuft import Tuft, ring

WHORL = (.27, -.02, .92)


def _f(px, py):
    """絵の画素 → 頭の座標 (x, z)"""
    return (px - 618) / 560, .485 + (745 - py) / 560


def boy_hair(s):
    L = []
    # えり足から上へ、下の段から順に重ねる
    for z, az, lift, w, loft, st in ((.12, (112, 130, 148, 166, 184, 202, 220, 238, 252), .06, .12, .05, .50),
                                     (.46, (100, 122, 145, 168, 192, 215, 238, 260), .20, .19, .13, .30),
                                     (.84, (92, 118, 146, 175, 204, 232, 260), .32, .21, .19, .18),
                                     (1.20, (104, 138, 172, 206, 242), .37, .21, .21, .08)):
        for i, p in enumerate(ring(s, z, az, lift, 5, int(z * 100))):
            L.append(Tuft(p, w, loft, st, bend=.10 * (-1) ** i, bulge=.45))
    # 正面から見える輪郭のはね。根もとの髪の厚みは、絵の谷の位置(頭から約 .22)に合わせる
    for px, py, y, w, loft, b in ((168, 722, .02, .16, .14, .08), (1070, 685, .12, .16, .14, -.08), (115, 592, .0, .19, .19, .08), (1108, 590, .06, .18, .19, -.06),
                                  (1100, 495, .16, .16, .20, -.05), (90, 458, -.02, .20, .21, .08), (1125, 410, -.02, .20, .21, -.06),
                                  (165, 248, .0, .20, .22, .12), (1022, 210, .0, .18, .21, -.10), (297, 130, -.02, .19, .21, .12),
                                  (450, 42, .00, .17, .20, .12), (640, 40, .04, .13, .20, .10), (838, 62, .06, .085, .14, .0)):
        x, z = _f(px, py)
        k = 1.11 if z > 1.5 else 1.06      # まわりの束に埋もれないよう、先だけ外へ出す
        x, z = x * k, CENTER[2] + (z - CENTER[2]) * k
        L.append(Tuft((x, y, z), w, loft, .16, bend=b, curl=.56, bulge=.60, back=.5, belly=.5))
    # 上に重なる短い束
    for px, py, w, loft, b in ((235, 345, .15, .21, .10), (500, 362, .12, .20, .08), (610, 385, .10, .20, .05), (930, 345, .15, .21, -.08), (475, 190, .13, .20, .08),
                               (745, 400, .09, .19, .02)):
        x, z = _f(px, py)
        p = s.front(x, z, loft + .03)
        L.append(Tuft(tuple(float(v) for v in p), w, loft, .10, bend=b, curl=.55, bulge=.45))
    # もみあげ
    for px, py, w in ((315, 800, .12), (920, 795, .11)):
        x, z = _f(px, py)
        L.append(Tuft((x * 1.02, -.20, z), w, .075, .10, bend=.05 if x < 0 else -.05, curl=.6))
    # 前髪
    for px, py, w, loft, b in ((262, 640, .16, .17, .06), (985, 640, .15, .17, -.06), (358, 582, .14, .165, .06), (915, 610, .13, .165, -.05), (430, 560, .125, .17, .07), (850, 565, .12, .17, -.03),
                               (520, 568, .115, .18, .07), (685, 560, .11, .185, .04), (565, 588, .12, .19, .06)):
        x, z = _f(px, py)
        p = s.front(np.clip(x, -.50, .50), z, .05) + [x - np.clip(x, -.50, .50), 0, 0]
        L.append(Tuft(tuple(float(v) for v in p), w, loft, .04, bend=b, curl=.45, bulge=.42))
    return L


BOY = dict(
    params=FaceRatios(width=.535, crown_width=1.05, cheek_width=.93, jaw_round=1.72, jaw_fill=.70, eye_height=.222, eye_width=.305, eye_gap=.338,
                      eye_open=.47, iris=.62, brow_rise=.205, nose_drop=.190, mouth_drop=.330)
    .params(eye_slant=.012, eye_arch=.045, eye_square=2.6, iris_x=.36, brow_in=-.035, brow_len=.330, brow_angle=1.05, brow_thick=4.2,
            lash_thick=.52, lash_wing=.5, lash_tail=.030, mouth_w=.105, mouth_smile=1.6),
    look=dict(skin='#f7d3b2', skin_shade='#d79a7c', blush='#e8987c', mouth='#8a3f34', mouth_in='#c4666a', white='#fffaf2', white_shade='#f3e6da',
              lash='#2a1712', brow='#46291d', line='#5a3022', glint='#fffbe8',
              iris=('#2c140b', '#7a3c12', '#cf8420', '#f6c04e', '#3a1a0c', '#5a2c10'),
              hair=('#70503f', '#432b30', '#45272d', '#311d26'), hair_glow='#98694b', hair_tip='#70503f', hair_line='#2f1a18', hair_gloss='#98694b',
              cap_off=.03, cloth='#ece2d2', cloth_shade='#b39c8c', scarf=('#c0504c', '#7f2f3c'), ears=1.75, sparks=((-.40, -.52, .17), (.42, -.58, .13))))
