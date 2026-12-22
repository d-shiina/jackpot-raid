class_name SigilCrystals
extends Node3D
## 魔法陣のまわりを漂うクリスタル。輪の上をゆっくり巡り、上下に浮き沈みし、解放で外へ飛び散る。

@export var count: int = 10
@export var orbit: float = 2.36
@export var size: float = 0.17
## 巡る速さ（ラジアン/秒）。
@export var spin_speed: float = -0.10
@export_range(0.0, 1.2) var grow: float = 1.0
@export var material: ShaderMaterial

var _items: Array[MeshInstance3D] = []
var _angle := 0.0
var _time := 0.0


func _ready() -> void:
	var mesh := _crystal()
	for i in count:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m: ShaderMaterial = material.duplicate()
		m.set_shader_parameter("seed", float(i) * 0.37)
		mi.material_override = m
		add_child(mi)
		_items.append(mi)


func tick(delta: float, boost: float) -> void:
	_angle += spin_speed * boost * delta
	_time += delta * (0.6 + 0.4 * boost)


## gain は光の強さ、apart は外へ飛び散った割合（0〜1）、pull は中央へ引き寄せる割合。
func push(gain: float, apart: float, pull: float = 0.0) -> void:
	visible = grow > 0.01 and gain > 0.02 and apart < 1.0
	if not visible:
		return
	for i in _items.size():
		var f := float(i) / _items.size()
		var a := f * TAU + _angle
		var r := orbit * (1.0 + 0.07 * sin(i * 2.4)) * (1.0 - 0.14 * pull) * (1.0 + 1.7 * apart)
		var it := _items[i]
		it.position = Vector3(sin(a) * r, cos(a) * r + 0.05 * sin(_time * 1.3 + i * 1.9), 0.22 * sin(i * 1.7) + 0.9 * apart)
		it.rotation = Vector3(0.35 * sin(_time * 0.7 + i) + 5.0 * apart * (0.5 + f), _time * 0.9 + i, -a + 4.0 * apart * sin(i * 3.1))
		it.scale = Vector3.ONE * maxf(size * (0.65 + 0.5 * absf(sin(i * 5.3))) * grow * (1.0 - apart * apart), 0.001)
		var m := it.material_override as ShaderMaterial
		m.set_shader_parameter("energy", gain)
		m.set_shader_parameter("clock", _time)


## 縦長の六角の水晶（面ごとに法線を分ける）。
func _crystal() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ring := func(y: float, r: float) -> PackedVector3Array:
		var out := PackedVector3Array()
		for i in 6:
			out.append(Vector3(sin(i / 6.0 * TAU) * r, y, cos(i / 6.0 * TAU) * r))
		return out
	var top := Vector3(0.0, 1.0, 0.0)
	var bottom := Vector3(0.0, -1.0, 0.0)
	var a: PackedVector3Array = ring.call(0.45, 0.34)
	var b: PackedVector3Array = ring.call(-0.35, 0.28)
	for i in 6:
		var j := (i + 1) % 6
		for v: Vector3 in [top, a[j], a[i], a[i], a[j], b[j], a[i], b[j], b[i], b[i], b[j], bottom]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()
