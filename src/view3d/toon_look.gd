class_name ToonLook
extends RefCounted
## アニメ調の質感。主人公・敵・武器の標準の材質を、2 階調の陰と輪郭線の材質へ置き換える。見た目だけ。
## 背景・小物・床は、それぞれのシェーダーがグローバル変数 toon_scene（0〜1）を見て切り替わる。

const BODY := preload("res://shaders/character_toon.gdshader")
const LINE := preload("res://shaders/character_outline.gdshader")

## 使うか。モデルを作る前に決める。
static var enabled := true


## 画面全体の輪郭線。3D の世界ごとに 1 つ置く（その世界を映すカメラすべてに掛かる）。
static func add_ink(parent: Node) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/toon_ink.gdshader")
	m.render_priority = Material.RENDER_PRIORITY_MIN
	var mi := MeshInstance3D.new()
	mi.name = "ToonInk"
	mi.mesh = quad
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	mi.ignore_occlusion_culling = true
	mi.visible = enabled
	parent.add_child(mi)


## 全体を切り替える（作る前に呼ぶ）。
static func use(on: bool) -> void:
	enabled = on
	RenderingServer.global_shader_parameter_set(&"toon_scene", 1.0 if on else 0.0)


## 標準の材質から作る。使わないときは写しをそのまま返す。
## params は character_toon.gdshader の値、line は輪郭線の太さ（1080p での画素。0 で無し）。
static func make(src: BaseMaterial3D, params: Dictionary = {}, line: float = 2.6, line_max: float = 0.009) -> Material:
	if not enabled:
		return src.duplicate()
	var m := ShaderMaterial.new()
	m.shader = BODY
	var base := src.albedo_color.srgb_to_linear()
	var tint := Vector4(base.r, base.g, base.b, 1.0)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tex", src.albedo_texture)
	m.set_shader_parameter("vertex_paint", 1.0 if src.vertex_color_use_as_albedo else 0.0)
	if src.normal_enabled:
		m.set_shader_parameter("normal_tex", src.normal_texture)
	if src.metallic_texture == null:
		m.set_shader_parameter("metal_flat", src.metallic)
	else:
		m.set_shader_parameter("orm_tex", src.metallic_texture)
		m.set_shader_parameter("metal_scale", src.metallic)
	if src.emission_enabled:
		if src.emission_texture != null:
			m.set_shader_parameter("glow_tex", src.emission_texture)
		else:
			var g := src.emission.srgb_to_linear()
			m.set_shader_parameter("glow_color", Vector3(g.r, g.g, g.b))
		m.set_shader_parameter("glow", src.emission_energy_multiplier)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	if line > 0.0:
		var o := ShaderMaterial.new()
		o.shader = LINE
		o.set_shader_parameter("tex", src.albedo_texture)
		o.set_shader_parameter("tint", tint)
		o.set_shader_parameter("width", line)
		o.set_shader_parameter("max_width", line_max)
		m.next_pass = o
	return m


## node の下のメッシュをまとめて置き換える（武器など）。
static func dress(node: Node, params: Dictionary = {}, line: float = 2.6, line_max: float = 0.009) -> void:
	if not enabled:
		return
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as BaseMaterial3D
			if src != null and src.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				mi.set_surface_override_material(i, make(src, params, line, line_max))


## 発光の強さ（標準の材質でも、アニメ調の材質でも）。
static func set_glow(mat: Material, energy: float) -> void:
	if mat is ShaderMaterial:
		mat.set_shader_parameter("glow", energy)
	else:
		(mat as BaseMaterial3D).emission_energy_multiplier = energy


static func glow_of(mat: Material) -> float:
	if mat is ShaderMaterial:
		return mat.get_shader_parameter("glow")
	return (mat as BaseMaterial3D).emission_energy_multiplier
