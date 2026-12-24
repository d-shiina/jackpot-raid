class_name BattleRing3D
extends MeshInstance3D
## 戦場の床に出す輪（衝撃波と魔法陣）。出して、終わると自分で消える。見た目だけ。

const SHADER := preload("res://shaders/battle_ring.gdshader")


static func shockwave(parent: Node3D, at: Vector3, size: float, color: Color, seconds: float = 0.5) -> BattleRing3D:
	return _spawn(parent, at, size, color, seconds, 0.0)


static func circle(parent: Node3D, at: Vector3, size: float, color: Color, seconds: float = 0.9) -> BattleRing3D:
	return _spawn(parent, at, size, color, seconds, 1.0)


static func _spawn(parent: Node3D, at: Vector3, size: float, color: Color, seconds: float, mode: float) -> BattleRing3D:
	var ring := BattleRing3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * size * 2.0
	ring.mesh = plane
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("tint", Vector3(color.r, color.g, color.b))
	mat.set_shader_parameter("mode", mode)
	ring.material_override = mat
	parent.add_child(ring)
	ring.global_position = Vector3(at.x, parent.global_position.y + 0.06, at.z)
	var tw := ring.create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, maxf(seconds, 0.05))
	tw.tween_callback(ring.queue_free)
	return ring
