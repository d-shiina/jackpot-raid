class_name FigureLook
extends RefCounted
## 主人公と敵の質感（figure.gdshader）。GLB の標準の材質を、やわらかい陰と控えめなつやの材質へ置き換える。見た目だけ。
## モデルのファイルは変えないので、モデルを作り直してもそのまま使える。

const SHADER := preload("res://shaders/figure.gdshader")
## 主人公の顔（目・まゆを描いた面）。
const FACE := preload("res://shaders/figure_face.gdshader")
## 敵の手塗り。はっきりした段の陰で、主人公（hero_*.gdshader）と灯りをそろえてある。
const PAINT := preload("res://shaders/af_figure.gdshader")

## 使うか（確認の画面で、元の材質と比べるため）。モデルを作る前に決める。
static var enabled := true


## 標準の材質から作る。params は figure.gdshader の値。
static func make(src: BaseMaterial3D, params: Dictionary = {}) -> Material:
	if not enabled:
		return src.duplicate()
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.resource_name = src.resource_name
	var c := src.albedo_color.srgb_to_linear()
	m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("tex", src.albedo_texture)
	if src.normal_enabled:
		m.set_shader_parameter("normal_tex", src.normal_texture)
	if src.metallic_texture != null:
		m.set_shader_parameter("orm_tex", src.metallic_texture)
		m.set_shader_parameter("metal", src.metallic)
	if src.emission_enabled:
		m.set_shader_parameter("glow_tex", src.emission_texture)
		m.set_shader_parameter("glow", src.emission_energy_multiplier)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


## 塗り直した敵の材質。色の絵と発光の絵だけを使う。params は af_figure.gdshader の値。
static func make_paint(src: BaseMaterial3D, params: Dictionary = {}) -> Material:
	if not enabled:
		return src.duplicate()
	var m := ShaderMaterial.new()
	m.shader = PAINT
	m.resource_name = src.resource_name
	var c := src.albedo_color.srgb_to_linear()
	m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("paint", src.albedo_texture)
	m.set_shader_parameter("glow", 0.0)
	if src.emission_enabled:
		m.set_shader_parameter("glow_tex", src.emission_texture)
		m.set_shader_parameter("glow", src.emission_energy_multiplier)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


## 発光の強さ（標準の材質でも、この材質でも）。
static func set_glow(mat: Material, energy: float) -> void:
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("glow", energy)
	else:
		(mat as BaseMaterial3D).emission_energy_multiplier = energy


static func glow_of(mat: Material) -> float:
	if mat is ShaderMaterial:
		return float((mat as ShaderMaterial).get_shader_parameter("glow"))
	return (mat as BaseMaterial3D).emission_energy_multiplier


## 撮影用の灯りの明るさ（1 がふだん）。
static func set_studio(level: float) -> void:
	RenderingServer.global_shader_parameter_set(&"figure_studio", level)
