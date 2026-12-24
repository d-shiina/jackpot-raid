class_name ScreenImpact
extends CanvasLayer
## 着弾の瞬間だけ、画面を中心から外へぶれさせ、集中線を走らせる。3D の上・HUD の下に置く。見た目だけ。

const SHADER := preload("res://shaders/battle/screen_impact.gdshader")

var _rect := ColorRect.new()
var _mat := ShaderMaterial.new()
var _tween: Tween


func _ready() -> void:
	layer = -1
	_mat.shader = SHADER
	_rect.material = _mat
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.visible = false
	add_child(_rect)


## at: 画面上の位置（画素）。power: 0〜1.5。lines: 集中線の濃さ。
func punch(at: Vector2, power: float, lines: float, color: Color, seconds: float = 0.24) -> void:
	var size := _rect.get_viewport_rect().size
	var gain := FxSettings.flash_amount(1.0)   # 画面効果を弱める設定に従う
	_mat.set_shader_parameter("center", at / size)
	_mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	_mat.set_shader_parameter("tint", Vector3(color.r, color.g, color.b))
	_mat.set_shader_parameter("seed", FxSettings.rng.randf() * 10.0)
	_rect.visible = true
	if _tween:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_method(func(v: float) -> void:
		_mat.set_shader_parameter("blur", FxSettings.blur_amount(0.16) * power * gain * v)
		_mat.set_shader_parameter("lines", lines * gain * v), 1.0, 0.0, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(func() -> void: _rect.visible = false)


func stop() -> void:
	if _tween:
		_tween.kill()
	_rect.visible = false
