"""Geometry Engine：形状を作る部品。前は -Y、右は +X、上は +Z、単位はメートル。"""
from math import cos, pi, radians, sin

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.geometry import tessellate_polygon

from . import poly as P

SMOOTH_ANGLE = radians(38)


def T(x=0, y=0, z=0):
    return Matrix.Translation((x, y, z))


def R(axis, deg):
    return Matrix.Rotation(radians(deg), 4, axis)


def S(x=1, y=1, z=1):
    return Matrix.Diagonal((x, y, z, 1))


def from_pydata(ctx, name, verts, faces, slot, M=None, smooth=True, recalc=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    if M is not None:
        bm.transform(M)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
    if recalc:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.validate()
    if smooth:
        me.shade_smooth()
        me.set_sharp_from_angle(angle=SMOOTH_ANGLE)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ctx.add(ob, slot)


def weighted(ob):
    m = ob.modifiers.new("AF WeightedNormal", "WEIGHTED_NORMAL")
    m.keep_sharp = True
    m.weight = 80
    return ob


def bevel(ob, width, segments=2, angle=30):
    m = ob.modifiers.new("AF Bevel", "BEVEL")
    m.width, m.segments, m.limit_method, m.angle_limit = width, segments, "ANGLE", radians(angle)
    m.use_clamp_overlap = True
    m.harden_normals = False
    return weighted(ob)


def boolean(ob, cutter, op="DIFFERENCE"):
    """cutter は描画も出力もしない。元の形は残るので、あとから動かせる。"""
    m = ob.modifiers.new("AF Boolean", "BOOLEAN")
    m.operation, m.object, m.solver = op, cutter, "EXACT"
    cutter.hide_render = True
    cutter.display_type = "WIRE"
    cutter["af_cutter"] = True
    return ob


def _bridge(rings, closed_path, closed_ring=True, cap=True):
    """同じ点数の輪を順につなぐ。"""
    n = len(rings[0])
    verts = [v for r in rings for v in r]
    faces = []
    count = len(rings)
    for i in range(count if closed_path else count - 1):
        a, b = i * n, ((i + 1) % count) * n
        for j in range(n if closed_ring else n - 1):
            k = (j + 1) % n
            faces.append((a + j, a + k, b + k, b + j))
    if cap and not closed_path and closed_ring:
        faces.append(tuple(reversed(range(n))))
        faces.append(tuple(range((count - 1) * n, count * n)))
    return verts, faces


def prism(ctx, name, outline, y0, y1, slot, holes=(), bev=0.004, segs=2, M=None, back_bevel=True):
    """XZ 平面の輪郭を Y 方向へ押し出す。縁の丸みは形状として作るので、穴があっても崩れない。"""
    if y0 > y1:
        y0, y1 = y1, y0
    loops = [P.ccw(list(outline))] + [list(reversed(P.ccw(list(h)))) for h in holes]
    bev = min(bev, (y1 - y0) * 0.45)
    steps = [(bev * (1 - sin(pi / 2 * i / segs)), bev * (1 - cos(pi / 2 * i / segs))) for i in range(segs + 1)] \
        if bev > 0 else [(0, 0)]
    layers = [(ins, y0 + dep) for ins, dep in steps]
    layers += [(ins, y1 - dep) for ins, dep in reversed(steps)] if back_bevel and bev > 0 else [(0, y1)]
    verts, faces, base = [], [], []
    for loop in loops:
        rings = [[Vector((x, y, z)) for x, z in P.offset(loop, -ins)] for ins, y in layers]
        v, f = _bridge(rings, False, cap=False)
        faces += [tuple(i + len(verts) for i in q) for q in f]
        base.append((len(verts), len(loop), rings))
        verts += v
    for layer in (0, len(layers) - 1):
        index = [off + layer * n + j for off, n, _ in base for j in range(n)]
        if len(loops) == 1:
            faces.append(tuple(index))
        else:
            flat = [[Vector((p.x, p.z, 0)) for p in rings[layer]] for _, _, rings in base]
            faces += [tuple(index[i] for i in t) for t in tessellate_polygon(flat)]
    return weighted(from_pydata(ctx, name, verts, faces, slot, M))


def box(ctx, name, size, loc, slot, bev=0.006, segs=2, M=None):
    x, y, z = (s / 2 for s in size)
    v = [(sx * x, sy * y, sz * z) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    m = T(*loc) @ (M if M is not None else Matrix())
    ob = from_pydata(ctx, name, v, f, slot, m)
    return bevel(ob, bev, segs) if bev else ob


def loft(ctx, name, sections, slot, bev=0.0, M=None, segs=2):
    """水平断面 (輪郭[(x, y)], z) を積む。断面の点数はそろえる。"""
    rings = [[(x, y, z) for x, y in o] for o, z in sections]
    v, f = _bridge(rings, False)
    ob = from_pydata(ctx, name, v, f, slot, M)
    return bevel(ob, bev, segs) if bev else weighted(ob)


def lathe(ctx, name, profile, slot, seg=48, M=None, scale=(1, 1, 1), arc=360.0):
    """(半径, 高さ) の断面を Z 軸で回す。"""
    full = abs(arc - 360) < 1e-6
    rings = []
    for i in range(seg if full else seg + 1):
        a = radians(arc) * i / seg
        rings.append([(r * cos(a) * scale[0], r * sin(a) * scale[1], z * scale[2]) for r, z in profile])
    v, f = _bridge(rings, full, closed_ring=False)
    if full:
        for end in (0, len(profile) - 1):
            if profile[end][0] > 1e-6:
                f.append(tuple(i * len(profile) + end for i in range(seg)))
    return weighted(from_pydata(ctx, name, v, f, slot, M))


def _frames(points, closed):
    pts = [Vector(p) for p in points]
    n = len(pts)
    tangents = []
    for i in range(n):
        a = pts[i - 1] if (closed or i) else pts[i]
        b = pts[(i + 1) % n] if (closed or i < n - 1) else pts[i]
        tangents.append((b - a).normalized())
    ref = Vector((0, 1, 0)) if abs(tangents[0].y) < 0.9 else Vector((1, 0, 0))
    normal = (ref - tangents[0] * ref.dot(tangents[0])).normalized()
    out = []
    for i, t in enumerate(tangents):
        normal = (normal - t * normal.dot(t)).normalized()
        out.append((pts[i], normal, t.cross(normal)))
    return out


def weld(ctx, obs):
    """重なった形を 1 つのメッシュに集める。ボクセルのリメッシュを掛けると、つなぎ目が消える。"""
    bm = bmesh.new()
    for ob in obs:
        bm.from_mesh(ob.data)
    bm.to_mesh(obs[0].data)
    bm.free()
    for ob in obs[1:]:
        ctx.objects.remove(ob)
        bpy.data.objects.remove(ob, do_unlink=True)
    return obs[0]


def tube(ctx, name, points, radius, slot, seg=8, closed=False, flat=1.0, M=None, cap=True):
    """点の列に沿う管。radius は数か、0〜1 を受け取る関数（先細り用）。flat は法線方向のつぶし。"""
    frames = _frames(points, closed)
    rings = []
    for i, (p, n, b) in enumerate(frames):
        r = radius(i / max(1, len(frames) - 1)) if callable(radius) else radius
        r = max(r, 2e-4)
        rings.append([p + n * (cos(2 * pi * j / seg) * r * flat) + b * (sin(2 * pi * j / seg) * r) for j in range(seg)])
    v, f = _bridge(rings, closed, cap=cap)
    return from_pydata(ctx, name, v, f, slot, M)


def molding(ctx, name, path, profile, slot, closed=True, M=None):
    """XZ 平面の輪郭に沿って、断面 (外向きの量, y) を留め継ぎで回す額縁。"""
    path = P.ccw(path) if closed else path
    rings = [[(x, y, z) for x, z in P.offset(path, n, closed)] for n, y in profile]
    v, f = _bridge(rings, True, closed_ring=closed)
    if not closed:
        n, k = len(path), len(profile)
        f.append(tuple(i * n for i in range(k)))
        f.append(tuple(i * n + n - 1 for i in reversed(range(k))))
    return weighted(from_pydata(ctx, name, v, f, slot, M))


def frame_profile(width, depth, y, style="ogee"):
    """額縁の断面。y は取り付け面、手前（-Y）へ depth だけ出る。"""
    w, d = width, depth
    if style == "bevel":
        pts = [(0, 0), (0, -d * .55), (w * .22, -d), (w * .78, -d), (w, -d * .55), (w, 0)]
    elif style == "double":
        pts = [(0, 0), (0, -d * .5), (w * .10, -d * .62), (w * .30, -d * .62), (w * .36, -d * .4), (w * .46, -d * .4),
               (w * .54, -d * .9), (w * .64, -d), (w * .86, -d), (w * .96, -d * .88), (w, -d * .6), (w, 0)]
    else:
        pts = [(0, 0), (0, -d * .35), (w * .08, -d * .45), (w * .2, -d * .5), (w * .34, -d * .62), (w * .44, -d * .84),
               (w * .54, -d * .97), (w * .68, -d), (w * .82, -d * .94), (w * .92, -d * .78), (w * .94, -d * .5), (w, -d * .4), (w, 0)]
    return [(n, y + yy) for n, yy in pts]


def dome(ctx, name, r, h, slot, seg=10, rings=3, M=None):
    prof = [(r, 0)] + [(r * cos(pi / 2 * i / rings), h * sin(pi / 2 * i / rings)) for i in range(1, rings)] + [(0, h)]
    return lathe(ctx, name, prof, slot, seg, M)


def studs(ctx, name, places, slot, r=0.008, h=0.006, seg=8, kind="dome"):
    """places は (位置, 法線)。頭だけの鋲・六角ボルトを 1 つのメッシュにまとめる。"""
    verts, faces = [], []
    for p, n in places:
        q = Vector(n).to_track_quat("Z", "Y").to_matrix().to_4x4()
        m = Matrix.Translation(p) @ q
        if kind == "hex":
            layers = [(r, -h * .2), (r, h * .75), (r * .86, h), (r * .45, h), (r * .38, h * .62)]
            count = 6
        else:
            layers = [(r, -h * .2), (r * .92, h * .45), (r * .55, h * .88)]
            count = seg
        base = len(verts)
        for rr, zz in layers:
            verts += [m @ Vector((rr * cos(2 * pi * i / count), rr * sin(2 * pi * i / count), zz)) for i in range(count)]
        for k in range(len(layers) - 1):
            for i in range(count):
                j = (i + 1) % count
                faces.append((base + k * count + i, base + k * count + j, base + (k + 1) * count + j, base + (k + 1) * count + i))
        if kind == "hex":
            top = base + (len(layers) - 1) * count
            faces.append(tuple(top + i for i in range(count)))
        else:
            verts.append(m @ Vector((0, 0, h)))
            top = base + (len(layers) - 1) * count
            faces += [(top + i, top + (i + 1) % count, len(verts) - 1) for i in range(count)]
    # 底は埋まって見えないので作らない。法線は自前の向きを保つ
    return from_pydata(ctx, name, verts, faces, slot, recalc=False)


def rivet_line(ctx, name, path, spacing, normal, slot, r=0.008, h=0.006, closed=False, kind="dome"):
    pts = P.resample([tuple(p) for p in path], spacing / max(ctx.density, .25), closed)
    return studs(ctx, name, [(p, normal) for p in pts], slot, r, h, kind=kind)


def crystal(ctx, name, r, h_top, h_bottom, slot, sides=6, M=None, waist=0.0, jitter=0.0):
    """尖った結晶。waist は胴の長さ。"""
    rng = ctx.rng
    k = [1 + rng.uniform(-jitter, jitter) for _ in range(sides)]
    ring = lambda z, s: [(r * s * k[i] * cos(2 * pi * i / sides), r * s * k[i] * sin(2 * pi * i / sides), z) for i in range(sides)]
    rings = [ring(-waist / 2 - h_bottom, .04), ring(-waist / 2, 1), ring(waist / 2, .94), ring(waist / 2 + h_top * .55, .55),
             ring(waist / 2 + h_top, .04)]
    v, f = _bridge(rings, False)
    ob = from_pydata(ctx, name, v, f, slot, M)
    ob.data.set_sharp_from_angle(angle=radians(8))
    return bevel(ob, r * .035, 1, 8)


def brilliant(ctx, name, r, depth, slot, sides=8, M=None):
    """正面（-Y）を向く、台座留めの宝石。"""
    def ring(rr, y, rot):
        return [(rr * cos(2 * pi * (i + rot) / sides), y, rr * sin(2 * pi * (i + rot) / sides)) for i in range(sides)]
    a, b, c = ring(r, 0, 0), ring(r * .82, -depth * .62, .5), ring(r * .5, -depth, 0)
    v = a + b + c
    f = []
    for i in range(sides):
        j = (i + 1) % sides
        f += [(i, j, sides + i), (sides + i, j, sides + j), (sides + i, sides + j, 2 * sides + j), (2 * sides + i, sides + i, 2 * sides + j)]
    f += [tuple(range(2 * sides, 3 * sides)), tuple(reversed(range(sides)))]
    ob = from_pydata(ctx, name, v, f, slot, M)
    ob.data.set_sharp_from_angle(angle=radians(5))
    return ob


def rivet_group():
    """Geometry Nodes「AF Rivet Path」：辺でつながった線の上に、等間隔で鋲を並べる。"""
    ng = bpy.data.node_groups.get("AF Rivet Path")
    if ng:
        return ng
    ng = bpy.data.node_groups.new("AF Rivet Path", "GeometryNodeTree")
    ng.is_modifier = True
    itf = ng.interface
    itf.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    for label, val in (("Spacing", .05), ("Radius", .008), ("Height", .6)):
        itf.new_socket(label, in_out="INPUT", socket_type="NodeSocketFloat").default_value = val
    itf.new_socket("Normal", in_out="INPUT", socket_type="NodeSocketVector").default_value = (0, -1, 0)
    itf.new_socket("Material", in_out="INPUT", socket_type="NodeSocketMaterial")
    itf.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    N, L = ng.nodes, ng.links
    gi, go = N.new("NodeGroupInput"), N.new("NodeGroupOutput")
    curve, res = N.new("GeometryNodeMeshToCurve"), N.new("GeometryNodeResampleCurve")
    inst, real = N.new("GeometryNodeInstanceOnPoints"), N.new("GeometryNodeRealizeInstances")
    ball, align, mat = N.new("GeometryNodeMeshUVSphere"), N.new("FunctionNodeAlignRotationToVector"), N.new("GeometryNodeSetMaterial")
    comb, smooth = N.new("ShaderNodeCombineXYZ"), N.new("GeometryNodeSetShadeSmooth")
    if "Mode" in res.inputs:
        res.inputs["Mode"].default_value = "Length"
    else:
        res.mode = "LENGTH"
    ball.inputs["Segments"].default_value, ball.inputs["Rings"].default_value = 8, 5
    ball.inputs["Radius"].default_value = 1.0
    align.axis = "Z"
    L.new(gi.outputs["Geometry"], curve.inputs[0])
    L.new(curve.outputs[0], res.inputs["Curve"])
    L.new(gi.outputs["Spacing"], res.inputs["Length"])
    L.new(res.outputs[0], inst.inputs["Points"])
    L.new(ball.outputs["Mesh"], inst.inputs["Instance"])
    L.new(gi.outputs["Normal"], align.inputs["Vector"])
    L.new(align.outputs[0], inst.inputs["Rotation"])
    mul = N.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    L.new(gi.outputs["Radius"], mul.inputs[0])
    L.new(gi.outputs["Height"], mul.inputs[1])
    L.new(gi.outputs["Radius"], comb.inputs[0])
    L.new(gi.outputs["Radius"], comb.inputs[1])
    L.new(mul.outputs[0], comb.inputs[2])
    L.new(comb.outputs[0], inst.inputs["Scale"])
    L.new(inst.outputs[0], real.inputs[0])
    L.new(real.outputs[0], smooth.inputs[0])
    L.new(smooth.outputs[0], mat.inputs["Geometry"])
    L.new(gi.outputs["Material"], mat.inputs["Material"])
    L.new(mat.outputs[0], go.inputs[0])
    return ng


def gn_rivets(ctx, name, path, slot, spacing=0.05, r=0.008, normal=(0, -1, 0), closed=False, height=.6):
    """Geometry Nodes 版の鋲。.blend を開いて間隔・大きさを後から変えられる。"""
    pts = [tuple(p) for p in path]
    me = bpy.data.meshes.new(name)
    edges = [(i, i + 1) for i in range(len(pts) - 1)] + ([(len(pts) - 1, 0)] if closed else [])
    me.from_pydata(pts, edges, [])
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ng = rivet_group()
    m = ob.modifiers.new("AF Rivet Path", "NODES")
    m.node_group = ng
    values = {"Spacing": spacing / max(ctx.density, .25), "Radius": r, "Height": height, "Normal": normal}
    for item in ng.interface.items_tree:
        if item.item_type == "SOCKET" and item.in_out == "INPUT" and item.name in values:
            m[item.identifier] = values[item.name]
    ob["af_gn_material"] = True
    return ctx.add(ob, slot)
