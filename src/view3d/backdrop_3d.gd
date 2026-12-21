class_name Backdrop3D
extends Node3D
## 筐体の雰囲気を確認するための簡易な背景（仮）。
## 石の卓、遺跡の柱とアーチ、奥の青緑の光、吊りランタン、漂う光の粒、壁の魔法陣。
## すべて Godot の基本形状で作っている。本番の背景イラスト（ASSET_SPEC B-2）が届いたら差し替える。

const TOON := preload("res://shaders/toon.gdshader")
const CIRCLE := preload("res://shaders/magic_circle.gdshader")

## 吊りランタンの灯り（フリーズ演出などで消灯できるように公開）。
var lantern_lights: Array[OmniLight3D] = []
var lantern_mats: Array[StandardMaterial3D] = []
## 空間に漂う光の粒。
var motes: GPUParticles3D
var circle_mat: ShaderMaterial

var _time := 0.0
var _lantern_level := 1.0
var _circle_energy := 0.22


func _ready() -> void:
	var stone := _toon(Color(0.27, 0.36, 0.34), {"mottle": 0.45})
	var stone_dark := _toon(Color(0.11, 0.19, 0.20), {"mottle": 0.4})
	var moss := _toon(Color(0.20, 0.38, 0.20), {"mottle": 0.6})
	var brass := _toon(Color(0.86, 0.60, 0.22), {"metal": 1.0})
	# 卓
	_box(Vector3(4.2, 0.20, 3.2), Vector3(0, 0.10, 0.1), stone)
	# 奥の壁と回廊
	_box(Vector3(16, 9, 0.5), Vector3(0, 3.5, -6.0), stone_dark)
	for i in 7:
		var x := (i - 3) * 2.1
		_cyl(0.28, 6.0, Vector3(x, 3.0, -4.6), stone)
		_box(Vector3(0.8, 0.22, 0.8), Vector3(x, 3.9, -4.6), stone)
		if i < 6:
			_box(Vector3(2.1, 0.5, 0.5), Vector3(x + 1.05, 4.3, -4.6), stone)
			# アーチの奥の青緑の光
			_glow_quad(Vector2(1.5, 3.4), Vector3(x + 1.05, 2.2, -5.6), Color(0.10, 0.75, 0.70), 0.9)
	# 手前の左右の柱
	for sx: float in [-1.0, 1.0]:
		_cyl(0.42, 7.0, Vector3(sx * 3.3, 3.5, -1.2), stone)
		_box(Vector3(1.1, 0.3, 1.1), Vector3(sx * 3.3, 0.35, -1.2), stone)
		_box(Vector3(0.9, 0.5, 0.2), Vector3(sx * 3.3, 2.6, -0.78), moss)
		_lantern(Vector3(sx * 2.15, 2.55, 0.15), brass)
	_lantern(Vector3(-2.9, 1.2, -2.6), brass)
	_lantern(Vector3(3.0, 3.1, -3.2), brass)
	# 滝（奥の右。縦に流れる光の帯）
	_glow_quad(Vector2(1.1, 5.0), Vector3(4.6, 2.6, -5.5), Color(0.35, 0.95, 1.0), 1.4)
	# 壁の魔法陣
	var circle := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(4.6, 4.6)
	circle.mesh = quad
	circle.position = Vector3(0, 3.0, -5.7)
	circle_mat = ShaderMaterial.new()
	circle_mat.shader = CIRCLE
	circle.material_override = circle_mat
	add_child(circle)
	_build_motes()


## ランタンの明るさ（0 で消灯）。
func set_lanterns(level: float) -> void:
	_lantern_level = level


## 魔法陣の明るさ。
func set_circle_energy(energy: float) -> void:
	_circle_energy = energy


func _process(delta: float) -> void:
	_time += delta
	for i in lantern_lights.size():
		var flicker := 0.92 + 0.08 * sin(_time * (5.0 + i) + i * 1.7)
		lantern_lights[i].light_energy = 1.5 * _lantern_level * flicker
		lantern_mats[i].emission_energy_multiplier = 2.6 * _lantern_level * flicker
	circle_mat.set_shader_parameter("energy", _circle_energy)
	circle_mat.set_shader_parameter("spin", _time * 0.05)


func _toon(albedo: Color, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("albedo", albedo)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


func _box(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = at
	mi.material_override = mat
	add_child(mi)
	return mi


func _cyl(radius: float, height: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 1.08
	mesh.height = height
	mesh.radial_segments = 14
	mi.mesh = mesh
	mi.position = at
	mi.material_override = mat
	add_child(mi)
	return mi


func _glow_quad(size: Vector2, at: Vector3, color: Color, energy: float) -> void:
	var mi := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = at
	var grad := Gradient.new()
	grad.set_color(0, Color(color.r, color.g, color.b, 1.0))
	grad.set_color(1, Color(color.r * 0.15, color.g * 0.2, color.b * 0.25, 1.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.5, 0.15)
	tex.fill_to = Vector2(0.5, 1.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.albedo_color = Color(energy, energy, energy)
	mi.material_override = m
	add_child(mi)


func _lantern(at: Vector3, brass: Material) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(1.0, 0.75, 0.35)
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.62, 0.22)
	glass.emission_energy_multiplier = 2.6
	_box(Vector3(0.22, 0.30, 0.22), at, glass)
	_box(Vector3(0.30, 0.05, 0.30), at + Vector3(0, 0.18, 0), brass)
	_box(Vector3(0.26, 0.04, 0.26), at + Vector3(0, -0.17, 0), brass)
	_cyl(0.012, 1.6, at + Vector3(0, 1.0, 0), brass)
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = Color(1.0, 0.68, 0.34)
	light.light_energy = 1.5
	light.omni_range = 4.5
	light.shadow_enabled = false
	add_child(light)
	lantern_lights.append(light)
	lantern_mats.append(glass)


func _build_motes() -> void:
	motes = GPUParticles3D.new()
	motes.amount = 90
	motes.lifetime = 9.0
	motes.preprocess = 9.0
	motes.position = Vector3(0, 2.0, -1.0)
	motes.visibility_aabb = AABB(Vector3(-6, -3, -6), Vector3(12, 7, 10))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(4.5, 2.0, 3.0)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 40.0
	pm.initial_velocity_min = 0.02
	pm.initial_velocity_max = 0.10
	pm.gravity = Vector3(0, 0.01, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	motes.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.035)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.5, 2.2, 1.9)
	var dot := GradientTexture2D.new()
	var dg := Gradient.new()
	dg.set_color(0, Color(1, 1, 1, 1))
	dg.set_color(1, Color(0, 0, 0, 1))
	dot.gradient = dg
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	m.albedo_texture = dot
	quad.material = m
	motes.draw_pass_1 = quad
	add_child(motes)
