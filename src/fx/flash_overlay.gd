class_name FlashOverlay
extends CanvasLayer
## 全画面フラッシュ。リールが見えている間は、リールの上だけ抜く。点滅軽減設定のときは自動で弱くなる。

var _rect: ColorRect
var _tween: Tween


func _ready() -> void:
	layer = 50
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.color = Color(1, 1, 1, 0)
	_rect.material = ReelCutout.material()
	add_child(_rect)


func flash(color: Color = Color(1.0, 0.95, 0.8), intensity: float = 0.6, duration: float = 0.35) -> void:
	if _tween:
		_tween.kill()
	var a := clampf(FxSettings.flash_amount(intensity), 0.0, 1.0)
	_rect.color = Color(color.r, color.g, color.b, a)
	_tween = create_tween()
	_tween.tween_property(_rect, "color:a", 0.0, maxf(duration, 0.05)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
