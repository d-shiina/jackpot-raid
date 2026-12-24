class_name BossRegalia3D
extends Node3D
## 幕の主が身につける飾り（D-097）。ほかの敵のモデルを借りている主を、ひと目で見分けられるようにする。
## 金庫番の巨像: 三つの錠と扉の輪 / 天秤の審問官: 傾く大天秤 / 蛾の仮面の主: 仮面の色に染まる翅。
## 大きさは Boss3D と同じで、高さ 1 を基準に作り、Boss3D が掛ける。状態は敵の memo を写すだけ。

const GOLD := Color(0.90, 0.70, 0.34)
const TEAL := Color(0.30, 0.89, 0.81)
## 役 → 翅の色（蛾の仮面の主がかぶっている仮面）。
const MASK := {&"sword": Color(0.95, 0.38, 0.30), &"shield": Color(0.36, 0.62, 1.0), &"heart": Color(1.0, 0.48, 0.66), &"bolt": Color(1.0, 0.83, 0.30),
	&"gem": Color(0.35, 0.95, 0.85), &"skull": Color(0.72, 0.50, 0.95), &"bar": Color(0.80, 0.82, 0.90), &"seven": Color(1.0, 0.35, 0.25)}
const BARE := Color(0.70, 0.62, 0.95)

var id: StringName

var _time := 0.0
var _state := {}
# 錠
var _locks: Array[Node3D] = []
var _lock_glow: Array[StandardMaterial3D] = []
var _door: Node3D
var _open := 0.0
# 天秤
var _beam: Node3D
var _pans: Array[Node3D] = []
var _tilt := 0.0
var _scale_glow: StandardMaterial3D
# 翅
var _wings: Array[Node3D] = []
var _wing_mat: ShaderMaterial
var _wing_color := BARE


static func exists(enemy_id: StringName) -> bool:
	return enemy_id in [&"vault_colossus", &"scale_inquisitor", &"moth_masked_lord"]


static func create(enemy_id: StringName) -> BossRegalia3D:
	var r := BossRegalia3D.new()
	r.id = enemy_id
	match enemy_id:
		&"vault_colossus": r._build_locks()
		&"scale_inquisitor": r._build_scales()
		&"moth_masked_lord": r._build_wings()
	return r


## { open: 金庫が開いているか, keys: 開いた錠, tilt: 傾き, level: 釣り合ったか, mask: 役 }
func set_state(s: Dictionary) -> void:
	_state = s


func _process(delta: float) -> void:
	_time += delta
	var soft := 1.0 - exp(-delta * 5.0)
	match id:
		&"vault_colossus":
			_open = lerpf(_open, 1.0 if _state.get("open", false) else 0.0, soft)
			_door.rotation.z += delta * (0.15 + 2.2 * _open)
			for i in _locks.size():
				var lit: bool = _state.get("open", false) or i < int(_state.get("keys", 0))
				var out := 0.10 * _open
				var a := (i - 1) * 0.62
				_locks[i].position = Vector3(sin(a) * (0.52 + out), 0.62 + cos(a) * (0.40 + out) + 0.012 * sin(_time * 1.6 + i), 0.22)
				_locks[i].rotation.z = lerp_angle(_locks[i].rotation.z, PI * 0.5 if lit else 0.0, soft)
				_lock_glow[i].emission = _lock_glow[i].emission.lerp(TEAL if lit else Color(0.75, 0.20, 0.10), soft)
		&"scale_inquisitor":
			_tilt = lerpf(_tilt, float(_state.get("tilt", 0)) * 0.10, soft)
			_beam.rotation.z = -_tilt + 0.012 * sin(_time * 1.3)
			for i in 2:
				_pans[i].rotation.z = -_beam.rotation.z   # 皿はいつも真下へ垂れる
			var glow := 2.4 + sin(_time * 5.0) if _state.get("level", false) else 0.5
			_scale_glow.emission_energy_multiplier = lerpf(_scale_glow.emission_energy_multiplier, glow, soft)
		&"moth_masked_lord":
			for i in _wings.size():
				var side := 1.0 if i % 2 == 0 else -1.0
				var low := 0.55 if i >= 2 else 0.0
				_wings[i].rotation.y = side * (0.22 + 0.20 * sin(_time * 1.7 - low))
			_wing_color = _wing_color.lerp(MASK.get(StringName(str(_state.get("mask", ""))), BARE), soft)
			_wing_mat.set_shader_parameter("eye", Vector3(_wing_color.r, _wing_color.g, _wing_color.b))
			_wing_mat.set_shader_parameter("masked", 1.0 if str(_state.get("mask", "")) != "" else 0.35)


# ---------------------------------------------------------------- 部品

static func _metal(color: Color, rough: float = 0.42) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.55
	m.roughness = rough
	m.rim_enabled = true
	m.rim = 0.5
	return m


static func _light(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.5)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _put(parent: Node3D, mesh: PrimitiveMesh, mat: Material, at: Vector3, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = turn
	parent.add_child(mi)
	return mi


static func _ring(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 40
	t.ring_segments = 10
	return t


static func _disc(radius: float, thick: float, sides: int = 32) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = thick
	c.radial_segments = sides
	return c


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _build_locks() -> void:
	var gold := _metal(GOLD)
	var dark := _metal(Color(0.24, 0.20, 0.17), 0.6)
	_door = Node3D.new()   # 背中の金庫の扉
	_door.position = Vector3(0, 0.62, -0.30)
	add_child(_door)
	_put(_door, _ring(0.44, 0.50), gold, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	_put(_door, _ring(0.27, 0.30), gold, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	for i in 8:
		var a := TAU * i / 8.0
		_put(_door, _box(0.045, 0.20, 0.04), dark, Vector3(sin(a), cos(a), 0) * 0.37, Vector3(0, 0, -a))
		_put(_door, _disc(0.035, 0.07, 12), gold, Vector3(sin(a), cos(a), 0) * 0.50, Vector3(PI / 2, 0, 0))
	for i in 3:
		var lock := Node3D.new()
		add_child(lock)
		_locks.append(lock)
		_put(lock, _disc(0.085, 0.045, 6), dark, Vector3.ZERO, Vector3(PI / 2, 0, 0))
		_put(lock, _ring(0.078, 0.102), gold, Vector3.ZERO, Vector3(PI / 2, 0, 0))
		var glow := _light(Color(0.75, 0.20, 0.10), 2.2)
		_lock_glow.append(glow)
		_put(lock, _disc(0.026, 0.06, 16), glow, Vector3(0, 0.014, 0), Vector3(PI / 2, 0, 0))
		_put(lock, _box(0.020, 0.052, 0.06), glow, Vector3(0, -0.022, 0))


func _build_scales() -> void:
	var gold := _metal(GOLD)
	_scale_glow = _light(Color(1.0, 0.86, 0.45), 0.5)
	_put(self, _disc(0.016, 0.62, 12), gold, Vector3(0, 0.86, -0.26))
	_put(self, _ring(0.10, 0.125), gold, Vector3(0, 1.22, -0.26), Vector3(PI / 2, 0, 0))
	_put(self, _disc(0.055, 0.03, 24), _scale_glow, Vector3(0, 1.22, -0.26), Vector3(PI / 2, 0, 0))
	_beam = Node3D.new()
	_beam.position = Vector3(0, 1.13, -0.24)
	add_child(_beam)
	_put(_beam, _box(0.98, 0.030, 0.035), gold, Vector3.ZERO)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var pan := Node3D.new()
		pan.position = Vector3(side * 0.48, 0, 0)
		_beam.add_child(pan)
		_pans.append(pan)
		_put(pan, _disc(0.022, 0.05, 12), gold, Vector3.ZERO, Vector3(PI / 2, 0, 0))
		for k in 3:
			var a := TAU * k / 3.0 + 0.5
			var foot := Vector3(sin(a) * 0.13, -0.36, cos(a) * 0.13)
			var rope := _put(pan, _disc(0.005, foot.length(), 6), gold, foot * 0.5)
			rope.quaternion = Quaternion(Vector3.UP, -foot.normalized())
		_put(pan, _disc(0.155, 0.018), gold, Vector3(0, -0.365, 0))
		_put(pan, _ring(0.145, 0.170), gold, Vector3(0, -0.355, 0))
		var orb := SphereMesh.new()
		orb.radius = 0.065
		orb.height = 0.13
		var ink := _light(Color(1.0, 0.42, 0.30) if i == 1 else Color(0.40, 0.70, 1.0), 1.3)   # 右が攻め、左が守り
		_put(pan, orb, ink, Vector3(0, -0.295, 0))


func _build_wings() -> void:
	_wing_mat = ShaderMaterial.new()
	_wing_mat.shader = load("res://shaders/battle/moth_wing.gdshader")
	for i in 4:
		var low := i >= 2
		var side := 1.0 if i % 2 == 0 else -1.0
		var root := Node3D.new()
		root.position = Vector3(side * 0.05, 0.62 if not low else 0.55, -0.16)
		add_child(root)
		_wings.append(root)
		var mi := MeshInstance3D.new()
		mi.mesh = _wing_mesh(low)
		mi.material_override = _wing_mat
		mi.scale = Vector3(side, 1.0, 1.0) * 0.86
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


## 翅 1 枚。根元が原点で +x へ広がる。UV は根元からの向きと距離ではなく、板の上の位置（模様はシェーダーが描く）。
static func _wing_mesh(low: bool) -> ArrayMesh:
	var edge: Array[Vector2] = []
	if low:
		edge.assign([Vector2(0.0, 0.05), Vector2(0.24, 0.05), Vector2(0.46, -0.05), Vector2(0.56, -0.20), Vector2(0.50, -0.34), Vector2(0.40, -0.40), Vector2(0.34, -0.56), Vector2(0.25, -0.44), Vector2(0.12, -0.30), Vector2(0.0, -0.08)])
	else:
		edge.assign([Vector2(0.0, 0.08), Vector2(0.18, 0.30), Vector2(0.42, 0.50), Vector2(0.68, 0.58), Vector2(0.82, 0.54), Vector2(0.80, 0.40), Vector2(0.72, 0.26), Vector2(0.70, 0.12), Vector2(0.56, 0.02), Vector2(0.30, -0.04), Vector2(0.0, -0.06)])
	var curve := Curve2D.new()   # 角をなめらかに
	for i in edge.size():
		var t := (edge[mini(i + 1, edge.size() - 1)] - edge[maxi(i - 1, 0)]) * 0.17
		curve.add_point(edge[i], -t, t)
	var rim := curve.tessellate_even_length(5, 0.02)
	var hub := Vector2(0.28, -0.14) if low else Vector2(0.40, 0.24)
	var eye := Vector2(0.36, -0.20) if low else Vector2(0.56, 0.34)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		for p: Array in [[hub, 0.0], [a, 1.0], [b, 1.0]]:
			var v: Vector2 = p[0]
			st.set_uv(v)
			st.set_uv2(eye)
			st.set_color(Color(p[1], 0, 0))   # 赤 = 縁への近さ
			st.set_normal(Vector3(0, 0, 1))
			st.add_vertex(Vector3(v.x, v.y, -0.10 * v.x * v.x))
	return st.commit()
