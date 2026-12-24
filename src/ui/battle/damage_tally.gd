class_name DamageTally
extends Control
## 大ダメージの虹色の数字（D-106、表示層）。このターンに自分たちが与えたダメージを足していき、
## 「大ダメージ」の線を超えたら画面の右下に現れて、当てるたびに数字が積み上がる。
## 足すのは、すでに見せたダメージだけ。結果には関与しない。線・大きさ・時間は data/battle_stage.tres の tally_*。

const FONT_SIZE := 160
const RIM := Color(1.0, 0.98, 0.93)
const EDGE := Color(0.07, 0.05, 0.10)
const CHIP_TIME := 0.30
const CHIP_DROP := 150.0
const FADE := 0.30
const TICK_GAP := 0.055

var config: BattleStageConfig
## このターンの合計（まだ現れていないときも数える）。
var total := 0
## 段階。0 = 出していない、1〜3 = 大きいほど派手。
var rank := 0
## 早送りの間は、数え上げを待たない。
var fast: Callable

var _open := false
var _line := 1                  # 大ダメージの線
var _caption := ""
var _from := 0.0
var _shown := 0.0
var _clock := 0.0               # いまの数え上げの経過
var _span := 0.0                # いまの数え上げの長さ
var _digits := 0                # 見せている桁数
var _enter := PackedFloat32Array()   # 桁ごと（右から）の、現れてからの時間
var _land := -1.0               # 数え終えてからの時間（負なら数えている途中）
var _chips: Array[Dictionary] = []
var _closing := false
var _hold := 0.0                # 閉じ始めてからの、消え始めるまでの残り（負は消えている途中）
var _size := 0.0
var _tick := 0.0
var _warm := 3                  # はじめの数コマだけ、見えない濃さで字の形を用意する
var _font: Font
var _mat := ShaderMaterial.new()


func _init(p_config: BattleStageConfig) -> void:
	config = p_config
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat.shader = preload("res://shaders/battle/rainbow_text.gdshader")
	material = _mat


func _ready() -> void:
	_font = GameTheme.sans(true)
	_mat.set_shader_parameter("linear_canvas", RenderInfo.linear_canvas(get_viewport()))


## 数え始める。units: いま戦っている敵（線は、敵の最大 HP と格で決まる）。
func begin(units: Array[EnemyUnit]) -> void:
	clear()
	_open = true
	var hp := 0
	var share := 1.0
	for u in units:
		hp += u.max_hp
		share = minf(share, float(config.tally_share.get(u.data.tier, 0.6)))
	_line = maxi(int(hp * share), config.tally_floor)
	_caption = "このターンのダメージ"


## 見せたダメージを足す。
func add(amount: int) -> void:
	if not _open or amount <= 0:
		return
	total += amount
	if total >= _line:
		_raise(amount)


## 決まった合計を、線に関係なく 0 から数え上げる（RUSH で与えたダメージ）。
func show_total(value: int, p_rank: int, caption: String) -> void:
	clear()
	total = value
	rank = clampi(p_rank, 1, 3)
	_caption = caption
	_start()


## 数え終えるまでの残り（秒）。
func remaining() -> float:
	return maxf(_span - _clock, 0.0) if rank > 0 and _land < 0.0 else 0.0


## 数え終え、しばらく見せてから消える。
func close() -> void:
	_open = false
	if rank > 0 and not _closing:
		_closing = true
		_hold = remaining() + config.tally_hold


## すぐ消す（やり直し・次の戦闘・次のターン）。
func clear() -> void:
	_open = false
	total = 0
	rank = 0
	_shown = 0.0
	_digits = 0
	_enter.clear()
	_chips.clear()
	_closing = false
	_hold = 0.0
	_land = -1.0
	_size = 0.0
	queue_redraw()


func _raise(amount: int) -> void:
	var before := rank
	rank = 1
	for i in config.tally_steps.size():
		if total >= _line * config.tally_steps[i]:
			rank = i + 2
	if before > 0:
		_chips.append({"text": "+%d" % amount, "t": 0.0})
	if rank > before:
		AudioManager.play(&"glow", -8.0 + 2.0 * rank, 0.9 + 0.12 * rank)
	_start()


func _start() -> void:
	_from = _shown
	_clock = 0.0
	_span = config.tally_count_time[clampi(rank - 1, 0, config.tally_count_time.size() - 1)]
	_land = -1.0


func _process(_delta: float) -> void:
	if _warm > 0:
		_warm -= 1
		queue_redraw()
		return
	if rank == 0:
		return
	var delta := get_process_delta_time() / maxf(Engine.time_scale, 0.01)
	if _land < 0.0:
		_clock = _span if fast.is_valid() and fast.call() else _clock + delta
		var k := clampf(_clock / maxf(_span, 0.001), 0.0, 1.0)
		_shown = lerpf(_from, total, 1.0 - pow(1.0 - k, 2.4))
		_tick -= delta
		if _tick <= 0.0 and k < 0.92:
			_tick = TICK_GAP
			AudioManager.play(&"resonance_tick", -14.0, 0.9 + 0.7 * k)
		if k >= 1.0:
			_shown = total
			_land = 0.0
	else:
		_land += delta
	var digits := str(int(_shown)).length()
	while _enter.size() < digits:
		_enter.append(0.0)
	_digits = digits
	for i in _enter.size():
		_enter[i] += delta
	for c in _chips:
		c.t += delta
	while not _chips.is_empty() and _chips[0].t > CHIP_TIME:
		_chips.pop_front()
	_size = lerpf(_size, config.tally_size[clampi(rank - 1, 0, config.tally_size.size() - 1)], 1.0 - exp(-14.0 * delta))
	if _closing:
		_hold -= delta
		if _hold < -FADE:
			clear()
			return
	queue_redraw()


func _draw() -> void:
	if _warm > 0:
		modulate.a = 0.004
		for i in 11:
			_glyph("0123456789+"[i], Vector2(200 + 100 * i, 300), 1.0)
		return
	if rank == 0:
		return
	modulate.a = clampf(1.0 + _hold / FADE, 0.0, 1.0)
	var text := str(int(_shown))
	var step := 0.0
	for d in 10:
		step = maxf(step, _font.get_string_size(str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	var k := _size * FxSettings.damage_number_scale
	step *= k
	var width := step * _digits
	var center := Vector2(minf(size.x - config.tally_offset.x, size.x - 70.0 - width * 0.5), size.y - config.tally_offset.y)
	var tall := FONT_SIZE * 0.75 * k
	_mat.set_shader_parameter("speed", 0.12 if FxSettings.reduce_flashing else 0.30 + 0.15 * rank)
	_mat.set_shader_parameter("top", (center.y - tall * 0.5) / size.y)
	_mat.set_shader_parameter("bottom", (center.y + tall * 0.5) / size.y)
	for i in _digits:
		var place := _digits - 1 - i
		# 新しい桁は上から落ちてくる。数え終えると、左から順に跳ねる
		var drop := clampf(_enter[place] / 0.16, 0.0, 1.0)
		var hop := 0.0
		if _land >= 0.0:
			var t := (_land - 0.045 * i) / 0.26
			if t > 0.0 and t < 1.0:
				hop = sin(t * PI)
		var at := center + Vector2(-width * 0.5 + step * (i + 0.5), -0.55 * tall * (1.0 - drop) * (1.0 - drop) - 0.16 * tall * hop)
		_glyph(text[i], at, k * (1.0 + 0.10 * hop))
	draw_set_transform(Vector2.ZERO)
	var note := _font.get_string_size(_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 26)
	var line := Vector2(center.x - note.x * 0.5, center.y + tall * 0.5 + 52.0)
	draw_string_outline(_font, line, _caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 10, _tone(EDGE))
	draw_string(_font, line, _caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, _tone(RIM))
	for c in _chips:
		var t: float = c.t / CHIP_TIME
		_word(c.text, center + Vector2(0, -tall * 0.5 - 30.0 - CHIP_DROP * (1.0 - t * t)), 0.42 * k, 1.0 - 0.7 * t * t)


## 1 文字を、中心を合わせて描く。外から、にじむ虹・濃い縁・白い縁・虹の字。
func _glyph(ch: String, at: Vector2, k: float, alpha: float = 1.0) -> void:
	var s := _font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var base := Vector2(-s.x * 0.5, FONT_SIZE * 0.375)
	draw_set_transform(at, 0.0, Vector2.ONE * k)
	draw_string_outline(_font, base, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 56, Color(1, 1, 1, 0.10 * rank * alpha))
	draw_string_outline(_font, base, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 34, _tone(EDGE, alpha))
	draw_string_outline(_font, base, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 14, _tone(RIM, alpha))
	draw_string(_font, base, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(1, 1, 1, alpha))


func _word(text: String, center: Vector2, k: float, alpha: float) -> void:
	var x := -_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x * 0.5
	for ch in text:
		var w := _font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		_glyph(ch, center + Vector2((x + w * 0.5) * k, 0), k, alpha)
		x += w


func _tone(c: Color, alpha: float = 1.0) -> Color:
	return Color(c, alpha)
