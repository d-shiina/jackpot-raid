class_name ScreenShake
extends Camera2D
## 画面振動。Camera2D の offset を揺らす。
## 「トラウマ」値を足すと揺れ、時間とともに減衰する。複数の揺れは自然に重なる。

## 最大の揺れ幅（ピクセル）。
@export var max_offset: Vector2 = Vector2(26.0, 20.0)
@export var max_roll: float = 0.012

var _trauma := 0.0
var _decay := 1.6
var _time := 0.0
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 1.0
	_noise.seed = FxSettings.rng.randi()
	ignore_rotation = false


## 揺らす。intensity は 0..1 程度、duration はおおよその継続時間（秒）。
func shake(intensity: float = 0.5, duration: float = 0.35) -> void:
	var amount := FxSettings.shake_amount(intensity)
	if amount <= 0.0:
		return
	_trauma = clampf(maxf(_trauma, amount), 0.0, 1.5)
	_decay = _trauma / maxf(duration, 0.05)


func _process(delta: float) -> void:
	if _trauma <= 0.0:
		if offset != Vector2.ZERO:
			offset = Vector2.ZERO
			rotation = 0.0
		return
	_time += delta
	_trauma = maxf(_trauma - _decay * delta, 0.0)
	var power := _trauma * _trauma
	var t := _time * 38.0
	offset = Vector2(_noise.get_noise_2d(t, 0.0), _noise.get_noise_2d(0.0, t)) * max_offset * power
	rotation = _noise.get_noise_2d(t, 77.0) * max_roll * power
