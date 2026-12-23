class_name RuneSpark3D
extends Node3D
## PERFECT で止まった絵柄の左右に、小さな古代文字が浮かんで消える（0.5 秒ほど）。見た目だけ。
## 絵柄には重ねず、止まったリールの幅から出ないので、まだ回っているリールの邪魔をしない。

const SHEET := preload("res://assets/art/textures/glyph_sheet.png")
const LIFE := 0.55
const COUNT := 4
const COLOR := Color(0.93, 0.66, 0.20)

var _runes: Array[Sprite3D] = []
var _from: Array[Vector3] = []
var _t := 0.0


## at: 絵柄の中心（parent の座標）。side: 中心から文字までの横の距離（m）。
static func spawn(parent: Node3D, at: Vector3, side: float) -> void:
	var fx := RuneSpark3D.new()
	parent.add_child(fx)
	fx.position = at
	fx._build(side)


func _build(side: float) -> void:
	for i in COUNT:
		var s := Sprite3D.new()
		s.texture = SHEET
		s.hframes = 8
		s.vframes = 2
		s.frame = FxSettings.rng.randi_range(0, 15)
		s.pixel_size = 0.00023
		s.shaded = false
		s.render_priority = 2
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.modulate = Color(COLOR, 0.0)
		add_child(s)
		_runes.append(s)
		var x := side if i % 2 == 0 else -side
		_from.append(Vector3(x, -0.045 + 0.055 * float(i / 2), 0.0))


func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
		return
	for i in _runes.size():
		var k := clampf((_t - 0.05 * i) / (LIFE - 0.05 * COUNT), 0.0, 1.0)
		_runes[i].position = _from[i] + Vector3(0, 0.030 * k, 0)
		_runes[i].modulate = Color(COLOR, smoothstep(0.0, 0.2, k) * (1.0 - smoothstep(0.55, 1.0, k)))
