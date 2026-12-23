class_name HeroLook
extends RefCounted
## 部品に分かれた主人公（着せ替えできるモデル）の材質と、部品の出し入れ。見た目だけ。
## 材質は名前（cloth / skin / face / hair / inner）で見分ける。灯りは figure.gdshader と同じ（hero_light.gdshaderinc）。

const CLOTH := preload("res://shaders/hero_cloth.gdshader")
const SKIN := preload("res://shaders/hero_skin.gdshader")
const HAIR := preload("res://shaders/hero_hair.gdshader")
## 服の下に入る部品 → 上に着ている間は隠す部品（薄い服から肌が突き抜けないように）
const HIDDEN_BY := {&"body_torso": &"top", &"body_arms": &"top", &"legs_waist": &"top", &"body_legs": &"legs", &"body_feet": &"boots"}
## 外せる部品
const PARTS: Array[StringName] = [&"scarf", &"top", &"belt", &"arms", &"legs", &"boots", &"pack"]


## 部品に分かれたモデルか。
static func fits(skeleton: Skeleton3D) -> bool:
	return skeleton.find_bone("SkirtLeft") >= 0


static func make(src: BaseMaterial3D, tint: Color) -> Material:
	var m := ShaderMaterial.new()
	m.resource_name = src.resource_name
	match src.resource_name:
		"cloth":
			m.shader = CLOTH
			m.set_shader_parameter("paint", src.albedo_texture)
			m.set_shader_parameter("stuff", src.roughness_texture)
			m.set_shader_parameter("bumps", src.normal_texture)
		"hair":
			m.shader = HAIR
		"skin", "face":
			m.shader = SKIN
			if src.resource_name == "face":
				m.set_shader_parameter("is_face", true)
				m.set_shader_parameter("paint", src.albedo_texture)
		_:
			var plain := src.duplicate() as BaseMaterial3D
			plain.albedo_color *= tint
			return FigureLook.make(plain)
	m.set_shader_parameter("tint", tint)
	return m


## 着ている物を決める。off に入れた部品を外す。
static func wear(model: Node3D, off: Array[StringName] = []) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var part := StringName(mi.name)
		if PARTS.has(part):
			mi.visible = not off.has(part)
		elif part == &"legs_waist":
			mi.visible = off.has(&"top") and not off.has(&"legs")
		elif HIDDEN_BY.has(part):
			mi.visible = off.has(HIDDEN_BY[part])
