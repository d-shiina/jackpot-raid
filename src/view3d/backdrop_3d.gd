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

var _time := 0.0
var _light_level := 1.0
var _circle_energy := 0.0
var _far_mat: StandardMaterial3D
var _mid_mat: StandardMaterial3D
var _dealer_mat: StandardMaterial3D
var _circle_mat: StandardMaterial3D
var _dealer_base_y := 0.0


func _ready() -> void:
	# 遠景（雲海と遺跡）
	_far_mat = _picture(FAR_TEX, Vector2(96.0, 54.0), Vector3(0.0, 9.0, -44.0), false)
	# 中景（手前の柱と蔦の額縁）
	_mid_mat = _picture(MID_TEX, Vector2(21.3, 12.0), Vector3(0.0, 4.3, -6.5), true)
	# ディーラー
	_dealer_mat = _picture(DEALER_TEX, Vector2(4.4, 4.4), Vector3(0.0, 3.05, -1.9), true)
	if _dealer_mat:
		dealer = get_child(get_child_count() - 1)
		_dealer_base_y = dealer.position.y
	# 魔法陣（ふだんは見えない。演出で空に浮かび上がる）
	_circle_mat = _picture(CIRCLE_TEX, Vector2(7.0, 7.0), Vector3(0.0, 3.6, -2.4), true)
	if _circle_mat:
		_circle_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_circle_mat.albedo_color = Color(0, 0, 0, 1)
	_build_ground()
	_build_motes()


## 場の明るさ（0 で暗転）。フリーズ演出などで使う。
func set_lanterns(level: float) -> void:
	_light_level = level


## 魔法陣の明るさ（0 で見えない）。
func set_circle_energy(energy: float) -> void:
	_circle_energy = energy


func _process(delta: float) -> void:
	_time += delta
	var lv := clampf(_light_level, 0.0, 2.5)
	if sun:
		sun.light_energy = sun_energy * lv
	var shade := clampf(0.12 + 0.88 * lv, 0.0, 1.25)
	if _far_mat:
		_far_mat.albedo_color = Color(shade, shade, shade)
	if _mid_mat:
		_mid_mat.albedo_color = Color(shade, shade, shade)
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


func _build_ground() -> void:
	var params := {"shade_strength": 0.38, "light_rim": 0.0}
	if ResourceLoader.exists(STONE_TEX):
		params["tex"] = load(STONE_TEX)
		params["tex_mix"] = 1.0
		params["tex_scale"] = 0.38
	var stone := _toon(Color(0.80, 0.75, 0.62), params)
	stone.set_shader_parameter("tex_tint", Color(0.78, 0.80, 0.82))
	# 石畳の台地
	_box(Vector3(11.0, 0.5, 8.0), Vector3(0.0, -0.15, 0.2), stone)
	# 崩れた低い壁
	_box(Vector3(1.6, 0.55, 0.5), Vector3(-3.3, 0.36, -2.6), stone)
	_box(Vector3(0.9, 0.32, 0.5), Vector3(-2.0, 0.25, -2.9), stone)
	_box(Vector3(2.0, 0.42, 0.5), Vector3(3.2, 0.30, -2.7), stone)
	# 草むら（左右と奥）
	var grass := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var blade := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.022, 0, 0), Vector3(0.022, 0, 0), Vector3(0.006, 0.26, 0.04)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	blade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.vertex_color_use_as_albedo = true
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	blade.surface_set_material(0, gm)
	mm.mesh = blade
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261221   # 見た目だけの固定配置（ゲーム進行の乱数とは無関係）
	var count := 2600
	mm.instance_count = count
	for i in count:
		var x := rng.randf_range(-5.2, 5.2)
		var z := rng.randf_range(-3.4, 2.2)
		# 筐体の前と足元は石畳を見せる
		if absf(x) < 2.4 and z > -1.9:
			x = signf(x if x != 0.0 else 1.0) * rng.randf_range(2.4, 5.6)
		var t := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.6, 1.3)), Vector3(x, 0.10, z))
		mm.set_instance_transform(i, t)
		mm.set_instance_color(i, Color(0.86, 0.74, 0.30).lerp(Color(0.56, 0.66, 0.30), rng.randf()))
	grass.multimesh = mm
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)


func _build_motes() -> void:
	motes = GPUParticles3D.new()
	motes.amount = 26
	motes.lifetime = 11.0
	motes.preprocess = 11.0
	motes.position = Vector3(-1.0, 3.6, -0.6)
	motes.visibility_aabb = AABB(Vector3(-8, -5, -6), Vector3(16, 9, 12))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(4.5, 0.8, 2.6)
	pm.direction = Vector3(1.0, -0.6, 0.2)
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
