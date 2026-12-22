class_name SynergyBurst
extends Control
## シナジー成立の演出: 3 つの絵柄が順に光る → 魔力の線がつながる → 「キィンッ！」→ SYNERGY ACTIVATED と効果の表示。
## 入力は止めない。次の操作をしたら stop() で打ち切る。見た目と音だけで、結果には関わらない。

const TICK := 0.13
const LINK := 0.10
const HOLD := 1.55
const FADE := 0.30

var _queue: Array[Dictionary] = []
var _now: Dictionary = {}
var _t := 0.0
var _fired := 0
var _sparks: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## items: [{ points: Callable() -> Array[Vector2]（この Control の座標）, radius, color, name, effect, raised: bool }]
func play(items: Array[Dictionary]) -> void:
	_queue = items.duplicate()
	_next()


func stop() -> void:
	_queue.clear()
	_now = {}
	visible = false


func is_playing() -> bool:
	return not _now.is_empty()


func _next() -> void:
	_sparks.clear()
	_t = 0.0
	_fired = 0
	_now = _queue.pop_front() if not _queue.is_empty() else {}
	visible = not _now.is_empty()


func _process(delta: float) -> void:
	if _now.is_empty():
		return
	_t += delta
	var pts: Array = (_now.points as Callable).call()
	var n := pts.size()
	while _fired < n and _t >= TICK * _fired:
		AudioManager.play(StringName("synergy_tick_%d" % mini(_fired + 1, 3)))
		_burst(pts[_fired], 10, 220.0)
		_fired += 1
	if _fired == n and _t >= _impact():
		_fired += 1
		AudioManager.play(&"synergy_on")
		for p: Vector2 in pts:
			_burst(p, 22, 520.0)
	for s in _sparks:
		s.p += s.v * delta
		s.v *= exp(-3.5 * delta)
		s.life -= delta
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s.life > 0.0)
	if _t > _impact() + HOLD + FADE:
		_next()
	queue_redraw()


## 「キィンッ！」の時刻。
func _impact() -> float:
	return TICK * 3.0 + LINK


func _burst(p: Vector2, count: int, speed: float) -> void:
	for i in count:
		_sparks.append({"p": p, "v": Vector2.from_angle(_rng.randf() * TAU) * speed * _rng.randf_range(0.3, 1.0), "life": _rng.randf_range(0.25, 0.7)})


func _draw() -> void:
	if _now.is_empty():
		return
	var pts: Array = (_now.points as Callable).call()
	var col: Color = _now.color
	var r: float = _now.radius
	var hit := _t - _impact()
	var out := 1.0 - clampf((hit - HOLD) / FADE, 0.0, 1.0)
	# 1. 順番に発光
	for i in pts.size():
		var a := _t - TICK * i
		if a < 0.0:
			continue
		var flash := exp(-a * 7.0)
		draw_circle(pts[i], r * (1.0 + 0.35 * flash), Color(1.0, 0.97, 0.82, 0.70 * flash * out))
		draw_arc(pts[i], r * (1.0 + a * 1.6), 0.0, TAU, 48, Color(col, maxf(0.8 - a * 2.0, 0.0)), 5.0, true)
		draw_arc(pts[i], r, 0.0, TAU, 48, Color(col.lightened(0.3), 0.95 * out), 4.0, true)
	# 2. 魔力の線がつながる
	for i in pts.size() - 1:
		var f := clampf((_t - TICK * (i + 1)) / LINK, 0.0, 1.0)
		if f > 0.0:
			_bolt(pts[i], (pts[i] as Vector2).lerp(pts[i + 1], f), col, out)
	for s in _sparks:
		draw_line(s.p, s.p - s.v * 0.035, Color(col.lightened(0.5), clampf(s.life * 2.5, 0.0, 1.0)), 2.5, true)
	if hit < 0.0:
		return
	# 3. 衝撃の輪と、名前の帯
	for p: Vector2 in pts:
		draw_arc(p, r + hit * 900.0, 0.0, TAU, 64, Color(col, maxf(0.5 - hit * 1.8, 0.0)), 7.0 * maxf(1.0 - hit * 2.0, 0.1), true)
	_banner(hit, out, col)


func _bolt(a: Vector2, b: Vector2, col: Color, alpha: float) -> void:
	var pts := PackedVector2Array([a])
	var side := (b - a).orthogonal().normalized()
	for i in range(1, 8):
		pts.append(a.lerp(b, i / 8.0) + side * sin(_t * 40.0 + i * 2.3) * 7.0)
	pts.append(b)
	draw_polyline(pts, Color(col, 0.45 * alpha), 12.0, true)
	draw_polyline(pts, Color(1.0, 0.98, 0.88, 0.95 * alpha), 3.5, true)


func _banner(hit: float, out: float, col: Color) -> void:
	var open := clampf(hit / 0.09, 0.0, 1.0)
	var h := 190.0 * open
	var y := size.y * 0.75   # 光っている 3 つの絵柄（画面中央）を隠さない高さ
	var mid := size.x * 0.5
	var bg := Color(GameTheme.BG, 0.97 * out)
	var none := Color(GameTheme.BG, 0.0)
	var solid := 330.0   # ここまでは透かさない（下の絵柄と文字が重なって読めなくなるため）
	var half := 700.0
	draw_rect(Rect2(mid - solid, y - h * 0.5, solid * 2.0, h), bg)
	for sgn: float in [-1.0, 1.0]:
		draw_polygon(PackedVector2Array([Vector2(mid + sgn * solid, y - h * 0.5), Vector2(mid + sgn * half, y - h * 0.5), Vector2(mid + sgn * half, y + h * 0.5), Vector2(mid + sgn * solid, y + h * 0.5)]),
			PackedColorArray([bg, none, none, bg]))
		for e: float in [-1.0, 1.0]:
			draw_polygon(PackedVector2Array([Vector2(mid, y + e * h * 0.5 - 1.5), Vector2(mid + sgn * half, y + e * h * 0.5 - 1.5), Vector2(mid + sgn * half, y + e * h * 0.5 + 1.5), Vector2(mid, y + e * h * 0.5 + 1.5)]),
				PackedColorArray([Color(col, out), Color(col, 0.0), Color(col, 0.0), Color(col, out)]))
	# 文字は少し大きい状態から、叩きつけるように収まる
	var slam := 1.0 + 0.45 * exp(-hit * 22.0)
	_line("SYNERGY ACTIVATED" if not _now.get("raised", false) else "SYNERGY STACKED", y - 50.0, GameTheme.sans(true), 26, col.lightened(0.35), out, slam)
	_line(_now.name, y + 14.0, GameTheme.serif(), 58, GameTheme.HILITE, out, slam)
	_line(_now.effect, y + 66.0, GameTheme.sans(true), 26, GameTheme.TEXT, out * clampf((hit - 0.12) / 0.1, 0.0, 1.0), 1.0)
	if hit < 0.12:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.97, 0.85, 0.16 * (1.0 - hit / 0.12)))


func _line(text: String, y: float, font: Font, font_size: int, col: Color, alpha: float, zoom: float) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_set_transform(Vector2(size.x * 0.5, y), 0.0, Vector2.ONE * zoom)
	draw_string_outline(font, Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color(0.03, 0.05, 0.06, 0.8 * alpha))
	draw_string(font, Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(col, alpha))
	draw_set_transform(Vector2.ZERO)
