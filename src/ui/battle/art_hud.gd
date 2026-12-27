class_name ArtHud
extends Control
## 主人公の「回し方」の計器（剣気・詠唱・弾倉）。必殺技の札の上に置く。CharacterArt.view() を写すだけで、計算はしない。
##   剣気 … 刃が下から満ちる。ターンの最後の回転では、放てるかどうかを文で示す
##   詠唱 … 役が材料として円に入る。そろうと大魔法
##   弾倉 … 残りの弾が並ぶ。撃つと減り、装填で戻る

const SIZE := Vector2(332, 50)
const EMPTY := Color(0.10, 0.17, 0.19)

var atlas: SymbolAtlas
var symbol_set: SymbolSet
var color := GameTheme.MANA

var _view: Dictionary = {}
var _title := ""
var _last := false
var _shown := 0.0
var _pulse := 0.0
var _time := 0.0


func _ready() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## last: 次に回すのが、このターンの最後の回転か。
func apply(snap: Dictionary, on: bool, last: bool) -> void:
	var view: Dictionary = snap.get("art", {})
	visible = on and StringName(str(view.get("kind", ""))) != &""
	if not visible:
		_view = {}
		return
	if not _view.is_empty() and (_view.value != view.value or _view.streak != view.streak or _view.pot != view.pot):
		_pulse = 1.0
	_view = view
	_title = str(snap.get("art_name", ""))
	_last = last
	queue_redraw()


func _process(delta: float) -> void:
	if not visible or _view.is_empty():
		return
	var goal := float(_view.value)
	var ready := _ready_now()
	if is_equal_approx(_shown, goal) and _pulse <= 0.0 and not ready:
		return
	_time += delta
	_shown = move_toward(_shown, goal, delta * maxf(12.0, absf(goal - _shown) * 6.0))
	_pulse = move_toward(_pulse, 0.0, delta * 2.0)
	queue_redraw()


## 次の回転で大きい技が出せるところまで来ているか。
func _ready_now() -> bool:
	match _view.kind:
		&"edge": return _last and int(_view.value) >= int(_view.least)
		&"chant": return int(_view.value) >= int(_view.max) - 1
	return false


func _draw() -> void:
	if _view.is_empty():
		return
	var ready := _ready_now()
	var breathe := 0.5 + 0.5 * sin(_time * (1.2 if FxSettings.reduce_flashing else 4.0)) if ready else 0.0
	draw_rect(Rect2(8, 0, SIZE.x - 14, SIZE.y - 2), Color(0.02, 0.065, 0.08, 0.90).lerp(color.darkened(0.6), 0.5 * breathe))
	if ready:
		draw_rect(Rect2(8, 0, SIZE.x - 14, SIZE.y - 2), Color(color.lerp(Color.WHITE, 0.3), 0.35 + 0.45 * breathe), false, 2.0)
	var sans := GameTheme.sans(true)
	OrnateDraw.text(self, sans, Vector2(16, 30), _title, 18, color.lerp(Color.WHITE, 0.5))
	match _view.kind:
		&"edge": _blade(sans, ready)
		&"chant": _circle(sans)
		&"magazine": _bullets(sans)


func _blade(sans: Font, ready: bool) -> void:
	var cap := maxi(int(_view.max), 1)
	var box := Rect2(66, 8, 176, 18)
	var tip := 16.0
	var shape := func(w: float) -> PackedVector2Array:
		return PackedVector2Array([box.position, box.position + Vector2(maxf(w - tip, 0.0), 0), box.position + Vector2(w, box.size.y * 0.75), box.position + Vector2(maxf(w - tip * 0.6, 0.0), box.size.y), box.position + Vector2(0, box.size.y)])
	draw_colored_polygon(shape.call(box.size.x), EMPTY)
	var fill := box.size.x * clampf(_shown / cap, 0.0, 1.0)
	if fill > tip:
		draw_colored_polygon(shape.call(fill), color.lerp(Color.WHITE, 0.15 + 0.6 * _pulse))
	for k in range(1, cap):
		var x := box.position.x + box.size.x * k / cap
		draw_line(Vector2(x, box.position.y), Vector2(x, box.end.y), Color(0.02, 0.06, 0.07, 0.8), 1.5)
	OrnateDraw.text(self, sans, Vector2(box.end.x + 10, 25), "%d/%d" % [int(_view.value), cap], 17, GameTheme.TEXT)
	var note := "攻撃をそろえると斬る" if ready else "最後の回転で斬る"
	if int(_view.streak) > 0:
		note = "連撃乱舞 ×%d" % int(_view.streak)
	OrnateDraw.text(self, sans, Vector2(66, 44), note, 14, GameTheme.HILITE if ready or int(_view.streak) > 0 else GameTheme.SUB)


func _circle(sans: Font) -> void:
	var n := maxi(int(_view.max), 1)
	var pot: Array = _view.pot
	for k in n:
		var c := Vector2(88 + k * 42.0, 24)
		var r := 16.0 + (3.0 * _pulse if k == pot.size() - 1 else 0.0)
		if k < pot.size():
			if pot[k] == &"blood":
				draw_circle(c, r, Color(0.82, 0.08, 0.16), true, -1.0, true)
			else:
				StockPanel.draw_symbol(self, atlas, symbol_set, pot[k], Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0))
		else:
			draw_circle(c, r, EMPTY, true, -1.0, true)
			draw_arc(c, r, 0, TAU, 32, Color(color, 0.55), 1.5, true)
	var x := 88 + n * 42.0 - 14.0
	var left := n - pot.size()
	OrnateDraw.text(self, sans, Vector2(x, 31), "連鎖×%d" % int(_view.streak) if int(_view.streak) > 0 else "あと%d" % left, 16, GameTheme.HILITE if left <= 1 else GameTheme.SUB)


func _bullets(sans: Font) -> void:
	var cap := maxi(int(_view.max), 1)
	var left := int(roundf(_shown))
	var per := ceili(cap / 2.0)
	var step := 190.0 / per
	for i in cap:
		var at := Vector2(70 + (i % per) * step, 6 + 19 * (i / per))
		var on := i < left
		var tone := Color(0.96, 0.74, 0.34).lerp(Color.WHITE, 0.5 * _pulse) if on else EMPTY
		draw_rect(Rect2(at + Vector2(0, 5), Vector2(step * 0.6, 11)), tone)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, 5), at + Vector2(step * 0.3, 0), at + Vector2(step * 0.6, 5)]), tone.lightened(0.25) if on else EMPTY)
	var text := "×∞" if int(_view.streak) > 0 else str(int(_view.value))
	OrnateDraw.text(self, sans, Vector2(270, 32), text, 22, GameTheme.HILITE if int(_view.streak) > 0 or left <= 6 else GameTheme.TEXT)
