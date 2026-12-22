class_name RuinProps
extends RefCounted
## 上部液晶の額縁・左右の石板・戦場の縁石など、寸法に合わせてコードで作る形と、その材質。
## 柱・木・歯車などの遺跡の小物は PropLib（assets/models/props/props.glb）を使う。

const TOON := preload("res://shaders/toon.gdshader")
const STONE_TEX := "res://assets/art/textures/stone_mossy.png"
const BRASS_TEX := "res://assets/art/textures/brass_engraved.png"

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
static func add(root: Node3D, mesh: Mesh, mat: Material, at: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	return Prim3D.mesh(root, mesh, mat, at, rot_deg, scl)


# ---------------------------------------------------------------- 形

## 縦溝のある柱の胴。broken なら上端が斜めに欠ける。
## 巨大な歯車（運命機関の残骸）。中心が原点、軸は Z。
## 灯火台: 石の柱に真鍮の皿、その上に揺れる炎（光源は戦場側で付ける）。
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


## 先の尖った六角柱（面ごとに明るさが変わるよう、角を立てる）。
## でこぼこの玉（樹冠・岩）。
static func blob(seed: int, rough: float) -> ArrayMesh:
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
