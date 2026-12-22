class_name EnemyAura3D
extends Node3D
## 変異した敵・レア敵の見た目（足元の印・立ちのぼる粒・変異ごとの飾り）。敵のモデルには手を入れないので、モデルが替わってもそのまま使える。
## 見せ方だけで、結果には関与しない。色は MutationData.aura。

const RING := preload("res://shaders/battle/aura_ring.gdshader")
const SHELL := preload("res://shaders/battle/aura_shell.gdshader")
## 変異 → 粒の動き: rise 昇る速さ、amount 数、spread 広がり（度）、size 粒の大きさ、spin 回り込み、gravity 上向きの力
const MOTION := {
	&"frenzy": {"rise": 2.6, "amount": 34, "spread": 10.0, "size": 0.16, "spin": 0.0, "gravity": 2.2},
	&"iron": {"rise": 0.4, "amount": 8, "spread": 40.0, "size": 0.08, "spin": 0.10, "gravity": 0.0},
	&"regen": {"rise": 1.0, "amount": 22, "spread": 14.0, "size": 0.13, "spin": 0.22, "gravity": 0.3},
	&"resonance": {"rise": 0.7, "amount": 14, "spread": 30.0, "size": 0.10, "spin": 0.35, "gravity": 0.0},
	&"golden": {"rise": 0.8, "amount": 30, "spread": 60.0, "size": 0.12, "spin": 0.12, "gravity": -0.2},
	&"rampage": {"rise": 3.2, "amount": 28, "spread": 40.0, "size": 0.11, "spin": -0.3, "gravity": 0.0},
	&"charged": {"rise": 1.6, "amount": 16, "spread": 60.0, "size": 0.08, "spin": 0.0, "gravity": 0.0},
	&"giant": {"rise": 0.5, "amount": 18, "spread": 70.0, "size": 0.20, "spin": 0.05, "gravity": 0.0},
}

var time_scale := 1.0
var _ids: Array[StringName] = []
var _colors: Array[Color] = []
var _rings: Array[ShaderMaterial] = []
var _motes: Array[GPUParticles3D] = []
var _shell: MeshInstance3D
var _shell_level := 0.0
var _clock := 0.0
var _next_arc := 0.6
var _height := 4.0


## data の変異に合わせて作り直す。height: 敵の全高（親の大きさを掛ける前）。
func setup(data: EnemyData, height: float) -> void:
	clear()
	_height = height
	for id in data.mutations:
		_ids.append(id)
		_colors.append(EnemyMutations.TABLE.get_entry(id).aura)
	if data.rare:   # レア敵は、変異が無くても金の印が付く
		_ids.append(&"golden")
		_colors.append(Color(1.0, 0.82, 0.25))
	for i in _ids.size():
		_add_ring(i)
		_add_motes(i)
	if _ids.has(&"iron"):
		_add_shell()
	set_process(not _ids.is_empty())


func clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_ids.clear()
	_colors.clear()
	_rings.clear()
	_motes.clear()
	_shell = null
	set_process(false)


## 倒れた・逃げた: 粒を止めて印を消す。
func fade() -> void:
	if _rings.is_empty():
		return
	for p in _motes:
		p.emitting = false
	_shell_level = 0.0
	var tw := create_tween().set_ignore_time_scale(true)
	for m in _rings:
		tw.parallel().tween_method(func(v: float) -> void: m.set_shader_parameter("power", v), 1.0, 0.0, 0.5)


## バリアの残り（0〜1）。0 で殻が消える。
func set_barrier(rate: float) -> void:
	_shell_level = clampf(rate, 0.0, 1.0)
	if _shell != null:
		_shell.visible = _shell_level > 0.0
		(_shell.material_override as ShaderMaterial).set_shader_parameter("level", _shell_level)


func shell_visible() -> bool:
	return _shell != null and _shell.visible


func _process(delta: float) -> void:
	_clock += delta * time_scale
	for p in _motes:
		p.speed_scale = time_scale
	if _ids.has(&"charged") and is_visible_in_tree():
		_next_arc -= delta * time_scale
		if _next_arc <= 0.0:
			_next_arc = FxSettings.rng.randf_range(0.5, 1.3)
			var c := _colors[_ids.find(&"charged")]
			BattleVfx.arcs(self, to_global(Vector3(0, _height * 0.5, 0)), _height * 0.34, 3, c, 0.3)


func _add_ring(i: int) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * _height * (0.95 + 0.26 * i)
	var mat := ShaderMaterial.new()
	mat.shader = RING
	var c := _colors[i]
	mat.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	mat.set_shader_parameter("kind", float(EnemyMutations.TABLE.entries.find(EnemyMutations.TABLE.get_entry(_ids[i]))))
	mat.set_shader_parameter("spin", 0.35 if i % 2 == 0 else -0.28)
	_rings.append(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = mat
	mi.position.y = 0.05 + 0.01 * i
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _add_motes(i: int) -> void:
	var k: Dictionary = MOTION[_ids[i]]
	var c := _colors[i]
	var p := GPUParticles3D.new()
	p.amount = k.amount
	p.lifetime = 1.7
	p.preprocess = 1.7
	p.randomness = 0.6
	p.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 10, 10))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = _height * 0.40
	pm.emission_ring_inner_radius = _height * 0.22
	pm.emission_ring_height = _height * (0.6 if _ids[i] in [&"golden", &"charged"] else 0.1)
	pm.direction = Vector3.UP
	pm.spread = k.spread
	pm.initial_velocity_min = float(k.rise) * 0.5
	pm.initial_velocity_max = float(k.rise) * 1.3
	pm.gravity = Vector3(0, k.gravity, 0)
	pm.orbit_velocity_min = 0.0
	pm.tangential_accel_min = float(k.spin) * 4.0
	pm.tangential_accel_max = float(k.spin) * 9.0
	pm.scale_min = 0.4
	pm.scale_max = 1.2
	pm.lifetime_randomness = 0.4
	pm.color_ramp = BattleVfx._ramp([Color(c, 0.0), Color(c, 1.0), Color(c, 0.0)], [0.0, 0.25, 1.0])
	p.process_material = pm
	p.draw_pass_1 = BattleVfx._dot_quad(float(k.size) * 1.9)
	add_child(p)
	_motes.append(p)


func _add_shell() -> void:
	var ball := SphereMesh.new()
	ball.radius = _height * 0.50
	ball.height = _height * 1.16
	ball.radial_segments = 32
	ball.rings = 16
	var mat := ShaderMaterial.new()
	mat.shader = SHELL
	var c := _colors[_ids.find(&"iron")]
	mat.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	_shell = MeshInstance3D.new()
	_shell.mesh = ball
	_shell.material_override = mat
	_shell.position.y = _height * 0.50
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shell)
	set_barrier(1.0)
