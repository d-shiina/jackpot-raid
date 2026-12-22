class_name RuinProps
extends RefCounted
## 戦場の遺跡の部品（柱・アーチ・歯車・結晶・木・岩・草）。形はコードで作った仮のもので、
## assets/models/props/ に同じ名前の GLB（column, column_broken, arch, gear, crystals, tree, rock, wall）があればそちらを使う。

const TOON := preload("res://shaders/toon.gdshader")
const LEAF := preload("res://shaders/battle_leaf.gdshader")
const GRASS := preload("res://shaders/battle_grass.gdshader")
const STONE_TEX := "res://assets/art/textures/stone_mossy.png"
const BRASS_TEX := "res://assets/art/textures/brass_engraved.png"
const PROP_DIR := "res://assets/models/props/"

static var _cache := {}


static func toon(albedo: Color, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("albedo", albedo)
	m.set_shader_parameter("smooth_falloff", 1.0)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


static func stone(tint: Color = Color(0.82, 0.84, 0.82), scale: float = 0.32, world: bool = true) -> ShaderMaterial:
	return toon(Color.WHITE, {"tex": load(STONE_TEX), "tex_mix": 1.0, "tex_scale": scale, "tex_tint": tint, "mottle": 0.55, "shade_strength": 0.42, "light_rim": 0.25, "use_world": 1.0 if world else 0.0})


static func brass(tint: Color = Color(0.80, 0.70, 0.50)) -> ShaderMaterial:
	return toon(Color.WHITE, {"tex": load(BRASS_TEX), "tex_mix": 1.0, "tex_scale": 0.5, "tex_tint": tint, "mottle": 0.35, "metal": 0.7, "shade_strength": 0.45})


static func glow(color: Color, energy: float) -> ShaderMaterial:
	return toon(color.darkened(0.35), {"emission": color, "emission_energy": energy, "shade_strength": 0.3})


## 名前の部品を作る。GLB があればそれ、無ければ仮の形。
static func make(kind: StringName, seed: int = 0) -> Node3D:
	var path := PROP_DIR + String(kind) + ".glb"
	if ResourceLoader.exists(path):
		return (load(path) as PackedScene).instantiate()
	var root := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7919 + kind.hash()
	match kind:
		&"column": _column(root, 5.2, false, rng)
		&"column_broken": _column(root, 1.6 + rng.randf() * 2.2, true, rng)
		&"arch": _arch(root, rng)
		&"gear": _gear_wheel(root)
		&"crystals": _crystals(root, rng)
		&"tree": _tree(root, rng)
		&"rock": _rock(root, rng)
		&"wall": _wall(root, rng)
		&"lamp": _lamp(root, seed)
	return root


static func add(root: Node3D, mesh: Mesh, mat: Material, at: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	return Prim3D.mesh(root, mesh, mat, at, rot_deg, scl)


# ---------------------------------------------------------------- 仮の形

static func _column(root: Node3D, height: float, broken: bool, rng: RandomNumberGenerator) -> void:
	var mat := stone()
	add(root, _box_mesh(Vector3(1.5, 0.35, 1.5)), mat, Vector3(0, 0.17, 0))
	add(root, _box_mesh(Vector3(1.25, 0.22, 1.25)), mat, Vector3(0, 0.45, 0), Vector3(0, 4, 0))
	add(root, _shaft(0.46, height, broken, rng.randi()), mat, Vector3(0, 0.55, 0))
	if broken:
		return
	var top := 0.55 + height
	add(root, _box_mesh(Vector3(1.15, 0.24, 1.15)), mat, Vector3(0, top + 0.10, 0))
	add(root, _box_mesh(Vector3(1.45, 0.32, 1.45)), mat, Vector3(0, top + 0.36, 0), Vector3(0, -3, 0))
	add(root, _box_mesh(Vector3(0.10, 1.6, 0.05)), glow(Color(0.30, 0.95, 0.85), 0.55), Vector3(0, 2.6, 0.45))


## 縦溝のある柱の胴。broken なら上端が斜めに欠ける。
static func _shaft(radius: float, height: float, broken: bool, seed: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 40
	var rows := 8
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 0.9
	var point := func(i: int, j: int) -> Vector3:
		var a := TAU * float(i % sides) / sides
		var v := float(j) / rows
		var flute := 0.035 * (1.0 if i % 4 < 2 else -1.0)
		var r := (radius + flute) * (1.0 - 0.14 * v * v)
		var y := height * v
		if broken and j == rows:
			y += 0.55 * noise.get_noise_2d(cos(a) * 1.4, sin(a) * 1.4) + 0.35 * cos(a + float(seed % 7))
			r *= 0.92
		return Vector3(cos(a) * r, y, sin(a) * r)
	for i in sides:
		for j in rows:
			_quad(st, point.call(i, j), point.call(i, j + 1), point.call(i + 1, j + 1), point.call(i + 1, j))
		_tri(st, point.call(i, rows), Vector3(0, height * (0.94 if broken else 1.0), 0), point.call(i + 1, rows))
	st.generate_normals()
	return st.commit()


static func _arch(root: Node3D, rng: RandomNumberGenerator) -> void:
	var mat := stone(Color(0.80, 0.82, 0.80), 0.28)
	for s: float in [-1.0, 1.0]:
		for i in 5:
			var w := 1.35 - 0.04 * i
			add(root, _box_mesh(Vector3(w, 0.92, 1.25)), mat, Vector3(2.35 * s + rng.randf_range(-0.05, 0.05), 0.46 + i * 0.90, 0), Vector3(0, rng.randf_range(-4, 4), 0))
	# 輪石。右側の途中で崩れている
	for i in 11:
		var a := PI * (float(i) + 0.5) / 11.0
		if i in [2, 3]:
			continue
		var at := Vector3(cos(a) * 2.35, 4.45 + sin(a) * 2.2, 0)
		add(root, _box_mesh(Vector3(1.15, 0.72, 1.15)), mat, at, Vector3(0, 0, rad_to_deg(a)))
	add(root, _box_mesh(Vector3(0.9, 1.15, 1.35)), brass(), Vector3(0, 6.75, 0))
	add(root, gear_mesh(0.40, 0.22, 10, 0.07, 0.16), brass(Color(0.95, 0.80, 0.52)), Vector3(0, 6.75, 0.70))
	Prim3D.ball(root, 0.20, glow(Color(0.35, 1.0, 0.85), 0.8), Vector3(0, 6.75, 0.62))
	for i in 3:
		add(root, _box_mesh(Vector3(1.0, 0.7, 0.9)), mat, Vector3(1.4 + i * 0.75, 0.3, 1.5 - i * 0.5), Vector3(rng.randf_range(-20, 20), rng.randf_range(0, 90), rng.randf_range(-20, 20)))


## 巨大な歯車（運命機関の残骸）。中心が原点、軸は Z。
## 灯火台: 石の柱に真鍮の皿、その上に揺れる炎（光源は戦場側で付ける）。
static func _lamp(root: Node3D, seed: int) -> void:
	var s := stone(Color(0.72, 0.76, 0.74), 0.5)
	add(root, bevel_box(Vector3(0.62, 0.26, 0.62), 0.05), s, Vector3(0, 0.13, 0))
	add(root, _shaft(0.17, 1.15, false, seed), s, Vector3(0, 0.26, 0))
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.40
	bowl.bottom_radius = 0.16
	bowl.height = 0.26
	bowl.radial_segments = 20
	add(root, bowl, brass(Color(0.70, 0.60, 0.42)), Vector3(0, 1.54, 0))
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.25)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/battle_flame.gdshader")
	m.set_shader_parameter("seed", float(seed))
	var f := add(root, quad, m, Vector3(0, 2.14, 0))
	f.name = "Flame"
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _gear_wheel(root: Node3D) -> void:
	var b := brass(Color(0.66, 0.66, 0.54))
	var s := stone(Color(0.62, 0.70, 0.68), 0.22, false)
	add(root, gear_mesh(6.2, 4.7, 26, 0.75, 1.3), b, Vector3.ZERO)
	add(root, gear_mesh(4.4, 3.9, 0, 0.0, 1.0), s, Vector3.ZERO)
	add(root, gear_mesh(1.7, 0.75, 12, 0.25, 1.7), b, Vector3.ZERO)
	for i in 6:
		var a := TAU * i / 6.0
		var spoke := add(root, _box_mesh(Vector3(2.7, 0.62, 0.7)), s, Vector3(cos(a), sin(a), 0) * 2.8)
		spoke.rotation.z = a
	add(root, gear_mesh(4.72, 4.58, 0, 0.0, 1.45), glow(Color(0.30, 0.95, 0.85), 0.5), Vector3.ZERO)
	Prim3D.ball(root, 0.72, glow(Color(0.45, 1.0, 0.90), 0.7), Vector3.ZERO)


## 歯車・輪の形。teeth 0 なら輪。
static func gear_mesh(outer: float, inner: float, teeth: int, tooth: float, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := teeth * 4 if teeth > 0 else 72
	var z := depth * 0.5
	for i in steps:
		var a0 := TAU * float(i) / steps
		var a1 := TAU * float(i + 1) / steps
		var r0 := outer + (tooth if teeth > 0 and i % 4 in [1, 2] else 0.0)
		var r1 := outer + (tooth if teeth > 0 and (i + 1) % 4 in [1, 2] else 0.0)
		var d0 := Vector3(cos(a0), sin(a0), 0)
		var d1 := Vector3(cos(a1), sin(a1), 0)
		var f := Vector3(0, 0, z)
		_quad(st, d0 * inner + f, d1 * inner + f, d1 * r1 + f, d0 * r0 + f)
		_quad(st, d0 * r0 - f, d1 * r1 - f, d1 * inner - f, d0 * inner - f)
		_quad(st, d0 * r0 + f, d1 * r1 + f, d1 * r1 - f, d0 * r0 - f)
		_quad(st, d0 * inner - f, d1 * inner - f, d1 * inner + f, d0 * inner + f)
	st.generate_normals()
	return st.commit()


static func _crystals(root: Node3D, rng: RandomNumberGenerator) -> void:
	var mats: Array[ShaderMaterial] = []
	for e: float in [0.16, 0.30]:
		mats.append(toon(Color(0.22, 0.66, 0.66), {"emission": Color(0.25, 0.95, 0.85), "emission_energy": e, "shade_strength": 0.35, "gloss": 0.5, "light_rim": 0.8, "rim": 0.25, "band_soft": 0.05}))
	for i in 6:
		var h := rng.randf_range(0.5, 1.7) * (1.25 if i == 0 else 0.8)
		var w := h * rng.randf_range(0.13, 0.19)
		var at := Vector3(rng.randf_range(-0.6, 0.6), -0.1, rng.randf_range(-0.5, 0.5)) * (0.0 if i == 0 else 1.0)
		add(root, _prism(w, h), mats[i % 2], at, Vector3(rng.randf_range(-24, 24), rng.randf_range(0, 90), rng.randf_range(-26, 26)))


## 先の尖った六角柱（面ごとに明るさが変わるよう、角を立てる）。
static func _prism(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var d0 := Vector3(cos(TAU * i / 6.0), 0, sin(TAU * i / 6.0))
		var d1 := Vector3(cos(TAU * (i + 1) / 6.0), 0, sin(TAU * (i + 1) / 6.0))
		var up := Vector3(0, h, 0)
		_quad(st, d0 * w * 0.75, d0 * w + up, d1 * w + up, d1 * w * 0.75)
		_tri(st, d0 * w + up, Vector3(0, h + w * (1.8 + 0.3 * (i % 2)), 0), d1 * w + up)
	st.generate_normals()
	return st.commit()


static func _tree(root: Node3D, rng: RandomNumberGenerator) -> void:
	var bark := toon(Color(0.36, 0.27, 0.19), {"grain": 0.9, "shade_strength": 0.45})
	var h := rng.randf_range(3.0, 4.2)
	Prim3D.cyl(root, 0.16, 0.34, h, bark, Vector3(0, h * 0.5, 0), 9, Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-5, 5)))
	# 銀杏の黄金色と若葉色の樹冠
	var gold := rng.randf() < 0.45
	var leaf := ShaderMaterial.new()
	leaf.shader = LEAF
	if gold:
		leaf.set_shader_parameter("light_col", Color(0.70, 0.50, 0.20))
		leaf.set_shader_parameter("dark_col", Color(0.32, 0.20, 0.11))
	for i in 9:
		var a := TAU * i / 8.0 + rng.randf() * 0.5
		var r := 0.0 if i == 8 else rng.randf_range(0.7, 1.25)
		var at := Vector3(cos(a) * r, h + rng.randf_range(-0.2, 0.7) + (0.9 if i == 8 else 0.0), sin(a) * r)
		add(root, _blob(rng.randi(), 0.28), leaf, at, Vector3(0, rng.randf() * 360.0, 0), Vector3.ONE * rng.randf_range(0.8, 1.15))


static func _rock(root: Node3D, rng: RandomNumberGenerator) -> void:
	var mat := stone(Color(0.66, 0.70, 0.70), 0.5)
	for i in 3:
		add(root, _blob(rng.randi(), 0.5), mat, Vector3(rng.randf_range(-0.8, 0.8), 0.1, rng.randf_range(-0.5, 0.5)) * float(i), Vector3(0, rng.randf() * 360.0, 0), Vector3(0.7, 0.5, 0.6) * rng.randf_range(0.5, 1.0) * (1.0 if i > 0 else 1.3))


static func _wall(root: Node3D, rng: RandomNumberGenerator) -> void:
	var mat := stone()
	for row in 3:
		for i in 5 - row:
			if row > 0 and rng.randf() < 0.25:
				continue
			add(root, _box_mesh(Vector3(1.12, 0.52, 0.8)), mat, Vector3(-2.4 + i * 1.16 + row * 0.5, 0.26 + row * 0.53, rng.randf_range(-0.06, 0.06)), Vector3(0, rng.randf_range(-3, 3), 0))


## でこぼこの玉（樹冠・岩）。
static func _blob(seed: int, rough: float) -> ArrayMesh:
	var key := "%d_%.2f" % [seed % 5, rough]
	if _cache.has(key):
		return _cache[key]
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 20
	s.rings = 10
	var arr := s.get_mesh_arrays()
	var noise := FastNoiseLite.new()
	noise.seed = seed % 5
	noise.frequency = 1.1
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		verts[i] *= 1.0 + rough * noise.get_noise_3dv(verts[i])
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TANGENT] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(m, 0)
	st.generate_normals()
	_cache[key] = st.commit()
	return _cache[key]


## 草むら。points に 1 株ずつ置く。
static func grass(points: PackedVector3Array, seed: int) -> MultiMeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in 9:
		var a := TAU * i / 9.0 + rng.randf()
		var base := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.02, 0.14)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.022
		var tip := base * 2.6 + Vector3(0, rng.randf_range(0.24, 0.46), 0)
		var mid := base * 1.5 + Vector3(0, tip.y * 0.55, 0)
		for t: Array in [[base - side, 0.0], [mid - side * 0.8, 0.55], [base + side, 0.0], [base + side, 0.0], [mid - side * 0.8, 0.55], [mid + side * 0.8, 0.55], [mid - side * 0.8, 0.55], [tip, 1.0], [mid + side * 0.8, 0.55]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.5, t[1]))
			st.add_vertex(t[0])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = points.size()
	for i in points.size():
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.5))
		mm.set_instance_transform(i, Transform3D(b, points[i]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = GRASS
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _box_mesh(size: Vector3) -> ArrayMesh:
	return bevel_box(size, minf(size.x, minf(size.y, size.z)) * 0.10)


## 角を落とした箱（まっすぐな箱より石らしく見える）。
static func bevel_box(size: Vector3, bevel: float) -> ArrayMesh:
	var key := "box_%s_%.3f" % [size, bevel]
	if _cache.has(key):
		return _cache[key]
	var h := size * 0.5
	var pts := PackedVector3Array()
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				pts.append(Vector3(sx * h.x, sy * (h.y - bevel), sz * (h.z - bevel)))
				pts.append(Vector3(sx * (h.x - bevel), sy * h.y, sz * (h.z - bevel)))
				pts.append(Vector3(sx * (h.x - bevel), sy * (h.y - bevel), sz * h.z))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := func(sx: int, sy: int, sz: int, axis: int) -> Vector3:
		return pts[(sx * 4 + sy * 2 + sz) * 3 + axis]
	for s in 2:
		_face(st, [p.call(s, 0, 0, 0), p.call(s, 0, 1, 0), p.call(s, 1, 1, 0), p.call(s, 1, 0, 0)])
		_face(st, [p.call(0, s, 0, 1), p.call(0, s, 1, 1), p.call(1, s, 1, 1), p.call(1, s, 0, 1)])
		_face(st, [p.call(0, 0, s, 2), p.call(1, 0, s, 2), p.call(1, 1, s, 2), p.call(0, 1, s, 2)])
	for a in 2:
		for b in 2:
			_face(st, [p.call(a, b, 0, 0), p.call(a, b, 1, 0), p.call(a, b, 1, 1), p.call(a, b, 0, 1)])
			_face(st, [p.call(a, 0, b, 0), p.call(a, 1, b, 0), p.call(a, 1, b, 2), p.call(a, 0, b, 2)])
			_face(st, [p.call(0, a, b, 1), p.call(1, a, b, 1), p.call(1, a, b, 2), p.call(0, a, b, 2)])
			for c in 2:
				_face(st, [p.call(a, b, c, 0), p.call(a, b, c, 1), p.call(a, b, c, 2)])
	_cache[key] = st.commit()
	return _cache[key]


## 凸な立体の 1 面。中心（原点）から外を向くように並べ替える。
static func _face(st: SurfaceTool, v: Array) -> void:
	var n: Vector3 = (v[1] - v[0]).cross(v[2] - v[0]).normalized()
	var mid := Vector3.ZERO
	for q: Vector3 in v:
		mid += q
	if n.dot(mid) < 0.0:
		n = -n
	else:
		v.reverse()
	for i in range(1, v.size() - 1):
		for q: Vector3 in [v[0], v[i], v[i + 1]]:
			st.set_normal(n)
			st.add_vertex(q)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(st, a, b, c)
	_tri(st, a, c, d)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_smooth_group(-1)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## 額縁。inner は内側の大きさ、profile は断面（x = 内側の縁から外への距離、y = 手前への高さ）を内から外の順に。
static func frame_mesh(inner: Vector2, profile: PackedVector2Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corner := func(k: int, p: Vector2) -> Vector3:
		var s: Vector2 = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)][k % 4]
		return Vector3(s.x * (inner.x * 0.5 + p.x), s.y * (inner.y * 0.5 + p.x), p.y)
	for k in 4:
		for i in profile.size() - 1:
			_quad(st, corner.call(k, profile[i]), corner.call(k + 1, profile[i]), corner.call(k + 1, profile[i + 1]), corner.call(k, profile[i + 1]))
	st.generate_normals()
	return st.commit()
