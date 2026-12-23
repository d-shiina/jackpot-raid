class_name ContributionBoard
extends Control
## 協力の貢献度の表。勝ったときに見せる。数えるのは Contribution で、ここは写すだけ。入力は受けず、待たせない。
## 項目ごとにいちばん大きい人を光らせ、1 人ずつ「いちばん光った役割」の名前を添える。

const ROW := 58.0
const HEAD := 92.0
const NAME_W := 250.0
const COL := 118.0
const HOLD := 5.0

var _names: Array[String] = []
var _c: Contribution
var _left := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## names: 番号順（自分が先頭）。
func open(c: Contribution, names: Array[String], seconds: float = HOLD) -> void:
	_c = c
	_names = names
	_left = seconds
	modulate.a = 1.0
	visible = true
	queue_redraw()


func close() -> void:
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta / maxf(Engine.time_scale, 0.01)
	modulate.a = clampf(_left / 0.4, 0.0, 1.0)
	if _left <= 0.0:
		visible = false


func _draw() -> void:
	if _c == null:
		return
	var w := NAME_W + COL * Contribution.KEYS.size() + 40.0
	var h := HEAD + ROW * _names.size() + 16.0
	var r := Rect2(Vector2((size.x - w) * 0.5, size.y - h - 112.0), Vector2(w, h))   # 下の仲間の札に重ねない
	draw_rect(r, Color(0.02, 0.06, 0.07, 0.90))
	OrnateDraw.frame(self, r)
	OrnateDraw.heading(self, r, "この戦いの貢献")
	var sans := GameTheme.sans(true)
	var top := {}
	for k in Contribution.KEYS:
		top[k] = 0
		for m in _names.size():
			top[k] = maxi(top[k], _c.value(m, k))
	for i in Contribution.KEYS.size():
		_center(sans, Contribution.NAMES[Contribution.KEYS[i]], 16, Vector2(r.position.x + NAME_W + 20.0 + (i + 0.5) * COL, r.position.y + HEAD - 14.0), GameTheme.SUB)
	for m in _names.size():
		var y := r.position.y + HEAD + ROW * m
		if m % 2 == 0:
			draw_rect(Rect2(r.position.x + 10, y, w - 20, ROW), Color(1, 1, 1, 0.035))
		OrnateDraw.text(self, GameTheme.serif(), Vector2(r.position.x + 24, y + 25), _names[m], OrnateDraw.fit(GameTheme.serif(), _names[m], 20, NAME_W - 20), GameTheme.TEXT)
		OrnateDraw.text(self, sans, Vector2(r.position.x + 24, y + 48), _c.title(m), 17, GameTheme.HILITE)
		for i in Contribution.KEYS.size():
			var k := Contribution.KEYS[i]
			var v := _c.value(m, k)
			var best: bool = v > 0 and v == int(top[k])
			_center(sans, str(v) if v > 0 else "―", 23 if best else 20, Vector2(r.position.x + NAME_W + 20.0 + (i + 0.5) * COL, y + 38), GameTheme.HILITE if best else GameTheme.TEXT if v > 0 else Color(GameTheme.SUB, 0.5))


func _center(font: Font, s: String, px: int, at: Vector2, color: Color) -> void:
	OrnateDraw.text(self, font, at - Vector2(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, 0), s, px, color)
