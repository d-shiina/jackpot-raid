class_name StockEnergyFx
extends Node3D
## 貯めた役がエネルギーの玉になり、左の石板から上部液晶へ吸い込まれる演出（見た目だけ）。

const TRAIL := 9

var _balls: Array[Dictionary] = []
var _mesh := QuadMesh.new()


func _init() -> void:
	_mesh.size = Vector2.ONE


## from から to へ、弧を描いて飛ぶ。届いたら arrived を呼ぶ。
func launch(from: Vector3, to: Vector3, color: Color, delay: float, time: float, arrived: Callable = Callable()) -> void:
	var nodes: Array[MeshInstance3D] = []
	for i in TRAIL:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.no_depth_test = true
		m.albedo_texture = SparkBurst3D._dot_texture()
		var k := 1.0 - float(i) / TRAIL
		m.albedo_color = Color(color.lerp(Color.WHITE, 0.55 if i == 0 else 0.0), k) * (1.8 if i == 0 else 1.1 * k)
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh
		mi.material_override = m
		mi.scale = Vector3.ONE * lerpf(0.05, 0.20, k)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		nodes.append(mi)
	var mid := from.lerp(to, 0.45) + Vector3(0.0, 0.35, 0.55)
	var ball := {"nodes": nodes, "from": from, "mid": mid, "to": to, "t": -delay, "time": maxf(time, 0.01), "arrived": arrived}
	_balls.append(ball)


func clear() -> void:
	for b in _balls:
		for n: Node in b.nodes:
			n.queue_free()
	_balls.clear()


func _process(delta: float) -> void:
	var dt := delta / maxf(Engine.time_scale, 0.01)
	for b: Dictionary in _balls.duplicate():
		b.t += dt
		var done := true
		for i in TRAIL:
			var t: float = (b.t - i * 0.016) / b.time
			var n: MeshInstance3D = b.nodes[i]
			n.visible = t > 0.0 and t < 1.0
			done = done and t >= 1.0
			var k := clampf(t, 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			n.global_position = (b.from as Vector3).lerp(b.mid, k).lerp((b.mid as Vector3).lerp(b.to, k), k)
		if b.t >= b.time and (b.arrived as Callable).is_valid():
			var f: Callable = b.arrived
			b.arrived = Callable()
			f.call()
		if done:
			for n: Node in b.nodes:
				n.queue_free()
			_balls.erase(b)
