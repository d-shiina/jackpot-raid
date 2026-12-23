class_name RainbowSevenFx
extends Node
## 虹 7 が止まったときの光の粒と、テンパイ中の画面の縁の虹（data/rainbow_seven.tres）。見せ方だけで、結果には関与しない。
## 止まった盤面を読むだけで、内部の成立は見ない。まだ回っているリールの上には何も出さない。

const CONFIG := preload("res://data/rainbow_seven.tres")
const EDGE_SHADER := preload("res://shaders/rainbow_edge.gdshader")

## 粒の材質は残しておく（はじめて出す瞬間に、目押しの最中の画面が引っかからないように）。
static var _grain: ParticleProcessMaterial
static var _quad: QuadMesh

var stage: SlotStage3D
var _edge: ColorRect
var _edge_mat: ShaderMaterial
var _grains: Node3D                     # 粒の置き場。粒がある間だけ見える（液晶の中に映る）
var _on := false
var _level := 0.0
var _time := 0.0
var _seen := 0                          # この回転で止まった虹 7 の数（音の高さを 1 つずつ上げる）


func setup(p_stage: SlotStage3D) -> void:
	stage = p_stage
	_edge_mat = ShaderMaterial.new()
	_edge_mat.shader = EDGE_SHADER
	_edge = ColorRect.new()
	_edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.material = _edge_mat
	_edge.visible = false
	stage.lcd.add_overlay(_edge)
	_grains = Node3D.new()
	_grains.visible = false
	add_child(_grains)
	stage.lcd.show_inside(_grains)
	stage.cabinet.machine.reel_stopped.connect(_on_reel_stopped)
	stage.cabinet.machine.lever_pulled.connect(func(_t: int, _lock: int) -> void: _seen = 0)
	for id: StringName in [&"rainbow_stop", &"rainbow_reach", &"rainbow_reach_loop"]:
		AudioManager.get_stream(id)


## テンパイの縁の光。
func set_reach(on: bool) -> void:
	_on = on
	_time = 0.0 if on else _time


func _process(delta: float) -> void:
	_grains.visible = _grains.get_child_count() > 0
	var goal := 1.0 if _on else 0.0
	if _level == 0.0 and not _on:
		return
	_level = move_toward(_level, goal, delta * (4.0 if _on else 8.0))
	_edge.visible = _level > 0.0
	_time += delta
	var beat := exp(-fmod(_time, CONFIG.reach_beat) * 4.0)
	var view := stage.lcd.overlay_size()
	_edge_mat.set_shader_parameter("aspect", view.x / maxf(view.y, 1.0))
	_edge_mat.set_shader_parameter("time", _time)
	_edge_mat.set_shader_parameter("linear_canvas", false)
	_edge_mat.set_shader_parameter("amount", _level * CONFIG.reach_edge * (0.70 + FxSettings.flash_amount(0.30) * beat))


## 止まったリールの 3 段に虹 7 があれば、その場所から粒を舞わせる。
func _on_reel_stopped(reel: int, _index: int) -> void:
	var cab := stage.cabinet
	for row: int in [-1, 0, 1]:
		if cab.reel_views[reel].strip.symbols[cab.strip_index_at(reel, row)] == CONFIG.symbol:
			# リールの後ろの上の縁から湧いて、液晶の中を舞い上がる。絵柄にも、まだ回っているリールにも重ならない
			spawn(_grains, cab.window_top(reel), BattleLcd3D.INSIDE_LAYER)
			_grains.visible = true
			AudioManager.play(&"rainbow_stop", CONFIG.stop_volume_db + 2.0 * _seen, pow(2.0, [0, 4, 7][mini(_seen, 2)] / 12.0))
			_seen += 1


## 虹色の光の粒が、ふわりと広がって舞い上がる。
static func spawn(parent: Node, at: Vector3, layers: int = 1) -> void:
	_prepare()
	var fx := GPUParticles3D.new()
	fx.amount = maxi(int(CONFIG.stop_grains * [0.4, 0.7, 1.0][clampi(FxSettings.vfx_quality, 0, 2)]), 8)
	fx.lifetime = CONFIG.stop_time
	fx.one_shot = true
	fx.explosiveness = 0.75
	fx.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	fx.process_material = _grain
	fx.draw_pass_1 = _quad
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.layers = layers
	parent.add_child(fx)
	fx.global_position = at
	fx.emitting = true
	fx.finished.connect(fx.queue_free)


static func _prepare() -> void:
	if _grain != null:
		return
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.19, 0.03, 0.01)
	pm.direction = Vector3(0, 1, 0.1)
	pm.spread = 40.0     # 上へ舞わせ、まだ回っている隣のリールへ流さない
	pm.initial_velocity_min = 0.18
	pm.initial_velocity_max = 0.50
	pm.gravity = Vector3(0, 0.10, 0)
	pm.damping_min = 0.25
	pm.damping_max = 0.60
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.25
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	var size := Curve.new()
	size.add_point(Vector2(0.0, 0.2))
	size.add_point(Vector2(0.15, 1.0))
	size.add_point(Vector2(1.0, 0.0))
	var size_tex := CurveTexture.new()
	size_tex.curve = size
	pm.scale_curve = size_tex
	var hues := Gradient.new()
	hues.offsets = PackedFloat32Array([0.0, 0.17, 0.33, 0.5, 0.67, 0.83, 1.0])
	var colors := PackedColorArray()
	for i in 7:
		colors.append(Color.from_hsv(i / 7.0, 0.80, 1.0))
	hues.colors = colors
	var hue_tex := GradientTexture1D.new()
	hue_tex.gradient = hues
	pm.color_initial_ramp = hue_tex
	_grain = pm
	var dot := GradientTexture2D.new()
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.gradient = Gradient.new()
	dot.gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	dot.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.25, 1.25, 1.25)
	m.albedo_texture = dot
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE * 0.046
	_quad.material = m
