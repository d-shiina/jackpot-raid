class_name WagerPanel
extends Control
## 賭け札（D-089）。敵を見てから、最初の 1 回転を始めるまでに張れる。張ったあとは、いま勝てているかを小さく見せる。
## 決まりと計算は RunState（wager_options / wager_view / set_wager）。ここは写して、押されたことを知らせるだけ。
## 場所はリールの左上。左の列（仲間・RUSH）、敵の立つ右側、リールのどれにも重ならない。

## 札を選んだ（同じ札をもう一度押すと取り消し）。
signal picked(kind: StringName)

const WIDTH := 218.0
const CARD := 62.0
const TOP := 52.0
const NAMES := {&"swift": "速攻", &"clean": "無傷"}
const GREEN := Color(0.47, 0.90, 0.68)

var view := {}
var options: Array[Dictionary] = []

var _hover := -1
var _pulse := 0.0
var _time := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, 10)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func() -> void:
		_hover = -1
		queue_redraw())
	visible = false


## 条件を 1 行で。
static func rule_text(kind: StringName, value: int) -> String:
	match kind:
		&"swift": return "%d ターン以内に倒す" % value
		&"clean": return "ダメージを受けない" if value <= 0 else "被ダメージ %d 以下" % value
	return ""


## いまの状態を写す。変わったところだけ動かす。
func show_view(v: Dictionary, p_options: Array[Dictionary]) -> void:
	var on: bool = v.open or v.kind != &""
	visible = on
	if v == view and p_options == options:
		return
	var was: StringName = view.get("state", &"none")
	view = v
	options = p_options
	size = Vector2(WIDTH, _height())
	mouse_filter = Control.MOUSE_FILTER_STOP if v.open else Control.MOUSE_FILTER_IGNORE
	if was != v.state and v.kind != &"":
		_pulse = 1.0
		if v.state == &"broken" and was == &"alive":
			AudioManager.play(&"ui_cancel")
	queue_redraw()


func _height() -> float:
	return TOP + options.size() * (CARD + 6.0) + 72.0 if view.open else 104.0


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_pulse = move_toward(_pulse, 0.0, delta * 1.6)
	if _pulse > 0.0 or view.open:
		queue_redraw()


func _card_rect(i: int) -> Rect2:
	return Rect2(8.0, TOP + i * (CARD + 6.0), WIDTH - 16.0, CARD)


func _gui_input(event: InputEvent) -> void:
	if not view.get("open", false):
		return
	if event is InputEventMouse:
		var at := -1
		for i in options.size():
			if _card_rect(i).has_point((event as InputEventMouse).position):
				at = i
		if at != _hover:
			_hover = at
			queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if _hover >= 0:
			var k: StringName = options[_hover].kind
			picked.emit(&"" if view.kind == k else k)


## B キー: 賭けない → 速攻 → 無傷 → 賭けない。
func next_kind() -> StringName:
	var list: Array[StringName] = [&""]
	for o in options:
		list.append(o.kind)
	return list[(list.find(view.kind) + 1) % list.size()]


func _draw() -> void:
	if view.is_empty():
		return
	var r := Rect2(Vector2.ZERO, size)
	var sans := GameTheme.sans(true)
	OrnateDraw.frame(self, r)
	if view.open:
		OrnateDraw.heading(self, r, "賭け札")
		for i in options.size():
			_draw_card(_card_rect(i), options[i], view.kind == options[i].kind, i == _hover)
		var y := r.end.y - 50.0
		OrnateDraw.text(self, sans, Vector2(12, y - 4.0), "勝てば強化を %d 回選べる" % view.boosts, 16, GREEN)
		OrnateDraw.text(self, sans, Vector2(12, y + 18.0), "負ければこの戦闘は強化なし", OrnateDraw.fit(sans, "負ければこの戦闘は強化なし", 16, WIDTH - 24.0), GameTheme.BAD)
		OrnateDraw.text(self, sans, Vector2(12, y + 40.0), "B で選ぶ", 16, GameTheme.SUB)
		OrnateDraw.text_right(self, sans, Vector2(WIDTH - 12.0, y + 40.0), "残り %d 枚" % view.left, 16, GameTheme.SUB)
		return
	# 張ったあと
	var broken: bool = view.state == &"broken"
	var ink := GameTheme.SUB if broken else GameTheme.HILITE
	_mark(view.kind, Vector2(32, 34), 15.0, ink)
	OrnateDraw.text(self, GameTheme.serif(), Vector2(60, 34), "賭け札「%s」" % NAMES.get(view.kind, ""), OrnateDraw.fit(GameTheme.serif(), "賭け札「無傷」", 22, WIDTH - 72.0), ink)
	var rule := rule_text(view.kind, view.value)
	OrnateDraw.text(self, sans, Vector2(60, 57), rule, OrnateDraw.fit(sans, rule, 16, WIDTH - 72.0), GameTheme.SUB)
	var now := "破れた　強化なし" if broken else _now_text()
	OrnateDraw.text(self, sans, Vector2(14, 88), now, OrnateDraw.fit(sans, now, 18, WIDTH - 26.0), GameTheme.BAD if broken else GREEN)
	if _pulse > 0.0:
		draw_rect(r.grow(3.0 + 5.0 * _pulse), Color(GameTheme.BAD if broken else GameTheme.HILITE, 0.8 * _pulse), false, 3.0)


func _now_text() -> String:
	match view.kind:
		&"swift":
			var left: int = view.value - view.turn + 1
			return "このターンで倒しきる" if left <= 1 else "あと %d ターン" % left
	return "まだ受けていない" if int(view.taken) <= 0 else "被ダメージ %d" % view.taken


func _draw_card(r: Rect2, o: Dictionary, on: bool, hover: bool) -> void:
	var glow := 0.5 + 0.5 * sin(_time * 3.0)
	var edge := GameTheme.HILITE if on else Color(GameTheme.GOLD, 0.9 if hover else 0.5)
	draw_rect(r, Color("1c4a4a") if on else Color("12343a") if hover else Color("0d262c"))
	draw_rect(r, edge, false, 2.5 if on else 1.5)
	if on:
		draw_rect(r.grow(2.0 + 2.0 * glow), Color(GameTheme.HILITE, 0.25 + 0.2 * glow), false, 2.0)
	_mark(o.kind, Vector2(r.position.x + 26, r.get_center().y), 15.0, GameTheme.HILITE if on else GameTheme.GOLD)
	OrnateDraw.text(self, GameTheme.serif(), r.position + Vector2(52, 27), NAMES.get(o.kind, "") + ("　張った" if on else ""), 22, GameTheme.HILITE if on else GameTheme.TEXT)
	var rule := rule_text(o.kind, o.value)
	OrnateDraw.text(self, GameTheme.sans(true), r.position + Vector2(52, 50), rule, OrnateDraw.fit(GameTheme.sans(true), rule, 16, r.size.x - 58.0), GameTheme.TEXT if on else GameTheme.SUB)


## 札の印。速攻は重なった矢じり、無傷は盾。
func _mark(kind: StringName, c: Vector2, s: float, color: Color) -> void:
	OrnateDraw.diamond(self, c, s + 5.0, Color(color, 0.18))
	if kind == &"swift":
		for k in 2:
			var x := c.x + (k - 0.7) * s * 0.75
			draw_polyline(PackedVector2Array([Vector2(x - s * 0.3, c.y - s * 0.65), Vector2(x + s * 0.4, c.y), Vector2(x - s * 0.3, c.y + s * 0.65)]), color, 3.5, true)
		return
	var w := s * 0.72
	draw_polyline(PackedVector2Array([c + Vector2(-w, -s * 0.6), c + Vector2(0, -s * 0.85), c + Vector2(w, -s * 0.6), c + Vector2(w * 0.85, s * 0.2), c + Vector2(0, s * 0.85),
		c + Vector2(-w * 0.85, s * 0.2), c + Vector2(-w, -s * 0.6)]), color, 3.0, true)
