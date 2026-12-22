@tool
class_name SigilGear
extends MeshInstance3D
## 魔法陣を回す精密な歯車（立体のメッシュをここで組み立てる）。面は XY、厚みは Z。

@export_range(6, 64) var teeth: int = 16:
	set(v):
		teeth = v
		_rebuild()
@export var radius: float = 0.3:
	set(v):
		radius = v
		_rebuild()
@export var tooth: float = 0.05
@export var thickness: float = 0.07
@export var spokes: int = 5
## 回る速さ（ラジアン/秒）。隣の歯車とは逆向きにする。
@export var spin_speed: float = 0.8
## 出具合（0〜1。AnimationPlayer が動かす）。
@export_range(0.0, 1.2) var grow: float = 1.0

var _mat: ShaderMaterial
var _angle := 0.0


func _ready() -> void:
	_mat = (material_override as ShaderMaterial).duplicate()
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rebuild()


func tick(delta: float, boost: float, clock: float) -> void:
	_angle = wrapf(_angle - spin_speed * boost * delta, -PI, PI)
	rotation.z = _angle
	_mat.set_shader_parameter("clock", clock)


func push(gain: float, crack: float) -> void:
	visible = grow > 0.01 and gain > 0.02 and crack < 0.9
	scale = Vector3.ONE * maxf(grow * (1.0 - 0.5 * crack), 0.001)
	_mat.set_shader_parameter("energy", gain)
	_mat.set_shader_parameter("crack", crack)
	_mat.set_shader_parameter("groove", radius * 0.70)


func _rebuild() -> void:
	if not is_inside_tree():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hz := thickness * 0.5
	# 外周（歯）と、リムの内側
	var outer := PackedVector2Array()
	for i in teeth:
		for k: Array in [[-0.30, 0.0], [-0.17, 1.0], [0.17, 1.0], [0.30, 0.0]]:
			var a: float = (i + k[0]) / teeth * TAU
			outer.append(Vector2(sin(a), cos(a)) * (radius + tooth * float(k[1])))
	_ring(st, outer, radius * 0.78, hz)
	# 軸のまわり
	var hub := PackedVector2Array()
	for i in 24:
		var a := i / 24.0 * TAU
		hub.append(Vector2(sin(a), cos(a)) * radius * 0.32)
	_ring(st, hub, radius * 0.14, hz * 1.5)
	# 腕
	for i in spokes:
		var a := i / float(spokes) * TAU
		var d := Vector2(sin(a), cos(a))
		var n := Vector2(d.y, -d.x)
		var w0 := radius * 0.09
		var w1 := radius * 0.055
		_prism(st, PackedVector2Array([d * radius * 0.28 - n * w0, d * radius * 0.80 - n * w1, d * radius * 0.80 + n * w1, d * radius * 0.28 + n * w0]), hz * 0.7)
	st.generate_normals()
	mesh = st.commit()


## 外周 pts と、半径 inner の穴を持つ板。
func _ring(st: SurfaceTool, pts: PackedVector2Array, inner: float, hz: float) -> void:
	st.set_smooth_group(-1)
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var ia := a.normalized() * inner
		var ib := b.normalized() * inner
		for s: float in [1.0, -1.0]:
			_quad(st, Vector3(ia.x, ia.y, hz * s), Vector3(a.x, a.y, hz * s), Vector3(b.x, b.y, hz * s), Vector3(ib.x, ib.y, hz * s), s < 0.0)
		_quad(st, Vector3(a.x, a.y, hz), Vector3(a.x, a.y, -hz), Vector3(b.x, b.y, -hz), Vector3(b.x, b.y, hz), false)
		_quad(st, Vector3(ia.x, ia.y, hz), Vector3(ia.x, ia.y, -hz), Vector3(ib.x, ib.y, -hz), Vector3(ib.x, ib.y, hz), true)


func _prism(st: SurfaceTool, q: PackedVector2Array, hz: float) -> void:
	st.set_smooth_group(-1)
	for s: float in [1.0, -1.0]:
		_quad(st, Vector3(q[0].x, q[0].y, hz * s), Vector3(q[1].x, q[1].y, hz * s), Vector3(q[2].x, q[2].y, hz * s), Vector3(q[3].x, q[3].y, hz * s), s < 0.0)
	for i in 4:
		var a := q[i]
		var b := q[(i + 1) % 4]
		_quad(st, Vector3(a.x, a.y, hz), Vector3(a.x, a.y, -hz), Vector3(b.x, b.y, -hz), Vector3(b.x, b.y, hz), false)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, flip: bool) -> void:
	for v: Vector3 in ([a, c, b, a, d, c] if flip else [a, b, c, a, c, d]):
		st.add_vertex(v)
