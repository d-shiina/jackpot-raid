"""魔法使いの少女: 部位の種。座標は glTF（x = キャラの左、y = 上、z = 前）、帽子を含む全高 1.0。"""
import numpy as np

from .split import hsv

PARTS = ['skin', 'head', 'hair', 'hat', 'cape', 'top', 'belt', 'book', 'armlet', 'tie', 'legs', 'boots']
SHOULDER, WRIST = np.array([.075, .605]), np.array([.208, .435])


def girl(f):
    """部位ごとの確かな面。-1 は未定"""
    x, y, z = f.at.T
    ax = abs(x)
    h, s, v = hsv(f.c)
    white = (s < .30) & (v > .50) & (h < 70)
    lilac = (h > 215) & (h < 300) & (s > .05) & (v > .35)
    red = ((h < 16) | (h > 345)) & (s > .6) & (v > .25)
    green = (h > 125) & (h < 180) & (s > .25) & (v < .40)
    cyan = (h > 165) & (h < 195) & (v > .5) & (s > .45)
    skin = (h > 8) & (h < 36) & (s > .16) & (s < .45) & (v > .78)
    gold = (h > 28) & (h < 58) & (s > .42) & (v > .25)
    dark = (v < .30) & (h < 60)
    q = np.stack([ax, y], 1) - SHOULDER
    u = (WRIST - SHOULDER) / np.linalg.norm(WRIST - SHOULDER)
    t = q @ u
    lab = np.full(len(x), -1)

    def put(name, m):
        lab[m & (lab < 0)] = PARTS.index(name)
    put('hair', lilac & (y > .56))
    put('tie', gold & (y > .664) & (y < .686) & (x < -.066) & (x > -.092) & (z > .045))
    # 帽子のつばは、前が高く後ろが低い
    brim = .795 + .35 * z
    put('hat', (green | gold | cyan) & (y > brim))
    put('hat', (green | gold | cyan) & (y > .72) & (np.hypot(x, z) > .13))
    put('head', skin & (y > .70) & (z > -.02) & (ax < .125))
    eye = (((ax - .046) / .034) ** 2 + ((y - .765) / .032) ** 2 < 1) & (z > .07)
    put('head', eye & ~lilac)
    put('skin', skin & (ax > .17) & (y < .47))
    put('boots', y < .150)
    put('legs', dark & (y > .165) & (y < .30))
    put('belt', red & (y > .33) & (y < .55))
    put('book', gold & (y > .375) & (y < .505) & (x > .045) & (x < .150) & (z > .055))
    put('book', white & (y > .405) & (y < .485) & (x > .070) & (x < .125) & (z > .092))
    put('armlet', (gold | cyan) & (y > .490) & (y < .560) & (x > .135) & (t < .125))
    put('cape', (gold | cyan) & (np.hypot(x, y - .625) < .024) & (z > .06))
    collar = (ax < .040) & (y > .640) & (z > .02) & (z < .062)
    put('top', collar & (green | gold))
    put('cape', green & (y > .575) & (y < .69) & ~collar)
    put('top', white & (y < .545) & (y > .28) & (z < .055))
    put('top', white & (y < .600) & (y > .550) & (ax < .05) & (z > .03))
    put('top', (green | gold) & (y < .34) & (y > .24) & (ax < .17))
    put('top', (green | gold) & (y < .50) & (y > .36) & (ax > .15))
    put('top', (green | gold) & (y < .48) & (y > .30) & (ax < .05) & (z > .05))
    return lab
