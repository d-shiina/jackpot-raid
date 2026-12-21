class_name WinFx
extends Node
## 当たったときの気持ちよさを作る演出（見せ方だけ。結果には一切関与しない）。
## main_3d.gd が、SlotGame の確定済みの結果を渡して呼ぶ。入力は待たせない（決まり 9）。
## リールが回っている間に出すのは、リールを隠さない位置の文字と、周囲の明るさ・音だけ。

## 強さの段階。0 ハズレ / 1 小当たり / 2 大当たり級の一撃（複数ライン・高倍率） / 3 大当たり（赤 7）
enum Tier { NONE, HIT, BIG, JACKPOT }

## 見せ方の調整値（結果には効かない）。
@export var big_damage: int = 25          # これ以上のダメージは「BIG」扱い
@export var hit_stop_hit: float = 0.05     # ヒットストップの長さ（秒）
@export var hit_stop_big: float = 0.11
@export var hit_stop_jackpot: float = 0.30
@export var count_up_time: float = 0.45    # ダメージ数字が数え上がる時間
@export var banner_y: float = 0.27        # バナーの高さ（画面高に対する比。リールより上）

const SYMBOL_COLOR := {
	&"sword": Color(0.55, 1.0, 0.75), &"shield": Color(0.55, 0.75, 1.0), &"heart": Color(1.0, 0.55, 0.6),
	&"bolt": Color(1.0, 0.9, 0.35), &"skull": Color(0.8, 0.6, 1.0), &"gem": Color(0.4, 1.0, 0.95),
	&"seven": Color(1.0, 0.45, 0.3), &"wild": Color(1.0, 0.85, 0.5),
}

var stage: SlotStage3D
var layer: CanvasLayer

var _reach_on := false
## 真なら、大当たりの解放を短く切り上げる（直後に RUSH 突入の演出が続くとき。呼び出し側が on_result の前に立てる）。
var jackpot_brief := false
var _beat := 0.0
var _beat_len := 0.8
var _banner: Label
var _banner_tween: Tween
var _count_label: Label
var _count_tween: Tween
var _jackpot_tween: Tween
var _confetti: CPUParticles2D
var _hue := 0.0
var _rainbow := false


func setup(p_stage: SlotStage3D) -> void:
	stage = p_stage
	layer = CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	_banner = _make_label(96)
	_banner.visible = false
	layer.add_child(_banner)
	_count_label = _make_label(110)
	_count_label.visible = false
	layer.add_child(_count_label)
	# よく使う音を先に作っておく（最初の当たりで引っかからないように）
	for id: StringName in [&"win", &"win_big", &"perfect", &"reach", &"jackpot", &"count", &"hit", &"impact"]:
		AudioManager.get_stream(id)


func _process(delta: float) -> void:
	if _reach_on:
		_beat += delta
		if _beat >= _beat_len:
			_beat -= _beat_len
			stage.cabinet.flash_gems(0.9)
			stage.backdrop.set_lanterns(0.55)
			create_tween().set_ignore_time_scale(true).tween_callback(func() -> void:
				if _reach_on:
					stage.backdrop.set_lanterns(0.40)).set_delay(0.12)
	if _rainbow and _banner.visible:
		_hue = fmod(_hue + delta * 1.4, 1.0)
		_banner.add_theme_color_override("font_color", Color.from_hsv(_hue, 0.55, 1.0) * 1.25)


## レバーを引いた: 前のゲームの余韻を片付ける。
func on_lever() -> void:
	set_reach(false)


## 1 本止まるたびの目押し評価。at はその列の上の画面座標。
func on_grade(reel: int, grade: String) -> void:
	if grade == "GREAT":
		AudioManager.play(&"aim_good", -2.0)
	elif grade == "GOOD":
		AudioManager.play(&"aim_good", -8.0)
	# MISS は毎回の停止で鳴ると煩わしいので、狙いを外したとき（リーチ中）だけ鳴らす
	elif grade == "MISS" and _reach_on:
		AudioManager.play(&"aim_miss", -4.0)
	if grade != "PERFECT":
		return
	var cab := stage.cabinet
	AudioManager.play(&"aim_perfect", -2.0)
	cab.flash_gems(0.8)
	SparkBurst3D.spawn(stage.fx_layer, cab.cell_position(reel, 0) + Vector3(0, 0, 0.12), 0.7, 0.5, Color(1.0, 0.9, 0.45))


## テンパイ（大当たり絵柄が 2 本そろって、残り 1 本が回っている）。リールは隠さない。
func set_reach(on: bool) -> void:
	if on == _reach_on:
		return
	_reach_on = on
	if on:
		AudioManager.play(&"reach", -3.0)
		AudioManager.duck_bgm(-10.0, 0.2)
		stage.backdrop.set_lanterns(0.45)
		stage.cabinet.flash_gems(1.2)
		# 鼓動の音に合わせて、筐体の光を脈打たせる（リールは暗くしない）
		var hb := AudioManager.get_stream(&"heartbeat")
		_beat_len = hb.get_length() if hb and hb.get_length() > 0.2 else 0.8
		_beat = 0.0
		AudioManager.start_loop(&"heartbeat", -4.0, 0.05)
		_show_banner("リーチ！", Color(1.0, 0.5, 0.35), 72, 30.0, false)
	else:
		stage.backdrop.set_lanterns(1.0)
		AudioManager.stop_loop(&"heartbeat", 0.05)
		AudioManager.restore_bgm(0.4)
		if _banner.text == "リーチ！":
			_hide_banner(0.15)


## 回転の結果。result は SlotGame.turn_resolved のもの（確定済み）。
func on_result(result: Dictionary) -> Tier:
	set_reach(false)
	var wins: Array = result.wins
	var dealt := 0
	var blocked := 0
	var healed := 0
	var gems := 0
	for e: Dictionary in result.player_events:
		match e.type:
			&"damage_enemy": dealt += e.amount
			&"block": blocked += e.amount
			&"heal": healed += e.amount
			&"gem": gems += e.amount
	var tier := Tier.NONE
	if result.jackpot:
		tier = Tier.JACKPOT
	elif not wins.is_empty():
		tier = Tier.BIG if (wins.size() >= 2 or dealt >= big_damage or result.grade_name == "PERFECT") else Tier.HIT
	if tier == Tier.NONE:
		return tier
	var cab := stage.cabinet
	var color: Color = SYMBOL_COLOR.get(wins[0].symbol, Color(1.0, 0.9, 0.6))
	# 成立した絵柄の位置で火花
	for w: Dictionary in wins:
		var payline: Payline = cab.config.paylines[w.line]
		var c: Color = SYMBOL_COLOR.get(w.symbol, color)
		for r in cab.reel_views.size():
			SparkBurst3D.spawn(stage.fx_layer, cab.cell_position(r, payline.rows[r]) + Vector3(0, 0, 0.15),
					0.5 + 0.35 * tier, 0.55 + 0.15 * tier, c)
	match tier:
		Tier.HIT:
			AudioManager.play(&"win")
			AudioManager.play(&"hit", -6.0)
			stage.flash.flash(color, 0.16, 0.25)
			stage.camera.slow_motion(0.05, hit_stop_hit, 0.0)
			cab.flash_gems(1.0)
		Tier.BIG:
			AudioManager.play(&"win_big")
			AudioManager.play(&"impact", -3.0)
			stage.flash.flash(color.lerp(Color.WHITE, 0.4), 0.38, 0.4)
			stage.camera.slow_motion(0.04, hit_stop_big, 0.02)
			stage.camera.shake(0.55, 0.35)
			cab.flash_gems(1.6)
			var text := "%d LINES!" % wins.size() if wins.size() >= 2 else ("PERFECT HIT!" if result.grade_name == "PERFECT" else "BIG HIT!")
			_show_banner(text, color.lerp(Color.WHITE, 0.25), 92, 1.1, false)
		Tier.JACKPOT:
			_play_jackpot()
	# 数字: 与ダメージは数え上げ、それ以外は短く出す
	if dealt > 0:
		_count_up(dealt, tier, color)
	elif blocked > 0:
		_pop_text("ブロック +%d" % blocked, SYMBOL_COLOR[&"shield"])
	elif healed > 0:
		_pop_text("回復 +%d" % healed, SYMBOL_COLOR[&"heart"])
	elif gems > 0:
		_pop_text("倍率アップ！", SYMBOL_COLOR[&"gem"])
	return tier


## 大当たり: 確定音（jackpot_confirm）の拍に合わせて「無音 → 衝撃 → 3 段の上昇 → 解放」を見せる。
## 0.00 第三停止（周囲が落ちる）/ 0.15 衝撃 / 0.23・0.35・0.50 左中右の 7 が順に強く光る / 0.65 解放（光・文字・紙吹雪）。
## jackpot_brief が真なら（このあと RUSH 突入の演出が続く）、解放を短く切り上げて次へ渡す。
func _play_jackpot() -> void:
	var cab := stage.cabinet
	if _jackpot_tween:
		_jackpot_tween.kill()
	var brief := jackpot_brief
	AudioManager.play(&"jackpot_confirm")
	# 0.00 溜め: 光も文字も出さず、周囲だけを落として止める
	stage.backdrop.set_lanterns(0.25)
	stage.camera.slow_motion(0.03, 0.12, 0.02)
	_jackpot_tween = create_tween().set_ignore_time_scale(true)
	_jackpot_tween.tween_interval(0.15)
	# 0.15 衝撃
	_jackpot_tween.tween_callback(func() -> void:
		stage.backdrop.set_lanterns(0.6)
		stage.camera.shake(0.6, 0.25)
		cab.flash_gems(1.0))
	_jackpot_tween.tween_interval(0.08)
	# 0.23 / 0.35 / 0.50 上昇: 左 → 中 → 右の順に、火花と画角を 1 段ずつ強める
	var waits := [0.12, 0.15, 0.15]
	for i in 3:
		_jackpot_tween.tween_callback(func() -> void:
			SparkBurst3D.spawn(stage.fx_layer, cab.cell_position(i, 0) + Vector3(0, 0, 0.18), 0.7 + 0.35 * i, 0.5, Color(1.0, 0.85 - 0.1 * i, 0.4))
			cab.flash_gems(1.0 + 0.4 * i)
			stage.backdrop.set_lanterns(0.6 + 0.2 * i)
			stage.camera.zoom_to(stage.camera.home_fov - 1.6 * (i + 1), 0.08))
		_jackpot_tween.tween_interval(waits[i])
	# 0.65 解放
	_jackpot_tween.tween_callback(func() -> void:
		stage.backdrop.set_lanterns(1.0)
		stage.flash.flash(Color(1.0, 0.97, 0.85), 0.8, 0.7)
		stage.camera.shake(1.0, 0.6)
		if not brief:
			stage.director.play_awaken()
		stage.camera.reset_view(0.5)
		_show_banner("JACKPOT!!", Color(1.0, 0.85, 0.35), 140, 0.35 if brief else 2.6, true)
		_start_confetti(1.2 if brief else 3.0))
	if brief:
		return
	for i in 6:
		_jackpot_tween.tween_interval(0.30)
		_jackpot_tween.tween_callback(func() -> void:
			var at := cab.global_position + Vector3(FxSettings.rng.randf_range(-1.4, 1.4), FxSettings.rng.randf_range(1.2, 2.8), 0.8)
			SparkBurst3D.spawn(stage.fx_layer, at, 1.3, 1.0, Color.from_hsv(FxSettings.rng.randf(), 0.5, 1.0))
			cab.flash_gems(1.4)
			AudioManager.play(&"spark", -8.0))


func _count_up(value: int, tier: Tier, color: Color) -> void:
	if _count_tween:
		_count_tween.kill()
	var l := _count_label
	var size := [0, 96, 124, 150][tier] as int
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color.lerp(Color(1.0, 0.95, 0.6), 0.5) * 1.2)
	l.visible = true
	l.modulate.a = 1.0
	var view := get_viewport().get_visible_rect().size
	var time := count_up_time * (1.0 + 0.6 * (tier - 1))
	var center := Vector2(view.x * 0.5, view.y * (0.135 if tier < Tier.JACKPOT else 0.15))
	var last := [-1]
	var set_value := func(v: float) -> void:
		var n := int(v)
		l.text = "-%d" % n
		l.pivot_offset = l.get_minimum_size() * 0.5
		l.position = center - l.get_minimum_size() * 0.5
		if n != last[0] and (n % maxi(value / 12, 1) == 0):
			AudioManager.play(&"count", -14.0, 1.0 + 0.5 * v / maxf(value, 1.0))
		last[0] = n
	set_value.call(0.0)
	l.scale = Vector2.ONE * 0.6
	_count_tween = create_tween().set_ignore_time_scale(true)
	_count_tween.tween_method(set_value, 0.0, float(value), time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_count_tween.parallel().tween_property(l, "scale", Vector2.ONE, time)
	# 数え終わりで弾ませる
	_count_tween.tween_callback(func() -> void:
		set_value.call(float(value))
		AudioManager.play(&"hit", -2.0 if tier >= Tier.BIG else -8.0)
		if tier >= Tier.BIG:
			stage.camera.shake(0.35 + 0.2 * tier, 0.25))
	_count_tween.tween_property(l, "scale", Vector2.ONE * (1.25 + 0.12 * tier), 0.07)
	_count_tween.tween_property(l, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_count_tween.tween_interval(0.55 + 0.4 * tier)
	_count_tween.tween_property(l, "modulate:a", 0.0, 0.25)
	_count_tween.tween_callback(func() -> void: l.visible = false)


func _pop_text(text: String, color: Color) -> void:
	_show_banner(text, color, 64, 0.9, false)


func _show_banner(text: String, color: Color, size: int, hold: float, rainbow: bool) -> void:
	if _banner_tween:
		_banner_tween.kill()
	_rainbow = rainbow
	var l := _banner
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color * 1.2)
	var view := get_viewport().get_visible_rect().size
	l.pivot_offset = l.get_minimum_size() * 0.5
	l.position = Vector2(view.x * 0.5, view.y * banner_y) - l.get_minimum_size() * 0.5
	l.visible = true
	l.modulate.a = 1.0
	l.scale = Vector2.ONE * 2.2
	l.rotation = -0.06
	_banner_tween = create_tween().set_ignore_time_scale(true)
	_banner_tween.tween_property(l, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.parallel().tween_property(l, "rotation", 0.0, 0.16)
	# 出ている間、ゆっくり脈打つ
	var beats := maxi(int(hold / 0.5), 1)
	for i in beats:
		_banner_tween.tween_property(l, "scale", Vector2.ONE * 1.06, hold / beats * 0.5)
		_banner_tween.tween_property(l, "scale", Vector2.ONE, hold / beats * 0.5)
	_banner_tween.tween_property(l, "modulate:a", 0.0, 0.25)
	_banner_tween.tween_callback(func() -> void: l.visible = false)


func _hide_banner(time: float) -> void:
	if _banner_tween:
		_banner_tween.kill()
	_banner_tween = create_tween().set_ignore_time_scale(true)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, time)
	_banner_tween.tween_callback(func() -> void: _banner.visible = false)


## 金色の紙吹雪。画面の上から降らせる（リールの前を通るので、出すのは全停止のあとだけ）。
func _start_confetti(seconds: float) -> void:
	if _confetti == null:
		_confetti = CPUParticles2D.new()
		_confetti.emitting = false
		_confetti.amount = 140
		_confetti.lifetime = 2.6
		_confetti.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		_confetti.direction = Vector2(0, 1)
		_confetti.spread = 25.0
		_confetti.gravity = Vector2(0, 420)
		_confetti.initial_velocity_min = 80.0
		_confetti.initial_velocity_max = 320.0
		_confetti.angular_velocity_min = -360.0
		_confetti.angular_velocity_max = 360.0
		_confetti.scale_amount_min = 5.0
		_confetti.scale_amount_max = 12.0
		_confetti.hue_variation_min = -0.08
		_confetti.hue_variation_max = 0.10
		_confetti.color = Color(1.0, 0.82, 0.3)
		layer.add_child(_confetti)
	var view := get_viewport().get_visible_rect().size
	_confetti.position = Vector2(view.x * 0.5, -20.0)
	_confetti.emission_rect_extents = Vector2(view.x * 0.5, 10.0)
	_confetti.emitting = true
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_interval(seconds)
	tw.tween_callback(func() -> void: _confetti.emitting = false)


func _make_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0.16, 0.06, 0.03))
	l.add_theme_constant_override("outline_size", 18)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
