class_name SecretEntrance
extends SceneView3D
## パスワードのあとの登場シーン（D-121）。SecretUnlock（希望・封印・セリフ）のあと、暗い祭壇に落ちてきて、銃を構えて撃ち、名前が 1 文字ずつ打ち込まれる。
## 見た目だけ。何か押すと飛ばせる。終わると finished。

signal finished

const HEIGHT := 1.75
const LENGTH := 13.5
const NAME := "坂井孝信"
## 文字の中心（画面の幅に対する割合）。人物の左右に 2 文字ずつ。
const LETTER_X := [0.105, 0.275, 0.725, 0.895]
const LETTER := 300
const GOLD := Color(1.0, 0.72, 0.28)
## 押しても飛ばさない時間（決定のボタンを押し直しても、すぐに終わらないように）。
const GUARD := 0.7
## 時刻の順のカメラ: [始まり, 位置の始め, 位置の終わり, 見る点の始め, 見る点の終わり, 画角]
const SHOTS := [
	[-SecretUnlock.LENGTH, Vector3(0.55, 1.42, 2.3), Vector3(0.30, 1.42, 1.9), Vector3(0.0, 1.30, 0.0), Vector3(0.0, 1.34, 0.0), 34.0],
	[0.0, Vector3(0.0, 0.5, 7.4), Vector3(0.0, 0.7, 6.4), Vector3(0.0, 2.4, 0.0), Vector3(0.0, 1.6, 0.0), 44.0],
	[2.35, Vector3(0.0, 0.7, 5.6), Vector3(0.0, 0.8, 4.9), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.95, 0.0), 40.0],
	[3.7, Vector3(0.95, 0.16, 1.55), Vector3(0.55, 0.18, 1.60), Vector3(0.0, 0.20, 0.0), Vector3(0.0, 0.24, 0.0), 26.0],
	[4.5, Vector3(-1.85, 1.12, 1.25), Vector3(-1.75, 1.16, 0.75), Vector3(0.0, 1.10, 0.62), Vector3(0.0, 1.10, 0.42), 34.0],
	[5.5, Vector3(0.95, 1.38, 1.65), Vector3(0.62, 1.40, 1.72), Vector3(0.0, 1.40, 0.0), Vector3(0.0, 1.42, 0.0), 30.0],
	[6.5, Vector3(0.75, 0.75, 3.1), Vector3(0.62, 0.72, 2.7), Vector3(0.0, 1.10, 0.0), Vector3(0.0, 1.12, 0.0), 44.0],
	[8.45, Vector3(0.0, 0.62, 4.1), Vector3(0.0, 0.74, 3.65), Vector3(0.0, 1.00, 0.0), Vector3(0.0, 0.94, 0.0), 36.0],
]

var hero: PlayerCharacter3D
## 0 で落ちてくる場面が始まる。それまでは SecretUnlock。
var _t := -SecretUnlock.LENGTH
var _cues: Array = []   # [時刻, Callable]。時刻の順
var _fx: Node3D
var _cam: Camera3D
var _key: SpotLight3D
var _rim: OmniLight3D
var _shake := 0.0
var _letters: Array[Label] = []
var _lines: ColorRect
var _white: ColorRect
var _black: ColorRect
var _band: Label
var _unlock: SecretUnlock
var _done := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	setup_view()
	_build_world()
	_build_front()
	FigureLook.set_studio(0.10)
	AudioManager.pause_bgm(0.25)
	_plan()
	_aim_camera(_t)


func _exit_tree() -> void:
	FigureLook.set_studio(1.0)


# ---------------------------------------------------------------- 組み立て

func _build_world() -> void:
	var world := Node3D.new()
	_vp.add_child(world)
	var env := Environment.new()
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 7.0
	env.fog_depth_end = 26.0
	env.fog_density = 0.9
	PropLib.gloom(env, Color(0.30, 0.42, 0.62), Color(0.04, 0.09, 0.12), 0.60)
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	_cam = Camera3D.new()
	world.add_child(_cam)
	_cam.current = true
	var tiles: Array[Transform3D] = []
	for x in 3:
		for z in 3:
			tiles.append(PropLib.at(Vector3(-8.0 + 8.0 * x, 0, 8.0 - 8.0 * z)))
	PropLib.scatter(world, &"floor_tile", tiles)
	for i in 5:
		PropLib.place(world, &"wall_arch", Vector3(-12.8 + 6.4 * i, 0, -8.5), 0.0, 1.35)
	for side: float in [-1.0, 1.0]:
		PropLib.place(world, &"pillar_glyph", Vector3(3.3 * side, 0, -3.4), 0.0, 1.2)
		PropLib.place(world, &"crystal_purple" if side > 0 else &"crystal_teal", Vector3(4.6 * side, 0, -2.0), 30.0 * side, 1.0)
		var at := Vector3(2.5 * side, 0, -2.0)
		PropLib.place(world, &"brazier", at, 0.0, 0.9)
		PropLib.flame(world, at + Vector3(0, 1.04, 0), 0.5)
		PropLib.omni(world, PropLib.WARM, 1.2, at + Vector3(0, 1.7, 0.4), 4.5)
	PropLib.motes(world, 40, Vector3(0, 2.0, 0), Vector3(4, 2.0, 3.0), Color(1.0, 0.80, 0.45, 0.5), 0.04)
	_key = SpotLight3D.new()
	_key.position = Vector3(1.2, 4.6, 3.6)
	_key.light_color = Color(1.0, 0.92, 0.80)
	_key.light_energy = 0.0
	_key.spot_range = 10.0
	_key.spot_angle = 26.0
	_key.shadow_enabled = true
	world.add_child(_key)
	_key.look_at(Vector3(0, 0.9, 0), Vector3.UP)
	_rim = PropLib.omni(world, GOLD, 0.0, Vector3(0, 1.7, -1.5), 4.0)
	_rim.light_specular = 0.0   # 黒い髪が白く飛ばないように
	_fx = Node3D.new()
	world.add_child(_fx)
	hero = (load(PlayerCharacter3D.SCENE) as PackedScene).instantiate()
	hero.follows_selection = false
	hero.data = load(PlayerCharacter3D.ROSTER[-1])
	hero.height = HEIGHT
	world.add_child(hero)
	hero.hold_own()
	hero.visible = false


func _build_front() -> void:
	var linear := RenderInfo.linear_canvas(get_viewport())
	_lines = _cover(Color.WHITE)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/entrance_lines.gdshader")
	m.set_shader_parameter("linear_out", linear)
	_lines.material = m
	for i in NAME.length():
		var l := Label.new()
		l.text = NAME[i]
		l.add_theme_font_override("font", GameTheme.serif())
		l.add_theme_font_size_override("font_size", LETTER)
		l.add_theme_color_override("font_color", Color.WHITE)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 34)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.anchor_left = LETTER_X[i]
		l.anchor_right = LETTER_X[i]
		l.anchor_top = 0.46
		l.anchor_bottom = 0.46
		l.offset_left = -LETTER * 0.6
		l.offset_right = LETTER * 0.6
		l.offset_top = -LETTER * 0.75
		l.offset_bottom = LETTER * 0.75
		l.pivot_offset = Vector2(LETTER * 0.6, LETTER * 0.75)
		var lm := ShaderMaterial.new()
		lm.shader = load("res://shaders/entrance_letter.gdshader")
		lm.set_shader_parameter("height", LETTER * 1.5)
		lm.set_shader_parameter("linear_out", linear)
		l.material = lm
		l.visible = false
		add_child(l)
		_letters.append(l)
	_band = Label.new()
	_band.text = "隠しキャラ　参戦！"
	_band.add_theme_font_override("font", GameTheme.serif())
	_band.add_theme_font_size_override("font_size", 78)
	_band.add_theme_color_override("font_color", GameTheme.HILITE)
	_band.add_theme_color_override("font_outline_color", Color(0.10, 0.02, 0.01))
	_band.add_theme_constant_override("outline_size", 20)
	_band.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.anchor_right = 1.0
	_band.anchor_top = 0.80
	_band.anchor_bottom = 0.80
	_band.modulate.a = 0.0
	add_child(_band)
	_white = _cover(Color(1.0, 0.95, 0.82, 0.0))
	for y: float in [0.0, 1.0]:   # 映画の黒帯
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if y == 0.0 else 0.92
		bar.anchor_bottom = 0.08 if y == 0.0 else 1.0
		add_child(bar)
	_black = _cover(Color.BLACK)
	_unlock = SecretUnlock.new()
	add_child(_unlock)


func _cover(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.color = color
	add_child(r)
	return r


# ---------------------------------------------------------------- 時刻表

func _plan() -> void:
	# 白い画面の奥に、本人をうっすら見せる → 暗転
	_at(SecretUnlock.WHITE - SecretUnlock.LENGTH - 0.2, func() -> void:
		hero.visible = true
		hero.play_battle(&"gun_stance", 0.0)
		FigureLook.set_studio(1.0)
		_key.light_energy = 4.0
		_black.color.a = 0.0)
	_at(0.0, func() -> void:
		hero.visible = false
		FigureLook.set_studio(0.10)
		_key.light_energy = 0.0
		_black.color.a = 1.0
		_unlock.queue_free()
		_unlock = null)
	_at(0.10, func() -> void:
		AudioManager.play(&"altar_awaken")
		create_tween().tween_property(_black, "color:a", 0.0, 0.7))
	# 祭壇が目を覚ます
	_at(0.45, func() -> void:
		UltimateFx.sigil(_fx, Vector3(0, 0.04, 0), 2.3, GOLD, 2.2, Vector3.UP, 0.4)
		BattleVfx.gather(_fx, Vector3(0, 1.0, 0), 3.0, 90, GOLD, 1.1)
		BattleVfx.motes(_fx, Vector3.ZERO, 2.4, 60, GOLD, 1.6, 2.4))
	_at(0.9, func() -> void: AudioManager.play(&"battle_charge", -4.0))
	_at(1.35, func() -> void:
		AudioManager.play(&"meteor_fall", -3.0)
		BattleVfx.column(_fx, Vector3.ZERO, 0.8, 12.0, GOLD, 1.0, 0.8))
	# 落ちてくる
	_at(1.95, func() -> void:
		hero.visible = true
		hero.position = Vector3(0, 9.0, 0)
		hero.play_battle(&"dive", 0.0)
		create_tween().tween_property(hero, "position:y", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN))
	_at(2.17, _land)
	# 逆光の影 → 足もと → 銃 → 顔
	_at(3.0, func() -> void:
		hero.play_battle(&"gun_stance", 0.25)
		create_tween().tween_property(_rim, "light_energy", 3.2, 0.6))
	_at(3.7, func() -> void:
		AudioManager.play(&"core_ring", -3.0)
		_light_up(0.55))
	_at(4.5, func() -> void:
		hero.play_battle(&"gun_aim", 0.12)
		AudioManager.play(&"gun_load")
		_light_up(0.75))
	_at(4.95, func() -> void: BattleVfx.star(_fx, _tip(), 1.5, GOLD, 0.35))
	_at(5.5, func() -> void:
		hero.play_battle(&"gun_up", 0.0)
		AudioManager.play(&"core_ring", -1.0, 1.25)
		_light_up(1.0))
	_at(6, func() -> void: BattleVfx.star(_fx, hero.position + Vector3(0.10, 1.44, 0.42), 1.0, Color.WHITE, 0.4))
	# こちらへ向けて連射
	_at(6.5, func() -> void: hero.play_battle(&"gun_aim", 0.05))
	for i in 24:
		_at(6.85 + 0.06 * i, _fire.bind(i))
	_at(8.3, func() -> void:
		AudioManager.play(&"gun_shells", -3.0)
		_fade_lines(0.0, 0.1))
	# 名前を 1 文字ずつ打ち込む
	_at(8.45, func() -> void: hero.play_battle(&"gun_stance", 0.1))
	for i in NAME.length():
		_at(8.65 + 0.42 * i, _stamp.bind(i))
	_at(10.35, _finale)
	_at(LENGTH - 0.55, func() -> void: create_tween().tween_property(_black, "color:a", 1.0, 0.5))
	_at(LENGTH, _finish)
	_cues.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _at(time: float, what: Callable) -> void:
	_cues.append([time, what])


func _land() -> void:
	hero.position = Vector3.ZERO
	hero.play_battle(&"land", 0.0)
	UltimateFx.impact(_fx, Vector3.ZERO, 1.6, true)
	BattleVfx.dust(_fx, Vector3.ZERO, 3.0, 40, Color(0.40, 0.34, 0.28), 1.8, 0.9)
	AudioManager.play(&"meteor_impact")
	_flash(0.75, 0.5)
	_shake = 1.0
	_rim.light_energy = 1.0


func _light_up(level: float) -> void:
	var tw := create_tween().set_parallel()
	tw.tween_method(FigureLook.set_studio, maxf(level - 0.3, 0.1), level, 0.12)
	tw.tween_property(_key, "light_energy", 4.0 * level, 0.12)
	tw.tween_property(_rim, "light_energy", 1.4, 0.3)


func _tip() -> Vector3:
	var gun := hero.socket(&"hand_r").get_child(0) as Node3D
	return gun.global_transform * (gun.get_meta(&"tip") as Vector3)


func _fire(i: int) -> void:
	var rng := FxSettings.rng
	var tip := _tip()
	var to := Vector3(rng.randf_range(-1.6, 2.4), rng.randf_range(0.2, 1.9), 6.0)
	var way := (to - tip).normalized()
	hero.kick(0.9)
	GunFx.muzzle(_fx, tip, way, way.cross(Vector3.UP), 1.0)
	GunFx.tracer(_fx, tip, to, GOLD, 0.07, 1.3)
	AudioManager.play(&"gun_shot", -4.0, rng.randf_range(0.94, 1.06))
	_shake = maxf(_shake, 0.45)
	if i == 0:
		_fade_lines(0.55, 0.08)


func _stamp(i: int) -> void:
	var l := _letters[i]
	var mat := l.material as ShaderMaterial
	l.visible = true
	l.scale = Vector2.ONE * 3.2
	l.rotation = 0.22 * (1.0 if i % 2 == 0 else -1.0)
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(l, "rotation", 0.0, 0.10)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("heat", v), 1.0, 0.0, 0.45)
	AudioManager.play(&"gun_blast", 0.0, 0.92 + 0.06 * i)
	hero.kick(1.5)
	var tip := _tip()
	GunFx.muzzle(_fx, tip, Vector3(0, 0, 1), Vector3.RIGHT, 1.6)
	# 文字の後ろで弾ける
	var at := Vector3((LETTER_X[i] - 0.5) * 5.0, 1.12, -0.6)
	BattleVfx.star(_fx, at, 4.2, GOLD, 0.35, 1.0, 0.08)
	BattleVfx.sparks(_fx, at, Vector3(0, 0.4, 0.6), 60, 9.0, GOLD, 80.0, 0.7)
	BattleVfx.debris(_fx, at, Vector3(0, 0.6, 0.6), 14, 6.0, 0.16, 0.9)
	_flash(0.30, 0.16)
	_shake = 0.85


func _finale() -> void:
	hero.play_battle(&"gun_up", 0.08)
	AudioManager.play(&"full_burst")
	AudioManager.play(&"battle_finale", -4.0)
	_flash(0.9, 0.7)
	_shake = 1.0
	_fade_lines(0.42, 0.1)
	for i in 5:
		var x := -3.6 + 1.8 * i
		BattleVfx.column(_fx, Vector3(x, 0, -2.6), 0.55, 9.0, Color.from_hsv(0.02 + 0.17 * i, 0.55, 1.0), 2.8, 0.8, 0.05 * i)
	UltimateFx.sigil(_fx, Vector3(0, 1.15, -1.0), 1.9, GOLD, 3.4, Vector3.BACK, 0.12)
	BattleRing3D.shockwave(_fx, Vector3.ZERO, 6.0, GOLD, 0.8)
	BattleVfx.motes(_fx, Vector3.ZERO, 3.6, 120, GOLD, 2.6, 2.6)
	for l in _letters:
		var mat := l.material as ShaderMaterial
		create_tween().tween_method(func(v: float) -> void: mat.set_shader_parameter("rainbow", v), 0.0, 1.0, 0.35)
		mat.set_shader_parameter("heat", 0.0)
	_band.pivot_offset = _band.size * 0.5
	_band.scale = Vector2(1.7, 1.7)
	var tw := create_tween().set_parallel()
	tw.tween_property(_band, "modulate:a", 1.0, 0.15).set_delay(0.35)
	tw.tween_property(_band, "scale", Vector2.ONE, 0.22).set_delay(0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _flash(power: float, seconds: float) -> void:
	_white.color.a = FxSettings.flash_amount(power)
	create_tween().tween_property(_white, "color:a", 0.0, seconds)


func _fade_lines(to: float, seconds: float) -> void:
	var m := _lines.material as ShaderMaterial
	var from: float = m.get_shader_parameter("strength") if m.get_shader_parameter("strength") != null else 0.0
	create_tween().tween_method(func(v: float) -> void: m.set_shader_parameter("strength", v), from, FxSettings.flash_amount(to), seconds)


# ---------------------------------------------------------------- 進行

func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if _unlock != null:
		_unlock.advance(_t + SecretUnlock.LENGTH)
	while not _cues.is_empty() and _cues[0][0] <= _t:
		(_cues.pop_front()[1] as Callable).call()
		if _done:
			return
	_shake = move_toward(_shake, 0.0, delta * 1.9)
	_aim_camera(_t)


func _aim_camera(t: float) -> void:
	var n := 0
	while n + 1 < SHOTS.size() and SHOTS[n + 1][0] <= t:
		n += 1
	var s: Array = SHOTS[n]
	var end: float = SHOTS[n + 1][0] if n + 1 < SHOTS.size() else LENGTH
	var k := clampf((t - s[0]) / (end - s[0]), 0.0, 1.0)
	k = 1.0 - (1.0 - k) * (1.0 - k)
	var amount := _shake * _shake * FxSettings.shake_amount(0.10)
	var off := Vector3(sin(t * 71.0), cos(t * 93.0), 0) * amount
	_cam.fov = s[5]
	_cam.position = (s[1] as Vector3).lerp(s[2], k) + off
	_cam.look_at((s[3] as Vector3).lerp(s[4], k) + off * 0.5, Vector3.UP)


## 飛ばす。
func skip() -> void:
	_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	AudioManager.restore_bgm()
	finished.emit()


## 出ている間の操作は、ここで全部止める（後ろのタイトルを動かさない）。
func _input(event: InputEvent) -> void:
	var press := (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) and event.is_pressed()
	if not press:
		return
	get_viewport().set_input_as_handled()
	if _t + SecretUnlock.LENGTH >= GUARD and not event.is_echo():
		skip()
