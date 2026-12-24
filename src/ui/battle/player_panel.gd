class_name PlayerPanel
extends Control
## 画面の左下に出す自分の状態（顔・HP・ブロック・攻撃力・受けている異常）。描くだけで、値は BattleHud が渡す。
## 祭壇の金の飾りの上に来るので、暗い板を敷く。右端は起動核、上は必殺技の札に重ならない大きさにしている。

const WIDTH := 332.0
## 異常が無いときの高さ。異常があると下へ 1 行伸びる（HP の位置は動かさない）。
const BODY := 126.0
const CHIPS := 38.0
## 画面の下端から板の上端まで。
const RISE := 180.0
const PAD := 12.0
const FACE := 102.0
## HP がこの割合以下なら赤で知らせる。
const LOW := 0.3

const BACK := Color(0.02, 0.065, 0.08, 0.93)
const HP_COLOR := Color(0.36, 0.84, 0.58)
const LOW_COLOR := Color(1.0, 0.36, 0.30)
const BLOCK_COLOR := Color(0.24, 0.45, 0.78)
const POISON_COLOR := Color(0.62, 0.42, 0.82)
const JAM_COLOR := Color(0.86, 0.45, 0.24)

var max_hp := 1
var hp := 0
var block := 0
var attack_percent := 100
## 受けている異常 [{ text, color }]
var effects: Array[Dictionary] = []

var _bar: BattleHud.HpBar
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = 24.0
	offset_right = offset_left + WIDTH
	offset_top = -RISE
	offset_bottom = offset_top + BODY
	var face := BattleHud.PortraitFrame.new()
	face.position = Vector2(PAD, PAD)
	face.size = Vector2(FACE, FACE)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(face)
	_bar = BattleHud.HpBar.new()
	_bar.color = HP_COLOR
	_bar.position = _bar_rect().position
	_bar.size = _bar_rect().size
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)


## 戦闘の状態をすべて写す。
func apply(b: Battle) -> void:
	var fresh := max_hp != b.player_max_hp
	max_hp = maxi(b.player_max_hp, 1)
	attack_percent = b.damage_percent()
	effects.clear()
	if b.player_poison > 0:
		effects.append({"text": "毒 %d" % b.player_poison, "color": POISON_COLOR})
	if b.spin_penalty > 0:
		effects.append({"text": "回転 −%d" % b.spin_penalty, "color": JAM_COLOR})
	for id in StatusSet.IDS:
		if b.player_status.has(id):
			var d := StatusSet.def(id)
			effects.append({"text": "%s %d" % [d.display_name, b.player_status.stacks(id)], "color": d.color})
	offset_bottom = offset_top + BODY + (CHIPS if not effects.is_empty() else 0.0)
	_bar.max_value = max_hp
	if fresh:   # 戦闘の始めは、動かさずにいまの量から見せる
		_bar.value = b.player_hp
		_bar.ghost = b.player_hp
	show_values(b.player_hp, b.player_block)


## HP とブロックだけを、見せている演出の進み具合に合わせる。
func show_values(p_hp: int, p_block: int) -> void:
	hp = p_hp
	block = p_block
	_bar.color = LOW_COLOR if _is_low() else HP_COLOR
	BattleHud.slide_bar(_bar, hp)
	queue_redraw()


func _is_low() -> bool:
	return hp <= max_hp * LOW


func _process(delta: float) -> void:
	if _is_low() and is_visible_in_tree():
		_time += delta
		queue_redraw()


func _bar_rect() -> Rect2:
	var x := PAD + FACE + 14.0
	return Rect2(x, 61.0, WIDTH - x - PAD, 18.0)


func _draw() -> void:
	var sans := GameTheme.sans(true)
	var low := _is_low()
	var beat := 0.5 + 0.5 * sin(_time * (1.2 if FxSettings.reduce_flashing else 4.0)) if low else 0.0
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, BACK)
	OrnateDraw.frame(self, r)
	if low:
		draw_rect(r.grow(2.0), Color(LOW_COLOR, 0.35 + 0.45 * beat), false, 3.0)
	# HP: いまの値を大きく、最大値は小さく
	var bar := _bar_rect()
	var y := bar.position.y - 13.0
	OrnateDraw.text(self, sans, Vector2(bar.position.x, y), "HP", 20, GameTheme.SUB)
	var top := " / %d" % max_hp
	var top_w := sans.get_string_size(top, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	OrnateDraw.text_right(self, sans, Vector2(bar.end.x, y), top, 24, GameTheme.SUB)
	OrnateDraw.text_right(self, sans, Vector2(bar.end.x - top_w, y), str(hp), 44, LOW_COLOR.lightened(0.25) if low else GameTheme.TEXT)
	draw_rect(bar.grow(3.0), Color(0.0, 0.02, 0.03))
	draw_rect(bar.grow(3.0), GameTheme.GOLD, false, 1.5)
	# ブロックと攻撃力
	var row := bar.end.y + 10.0
	if block > 0:
		var w := 42.0 + sans.get_string_size(str(block), HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		_plate(Rect2(bar.position.x - 3.0, row, w, 29.0), BLOCK_COLOR)
		_shield(Vector2(bar.position.x + 14.0, row + 14.5))
		OrnateDraw.text(self, sans, Vector2(bar.position.x + 30.0, row + 23.0), str(block), 24, Color.WHITE)
	var power := "×%.2f" % (attack_percent / 100.0)
	var color := GameTheme.HILITE if attack_percent > 100 else (GameTheme.BAD if attack_percent < 100 else GameTheme.TEXT)
	var power_w := sans.get_string_size(power, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	OrnateDraw.text_right(self, sans, Vector2(bar.end.x, row + 23.0), power, 22, color)
	OrnateDraw.text_right(self, sans, Vector2(bar.end.x - power_w - 5.0, row + 22.0), "攻撃", 18, GameTheme.SUB)
	_draw_effects(sans)


## 受けている異常を 1 行に並べる。入りきらないぶんは、最後に「+数」で残りがあることだけ示す。
func _draw_effects(sans: Font) -> void:
	var x := PAD
	for i in effects.size():
		var rest := effects.size() - i
		var w := _chip_width(sans, effects[i].text)
		if x + w + (_chip_width(sans, "+%d" % (rest - 1)) + 6.0 if rest > 1 else 0.0) > WIDTH - PAD:
			_chip(sans, x, "+%d" % rest, GameTheme.SUB)
			return
		_chip(sans, x, effects[i].text, effects[i].color)
		x += w + 6.0


func _chip_width(sans: Font, s: String) -> float:
	return sans.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 16.0


func _chip(sans: Font, x: float, s: String, color: Color) -> void:
	_plate(Rect2(x, BODY, _chip_width(sans, s), 28.0), color)
	OrnateDraw.text(self, sans, Vector2(x + 8.0, BODY + 20.5), s, 18, Color.WHITE)


func _plate(r: Rect2, color: Color) -> void:
	draw_rect(r, color.darkened(0.42))
	draw_rect(r, color.lightened(0.2), false, 1.5)


func _shield(c: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -10), c + Vector2(9, -7), c + Vector2(8, 2), c + Vector2(0, 11), c + Vector2(-8, 2), c + Vector2(-9, -7)]), Color(0.90, 0.95, 1.0))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(5.5, -4), c + Vector2(5, 1), c + Vector2(0, 7)]), BLOCK_COLOR)
