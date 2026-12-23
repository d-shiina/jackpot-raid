"""試作の2人。土台と部品は共通で、つまみ・髪の房・配色だけが違う。"""
from .hair import Lock, Shell
from .ratios import FaceRatios

BASE = dict(skin='#fde3d0', skin_shade='#eab49f', blush='#f6a897', mouth='#8c2f35', white='#fffaf4',
            white_shade='#cfc3cf', lash='#2b1d28', lash_soft='#a4686a', line='#6b3a3a')


def _bang(a, el, w, sk=0., o=.075, cut=.42, sweep=0., gloss=(.40, .50), tips=1):
    """前髪の房。a: 頭頂での方位、el: 毛先の仰角、sweep: 毛先の横流れ"""
    return Lock([(a * .6, 87, .12), (a * .9, 62, .150), (a + sweep * .4, 38, .115), (a + sweep, el, o)],
                [(0, .03), (.35, w), (.7, w * .92), (1, w * .30)], tips=tips, cut=cut, skew=sk, bulge=.20, gloss=gloss)


def _girl():
    # 横と後ろ: あごの長さの内巻き
    L = [Shell([62, 82, 98, 120, 137, 160, 180, 203, 222, 241, 262, 279, 298],
               [(88, .13), (66, .155), (40, .165), (10, .165), (-8, .165)],
               tail=[(.035, -.16), (.0, -.30), (-.09, -.38)], cut=.16, lengths=[1., .94, 1.03, .96, 1.02],
               skews=[.3, -.35, .1, .4, -.2])]
    # 顔の横にかかる長い房
    for d in (1, -1):
        L.append(Lock([(d * 40, 87, .13), (d * 56, 62, .165), (d * 63, 30, .145), (d * 62, 0, .115)],
                      [(0, .03), (.3, .13), (.62, .125), (.88, .075), (1, .01)],
                      tail=[(.015, -d * .02, -.17), (-.03, -d * .075, -.36)], cut=.10, skew=-d * .5, bulge=.26, gloss=(.25, .32)))
    # 前髪: 外側から中央へ重ねる
    L += [_bang(-45, 2, .115, .45, sweep=-5), _bang(47, 4, .115, -.45, sweep=5),
          _bang(-27, 9, .120, -.35, .082, sweep=-3), _bang(30, 10, .120, .40, .082, sweep=4),
          _bang(-7, 5, .150, .30, .098, sweep=2, cut=.38), _bang(13, 13, .100, -.30, .106, sweep=3)]
    # はね毛
    L.append(Lock([(20, 84, .15), (30, 74, .175)], [(0, .02), (.5, .030), (1, .004)],
                  tail=[(.09, .05, .05), (.17, .10, .0)], cut=.4, thick=.02))
    return L


def _boy():
    # 後ろは短く、えり足へ細くまとめる
    L = [Shell([66, 88, 108, 126, 149, 170, 192, 212, 235, 252, 272, 294],
               [(88, .12), (66, .165), (40, .165), (12, .135), (-16, .075)],
               tail=[(.005, -.09)], cut=.30, groove=.045, lengths=[.92, 1.02, .95, 1.05], skews=[-.4, .35, -.2, .45])]
    # 上の段は外へはねる束。大きさをそろえない
    for a, e, w, o, z, sk in ((-78, 34, .12, .10, -.05, -.4), (84, 30, .13, .11, -.03, .35), (-118, 34, .14, .12, -.05, .3),
                              (124, 38, .13, .10, -.06, -.3), (-160, 32, .14, .10, -.07, .2), (166, 40, .14, .12, -.03, -.35)):
        L.append(Lock([(a * .92, 86, .14), (a, (e + 86) / 2, .195), (a + sk * 12, e, .175)],
                      [(0, .04), (.4, w), (.72, w * .8), (1, .008)], tail=[(o, 0, z)], cut=.42, skew=sk, bulge=.30, gloss=(.40, .50)))
    # 頭頂の束
    for a, e, w, o, z, sk in ((-35, 72, .11, .08, .08, -.3), (60, 70, .12, .10, .06, .3), (170, 74, .12, .10, .03, .2)):
        L.append(Lock([(a, 88, .13), (a, (e + 88) / 2, .175), (a, e, .185)], [(0, .04), (.45, w), (.75, w * .7), (1, .008)],
                      tail=[(o, 0, z)], cut=.5, skew=sk, bulge=.34))
    # もみあげ
    for d in (1, -1):
        L.append(Lock([(d * 60, 80, .12), (d * 68, 44, .14), (d * 71, 12, .09), (d * 70, -14, .04)],
                      [(0, .05), (.4, .10), (.7, .07), (1, .008)], cut=.3, skew=-d * .4))
    # 前髪: 右から左へ流す
    L += [_bang(-50, 10, .11, .4, sweep=-10), _bang(50, 14, .11, .45, sweep=2),
          _bang(-30, 14, .125, -.3, .085, sweep=-12), _bang(33, 20, .115, .4, .088, sweep=-8),
          _bang(-10, 17, .13, -.35, .098, sweep=-13, cut=.5), _bang(14, 10, .125, -.4, .106, sweep=-12, cut=.5)]
    return L


GIRL = dict(
    params=FaceRatios(jaw_round=1.6, eye_height=.235, eye_width=.280, eye_open=.50, iris=.70, brow_rise=.275)
    .params(mouth_smile=1., eye_arch=.030, eye_square=2.7, lash_thick=.85, brow_thick=1.2, brow_angle=-.12),
    look=dict(BASE, iris=('#0a2a33', '#0f5f66', '#2fa79f', '#8fe6cf', '#eafff2', '#3c9c93'), glint='#ffffff', brow='#7d749c',
              hair=('#d9d2f0', '#a496cf', '#8f6fb0', '#6c4f92'), hair_tip='#b9a9e2', hair_line='#5b4a80', hair_gloss='#fbf8ff', braid=-1,
              cloth='#2f6b57', cloth_shade='#1b4140'),
    locks=_girl())
BOY = dict(
    params=FaceRatios(jaw_round=1.45, jaw_fill=.78, cheek_width=.93, eye_height=.185, eye_width=.250, eye_gap=.330, eye_open=.48, iris=.66,
                      brow_rise=.205, nose_drop=.165, mouth_drop=.325)
    .params(eye_slant=.010, brow_angle=.42, brow_thick=2.1, brow_len=.200, lash_thick=.62, lash_wing=.25, lash_tail=.028, eye_arch=.012, mouth_smile=1., mouth_w=.044),
    look=dict(BASE, skin='#f8cfae', skin_shade='#d99678', iris=('#3a1808', '#8a420f', '#d98a26', '#ffd36a', '#fff0b8', '#b8671a'), glint='#ffffff', brow='#4a2a1c',
              hair=('#8a5638', '#5a3230', '#6b2f38', '#4b2230'), hair_tip='#6e3f2c', hair_line='#2e1717', hair_gloss='#d08a55',
              cloth='#b8473f', cloth_shade='#7c2a34', ears=True),
    locks=_boy())
