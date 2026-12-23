"""つまみの値と配色から頭を組み立てる。"""
import bpy
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from . import hair as H
from .surface import CENTER, HeadParams, HeadSurface
from .topology import IRIS_SQUARE, build_head, eye_parts, eyeball, ribbon


def rgb(h):
    return np.array([int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)])


def head_mesh(p: HeadParams, level=2):
    """細分した頭。(頂点, 面, 面の区画)。p を変えても頂点の順番は同じ。"""
    s = HeadSurface(p)
    A, T, D, F, tag = build_head(s)
    P = s.at(A, T, -D)
    me = bpy.data.meshes.new('tmp')
    me.from_pydata(P.tolist(), [], F)
    names = sorted(set(tag))
    for n in names:
        me.materials.append(bpy.data.materials.get('t_' + n) or bpy.data.materials.new('t_' + n))
    me.polygons.foreach_set('material_index', [names.index(t) for t in tag])
    o = bpy.data.objects.new('tmp', me)
    bpy.context.scene.collection.objects.link(o)
    m = o.modifiers.new('s', 'SUBSURF')
    m.levels = level
    ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    V = np.empty(len(ev.vertices) * 3)
    ev.vertices.foreach_get('co', V)
    V = V.reshape(-1, 3)
    F2 = [list(q.vertices) for q in ev.polygons]
    T2 = [names[q.material_index] for q in ev.polygons]
    bpy.data.objects.remove(o)
    skin = np.ones(len(V), bool)
    for f, t in zip(F2, T2):
        if t != 'skin':
            skin[f] = False
    # 細分でやせた分を曲面へ戻し、鼻先や頬の線を正確に出す
    el = np.arctan2(V[:, 2] - CENTER[2], np.hypot(V[:, 0], V[:, 1] - CENTER[1]))
    k = skin & (el > np.radians(-84))
    V[k] = s.project(V[k])
    return V, F2, T2


def toon_normals(V, F):
    """顔の影がまだらにならないよう、丸い形の法線へ寄せる。あごの裏は実際の面の向きを使い、影の境目を面に合わせる。"""
    n = V - np.array([0, .10, .48])
    n[:, 2] *= .55
    n /= np.linalg.norm(n, axis=1)[:, None]
    f = np.array(F)
    fn = np.cross(V[f[:, 2]] - V[f[:, 0]], V[f[:, 3]] - V[f[:, 1]])
    g = np.zeros_like(V)
    for k in range(4):
        np.add.at(g, f[:, k], fn)
    g /= np.linalg.norm(g, axis=1)[:, None] + 1e-12
    w = np.clip((-g[:, 2] - .15) / .3, 0, 1)[:, None] * (V[:, 2] < .34)[:, None]
    n = n * (1 - w) + g * w
    return n / np.linalg.norm(n, axis=1)[:, None]


def iris_image(rim, top, band, low, pupil, ring, shape=(.29, .42), size=512, sparks=()):
    """瞳の絵。濃い上半分、細い帯、明るい下半分の3段に、輪で囲んだ瞳孔を重ねる。"""
    S = size
    y, x = np.mgrid[0:S, 0:S] / (S - 1) * 2 - 1
    r = (np.abs(x) ** IRIS_SQUARE + np.abs(y) ** IRIS_SQUARE) ** (1 / IRIS_SQUARE)
    e = y - .05 + .10 * x * x
    pick = lambda m, a, b: np.where(m[..., None], a, b)
    c = pick(e < 0, top, pick(e < .17, band, low))
    pr = np.hypot(x / shape[0], (y - .04) / shape[1])
    c = pick(pr < 1.16, ring, c)
    c = pick(pr < 1, pupil, c)
    for sx, sy, sr in sparks:
        c = pick(np.hypot(x - sx, (y - sy) * .85) < sr, np.array([1., 1., .97]), c)
    c = pick(r > .885, rim, c)
    im = Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8))
    a = Image.fromarray(((r < .985) * 255).astype(np.uint8))
    im.putalpha(a.filter(ImageFilter.GaussianBlur(1)))
    b = bpy.data.images.new('iris', S, S, alpha=True)
    b.colorspace_settings.name = 'Non-Color'
    b.alpha_mode = 'CHANNEL_PACKED'
    b.pixels.foreach_set((np.asarray(im)[::-1] / 255).astype('f').ravel())
    return b


def add_character(st, p: HeadParams, look, locks, cap=True):
    s = HeadSurface(p)
    V, F, T = head_mesh(p)
    skin, skin_s = rgb(look['skin']), rgb(look['skin_shade'])
    lit, sh = np.tile(skin, (len(V), 1)), np.tile(skin_s, (len(V), 1))
    for f, t in zip(F, T):
        if t == 'mouth':
            if p.mouth_open >= .6:
                lit[f] = sh[f] = rgb(look['mouth'])
        elif t == 'rim':
            lit[f] = sh[f] = skin * .5 + skin_s * .5
    lw = np.full(len(V), look.get('line_w', .0040))
    lw[(np.abs(V[:, 0]) < .40) & (V[:, 1] < -.30) & (V[:, 2] > .12 + .5 * np.maximum(np.abs(V[:, 0]) - .12, 0)) & (V[:, 2] < .85)] = 0.0004
    line = rgb(look['line'])
    st.add('head', V, F, lit, sh, line=line, line_w=lw, normals=toon_normals(V, F))
    # 鼻の点
    q = s.front(.6 * np.array([0, .0035, .0055, .004, 0, -.004, -.0055, -.0035]), p.nose_z + .6 * np.array([-.014, -.003, .004, .008, .009, .008, .004, -.003]), .006)
    st.add('nose', q, [list(range(8))], rgb(look['lash']), rgb(look['lash']), cast=False)
    img = iris_image(*[rgb(c) for c in look['iris']], p.pupil, sparks=look.get('sparks', ()))
    for sd in (1, -1):
        w, ir, gl = eyeball(s, sd)
        z = w[0][:, 2]
        g = np.clip((z - (p.eye_top - .030)) / .004, 0, 1)[:, None]
        wc = rgb(look['white']) * (1 - g) + rgb(look['white_shade']) * g
        st.add('white', w[0], w[1], wc, wc, cast=False)
        st.add('iris', ir[0], ir[1], (1, 1, 1), (1, 1, 1), image=img, uv=ir[2], cast=False)
        st.add('glint', gl[0], gl[1], rgb(look['glint']), rgb(look['glint']), cast=False)
        for n, (q, f) in eye_parts(s, sd).items():
            c = rgb(look['brow'] if n == 'brow' else look['lash'])
            st.add(n, q, f, c, c, cast=False)
    hl, hs, hi, his = (rgb(c) for c in look['hair'])
    # 頬の線
    for sd in (1, -1):
        for i in range(look.get('cheek_lines', 0)):
            # 細いしずく形を2本、少し傾けて並べる
            v = np.linspace(0, 1, 7)
            half = .0045 * np.sin(np.pi * v ** .7) ** .8 + .0003
            x = p.eye_in + (p.eye_out - p.eye_in) * (.54 + .10 * i) + sd * .006 * (v - .5)
            z = p.eye_top - p.eye_h - .055 - .040 * v
            q = np.concatenate([s.front(sd * x - half, z, .002), s.front(sd * x + half, z, .002)])
            st.add('blush', q, [[j, j + 1, 8 + j, 7 + j] for j in range(6)], rgb(look['blush']), rgb(look['blush']), cast=False)
    if cap:
        q, f, t = H.cap_mesh(s, look.get('cap_off', .012))
        st.add('cap', q, f, hs, hs)
    for i, L in enumerate(locks):
        if isinstance(L, H.Shell):
            q, f, t = H.shell_mesh(s, L)
            c, d = np.tile(hl, (len(q), 1)), np.tile(hs, (len(q), 1))
            n = len(q) // 2
            c[n:], d[n:] = hi, his
            st.add('hair%d' % i, q, f, c, d, line=rgb(look['hair_line']), line_w=.0042)
            continue
        if isinstance(L, H.Panel):
            q, f = H.panel_mesh(L)
            g = np.clip((q[:, 2] - look.get('grad_z', .35)) / .6, 0, 1)[:, None]
            c = hs if L.tone == 'shade' else rgb(look['hair_tip']) * (1 - g) + hl * g
            d = hs if L.tone == 'shade' or look.get('hair_self_shade') else c
            st.add('hair%d' % i, q, f, c, d, line=rgb(look['hair_line']), line_w=.0036, cast=L.cast)
            continue
        q, f, t, gl = H.lock_mesh(s, L)
        g = np.clip((q[:, 2] - look.get('grad_z', .35)) / .6, 0, 1)[:, None]
        base = hl * (1 - .0 * g) + (rgb(look['hair_tip']) - hl) * (1 - g) * .35
        n = len(q) // 2
        lit, sh = np.array(np.broadcast_to(base, (len(q), 3))), np.tile(hs, (len(q), 1))
        lit[n:], sh[n:] = hi, his
        st.add('hair%d' % i, q, f, lit, sh, line=rgb(look['hair_line']), line_w=.0042)
        if gl:
            st.add('gloss', *gl, rgb(look['hair_gloss']), base[0] * .4 + rgb(look['hair_gloss']) * .15 + hs * .45, cast=False)
    if look.get('braid'):
        blobs, ring, tail = H.braid_mesh(s, look['braid'])
        for q, f in [*blobs, tail]:
            st.add('braid', q, f, hl, hs, line=rgb(look['hair_line']), line_w=.0042)
        st.add('ring', *ring, rgb('#e0b75c'), rgb('#94692f'), line=rgb('#4a3214'), line_w=.0035)
    if p.mouth_open <= .02:
        # 閉じた口は、両端が細い一本の線
        k = np.linspace(-1, 1, 17)
        z = p.mouth_z + p.mouth_smile * .012 * (k ** 2 - .5) + p.mouth_wave * .005 * np.exp(-(k / .45) ** 2) * (1 - .9 * np.exp(-(k / .16) ** 2))
        half = .0030 * (1 - .75 * k ** 4)
        q, f = ribbon(s, k * p.mouth_w, z, np.stack([half, half], -1), .004, .001)
        st.add('mouth_line', q, f, rgb(look['mouth']), rgb(look['mouth']), cast=False)
        if look.get('cloth'):
            bust(st, s, look)
        return s
    o = p.mouth_open
    if o < .6:
        # 小さく開いた口は、上が平らで下が丸い1色の形にふちをつけるだけ。歯と舌は出さない
        t = np.linspace(0, 2 * np.pi, 41)[:-1]
        cx, cy = np.cos(t), np.sin(t)
        x = p.mouth_w * (1 + .35 * o) * np.sign(cx) * np.abs(cx) ** .6
        z = p.mouth_z + np.where(cy > 0, .020, .070) * o * np.sign(cy) * np.abs(cy) ** .7
        e = .0042
        for n, g, off, c in (('mouth_line', e, .003, look['mouth']), ('mouth_in', 0, .005, look.get('mouth_in', '#c9676a'))):
            q = np.concatenate([s.front(x + g * cx, z + g * cy, off), s.front(np.zeros(1), np.full(1, p.mouth_z - .025 * o), off)])
            st.add(n, q, [[i, (i + 1) % 40, 40] for i in range(40)], rgb(c), rgb(c), cast=False)
        if look.get('cloth'):
            bust(st, s, look)
        return s
    # 上の歯と舌
    mw = p.mouth_w * (1 + .35 * o)
    z0 = p.mouth_z
    k = np.linspace(-1, 1, 11)
    a = s.front(k * mw * .92, z0 + .012 + .010 * o + 0 * k, -.012)
    b = s.front(k * mw * .86, z0 + .004 + .004 * o - .010 * o * (1 - k ** 4), -.012)
    st.add('teeth', np.concatenate([a, b]), [[11 + i, 12 + i, i + 1, i] for i in range(10)], rgb('#fff6ee'), rgb('#e9d3cc'), cast=False)
    th = np.linspace(0, 2 * np.pi, 20, endpoint=False)
    c = s.front(mw * .62 * np.cos(th), z0 - .050 * o + .020 * o * np.sin(th), -.014)
    st.add('tongue', c, [list(range(20))], rgb('#e0666a'), rgb('#c04f58'), cast=False)
    if look.get('cloth'):
        bust(st, s, look)
    return s


def lathe(profile, n=48, squash=1.0, cy=.06):
    """(半径, z) の列を回した面。"""
    a = np.linspace(0, 2 * np.pi, n, endpoint=False)
    P = np.concatenate([np.stack([r * np.sin(a), cy - r * squash * np.cos(a), 0 * a + z], -1) for r, z in profile])
    m = len(profile)
    F = [[j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i] for j in range(m - 1) for i in range(n)]
    return P, F


def ear(s, sd, look, st):
    m = float(look['ears'])     # 大きさの倍率
    """耳。外側へ開いた浅い皿。"""
    c = s.at(np.radians(sd * 92), np.radians(-3))
    t = np.linspace(0, 2 * np.pi, 20, endpoint=False)
    P, F = [c + [sd * .012, .02, 0]], []
    for k, (r, d) in enumerate(((.45, .012), (.8, .030), (1, .040), (1.02, .026), (.7, -.02))):
        d *= m
        y = .062 * m * r * np.cos(t) * (1 + .15 * np.sin(t))
        z = .088 * m * r * np.sin(t) + .012 * m * r * np.cos(t)
        P += list(np.stack([c[0] + sd * (d + .35 * y + .012), c[1] + .02 + y, c[2] + z], -1))
    for i in range(20):
        F.append([0, 1 + i, 1 + (i + 1) % 20])
        for k in range(4):
            a, b = 1 + 20 * k, 21 + 20 * k
            F.append([a + i, b + i, b + (i + 1) % 20, a + (i + 1) % 20])
    if sd < 0:
        F = [f[::-1] for f in F]
    F = [f[::-1] for f in F]
    lit, sh = np.tile(rgb(look['skin']), (len(P), 1)), np.tile(rgb(look['skin_shade']), (len(P), 1))
    lit[:21] = lit[:21] * .35 + rgb(look['skin_shade']) * .65
    st.add('ear', P, F, lit, sh, line=rgb(look['line']), line_w=.004)


def bust(st, s, look):
    """首と肩。体をつなぐまでの仮の胸像。"""
    ln = rgb(look['line'])
    P, F = lathe([(.125, .22), (.118, .08), (.115, -.02), (.135, -.10), (.19, -.16)])
    st.add('neck', P, F, rgb(look['skin']), rgb(look['skin_shade']), line=ln, line_w=.004)
    if look.get('ears'):
        for sd in (1, -1):
            ear(s, sd, look, st)
    prof = [(.150, -.045), (.165, -.050), (.185, -.085), (.24, -.125), (.33, -.17), (.41, -.25), (.455, -.36), (.48, -.50)]
    P, F = lathe(prof, squash=.78)
    c, d = rgb(look['cloth']), rgb(look['cloth_shade'])
    st.add('cloth', P, F, c, d, line=rgb('#16241f'), line_w=.005)
    if look.get('scarf'):
        # 首に巻いた布。太い輪を少し傾けて2段に重ねる
        a, b = np.linspace(0, 2 * np.pi, 40, endpoint=False), np.linspace(0, 2 * np.pi, 12, endpoint=False)
        for R, r, z, tilt, tw in ((.30, .095, -.115, .03, 0.), (.250, .090, -.015, -.035, 1.3)):
            A, D = np.meshgrid(a, b, indexing='ij')
            rr = r * (1 + .16 * np.sin(3 * A + tw) + .10 * np.sin(7 * A + 2 * D + tw))
            q = np.stack([(R + rr * np.cos(D)) * np.sin(A), .04 - (R * .92 + rr * np.cos(D)) * np.cos(A), z + rr * 1.05 * np.sin(D) + tilt * np.sin(A) - .03 * np.cos(A)], -1).reshape(-1, 3)
            f = [[i * 12 + j, i * 12 + (j + 1) % 12, (i + 1) % 40 * 12 + (j + 1) % 12, (i + 1) % 40 * 12 + j] for i in range(40) for j in range(12)]
            st.add('scarf', q, f, *(rgb(v) for v in look['scarf']), line=rgb('#4a1a22'), line_w=.006)
        return
    for z0, z1, r0, r1 in ((-.085, -.103, .187, .213),):
        P, F = lathe([(r0 + .006, z0 + .004), (r1 + .006, z1)], squash=.79)
        st.add('trim', P, F, rgb('#d8ae55'), rgb('#94692f'), cast=False)
