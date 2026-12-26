class_name SecretUnlock
extends Control
## パスワードが合ってから、坂井孝信が落ちてくるまでの演出（D-124）。SecretEntrance の先頭で流れる。
## キボウ → 希望 → 文字の壁 → 封印の石板が裏返る → 真っ白な画面にセリフ → 虹色。
## 時刻は SecretEntrance から advance(u) で受け取る。流れは人間が渡した動画に合わせ、絵と文字はこのゲームのもの。

const LENGTH := 9.4
const KANJI := 0.30
const WALL := 1.25
const SEAL := 2.05
const OPEN := 3.75
const WHITE := 4.25
const LINE_2 := 6.45
const RAINBOW := 7.45
## 登場するときのセリフ（人間の指定）。[文字, 出る時刻, 大きさ, 位置（画面に対する割合）]
const LINES := [
	["足音？", 4.55, 230, Vector2(0.27, 0.27)],
	["聞こえなかったぜ！", 5.15, 150, Vector2(0.60, 0.66)],
]
const LAST: Array[String] = ["ゲーム用のイコライザー", "じゃないからな！"]
const GLYPHS := "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン0123456789"
const TEAL := Color(0.30, 0.95, 0.80)
const PAPER := Color(0.97, 0.965, 0.95)

var _u := -1.0
var _linear := false
var _ground: ColorRect
var _tiles: ColorRect
var _wall: Control
var _pass: Control
var _kana: Label
var _kanji: Label
var _seal: Label
var _words: Array[Label] = []
var _last: Array[Label] = []
var _flash: ColorRect


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_linear = RenderInfo.linear_canvas(get_viewport())
	_ground = _cover(Color(0.03, 0.01, 0.02))
	_tiles = _cover(Color.WHITE)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/seal_tiles.gdshader")
	m.set_shader_parameter("linear_out", _linear)
	_tiles.material = m
	_wall = Control.new()
	_wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wall)
	_wall.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wall.draw.connect(_draw_wall)
	# PasswordScreen と同じ場所・大きさで始め、そのまま寄る
	_pass = Control.new()
	_pass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pass)
	_pass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ink(_pass, "PASSWORD", 170, Vector2(0.5, 0.134), true, 14)
	_kana = _ink(_pass, "キ ボ ウ", 150, Vector2(0.5, 0.31), true, 14)
	_kanji = _ink(_pass, "希望", 250, Vector2(0.5, 0.36), true, 20)
	_seal = _ink(self, "封印", 260, Vector2(0.5, 0.5), false, 34)
	for l: Array in LINES:
		_words.append(_ink(self, l[0], l[2], l[3], false, 0))
	for i in LAST.size():
		_last.append(_ink(self, LAST[i], 130, Vector2(0.5, 0.40 + 0.19 * i), false, 0))
	for l: Label in _words + _last:
		(l.material as ShaderMaterial).set_shader_parameter("dark", 1.0)
	_flash = _cover(Color(1, 1, 1, 0))
	advance(0.0)


func _cover(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


func _ink(parent: Control, text: String, font_size: int, at: Vector2, sans: bool, outline: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", GameTheme.sans(true) if sans else GameTheme.serif())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var half := Vector2(font_size * (text.length() + 1) * 0.5, font_size * 0.75)
	l.anchor_left = at.x
	l.anchor_right = at.x
	l.anchor_top = at.y
	l.anchor_bottom = at.y
	l.offset_left = -half.x
	l.offset_right = half.x
	l.offset_top = -half.y
	l.offset_bottom = half.y
	l.pivot_offset = half
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/entrance_letter.gdshader")
	m.set_shader_parameter("height", font_size * 1.5)
	m.set_shader_parameter("linear_out", _linear)
	l.material = m
	parent.add_child(l)
	return l


# ---------------------------------------------------------------- 進行

func _crossed(before: float, time: float) -> bool:
	return before < time and _u >= time


func advance(u: float) -> void:
	var before := _u
	_u = u
	_sounds(before)
	# キボウ → 希望
	_pass.visible = u < WALL
	_kana.visible = u < KANJI
	_kanji.visible = u >= KANJI
	_pass.pivot_offset = Vector2(size.x * 0.5, size.y * 0.33)
	_pass.scale = Vector2.ONE * (1.0 + 0.25 * _ease(u, 0.0, KANJI) + 0.45 * _ease(u, KANJI, 0.12) + 0.10 * clampf(u - KANJI, 0.0, 1.0))
	_param(_kanji, "heat", 1.0 - _ease(u, KANJI, 0.35))
	# 文字の壁
	_wall.visible = u >= WALL and u < SEAL
	if _wall.visible:
		_wall.queue_redraw()
	# 封印の石板
	_tiles.visible = u >= SEAL and u < WHITE + 0.02
	var m := _tiles.material as ShaderMaterial
	m.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	m.set_shader_parameter("progress", clampf((u - SEAL - 0.30) / 1.25, 0.0, 1.0))
	m.set_shader_parameter("zoom", 1.0 + 0.16 * (u - SEAL))
	m.set_shader_parameter("glow", clampf((u - OPEN - 0.05) / 0.4, 0.0, 1.0) * _bright() * 1.6)
	_seal.visible = _tiles.visible and (u < SEAL + 0.55 or u >= OPEN - 0.15)
	_seal.text = "封印" if u < OPEN - 0.15 else "解除"
	var hit := SEAL if u < OPEN - 0.15 else OPEN - 0.15
	_seal.scale = Vector2.ONE * lerpf(2.2, 1.0, _ease(u, hit, 0.10))
	_param(_seal, "heat", 1.0 - _ease(u, hit, 0.4))
	# 真っ白な画面。奥に、かすかに本人が見える
	_ground.color = Color(0.03, 0.01, 0.02) if u < WHITE else Color(PAPER * _bright(), 0.92 - 0.14 * _ease(u, WHITE, 1.5))
	for i in LINES.size():
		var t: float = LINES[i][1]
		_words[i].visible = u >= t and u < LINE_2
		_words[i].modulate.a = _ease(u, t, 0.12)
		_words[i].scale = Vector2.ONE * (lerpf(1.35, 1.0, _ease(u, t, 0.14)) + 0.03 * maxf(u - t, 0.0))
	for l in _last:
		l.visible = u >= LINE_2 + 0.15
		l.modulate.a = _ease(u, LINE_2 + 0.15, 0.2)
		l.scale = Vector2.ONE * (1.0 + 0.10 * (1.0 - _ease(u, RAINBOW, 0.3)) * float(u >= RAINBOW) + 0.012 * (u - LINE_2))
		_param(l, "dark", 1.0 if u < RAINBOW else 0.0)
		_param(l, "deep", 1.0)
		_param(l, "rainbow", 1.0)
	_flash.color.a = FxSettings.flash_amount(0.8) * maxf(_pulse(u, KANJI, 0.25), maxf(_pulse(u, SEAL, 0.2), _pulse(u, RAINBOW, 0.3)))


func _sounds(before: float) -> void:
	if _crossed(before, KANJI):
		AudioManager.play(&"battle_smash")
		AudioManager.play(&"core_ring", -2.0, 0.8)
	for i in 10:
		if _crossed(before, WALL + 0.08 * i):
			AudioManager.play(&"resonance_tick", -3.0, 1.0 + 0.05 * i)
	if _crossed(before, SEAL):
		AudioManager.play(&"battle_guard_up")
	for i in 9:
		if _crossed(before, SEAL + 0.35 + 0.13 * i):
			AudioManager.play(&"stop_crystal", -3.0, 0.8 + 0.07 * i)
	if _crossed(before, OPEN - 0.15):
		AudioManager.play(&"release_start")
	for l: Array in LINES:
		if _crossed(before, l[1]):
			AudioManager.play(&"heartbeat")
	if _crossed(before, LINE_2 + 0.15):
		AudioManager.play(&"heartbeat")
	if _crossed(before, RAINBOW):
		AudioManager.play(&"rainbow_stop")


## 点滅軽減のときは、白い画面もまぶしくしない。
func _bright() -> float:
	return 0.62 + 0.38 * FxSettings.flash_amount(1.0)


func _ease(u: float, from: float, seconds: float) -> float:
	var k := clampf((u - from) / seconds, 0.0, 1.0)
	return 1.0 - (1.0 - k) * (1.0 - k)


func _pulse(u: float, at: float, seconds: float) -> float:
	return 0.0 if u < at else clampf(1.0 - (u - at) / seconds, 0.0, 1.0)


func _param(l: Label, key: String, v: float) -> void:
	(l.material as ShaderMaterial).set_shader_parameter(key, v)


## 流れ落ちる文字の壁。字は時刻から決まる（乱数は使わない）。
func _draw_wall() -> void:
	var font := GameTheme.sans(true)
	var step := Vector2(48, 45)
	var t := _u - WALL
	var frame := int(t * 24.0)
	for x in ceili(_wall.size.x / step.x):
		var speed := 26.0 + 18.0 * absf(sin(x * 12.9898))
		var head := t * speed + 9.0 * absf(sin(x * 4.1414)) - 4.0
		for y in ceili(_wall.size.y / step.y) + 1:
			if y > head:
				break
			var n := absi(x * 7919 + y * 104729 + (frame if (x + y) % 3 == 0 else 0) * 31) % GLYPHS.length()
			var near := clampf(1.0 - (head - y) / 5.0, 0.0, 1.0)
			_wall.draw_string(font, Vector2(x * step.x + 6, (y + 0.85) * step.y), GLYPHS[n], HORIZONTAL_ALIGNMENT_LEFT, -1, 38,
					TEAL.lerp(Color.WHITE, near) * Color(1, 1, 1, 0.45 + 0.55 * near))
