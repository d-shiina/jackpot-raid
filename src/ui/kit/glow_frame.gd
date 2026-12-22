class_name GlowFrame
extends ColorRect
## 選択中の細い金の発光（枠の外側に少し広がる）。親の大きさに合わせて追従する。
## sweep() で光が枠線を一周する（強化成功の演出）。

const MARGIN := 24.0

var radius := 14.0
var strength := 1.0:
	set(v):
		strength = v
		if material:
			(material as ShaderMaterial).set_shader_parameter("strength", v)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ui_glow_frame.gdshader")
	mat.set_shader_parameter("margin", MARGIN)
	mat.set_shader_parameter("radius", radius)
	mat.set_shader_parameter("strength", strength)
	mat.set_shader_parameter("linear_out", RenderInfo.linear_canvas(get_viewport()))
	material = mat
	var parent := get_parent() as Control
	if parent:
		parent.resized.connect(_fit)
	_fit.call_deferred()


func _fit() -> void:
	var parent := get_parent() as Control
	if parent == null:
		return
	position = Vector2(-MARGIN, -MARGIN)
	size = parent.size + Vector2(MARGIN, MARGIN) * 2.0
	(material as ShaderMaterial).set_shader_parameter("rect_size", parent.size)


func sweep(time: float = 0.6) -> void:
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: (material as ShaderMaterial).set_shader_parameter("sweep", v), 0.0, 1.0, time)
	tw.tween_callback(func() -> void: (material as ShaderMaterial).set_shader_parameter("sweep", -1.0))
