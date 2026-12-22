class_name ScreenTransition
extends ColorRect
## 画面遷移（300ms）: 暗い幕が一度閉じて開く。入力は止めない。


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color(GameTheme.BG, 0.0)


## 幕を閉じた状態から開く（新しい画面を出した直後に呼ぶ）。
func reveal() -> void:
	color.a = 1.0
	create_tween().tween_property(self, "color:a", 0.0, GameTheme.SCREEN_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
