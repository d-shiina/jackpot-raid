class_name WeaponTrail3D
extends MeshInstance3D
## 振った武器の軌跡の帯。武器（根元 base と先 tip の点）を毎コマ追いかけ、間を曲線でつなぐ。

const SHADER := preload("res://shaders/battle/weapon_trail.gdshader")
const LIFE := 0.13
const SUB := 5

var base := 0.10
var tip := 0.64
var on := false
var color := Color(0.4, 1.0, 0.85):
	set(v):
		color = v
		_mat.set_shader_parameter("tint", Vector3(v.r, v.g, v.b))

var _weapon: Node3D
var _mat := ShaderMaterial.new()
var _im := ImmediateMesh.new()
var _pts: Array[Dictionary] = []


func _init() -> void:
	_mat.shader = SHADER
	mesh = _im
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 6.0
	top_level = true


func follow(weapon: Node3D) -> void:
	_weapon = weapon
	tip = weapon.get_meta(&"reach", 0.64) if weapon != null else 0.64
	_pts.clear()


func _process(delta: float) -> void:
	var dt := delta / maxf(Engine.time_scale, 0.01)
	for p in _pts:
		p.age += dt
	while not _pts.is_empty() and _pts[0].age > LIFE:
		_pts.pop_front()
	if on and is_instance_valid(_weapon) and _weapon.is_inside_tree():
		var xf := _weapon.global_transform
		_pts.append({"a": xf * Vector3(0, base, 0), "b": xf * Vector3(0, tip, 0), "age": 0.0})
	_im.clear_surfaces()
	if _pts.size() < 2:
		return
	global_transform = Transform3D.IDENTITY
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _pts.size() - 1:
		for k in SUB if i < _pts.size() - 2 else SUB + 1:
			var w := float(k) / SUB
			var p0 := _pts[maxi(i - 1, 0)]
			var p3 := _pts[mini(i + 2, _pts.size() - 1)]
			var life := 1.0 - lerpf(_pts[i].age, _pts[i + 1].age, w) / LIFE
			for e: Array in [["a", 0.0], ["b", 1.0]]:
				_im.surface_set_color(Color(1, 1, 1, clampf(life, 0.0, 1.0)))
				_im.surface_set_uv(Vector2(w, e[1]))
				_im.surface_add_vertex((_pts[i][e[0]] as Vector3).cubic_interpolate(_pts[i + 1][e[0]], p0[e[0]], p3[e[0]], w))
	_im.surface_end()
