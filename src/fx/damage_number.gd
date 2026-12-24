class_name DamageNumber
extends Node2D
## ダメージ数字のポップアップ。play() で跳ねて浮き上がり、消える。

const SCENE := "res://scenes/fx/damage_number.tscn"

var _label: Label


static func spawn(parent: Node, at: Vector2, value: int, intensity: float = 1.0, duration: float = 1.0, color: Color = Color(1.0, 0.86, 0.4)) -> DamageNumber:
	var fx: DamageNumber = (load(SCENE) as PackedScene).instantiate()
	parent.add_child(fx)
	fx.position = at
	fx.play(value, intensity, duration, color)
	return fx


func play(value: int, intensity: float = 1.0, duration: float = 1.0, color: Color = Color(1.0, 0.86, 0.4)) -> void:
	_label = Label.new()
	_label.text = _format(value)
	_label.add_theme_font_size_override("font_size", int(64.0 + 30.0 * clampf(intensity, 0.0, 3.0)))
	_label.add_theme_color_override("font_color", Color(color.r * 1.3, color.g * 1.3, color.b * 1.3))
	_label.add_theme_color_override("font_outline_color", Color(0.12, 0.02, 0.02))
	_label.add_theme_constant_override("outline_size", 14)
	add_child(_label)
	_label.position = -_label.get_minimum_size() * 0.5
	z_index = 50
	rotation = FxSettings.rng.randf_range(-0.10, 0.10)
	scale = Vector2.ONE * 0.2
	var rise := 90.0 + 50.0 * intensity
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2.ONE * (1.0 + 0.15 * intensity), duration * 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "position:y", position.y - rise, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "modulate:a", 0.0, duration * 0.3).set_delay(duration * 0.7)
	tw.tween_callback(queue_free)


static func _format(value: int) -> String:
	var s := str(absi(value))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if value < 0 else "") + s + out
