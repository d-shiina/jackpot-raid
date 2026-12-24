class_name SparkBurst3D
extends GPUParticles3D
## 火花のパーティクル（3D）。spawn() で1回はじけて、終わると自分で消える。

static var _dot: GradientTexture2D
## 最初の材質を残す（粒が無くなるたびにシェーダーが捨てられ、次に出す瞬間に引っかかるのを防ぐ）。
static var _keep: Array[Material] = []


static func spawn(parent: Node, at: Vector3, intensity: float = 1.0, duration: float = 0.8, color: Color = Color(0.4, 1.0, 0.85), close: bool = false) -> SparkBurst3D:
	var fx := SparkBurst3D.new()
	parent.add_child(fx)
	fx.global_position = at
	fx.play(intensity, duration, color, close)
	return fx


func play(intensity: float = 1.0, duration: float = 0.8, color: Color = Color(0.4, 1.0, 0.85), close: bool = false) -> void:
	# close: カメラのすぐ前で出すとき。小さく、色を残して、白い玉に見えないようにする
	amount = clampi(int(80.0 * intensity), 8, 500)
	lifetime = maxf(duration, 0.15)
	one_shot = true
	explosiveness = 0.92
	randomness = 0.6
	visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0.4)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.5 * sqrt(intensity)
	pm.initial_velocity_max = 2.2 * sqrt(intensity)
	pm.gravity = Vector3(0, -2.4, 0)
	pm.damping_min = 0.3
	pm.damping_max = 1.0
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, color if close else Color(1.0, 1.0, 0.9, 1.0))
	grad.set_color(1, Color(color.r, color.g, color.b, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (0.014 if close else 0.03)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.4, 1.4, 1.4) if close else Color(2.5, 2.5, 2.5)
	m.albedo_texture = _dot_texture()
	quad.material = m
	if _keep.is_empty():
		_keep = [pm, m]
	draw_pass_1 = quad
	restart()
	emitting = true
	get_tree().create_timer(lifetime + 0.3).timeout.connect(queue_free)


static func _dot_texture() -> Texture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(0, 0, 0, 1))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 32
		_dot.height = 32
	return _dot
