class_name WinFx
extends Node
## 当たったときの気持ちよさを作る演出（見せ方だけ。結果には一切関与しない）。
## main_3d.gd が、SlotGame の確定済みの結果を渡して呼ぶ。入力は待たせない（決まり 9）。
## リールが回っている間に出すのは、リールを隠さない位置の文字と、周囲の明るさ・音だけ。

## 強さの段階。0 ハズレ / 1 小当たり / 2 大当たり級の一撃（複数ライン・高倍率） / 3 大当たり（BAR・赤 7・虹 7。画面全体の演出は CelebrationDirector が受け持ち、ここは数字だけ）
enum Tier { NONE, HIT, BIG, JACKPOT }

## 見せ方の調整値（結果には効かない）。
@export var big_damage: int = 25          # これ以上のダメージは「BIG」扱い
@export var hit_stop_hit: float = 0.05     # ヒットストップの長さ（秒）
@export var hit_stop_big: float = 0.11
@export var count_up_time: float = 0.45    # ダメージ数字が数え上がる時間
@export var snipe_at: Vector2 = Vector2(0.145, 0.37)   # 「狙い撃ち」の文字の中心（画面に対する比。リールの左、主人公の上）
@export var banner_y: float = 0.27        # バナーの高さ（画面高に対する比。リールより上）

const SYMBOL_COLOR := {
	&"sword": Color(0.55, 1.0, 0.75), &"shield": Color(0.55, 0.75, 1.0), &"heart": Color(1.0, 0.55, 0.6),
	&"bolt": Color(1.0, 0.9, 0.35), &"skull": Color(0.8, 0.6, 1.0), &"gem": Color(0.4, 1.0, 0.95),
	&"seven": Color(1.0, 0.45, 0.3), &"wild": Color(1.0, 0.85, 0.5),
}

var stage: SlotStage3D
var layer: CanvasLayer

## PERFECT の瞬間の、判定ラインの光。
var perfect_line: PerfectLine3D
## この回転で続いている PERFECT の本数（途切れたら -1）。
var _chain := 0
var _reach_on := false
var _reach_rainbow := false
## 虹 7 が止まったときの粒と、テンパイ中の縁の光。
var rainbow: RainbowSevenFx
var _beat := 0.0
var _beat_len := 0.8
var _banner: Label
var _banner_tween: Tween
var _count_label: Label
var _snipe_label: Label
var _snipe_tween: Tween
var _count_tween: Tween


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
	_snipe_label = _make_label(54)
	_snipe_label.visible = false
	layer.add_child(_snipe_label)
	perfect_line = PerfectLine3D.new()
	perfect_line.setup(stage.cabinet)
	rainbow = RainbowSevenFx.new()
	add_child(rainbow)
	rainbow.setup(stage)
	# よく使う音を先に作っておく（最初の当たりで引っかからないように）
	for id: StringName in [&"win", &"win_big", &"perfect_1", &"perfect_2", &"perfect_3", &"reach", &"count", &"hit", &"impact"]:
		AudioManager.get_stream(id)


func _process(delta: float) -> void:
	if _reach_on:
		_beat += delta
		if _reach_rainbow:
			_banner.add_theme_color_override("font_color", Color.from_hsv(fmod(Time.get_ticks_msec() / 2400.0, 1.0), 0.45, 1.0) * 1.2)
		if _beat >= _beat_len:
			_beat -= _beat_len
			stage.cabinet.flash_gems(0.9)
			var low := RainbowSevenFx.CONFIG.reach_lanterns if _reach_rainbow else 0.40
			stage.backdrop.set_lanterns(low + 0.15)
			create_tween().set_ignore_time_scale(true).tween_callback(func() -> void:
				if _reach_on:
					stage.backdrop.set_lanterns(low)).set_delay(0.12)


## レバーを引いた: 前のゲームの余韻を片付ける。
func on_lever() -> void:
	set_reach(false)
	_chain = 0
	perfect_line.clear()
	if _snipe_tween:
		_snipe_tween.kill()
	_snipe_label.hide()


## 1 本止まるたびの目押し評価。at はその列の上の画面座標。
func on_grade(reel: int, grade: String) -> void:
	_chain = _chain + 1 if grade == "PERFECT" and _chain >= 0 else -1
	if grade == "GREAT":
		AudioManager.play(&"aim_good", -2.0)
	elif grade == "GOOD":
		AudioManager.play(&"aim_good", -8.0)
	# MISS は毎回の停止で鳴ると煩わしいので、狙いを外したとき（リーチ中）だけ鳴らす
	elif grade == "MISS" and _reach_on:
		AudioManager.play(&"aim_miss", -4.0)
	if grade != "PERFECT":
		return
	# 続いた本数ぶん、打音の高さと厚み・ラインの光・筐体の光が育つ。途切れたあとの PERFECT は 1 本目の強さ。
	# 音は世界の音の側（Mechanical）から鳴らす（3 本目のあと、魔法陣と祝福演出の無音に余韻が残らないように）
	var cab := stage.cabinet
	var step := clampi(_chain, 1, 3)
	var cfg := AimAssist.config
	AudioManager.play(StringName("perfect_%d" % step), cfg.hit_db[step - 1])
	cab.flash_gems(cfg.hit_gems[step - 1])
	perfect_line.hit(reel, step)
	SparkBurst3D.spawn(stage.lcd.inside_fx(), cab.window_top(reel), 0.55 + 0.15 * step, 0.4 + 0.1 * step, Color(1.0, 0.9, 0.45))


## テンパイ（大当たり絵柄が 2 本そろって、残り 1 本が回っている）。リールは隠さない。seven_rainbow は虹 7 のテンパイ（専用の音と縁の虹）。
func set_reach(on: bool, seven_rainbow: bool = false) -> void:
	if on == _reach_on:
		return
	_reach_on = on
	if on and seven_rainbow:
		var look := RainbowSevenFx.CONFIG
		_reach_rainbow = true
		AudioManager.play(&"rainbow_reach", look.reach_volume_db)
		AudioManager.duck_bgm(-16.0, 0.12)
		AudioManager.start_loop(&"rainbow_reach_loop", look.reach_loop_db, 0.05)
		stage.backdrop.set_lanterns(look.reach_lanterns)
		stage.cabinet.flash_gems(2.0)
		_beat_len = look.reach_beat
		_beat = 0.0
		_show_banner(look.reach_text, Color(1.0, 0.75, 0.95), 84, 30.0)
		rainbow.set_reach(true)
	elif on:
		AudioManager.play(&"reach", -3.0)
		AudioManager.duck_bgm(-10.0, 0.2)
		stage.backdrop.set_lanterns(0.45)
		stage.cabinet.flash_gems(1.2)
		# 鼓動の音に合わせて、筐体の光を脈打たせる（リールは暗くしない）
		var hb := AudioManager.get_stream(&"heartbeat")
		_beat_len = hb.get_length() if hb and hb.get_length() > 0.2 else 0.8
		_beat = 0.0
		AudioManager.start_loop(&"heartbeat", -4.0, 0.05)
		_show_banner("リーチ！", Color(1.0, 0.5, 0.35), 72, 30.0)
	else:
		stage.backdrop.set_lanterns(1.0)
		AudioManager.stop_loop(&"heartbeat", 0.05)
		AudioManager.stop_loop(&"rainbow_reach_loop", 0.05)
		AudioManager.restore_bgm(0.4)
		if _reach_rainbow or _banner.text == "リーチ！":
			_hide_banner(0.15)
		_reach_rainbow = false
		rainbow.set_reach(false)


## 結果の強さの段階。
func tier_of(result: Dictionary) -> Tier:
	var wins: Array = result.wins
	if result.jackpot or StringName(result.get("bonus", &"")) != &"":
		return Tier.JACKPOT
	if wins.is_empty():
		return Tier.NONE
	var dealt := 0
	for e: Dictionary in result.player_events:
		if e.type == &"damage_enemy":
			dealt += int(e.amount)
	return Tier.BIG if (wins.size() >= 2 or dealt >= big_damage or result.grade_name == "PERFECT") else Tier.HIT


## 回転の結果。大当たりのときは、祝福演出の解放の瞬間に呼ばれる。result は SlotGame.turn_resolved のもの（確定済み）。
func on_result(result: Dictionary, headline: bool = true) -> Tier:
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
	var tier := tier_of(result)
	show_snipe(result)
	if tier == Tier.NONE:
		if dealt > 0 and not result.get("stocked", false):   # RUSH の回転の、狙い撃ちや縦役だけのダメージ
			_count_up(dealt, Tier.HIT, Color(1.0, 0.9, 0.6))
		return tier
	var cab := stage.cabinet
	var color: Color = SYMBOL_COLOR.get(wins[0].symbol, Color(1.0, 0.9, 0.6))
	# リールの後ろから上がる火花（液晶の中。リールの上には何も重ねない）。大当たりは祝福演出に任せる
	for w: Dictionary in wins if tier != Tier.JACKPOT else []:
		var c: Color = SYMBOL_COLOR.get(w.symbol, color)
		for r in cab.reel_views.size():
			SparkBurst3D.spawn(stage.lcd.inside_fx(), cab.window_top(r),
					0.5 + 0.35 * tier, 0.55 + 0.15 * tier, c)
	match tier:
		Tier.HIT:
			# 音と黄金の発光は祝福演出の「通常当たり」（CelebrationDirector）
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
			if headline:
				_show_banner(text, color.lerp(Color.WHITE, 0.25), 92, 1.1)
	# 通常の回転はターンの終わりにまとめて攻撃する。ここでは数字を出さず、左の石板の札に任せる
	if result.get("stocked", false):
		return tier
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


## 狙い撃ち: 役が揃わなくても、PERFECT で止めたぶんの効果が出たことを知らせる。
## リールの上には何も重ねない（D-077）。文字はリールの左の空いた所に出し、次のレバーで消える。
func show_snipe(result: Dictionary) -> void:
	var s: Dictionary = result.get("snipe", {})
	if s.is_empty():
		return
	var color: Color = SYMBOL_COLOR.get(s.symbol, Color(1.0, 0.9, 0.6))
	AudioManager.play(&"hit", -3.0 if s.full else -8.0)
	stage.lcd.pulse(0.6 if s.full else 0.3)
	var l := _snipe_label
	l.text = "%sの狙い撃ち！" % SpinAction.NAMES.get(s.symbol, "")
	l.add_theme_font_size_override("font_size", 54 if s.full else 42)
	l.add_theme_color_override("font_color", color.lerp(Color(1.0, 0.95, 0.7), 0.45))
	l.visible = true
	l.modulate.a = 1.0
	var view := get_viewport().get_visible_rect().size
	l.reset_size()
	l.pivot_offset = l.get_minimum_size() * 0.5
	l.position = view * snipe_at - l.get_minimum_size() * 0.5
	l.scale = Vector2.ONE * 1.35
	if _snipe_tween:
		_snipe_tween.kill()
	_snipe_tween = create_tween().set_ignore_time_scale(true)
	_snipe_tween.tween_property(l, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_snipe_tween.tween_interval(0.9)
	_snipe_tween.tween_property(l, "modulate:a", 0.0, 0.25)
	_snipe_tween.tween_callback(l.hide)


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
	_show_banner(text, color, 64, 0.9)


func _show_banner(text: String, color: Color, size: int, hold: float) -> void:
	if _banner_tween:
		_banner_tween.kill()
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


func _make_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0.16, 0.06, 0.03))
	l.add_theme_constant_override("outline_size", 18)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
