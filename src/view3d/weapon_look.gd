class_name WeaponLook
extends RefCounted
## 手に持つ武器のモデルと材質。材質は名前（paint / glow / crystal）で見分け、ほかの名前はモデルのまま使う。見た目だけ。

const PATH := "res://assets/models/weapons/%s.glb"
const PAINT := preload("res://shaders/weapon.gdshader")
const PLAIN := {"glow": preload("res://shaders/af_glow.gdshader"), "crystal": preload("res://shaders/af_crystal.gdshader")}

## 刃先（杖の頭）までの長さ。振った跡の帯の幅になる。
const REACH := {"wind_sword": 0.76, "astral_staff": 0.74}

## 銃: 銃口の位置と、左手を添える所（握りから見た位置）。ここにある武器は GunRig3D が両手で構えさせる。
const GUNS := {"m4a1": {"muzzle": Vector3(0.0, 0.338, -0.0647), "fore": Vector3(0.0, 0.142, -0.036)}}

## 体をよけるときの武器の形: 線分の両端（+Y が刃先、+Z が刃の向き、原点が握り）と太さの半分。
const CORE := {
	"wind_sword": [[Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.74, 0.0), 0.040], [Vector3(0.0, 0.07, -0.10), Vector3(0.0, 0.07, 0.10), 0.018], [Vector3(0.0, -0.10, 0.0), Vector3(0.0, 0.05, 0.0), 0.022]],
	"astral_staff": [[Vector3(0.0, -0.40, 0.0), Vector3(0.0, 0.46, 0.0), 0.018], [Vector3(0.0, 0.62, -0.10), Vector3(0.0, 0.62, 0.10), 0.060]],
	"skull_hammer": [[Vector3(0.0, -0.17, 0.0), Vector3(0.0, 0.36, 0.0), 0.022], [Vector3(0.0, 0.48, -0.10), Vector3(0.0, 0.48, 0.10), 0.115]],
}

## 読んだモデルと作った材質を残す（持ち替えるたびに読み直すと、攻撃の途中で引っかかる）。
static var _scenes: Dictionary[String, PackedScene] = {}
static var _materials: Dictionary[String, Material] = {}


static func spawn(name: String) -> Node3D:
	if not _scenes.has(name):
		_scenes[name] = load(PATH % name)
	var w: Node3D = _scenes[name].instantiate()
	w.set_meta(&"reach", REACH.get(name, 0.64))
	w.set_meta(&"core", CORE.get(name, []))
	w.set_meta(&"tip", GUNS[name].muzzle if GUNS.has(name) else Vector3(0.0, 0.6, 0.0))
	if GUNS.has(name):
		w.set_meta(&"gun", GUNS[name])
	for mi: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := _material(name, mi.mesh.surface_get_material(i) as BaseMaterial3D)
			if m != null:
				mi.set_surface_override_material(i, m)
	return w


static func _material(name: String, src: BaseMaterial3D) -> Material:
	if src == null or (src.resource_name != "paint" and not PLAIN.has(src.resource_name)):
		return null
	var key := name + "/" + src.resource_name
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		if src.resource_name == "paint":
			m.shader = PAINT
			m.set_shader_parameter("paint", src.albedo_texture)
		else:
			m.shader = PLAIN[src.resource_name]
		_materials[key] = m
	return _materials[key]
