class_name PowerStream3D
extends MeshInstance3D
## 筐体の起動核から主人公へ流れる力の帯。何本もの光がねじれながら 1 つになる。両端は動いてよい（毎コマ聞き直す）。見た目だけ。
## 液晶の中の主人公へ伸ばすので、奥行きは見ずにいつも手前に描く。

const SHADER := preload("res://shaders/battle/power_stream.gdshader")
const SEGMENTS := 30
## 先頭と末尾がこの値を越えたら、流れ切っている。
const END := 1.25

## 両端の位置（ワールド座標）を返す関数。
var from: Callable
var to: Callable
var colors: Array[Color] = []
## 帯の太さと、ねじれの広がり（カメラからの距離に対する割合）。
var width := 0.020
var spread := 0.036
## 通り道のふくらみ。出るときと入るときの、画面の右・上へのずれ（距離に対する割合）。
var leave := Vector2.ZERO
var enter := Vector2.ZERO
var head := 0.0
var tail := 0.0

var _mat := ShaderMaterial.new()
var _im := ImmediateMesh.new()
var _time := 0.0


func _init() -> void:
	_mat.shader = SHADER
	mesh = _im
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))   # いつも描く
	top_level = true


func clear() -> void:
	head = 0.0
	tail = 0.0
	_im.clear_surfaces()


func step(delta: float) -> void:
	_time += delta
	_im.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if cam == null or head <= 0.0 or tail >= END or colors.is_empty():
		return
	global_transform = Transform3D.IDENTITY
	_mat.set_shader_parameter("head", head)
	_mat.set_shader_parameter("tail", tail)
	_mat.set_shader_parameter("flow", _time * 2.6)
	var a: Vector3 = from.call()
	var b: Vector3 = to.call()
	var eye := cam.global_position
	var up := cam.global_basis.y
	var right := cam.global_basis.x
	var c1 := a.lerp(b, 0.33) + (right * leave.x + up * leave.y) * eye.distance_to(a)
	var c2 := a.lerp(b, 0.67) + (right * enter.x + up * enter.y) * eye.distance_to(b)
	var strands := maxi(colors.size() * 2, 4)
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in strands:
		var c := colors[s % colors.size()]
		var phase := TAU * s / strands
		var thick := 1.0 if s < colors.size() else 0.45
		var pts: Array[Vector3] = []
		for i in SEGMENTS + 1:
			var u := float(i) / SEGMENTS
			var p := a.bezier_interpolate(c1, c2, b, u)
			var ang := phase + u * 7.0 - _time * 5.0
			var r := spread * (0.10 + sin(PI * pow(u, 0.8))) * eye.distance_to(p) * (1.0 if s < colors.size() else 1.35)
			pts.append(p + (right * cos(ang) + up * sin(ang)) * r)
		for i in SEGMENTS:
			var side := (pts[i + 1] - pts[i]).cross(eye - pts[i]).normalized()
			for q: Array in [[0, -1.0], [0, 1.0], [1, 1.0], [0, -1.0], [1, 1.0], [1, -1.0]]:
				var p := pts[i + int(q[0])]
				_im.surface_set_color(Color(c, thick))
				_im.surface_set_uv(Vector2(float(i + int(q[0])) / SEGMENTS, float(q[1]) * 0.5 + 0.5))
				_im.surface_add_vertex(p + side * float(q[1]) * width * thick * eye.distance_to(p))
	_im.surface_end()
