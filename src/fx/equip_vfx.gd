class_name EquipVfx
extends Node3D
## 装備の強化・覚醒・系統の発光を筐体へ掛ける係（見た目だけ。結果には関与しない）。
## 部品ごとの material_overlay に加算の膜を重ねるので、元のマテリアルは触らない。
## リールの帯には掛けない（目押し中の視認性を落とさないため）。粒も筐体の外側だけに出す。
## 装備のロジックは未実装なので、いまはデバッグキーと確認シーンから呼ぶ。

const SHADER := preload("res://shaders/equip_aura.gdshader")
const CONFIG: EquipVfxConfig = preload("res://data/equip_vfx.tres")
enum Awaken { NONE, ENCHANT, TRUE }

var level: int = 0
var awaken: Awaken = Awaken.NONE
var element: StringName = &"none"

var _cabinet: Cabinet3D
var _mat: ShaderMaterial
var _targets: Array[MeshInstance3D] = []
var _motes: GPUParticles3D
var _mote_mat: StandardMaterial3D
var _light: OmniLight3D
var _boost := 0.0
var _extra_pass: Material
var _boost_color := Color(1.0, 0.82, 0.35)


func setup(cabinet: Cabinet3D) -> void:
	_cabinet = cabinet
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	cabinet.model_changed.connect(_refresh_targets)
	_light = OmniLight3D.new()
	_light.position = Vector3(0.0, 1.2, 1.2)
	_light.omni_range = 4.0
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	cabinet.add_child(_light)
	_build_motes(cabinet)
	_refresh_targets()


func _refresh_targets() -> void:
	_targets.clear()
	for key: String in _cabinet.parts:
		var mi: MeshInstance3D = _cabinet.parts[key]
		# ボタンの水晶とレバーの玉は自前で光るので除く
		if key.begins_with("Button_Cap") or key == "Core_Crystal":
			continue
		_targets.append(mi)
	apply()


func set_level(p_level: int) -> void:
	level = clampi(p_level, 0, CONFIG.levels.size() - 1)
	apply()


func set_awaken(p_awaken: Awaken) -> void:
	awaken = p_awaken
	apply()


func set_element(p_element: StringName) -> void:
	element = p_element if CONFIG.elements.has(p_element) else &"none"
	apply()


## いまの系統の色。
func tint() -> Color:
	return CONFIG.elements[element].tint


func element_ids() -> Array:
	return CONFIG.elements.keys()


## いまの状態を短い文で（デバッグ表示用）。
func describe() -> String:
	var a: String = ["", "　エンチャント覚醒", "　真覚醒"][awaken]
	return "強化 +%d%s　系統 %s" % [level, a, CONFIG.elements[element].name]


## 一時的に筐体の魔力回路を光らせる（予告・運命干渉用）。amount 0 で元へ戻る。装備の状態は変えない。
func set_boost(amount: float, color: Color = Color(1.0, 0.82, 0.35)) -> void:
	_boost = maxf(amount, 0.0)
	_boost_color = color
	apply()


## 装備の光の上にもう 1 枚重ねる膜（RUSH の覚醒など）。null で外す。装備の光とは別に描かれるので共存する。
func set_extra_pass(mat: Material) -> void:
	_extra_pass = mat
	apply()


## 演出用の時間の倍率（粒の速さ）。
func set_time_scale(scale: float) -> void:
	if _motes:
		_motes.speed_scale = scale


func apply() -> void:
	if _mat == null:
		return
	var p: Dictionary = CONFIG.levels[level]
	if awaken == Awaken.ENCHANT:
		p = CONFIG.enchant
	elif awaken == Awaken.TRUE:
		p = CONFIG.true_awaken
	var e: Dictionary = CONFIG.elements[element]
	if _boost > 0.0:
		# 予告・運命干渉の間は、装備の光より強い回路の光で上書きする
		p = p.duplicate()
		p.intensity = maxf(p.intensity, 0.9 * _boost)
		p.band = maxf(p.band, 0.8 * _boost)
		p.face = maxf(p.face, 0.05 * _boost)
		p.light = maxf(p.light, 1.2 * _boost)
		p.particles = maxi(p.particles, int(40 * _boost))
		e = e.duplicate()
		e.tint = (e.tint as Color).lerp(_boost_color, clampf(_boost, 0.0, 1.0))
		e.tint2 = Color(1.0, 0.97, 0.80)
	var on: bool = p.intensity > 0.0 or _extra_pass != null
	_mat.next_pass = _extra_pass
	for mi in _targets:
		mi.material_overlay = _mat if on else null
	var tint: Color = e.tint
	var tint2: Color = e.tint2
	_mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_mat.set_shader_parameter("tint2", Vector3(tint2.r, tint2.g, tint2.b))
	_mat.set_shader_parameter("intensity", p.intensity)
	_mat.set_shader_parameter("face_glow", p.face)
	_mat.set_shader_parameter("band", p.band)
	_mat.set_shader_parameter("pulse", p.pulse)
	_mat.set_shader_parameter("noise_amount", e.noise)
	_mat.set_shader_parameter("scroll_speed", e.scroll)
	_mat.set_shader_parameter("shell", p.get("shell", 0.0))
	_mat.set_shader_parameter("iridescence", p.get("iridescence", 0.0))
	_light.light_color = tint
	_light.light_energy = p.light * 0.5
	var count: int = p.particles
	_motes.emitting = count > 0
	_motes.amount_ratio = clampf(count / 90.0, 0.0, 1.0)
	_mote_mat.albedo_color = tint.lerp(tint2, 0.4)


## 筐体の左右と上を立ちのぼる光の粒。リール窓の前には出さない（左右の柱の外側と屋根の上だけ）。
func _build_motes(cabinet: Node3D) -> void:
	_motes = GPUParticles3D.new()
	_motes.amount = 90
	_motes.lifetime = 2.4
	_motes.emitting = false
	_motes.position = Vector3(0.0, 0.3, 0.2)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 1.35
	pm.emission_ring_inner_radius = 1.15
	pm.emission_ring_height = 0.2
	pm.direction = Vector3.UP
	pm.spread = 8.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.1
	pm.gravity = Vector3(0.0, 0.25, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.0))
	curve.add_point(Vector2(0.2, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	_motes.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	_mote_mat = StandardMaterial3D.new()
	_mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mote_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mote_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mote_mat.billboard_keep_scale = true
	# 丸くにじむ光にする（板のままだと、近くの粒が白い四角に見える）
	var soft := Gradient.new()
	soft.set_color(0, Color.WHITE)
	soft.set_color(1, Color(1, 1, 1, 0))
	var dot := GradientTexture2D.new()
	dot.gradient = soft
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	_mote_mat.albedo_texture = dot
	_mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = _mote_mat
	_motes.draw_pass_1 = quad
	cabinet.add_child(_motes)
