class_name SparkBurst
extends GPUParticles2D
## 火花のパーティクル。play() で1回はじけて、終わると自分で消える。

const SCENE := "res://scenes/fx/spark_burst.tscn"


static func spawn(parent: Node, at: Vector2, intensity: float = 1.0, duration: float = 0.8, color: Color = Color(1.0, 0.8, 0.35)) -> SparkBurst:
	var fx: SparkBurst = (load(SCENE) as PackedScene).instantiate()
	parent.add_child(fx)
	fx.position = at
	fx.play(intensity, duration, color)
	return fx


func play(intensity: float = 1.0, duration: float = 0.8, color: Color = Color(1.0, 0.8, 0.35)) -> void:
	amount = clampi(int(70.0 * intensity), 6, 400)
	lifetime = maxf(duration, 0.15)
	one_shot = true
	explosiveness = 0.92
	randomness = 0.6
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, -1, 0)
	mat.spread = 180.0
	mat.initial_velocity_min = 220.0 * sqrt(intensity)
	mat.initial_velocity_max = 760.0 * sqrt(intensity)
	mat.gravity = Vector3(0, 900.0, 0)
	mat.damping_min = 40.0
	mat.damping_max = 120.0
	mat.scale_min = 0.6
	mat.scale_max = 1.7
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	var ct := CurveTexture.new()
	ct.curve = curve
	mat.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, Color(color.r * 1.8, color.g * 1.8, color.b * 1.8, 1.0))
	grad.set_color(1, Color(color.r, color.g * 0.45, color.b * 0.2, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	mat.color_ramp = gt
	process_material = mat
	texture = _dot_texture()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add
	restart()
	emitting = true
	get_tree().create_timer(lifetime + 0.3).timeout.connect(queue_free)


static var _dot: GradientTexture2D


static func _dot_texture() -> Texture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 20
		_dot.height = 20
	return _dot
