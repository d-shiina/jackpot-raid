class_name Backdrop3D
extends Node3D
## 筐体のまわりの舞台。雲海に浮かぶ遺跡の屋外。
## 遠景・中景・ディーラーは受け取った絵（assets/art/）を板に貼り、足元の石畳と草だけ 3D で作る。
## 絵が無い場合はその層を出さない（空の色だけになる）。

const TOON := preload("res://shaders/toon.gdshader")
const FAR_TEX := "res://assets/art/backgrounds/ruins_hall_far.png"
const MID_TEX := "res://assets/art/backgrounds/ruins_hall_mid.png"
const DEALER_TEX := "res://assets/art/dealers/dealer_yoi_no_bannin.png"
const CIRCLE_TEX := "res://assets/art/textures/magic_circle.png"
const LEAF_TEX := "res://assets/art/relics/relic_ginkgo.png"
const STONE_TEX := "res://assets/art/textures/stone_mossy.png"

## 日差し（SlotStage3D が渡す）。消灯演出で弱める。
var sun: DirectionalLight3D
var sun_energy := 1.0
## 空間に舞う葉。
var motes: GPUParticles3D
## ディーラーの絵（2D の板。後で 3D モデルに差し替えられるよう独立したノード）。
var dealer: MeshInstance3D

## 構図の調整値（見た目だけ）。カメラを変えたらここも合わせる。
var dealer_size := 5.6
var dealer_position := Vector3(0.0, 2.75, -1.6)
var mid_size := Vector2(15.6, 8.8)
var mid_position := Vector3(0.0, 2.1, -6.5)

## 真なら背景の絵と床を作らない（背景に 3D の戦場の映像を広げる筐体の画面）。灯りの強さ・色・魔法陣・舞う葉だけを受け持つ。
var screen_only := false
## 真なら遺跡の屋内（アーチの壁と灯火）。偽なら以前の屋外の中景の絵。
var indoor := true

var _time := 0.0
## 演出用の時間の倍率（VISUAL_SLOW）。舞う葉と背景の動きに掛かる。
var time_scale: float = 1.0:
	set(v):
		time_scale = v
		if motes:
			motes.speed_scale = v
## 背景の絵に掛ける色（時間干渉で色を沈める）。白で通常。
var tint := Color.WHITE
## 絵そのものの明るさと色調（薄暗い遺跡）。tint とは別に、いつも掛かる。
var base_tint := Color.WHITE
var _light_level := 1.0
var _circle_energy := 0.0
var _far_mat: StandardMaterial3D
var _mid_mat: StandardMaterial3D
var _dealer_mat: StandardMaterial3D
var _circle_mat: StandardMaterial3D
var _dealer_base_y := 0.0


func _ready() -> void:
	if screen_only:
		_build_circle()
		_build_motes()
		return
	# 遠景（雲海と遺跡）
	_far_mat = _picture(FAR_TEX, Vector2(96.0, 54.0), Vector3(0.0, 9.0, -44.0), false)
	if _far_mat:
		# カメラを横や上へ振る構図でも空が途切れないよう、鏡写しの板を左右と上に足す（継ぎ目が目立たない）
		_far_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var far := get_child(get_child_count() - 1) as MeshInstance3D
		for ix in [-1, 0, 1]:
			for iy in [-1, 0, 1]:
				if ix == 0 and iy == 0:
					continue
				var copy := far.duplicate() as MeshInstance3D
				copy.position = far.position + Vector3(96.0 * ix, 54.0 * iy, 0.0)
				copy.scale = Vector3(-1.0 if ix != 0 else 1.0, -1.0 if iy != 0 else 1.0, 1.0)
				add_child(copy)
	# 中景（手前の柱と蔦の額縁）
	# 画面の左右の端に柱と蔦が来る大きさにする（カメラの画角に合わせた値）
	if not indoor:
		_mid_mat = _picture(MID_TEX, mid_size, mid_position, true)
	else:
		_build_hall()
	# ディーラー（ボス）。筐体の向こうで両腕を広げ、顔・肩・両腕が筐体の上に見える大きさと高さ
	_dealer_mat = _picture(DEALER_TEX, Vector2(dealer_size, dealer_size), dealer_position, true)
	if _dealer_mat:
		dealer = get_child(get_child_count() - 1)
		_dealer_base_y = dealer.position.y
	_build_circle()
	_build_ground()
	_build_motes()


## 魔法陣（ふだんは見えない。演出で空に浮かび上がる）。
func _build_circle() -> void:
	_circle_mat = _picture(CIRCLE_TEX, Vector2(7.0, 7.0), Vector3(0.0, 4.0, -2.4), true)
	if _circle_mat:
		_circle_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_circle_mat.albedo_color = Color(0, 0, 0, 1)


## 灯りの強さから決まる、背景の明るさ。
func shade_level() -> float:
	return clampf(0.12 + 0.88 * clampf(_light_level, 0.0, 2.5), 0.0, 1.25)


## 場の明るさ（0 で暗転）。フリーズ演出などで使う。
func set_lanterns(level: float) -> void:
	_light_level = level


## 魔法陣の明るさ（0 で見えない）。
func set_circle_energy(energy: float) -> void:
	_circle_energy = energy


func _process(delta: float) -> void:
	_time += delta * time_scale
	var lv := clampf(_light_level, 0.0, 2.5)
	if sun:
		sun.light_energy = sun_energy * lv
	var shade := shade_level()
	if _far_mat:
		_far_mat.albedo_color = Color(shade * tint.r, shade * tint.g, shade * tint.b) * base_tint
	if _mid_mat:
		_mid_mat.albedo_color = Color(shade * tint.r, shade * tint.g, shade * tint.b) * base_tint
	if _dealer_mat:
		_dealer_mat.albedo_color = Color(shade, shade, shade)
		# ゆっくりした呼吸のような上下
		dealer.position.y = _dealer_base_y + 0.012 * sin(_time * 1.1)
	if _circle_mat:
		var e := _circle_energy
		_circle_mat.albedo_color = Color(0.35 * e, 1.0 * e, 0.85 * e, 1.0)
		(get_node("Pic_magic_circle") as Node3D).rotation.z = _time * 0.05


## 絵を貼った板を置く。絵が無ければ何もしない。
func _picture(path: String, size: Vector2, at: Vector3, transparent: bool) -> StandardMaterial3D:
	if not ResourceLoader.exists(path):
		return null
	var mi := MeshInstance3D.new()
	mi.name = "Pic_" + path.get_file().get_basename()
	var quad := QuadMesh.new()
	quad.size = size
	mi.mesh = quad
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = load(path)
	m.disable_fog = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	add_child(mi)
	return m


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


## 遺跡の広間の奥の壁。アーチの向こうに外（far の絵、RUSH の空）が暗く見える。
func _build_hall() -> void:
	RuinHall.arcade(self, Vector3(0, 0.1, 3.0), 14.5, -170.0, -10.0, 10, 2, false)
	for s: float in [-1.0, 1.0]:
		var stand := PropLib.place(self, &"brazier", Vector3(5.0 * s, 0.1, -5.6), 0.0, 1.2)
		PropLib.flame(stand, Vector3(0, 1.22, 0), 0.9)
		PropLib.omni(self, PropLib.WARM, 1.1, Vector3(5.0 * s, 2.6, -5.4), 7.0)
		PropLib.place(self, &"crystal_teal", Vector3(6.6 * s, 0.1, -7.4), 60.0 * s, 1.5)
		PropLib.place(self, &"rubble_a", Vector3(5.8 * s, 0.1, -4.2), 80.0 * s, 0.9)
		PropLib.omni(self, PropLib.TEAL, 0.9, Vector3(6.2 * s, 2.4, -7.0), 6.5)


func _build_ground() -> void:
	var params := {"shade_strength": 0.38, "light_rim": 0.0}
	if ResourceLoader.exists(STONE_TEX):
		params["tex"] = load(STONE_TEX)
		params["tex_mix"] = 1.0
		params["tex_scale"] = 0.38
	var stone := _toon(Color(0.80, 0.75, 0.62), params)
	stone.set_shader_parameter("smooth_falloff", 1.0)
	stone.set_shader_parameter("tex_tint", Color(0.78, 0.80, 0.82))
	# 石畳の台地
	_box(Vector3(26.0, 0.5, 18.0) if indoor else Vector3(11.0, 0.5, 8.0), Vector3(0.0, -0.15, -3.0 if indoor else 0.2), stone)
	# 単純な石のブロック（崩れた低い壁）は人間の指示で撤去（2026-12-21）。左右は中景の柱と蔦で締める。


func _build_motes() -> void:
	motes = GPUParticles3D.new()
	motes.amount = 12
	motes.lifetime = 11.0
	motes.preprocess = 11.0
	motes.position = Vector3(-1.0, 3.6, -2.6)   # リールの前を横切らないよう、祭壇より奥だけに舞わせる
	motes.visibility_aabb = AABB(Vector3(-8, -5, -6), Vector3(16, 9, 12))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(5.5, 0.8, 1.0)
	pm.direction = Vector3(1.0, -0.6, 0.0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.55
	pm.gravity = Vector3(0.05, -0.10, 0.0)
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	pm.angular_velocity_min = -90.0
	pm.angular_velocity_max = 90.0
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 1))
	fade.add_point(0.85, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	motes.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	if ResourceLoader.exists(LEAF_TEX):
		m.albedo_texture = load(LEAF_TEX)
	else:
		m.albedo_color = Color(0.97, 0.80, 0.25)
	m.disable_fog = true
	quad.material = m
	motes.draw_pass_1 = quad
	add_child(motes)
