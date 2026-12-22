class_name FxDirector
extends Node
## 演出の進行役。スロットのシグナルを聞いて、音・画面振動・パーティクルなどを再生する。
##
## ロジックへは一切書き込まない（聞くだけ）。演出を増やす・変えるときはこのクラスと
## 個々の演出シーンだけを触ればよく、SlotMachine や戦闘ロジックは変更不要。
##
## play(&"名前") で個別の演出を単体再生できる（演出テストシーンが使う）。

## 演出テストシーンから調整する共通パラメータ。
var intensity: float = 1.0        # 強度
var duration_scale: float = 1.0   # 継続時間の倍率
var speed: float = 1.0            # 速度（動きの速さ・回転数）

## 始動演出の基準の長さ（秒）。
const START_FX_DURATION := {
	&"reverse": 1.5,
	&"freeze": 3.2,
}

## 筐体。2D の SlotCabinet でも 3D の Cabinet3D でもよい（同じ名前のシグナルとメソッドを持つ）。
var cabinet: Node
## 画面を揺らせるカメラ（shake(intensity, duration) を持つもの）。
var camera: Node
var flash: FlashOverlay
var fx_layer: Node

var _tweens: Array[Tween] = []
var _spinning := 0


func bind(p_cabinet: Node, p_camera: Node, p_flash: FlashOverlay, p_fx_layer: Node) -> void:
	cabinet = p_cabinet
	camera = p_camera
	flash = p_flash
	fx_layer = p_fx_layer
	cabinet.lever_feedback.connect(_on_lever)
	cabinet.stop_feedback.connect(_on_stop_pressed)
	cabinet.start_fx_requested.connect(_on_start_fx)
	cabinet.machine.reel_started.connect(_on_reel_started)
	cabinet.machine.reel_stopped.connect(_on_reel_stopped)
	cabinet.machine.all_reels_stopped.connect(_on_all_stopped)


## 始動演出の長さ（秒）。演出スキップ設定のときは最短になる。
func start_fx_duration(fx_name: StringName) -> float:
	var base: float = START_FX_DURATION.get(fx_name, 0.0)
	if FxSettings.skip_long_fx:
		return minf(base, 0.3)
	return base * duration_scale


## 演出を単体で再生する。知らない名前なら false。
func play(fx_name: StringName) -> bool:
	match fx_name:
		&"glow": play_glow(0)
		&"line": play_line(1)
		&"lines": play_lines([1, 3, 4])
		&"backlight_blink": play_backlight_blink()
		&"backlight_off": play_backlight_off()
		&"shake": play_shake()
		&"sparks": play_sparks()
		&"damage": play_damage()
		&"flash": play_flash()
		_: return false
	return true


## 段 row（-1 上段, 0 中段, 1 下段）に止まっている絵柄を光らせる。
func play_glow(row: int = 0) -> void:
	var hold := 1.1 * duration_scale
	for i in cabinet.reel_views.size():
		if cabinet.machine.is_reel_spinning(i):
			continue
		var view: Node = cabinet.reel_views[i]
		var idx: int = cabinet.strip_index_at(i, row)
		var tw := _tween()
		tw.tween_interval(0.07 * i / speed)
		tw.tween_method(func(v: float) -> void: view.set_symbol_glow(idx, v), 0.0, minf(intensity, 1.0), 0.10 / speed)
		tw.tween_interval(hold)
		tw.tween_method(func(v: float) -> void: view.set_symbol_glow(idx, v), minf(intensity, 1.0), 0.0, 0.45 / speed)
	AudioManager.play(&"glow")


## 有効ラインを1本強調する。
func play_line(line: int = 0) -> void:
	cabinet.line_overlay.highlight(line, intensity, 1.4 * duration_scale)


## 複数ライン成立の演出: 順番に点灯して、最後に全ラインを同時発光させる。
func play_lines(lines: Array) -> void:
	if cabinet.line_overlay.has_method(&"play_sequence"):
		cabinet.line_overlay.play_sequence(lines, intensity, 1.0 / speed, duration_scale)
	else:
		for line: int in lines:
			cabinet.line_overlay.highlight(line, intensity, 1.4 * duration_scale)
	AudioManager.play(&"glow")


## 役が揃ったライン。ラインの光が走り、通った絵柄から順に点火する。
func play_win(wins: Array) -> void:
	if cabinet.has_method(&"play_win"):
		cabinet.play_win(wins, intensity, speed, duration_scale)
	AudioManager.play(&"glow")


## バックライトの点滅（リールごとに順番に明滅）。
func play_backlight_blink() -> void:
	var cycles := maxi(int(4.0 * duration_scale), 1)
	var step := (0.16 if FxSettings.reduce_flashing else 0.07) / speed
	var low := 0.55 if FxSettings.reduce_flashing else maxf(0.0, 1.0 - intensity)
	for i in cabinet.reel_views.size():
		var view: Node = cabinet.reel_views[i]
		var tw := _tween()
		tw.tween_interval(step * i)
		for c in cycles:
			tw.tween_property(view, "backlight", Vector3.ONE * low, step * 0.5)
			tw.tween_property(view, "backlight", Vector3.ONE * (1.0 + 0.3 * intensity), step * 0.5)
		tw.tween_property(view, "backlight", Vector3.ONE, 0.2)


## バックライト消灯（上段→中段→下段の順に落として、あとで戻す）。
func play_backlight_off() -> void:
	var hold := 1.0 * duration_scale
	for i in cabinet.reel_views.size():
		var view: Node = cabinet.reel_views[i]
		var dark := maxf(0.0, 1.0 - intensity)
		var tw := _tween()
		tw.tween_interval(0.12 * i / speed)
		tw.tween_property(view, "backlight", Vector3(dark, 1, 1), 0.08 / speed)
		tw.tween_property(view, "backlight", Vector3(dark, dark, 1), 0.08 / speed)
		tw.tween_property(view, "backlight", Vector3(dark, dark, dark), 0.08 / speed)
		tw.tween_interval(hold)
		tw.tween_property(view, "backlight", Vector3.ONE, 0.35 / speed)


func play_shake() -> void:
	camera.shake(0.7 * intensity, 0.45 * duration_scale)
	AudioManager.play(&"impact")


func play_sparks() -> void:
	_spawn_sparks()
	AudioManager.play(&"spark")


func play_damage(value: int = -1) -> void:
	if value < 0:
		value = FxSettings.rng.randi_range(12, 2480)
	_spawn_damage(value)
	AudioManager.play(&"hit")
	camera.shake(0.25 * intensity, 0.2)


## 火花を出す。表示方法（2D / 3D）ごとに差し替える。
func _spawn_sparks() -> void:
	SparkBurst.spawn(fx_layer, Vector2.ZERO, intensity, 0.9 * duration_scale)


## ダメージ数字を出す。表示方法ごとに差し替える。
func _spawn_damage(value: int) -> void:
	var jitter := Vector2(FxSettings.rng.randf_range(-90.0, 90.0), FxSettings.rng.randf_range(-30.0, 30.0))
	DamageNumber.spawn(fx_layer, Vector2(0.0, -120.0) + jitter, -value, intensity, 1.0 * duration_scale)


func play_flash() -> void:
	flash.flash(Color(1.0, 0.93, 0.78), 0.55 * intensity, 0.4 * duration_scale)


# --- スロットのシグナルに対する反応 ---

func _on_lever(accepted: bool) -> void:
	if not accepted:
		AudioManager.play(&"button_empty", -4.0)
		return
	_kill_tweens()
	for v in cabinet.reel_views:
		v.backlight = Vector3.ONE
	AudioManager.play(&"lever")
	camera.shake(0.16, 0.18)


func _on_stop_pressed(_reel: int, accepted: bool) -> void:
	AudioManager.play(&"button" if accepted else &"button_empty", 0.0 if accepted else -4.0)


func _on_reel_started(_reel: int) -> void:
	if _spinning == 0:
		AudioManager.play(&"reel_start", -3.0)
		AudioManager.start_reel_spin(cabinet.machine.speed_scale)
	_spinning += 1


func _on_reel_stopped(_reel: int, _index: int) -> void:
	_spinning = maxi(_spinning - 1, 0)
	# 止まるたびに少しずつ音を低く・重くして、3つ目で締まるようにする。
	var order := 3 - _spinning
	# 第一停止は硬いクリック、第二は高く、第三は重く締まる。止まるたびに回転音の密度を下げる。
	AudioManager.play_reel_stop(order - 1)
	AudioManager.on_reel_stopped(_spinning)
	camera.shake(0.10 + 0.03 * order, 0.12)


func _on_all_stopped(_indices: PackedInt32Array) -> void:
	_spinning = 0
	AudioManager.stop_reel_spin()
	# 2D 版のみ: 中段ラインを軽く光らせる。3D 版は成立時以外ラインを光らせない。
	if not cabinet.line_overlay.has_method(&"play_sequence"):
		cabinet.line_overlay.highlight(0, 0.35, 0.5)


func _on_start_fx(fx_name: StringName, duration: float) -> void:
	match fx_name:
		&"reverse": _start_reverse(duration)
		&"freeze": _start_freeze(duration)


## 逆回転: 全リールが逆方向へ回ってから通常回転に入る。
func _start_reverse(duration: float) -> void:
	AudioManager.play(&"reverse", 0.0, clampf(0.9 / maxf(duration, 0.2), 0.5, 2.0))
	var turns := maxf(roundf(speed), 1.0)
	for i in cabinet.reel_views.size():
		var view: Node = cabinet.reel_views[i]
		var n: float = float(view.strip.length())
		var tw := _tween()
		view.visual_offset = 0.0
		tw.tween_property(view, "visual_offset", -n * turns, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(func() -> void: view.visual_offset = 0.0)


## フリーズ: 消灯・無音でリールがロックされ、最後に閃光とともに解放される。
func _start_freeze(duration: float) -> void:
	AudioManager.pause_bgm(0.05)
	AudioManager.play(&"freeze")
	camera.shake(0.3 * intensity, 0.25)
	var release := maxf(duration - 0.12, 0.05)
	for i in cabinet.reel_views.size():
		var view: Node = cabinet.reel_views[i]
		var tw := _tween()
		tw.tween_property(view, "backlight", Vector3.ONE * 0.04, minf(0.25, release * 0.3))
		tw.tween_interval(maxf(release - minf(0.25, release * 0.3), 0.0))
		tw.tween_property(view, "backlight", Vector3.ONE, 0.10)
	# ロック中、だんだん強くなる身震い
	var beats := maxi(int(release / 0.45), 1)
	var shiver := _tween()
	for b in beats:
		var k := float(b + 1) / beats
		shiver.tween_interval(release / beats)
		shiver.tween_callback(func() -> void:
			for v in cabinet.reel_views:
				v.play_shake(0.6 + 1.6 * k * intensity))
	var end := _tween()
	end.tween_interval(release)
	end.tween_callback(func() -> void:
		flash.flash(Color(1.0, 0.9, 0.7), 0.7 * intensity, 0.5)
		camera.shake(0.8 * intensity, 0.5)
		AudioManager.play(&"impact")
		AudioManager.restore_bgm(0.8))


func _tween() -> Tween:
	var tw := create_tween()
	_tweens.append(tw)
	return tw


func _kill_tweens() -> void:
	for tw in _tweens:
		if tw and tw.is_valid():
			tw.kill()
	_tweens.clear()
	for v in cabinet.reel_views:
		v.visual_offset = 0.0
