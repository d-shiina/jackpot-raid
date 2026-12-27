class_name AwakenHud
extends Control
## 真覚醒の一撃のゲージと、たまっている電力。必殺技の札の上に置く。Battle の値を写すだけで、計算はしない。
## どちらも無いランでは出ない。

const SIZE := Vector2(332, 34)

var _gauge := 0
var _cap := 0
var _volt := 0
var _volt_cap := 0
var _name := ""
var _color := GameTheme.HILITE
var _shown := 0.0
var _pulse := 0.0


func _ready() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## いまの戦闘の値に合わせる。
func apply(b: Battle, on: bool) -> void:
	var has := not b.awaken.is_empty() and int(b.awaken.cap) < AwakenStyleData.NO_GAUGE   # キャラ別の真覚醒はゲージを使わない
	var gauge := b.awaken_gauge if has else 0
	if gauge > _gauge or b.volt > _volt:
		_pulse = 1.0
	_gauge = gauge
	_cap = int(b.awaken.cap) if has else 0
	_name = str(b.awaken.name) if has else ""
	_color = FinisherStage.LOOKS.get(StringName("awaken_" + str(b.awaken.id)), FinisherStage.DEFAULT).color if has else Color(1.0, 0.86, 0.30)
	_volt = b.volt
	_volt_cap = b.rules.volt_cap
	visible = on and (has or _volt > 0)
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	var goal := float(_gauge) / maxf(_cap, 1.0)
	if is_equal_approx(_shown, goal) and _pulse <= 0.0:
		return
	_shown = move_toward(_shown, goal, delta * 1.6)
	_pulse = move_toward(_pulse, 0.0, delta * 2.0)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(8, 0, SIZE.x - 14, 32), Color(0.02, 0.065, 0.08, 0.90))
	var sans := GameTheme.sans(true)
	var x := 16.0
	if _cap > 0:
		OrnateDraw.text(self, sans, Vector2(x, 23), _name, 18, _color.lerp(Color.WHITE, 0.45))
		var w := 54.0 if _volt > 0 else 164.0
		var bar := Rect2(98, 10, w, 12)
		draw_rect(bar, Color(0.02, 0.05, 0.06))
		draw_rect(Rect2(bar.position, Vector2(w * clampf(_shown, 0.0, 1.0), bar.size.y)), _color.lerp(Color.WHITE, 0.5 * _pulse))
		draw_rect(bar, GameTheme.GOLD, false, 1.5)
		OrnateDraw.text(self, sans, Vector2(bar.end.x + 8, 23), "%d/%d" % [mini(_gauge, _cap), _cap], 17, GameTheme.TEXT)
		x = bar.end.x + 56.0
	if _volt > 0:
		OrnateDraw.text(self, sans, Vector2(x, 23), "電力", 17, Color(1.0, 0.92, 0.60))
		for i in _volt_cap:
			var c := Vector2(x + 44.0 + i * 13.0, 16.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(2, -9), c + Vector2(-4, 1), c + Vector2(0, 1), c + Vector2(-2, 9), c + Vector2(4, -1), c + Vector2(0, -1)]),
				Color(1.0, 0.86, 0.28) if i < _volt else Color(0.16, 0.20, 0.20))
