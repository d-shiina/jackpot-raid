"""小物づくりの土台（build_props.py から使う）。

座標は Godot と同じ（Y が上、手前が +Z、単位は m）で書き、書き出すときに Blender の向きへ直す。
頂点の色には、塗りの色・接地や隙間の陰（AO）・角の擦れた明るさを焼き込む。値は sRGB のまま入れ、シェーダーで線形に直す。
頂点の色の A は「風で揺れる量」（葉・草・布だけ）。
"""
import math
import random

import bpy  # bmesh より先に読む（pip 版の bpy は、読むまで bmesh が見つからない）
import bmesh
import numpy as np
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.noise import noise as pnoise

# 角の擦れの強さ
WEAR = {"stone": .30, "stone_dark": .22, "wood": .22, "brass": .35, "gold": .30, "iron": .40, "paint": .12, "crystal_purple": .5, "crystal_teal": .5}
# 陰も擦れも付けない材質
FLAT = {"glow_teal", "glow_warm", "glow_red", "glow_purple", "leaf_gold", "leaf_green", "ivy", "grass", "glass"}


def rot(x=0, y=0, z=0):
    """Godot と同じ順（YXZ）の回転。度で渡す。"""
    return (Matrix.Rotation(math.radians(y), 3, "Y") @ Matrix.Rotation(math.radians(x), 3, "X") @ Matrix.Rotation(math.radians(z), 3, "Z"))


class Prop:
    def __init__(self, name, seed=1, ground=True, ao=0.5):
        self.name = name
        self.rng = random.Random(seed)
        self.ground = ground      # 床からの陰も付ける
        self.ao = ao              # 陰を調べる距離
        self.v, self.c, self.f, self.m, self.uv, self.n = [], [], [], [], [], {}
        self.stack = [Matrix.Identity(4)]

    # ---- 座標の入れ子 ----
    def push(self, pos=(0, 0, 0), r=(0, 0, 0), s=1.0):
        m = Matrix.Translation(pos) @ rot(*r).to_4x4()
        m = m @ (Matrix.Diagonal((s, s, s, 1)) if not isinstance(s, tuple) else Matrix.Diagonal((*s, 1)))
        self.stack.append(self.stack[-1] @ m)
        return self

    def pop(self):
        self.stack.pop()

    def add(self, verts, faces, mat, color, uvs=None, normals=None, jitter=0.0):
        base = len(self.v)
        top = self.stack[-1]
        k = 1.0 + (self.rng.random() - .5) * 2 * jitter
        for i, p in enumerate(verts):
            self.v.append(top @ Vector(p))
            c = color(i) if callable(color) else color
            c = tuple(c) + ((0.0,) if len(c) == 3 else ())
            self.c.append((c[0] * k, c[1] * k, c[2] * k, c[3]))
            if normals is not None:
                self.n[base + i] = (top.to_3x3() @ Vector(normals[i])).normalized()
        for i, f in enumerate(faces):
            self.f.append([base + j for j in f])
            self.m.append(mat)
            self.uv.append(uvs[i] if uvs else None)

    # ---- 形 ----
    def block(self, size, pos=(0, 0, 0), r=(0, 0, 0), mat="stone", color=(.8, .76, .66), bevel=.04, rough=.0, jitter=.07, taper=1.0, seg=1):
        """角を落とした石や板。rough は角のずれ、taper は上面のすぼまり。"""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            t = taper if v.co.y > 0 else 1.0
            v.co = Vector((v.co.x * size[0] * t, v.co.y * size[1], v.co.z * size[2] * t))
            if rough:
                v.co += Vector([(self.rng.random() - .5) * 2 * rough for _ in range(3)])
        b = min(bevel, min(size) * .45)
        if b > 0:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=b, segments=seg, profile=.6, affect="EDGES")
        self._bm(bm, pos, r, mat, color, jitter)

    def rock(self, size, pos=(0, 0, 0), r=None, mat="stone", color=(.76, .74, .66), points=16, bevel=.06, jitter=.1):
        """割れた岩。ばらまいた点の凸包の角を落とす。"""
        bm = bmesh.new()
        for _ in range(points):
            d = Vector([self.rng.gauss(0, 1) for _ in range(3)]).normalized()
            bm.verts.new((d.x * size[0] / 2, d.y * size[1] / 2, d.z * size[2] / 2))
        h = bmesh.ops.convex_hull(bm, input=bm.verts[:])
        bmesh.ops.delete(bm, geom=[g for g in h["geom_interior"] if isinstance(g, bmesh.types.BMVert)], context="VERTS")
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(14), verts=bm.verts[:], edges=bm.edges[:])
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel * min(size), segments=1, profile=.6, affect="EDGES", clamp_overlap=True)
        if r is None:
            r = (0, self.rng.random() * 360, 0)
        self._bm(bm, pos, r, mat, color, jitter)

    def _bm(self, bm, pos, r, mat, color, jitter):
        bm.verts.index_update()
        bm.normal_update()
        R = rot(*r)
        vs = [R @ v.co + Vector(pos) for v in bm.verts]
        fs = [[v.index for v in f.verts] for f in bm.faces]
        self.add(vs, fs, mat, color if not callable(color) else (lambda i: color(vs[i])), jitter=jitter)
        bm.free()

    def lathe(self, profile, sides=16, pos=(0, 0, 0), r=(0, 0, 0), mat="stone", color=(.8, .76, .66), shape=None, cap=True, jitter=0.0, arc=(0, 360), scale=(1, 1)):
        """回転体。profile は [(半径, 高さ)]。shape(角度, t, 半径) で半径を変えられる。color は (角度, t) の関数でもよい。"""
        R = rot(*r)
        full = arc[1] - arc[0] >= 360
        cols = sides if full else sides + 1
        vs, cs, fs = [], [], []
        n = len(profile)
        for j, (rad, y) in enumerate(profile):
            t = j / max(n - 1, 1)
            for i in range(cols):
                a = math.radians(arc[0] + (arc[1] - arc[0]) * i / sides)
                q = shape(a, t, rad) if shape else rad
                vs.append(R @ Vector((math.sin(a) * q * scale[0], y, math.cos(a) * q * scale[1])) + Vector(pos))
                cs.append(color(a, t) if callable(color) else color)
        for j in range(n - 1):
            for i in range(sides):
                a, b = j * cols + i, j * cols + (i + 1) % cols
                fs.append([a, b, b + cols, a + cols])
        if cap and full:
            if profile[0][0] > 1e-4:
                fs.append([i for i in reversed(range(cols))])
            if profile[-1][0] > 1e-4:
                fs.append([(n - 1) * cols + i for i in range(cols)])
        self.add(vs, fs, mat, lambda i: cs[i], jitter=jitter)

    def cyl(self, r0, r1, h, pos=(0, 0, 0), r=(0, 0, 0), sides=12, bevel=.02, **kw):
        """上下の角を落とした円柱。pos は底の中心。"""
        b = min(bevel, h * .4, max(min(r0, r1) * .5, .001))
        self.lathe([(max(r0 - b, .0), 0), (r0, b), (r1, h - b), (max(r1 - b, .0), h)], sides, pos, r, **kw)

    def ball(self, rad, pos=(0, 0, 0), s=(1, 1, 1), rings=8, sides=14, **kw):
        prof = [(math.sin(math.pi * i / rings) * rad, -math.cos(math.pi * i / rings) * rad) for i in range(rings + 1)]
        self.push(pos, (0, 0, 0), s)
        self.lathe(prof, sides, cap=False, **kw)
        self.pop()

    def tube(self, pts, radii, sides=8, mat="wood", color=(.4, .25, .14), jitter=0.0, cap=True, lump=0.0):
        """点の列に沿った管（枝・綱・柄）。"""
        pts = [Vector(p) for p in pts]
        if not isinstance(radii, (list, tuple)):
            radii = [radii] * len(pts)
        vs, fs = [], []
        up = Vector((0, 0, 1))
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            x = d.cross(up)
            if x.length < .1:
                x = d.cross(Vector((1, 0, 0)))
            x.normalize()
            y = x.cross(d).normalized()
            up = y if abs(y.dot(d)) < .9 else up
            for k in range(sides):
                a = math.tau * k / sides
                q = radii[i] * (1 + lump * pnoise(Vector((k * 1.7, i * .9, len(self.v) * .01))))
                vs.append(p + x * math.cos(a) * q + y * math.sin(a) * q)
        for i in range(len(pts) - 1):
            for k in range(sides):
                a, b = i * sides + k, i * sides + (k + 1) % sides
                fs.append([a, a + sides, b + sides, b])
        if cap:
            fs.append(list(range(sides)))
            fs.append([(len(pts) - 1) * sides + k for k in reversed(range(sides))])
        self.add(vs, fs, mat, color, jitter=jitter)

    def ring(self, rad, thick, pos=(0, 0, 0), r=(0, 0, 0), n=24, sides=8, wob=0.0, s=(1, 1, 1), **kw):
        """輪（水平が基準）。"""
        self.push(pos, r, s)
        vs, fs = [], []
        for i in range(n):
            a = math.tau * i / n
            q = thick * (1 + wob * math.sin(a * 3 + 1.0))
            for k in range(sides):
                b = math.tau * k / sides
                R = rad + math.cos(b) * q
                vs.append((math.sin(a) * R, math.sin(b) * q + wob * .3 * thick * math.sin(a * 5), math.cos(a) * R))
        for i in range(n):
            for k in range(sides):
                a, b = i * sides + k, i * sides + (k + 1) % sides
                c, d = ((i + 1) % n) * sides + (k + 1) % sides, ((i + 1) % n) * sides + k
                fs.append([a, d, c, b])
        self.add(vs, fs, kw.get("mat", "brass"), kw.get("color", (.86, .66, .32)), jitter=kw.get("jitter", 0))
        self.pop()

    def sheet(self, fn, nu, nv, thick=.03, mat="paint", color=(.3, .3, .6), sway=None):
        """布。fn(u, v) が位置。color は (u, v) の関数でもよい。sway(u, v) は揺れる量。"""
        P = [[Vector(fn(i / nu, j / nv)) for i in range(nu + 1)] for j in range(nv + 1)]
        vs, cs, fs = [], [], []
        for side in (0, 1):
            for j in range(nv + 1):
                for i in range(nu + 1):
                    du = P[j][min(i + 1, nu)] - P[j][max(i - 1, 0)]
                    dv = P[min(j + 1, nv)][i] - P[max(j - 1, 0)][i]
                    n = du.cross(dv)
                    n = n.normalized() if n.length > 1e-9 else Vector((0, 1, 0))
                    vs.append(P[j][i] + n * (thick * .5 if side == 0 else -thick * .5))
                    c = color(i / nu, j / nv) if callable(color) else color
                    cs.append((c[0], c[1], c[2], sway(i / nu, j / nv) if sway else 0.0))
        w, off = nu + 1, (nu + 1) * (nv + 1)
        for j in range(nv):
            for i in range(nu):
                a, b, c, d = j * w + i, j * w + i + 1, (j + 1) * w + i + 1, (j + 1) * w + i
                fs.append([a, b, c, d])
                fs.append([off + d, off + c, off + b, off + a])
        rim = [i for i in range(nu)] + [j * w + nu for j in range(nv)] + [nv * w + i for i in range(nu, 0, -1)] + [j * w for j in range(nv, 0, -1)]
        for k in range(len(rim)):
            a, b = rim[k], rim[(k + 1) % len(rim)]
            fs.append([b, a, off + a, off + b])
        self.add(vs, fs, mat, lambda i: cs[i])

    def card(self, center, size, normal, spin, mat, color, shade_n=None, sway=1.0):
        """葉の束を描いた板。shade_n を渡すと、陰影は樹冠の丸みに沿う。"""
        n = Vector(normal).normalized()
        x = n.cross(Vector((0, 1, 0)))
        x = x.normalized() if x.length > .05 else Vector((1, 0, 0))
        y = x.cross(n) * -1.0
        x, y = x * math.cos(spin) + y * math.sin(spin), y * math.cos(spin) - x * math.sin(spin)
        c = Vector(center)
        vs = [c - x * size - y * size, c + x * size - y * size, c + x * size + y * size, c - x * size + y * size]
        sn = Vector(shade_n if shade_n is not None else n)
        ns = [(sn * 1.4 + (v - c).normalized() * .5).normalized() for v in vs]
        self.add(vs, [[0, 1, 2, 3]], mat, (*color, sway), uvs=[[(0, 0), (1, 0), (1, 1), (0, 1)]], normals=ns)

    def gear(self, rad, teeth, thick, pos=(0, 0, 0), r=(0, 0, 0), hole=.70, spokes=6, mat="brass", color=(.80, .60, .30), depth=.16, sub=6):
        """平歯車（XY 面、軸は Z）。輪・歯・スポーク・軸受け・鋲。"""
        self.push(pos, r)
        N = teeth * sub
        prof = [0, .5, 1, 1, 1, .5, 0, 0][:sub] if sub == 8 else [0, 1, 1, 1, 0, 0]
        out = [rad * (1 - depth + depth * prof[i % sub]) for i in range(N)]
        ch = thick * .22
        rows = [([rad * hole] * N, -thick / 2 + ch), ([rad * hole + ch] * N, -thick / 2), ([o - ch for o in out], -thick / 2), (out, -thick / 2 + ch),
                (out, thick / 2 - ch), ([o - ch for o in out], thick / 2), ([rad * hole + ch] * N, thick / 2), ([rad * hole] * N, thick / 2 - ch)]
        vs, fs = [], []
        for rr, z in rows:
            vs += [(math.cos(math.tau * i / N) * rr[i], math.sin(math.tau * i / N) * rr[i], z) for i in range(N)]
        for j in range(8):
            for i in range(N):
                a, b = j * N + i, j * N + (i + 1) % N
                c, d = ((j + 1) % 8) * N + (i + 1) % N, ((j + 1) % 8) * N + i
                fs.append([a, b, c, d])
        self.add(vs, fs, mat, color)
        # 前後の飾りの輪
        for z in (1, -1):
            self.ring(rad * (hole + .06), thick * .14, (0, 0, z * thick * .5), (90, 0, 0), n=min(N, 40), sides=5, mat=mat, color=tuple(k * 1.08 for k in color))
        for i in range(spokes):
            a = 360 * i / spokes
            c = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0)) * rad * hole * .56
            self.block((rad * hole * .98, rad * .11, thick * .55), c, (0, 0, a), mat=mat, color=tuple(k * .92 for k in color), bevel=thick * .1, jitter=.02)
        self.lathe([(0, -thick * .75), (rad * .15, -thick * .75), (rad * .19, -thick * .5), (rad * .19, thick * .5), (rad * .15, thick * .75), (0, thick * .75)], 16, r=(90, 0, 0), mat=mat, color=tuple(k * 1.05 for k in color), cap=False)
        self.pop()

    # ---- 仕上げ ----
    def tris(self):
        return sum(len(f) - 2 for f in self.f)

    def build(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(v) for v in self.v], [], self.f)
        names = sorted(set(self.m))
        for n in names:
            mat = bpy.data.materials.get(n) or bpy.data.materials.new(n)
            me.materials.append(mat)
        me.polygons.foreach_set("material_index", [names.index(m) for m in self.m])
        me.polygons.foreach_set("use_smooth", [True] * len(self.f))
        me.update()
        col = self._shade(me)
        # Godot の向き -> Blender の向き
        me.transform(Matrix.Rotation(math.radians(90), 4, "X"))
        me.set_sharp_from_angle(angle=math.radians(38))
        layer = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        layer.data.foreach_set("color", col.astype(np.float32).ravel())
        me.color_attributes.active_color = layer
        if any(u for u in self.uv):
            uvl = me.uv_layers.new(name="UVMap")
            k = 0
            for f, u in zip(self.f, self.uv):
                for q in range(len(f)):
                    uvl.data[k].uv = u[q] if u else (0, 0)
                    k += 1
        if self.n:
            me.update()
            R = Matrix.Rotation(math.radians(90), 3, "X")
            ln = [Vector(c.vector) for c in me.corner_normals]
            for li, l in enumerate(me.loops):
                if l.vertex_index in self.n:
                    ln[li] = R @ self.n[l.vertex_index]
            me.normals_split_custom_set(ln)
        o = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(o)
        return o

    def _shade(self, me):
        n = len(self.v)
        co = np.array([tuple(v) for v in self.v])
        col = np.array(self.c, float)
        no = np.zeros(n * 3)
        me.vertices.foreach_get("normal", no)
        no = no.reshape(-1, 3)
        matv = [None] * n
        for f, m in zip(self.f, self.m):
            for i in f:
                matv[i] = m
        wear = np.array([WEAR.get(m, 0.0) for m in matv])
        solid = np.array([m not in FLAT for m in matv])
        # 角（出っ張り）の明るさ
        e = np.zeros(len(me.edges) * 2, int)
        me.edges.foreach_get("vertices", e)
        e = e.reshape(-1, 2)
        d = co[e[:, 0]] - co[e[:, 1]]
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-6)
        cv, ct = np.zeros(n), np.zeros(n)
        np.add.at(cv, e[:, 0], (no[e[:, 0]] * d).sum(1))
        np.add.at(cv, e[:, 1], -(no[e[:, 1]] * d).sum(1))
        np.add.at(ct, e.ravel(), 1)
        cv = np.clip(cv / np.maximum(ct, 1), -1, 1)
        # 陰
        tree = BVHTree.FromPolygons([tuple(v) for v in co], [f for f, m in zip(self.f, self.m) if m not in FLAT] or [[0, 1, 2]])
        dirs = []
        for i in range(20):
            z = 1 - (i + .5) / 20
            a = i * 2.39996
            q = math.sqrt(1 - z * z)
            dirs.append(Vector((math.cos(a) * q, math.sin(a) * q, z)))
        occ = np.zeros(n)
        reach = self.ao
        for i in np.nonzero(solid)[0]:
            N = Vector(no[i])
            if N.length < .5:
                continue
            q = N.to_track_quat("Z", "Y")
            p = Vector(co[i]) + N * .006
            hit = 0.0
            tot = 0.0
            back = 0
            for dd in dirs:
                w = dd.z + .15
                tot += w
                k = q @ dd
                h = tree.ray_cast(p, k, reach)
                if h[0] is not None:
                    hit += w * (1 - .6 * h[3] / reach)
                    back += h[1].dot(k) > 0
                elif self.ground and k.y < -.05 and p.y / -k.y < reach:
                    hit += w * .55 * (1 - .6 * (p.y / -k.y) / reach)
            # 裏向きの面ばかり見える点は、ほかの部品の中に埋まっている。見えない所の暗さが見える面へにじむので、陰にしない
            occ[i] = .12 if back > len(dirs) * .5 else hit / tot
        shade = 1 - .72 * np.clip(occ * 1.15, 0, 1)
        shade = shade * (1 + wear * np.clip(cv * 2.2, -.4, 1))
        shade[~solid] = 1.0
        col[:, :3] *= shade[:, None]
        # 陰は少し青緑へ寄せる
        k = np.clip(1 - shade, 0, 1)[:, None] * solid[:, None] * .35
        col[:, :3] = col[:, :3] * (1 - k) + col[:, :3] * np.array([.72, .98, 1.12]) * k
        return np.clip(col, 0, 1)


def export(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=False, export_materials="EXPORT", export_vertex_color="ACTIVE",
                              export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True, export_tangents=False, export_animations=False, export_yup=True)
