class_name MonitorRoleFx
extends Node
## 役が揃ったとき、モニター（リールの後ろの戦場の映像 = BattleLcd3D）で見せる演出。
## 映像の側は shaders/monitor_role.gdshaderinc（輪・役ごとの模様・揃った絵柄の像）、戦場の側は主人公のまわりの光と粒。
## 見せ方だけで、結果にも次のレバーまでの待ち時間にも関与しない。次の回転が始まるとすぐ消える。

const CONFIG := preload("res://data/monitor_role.tres")

var stage: SlotStage3D
## いま見せているか。
var playing := false
var _tween: Tween
var _strength := 0.0


func setup(p_stage: SlotStage3D) -> void:
	stage = p_stage
	var atlas := stage.cabinet.symbol_atlas
	stage.lcd.put_role("atlas", atlas.texture)
	stage.lcd.put_role("shape", atlas.distance_texture())
	stage.lcd.put_role("grid", Vector2(atlas.grid))


## wins: 成立したライン（{symbol, line}）。違う役が同時に揃ったら、絵柄を 3 つまで並べる。模様と色は先頭の役。
func play(wins: Array, big: bool = false) -> void:
	if wins.is_empty():
		return
	_stop()
	playing = true
	var roles: Array[StringName] = []
	for w: Dictionary in wins:
		if not roles.has(w.symbol):
			roles.append(w.symbol)
	var cells := Vector3(-1, -1, -1)
	for i in mini(roles.size(), 3):
		cells[i] = maxi(stage.cabinet.symbol_set.index_of(roles[i]), 0)
	var color: Color = Cabinet3D.WIN_LINE.color_of(roles[0])
	var lcd := stage.lcd
	lcd.put_role("cells", cells)
	lcd.put_role("symbol", CONFIG.big_symbol_place if big else CONFIG.symbol_place)
	lcd.put_role("kind", int(CONFIG.kinds.get(roles[0], 0)))
	for i in mini(roles.size(), 3):
		# 映像の計算は光の強さのまま行うので、色も合わせる（合わせないと白っぽくなる）
		var c := Cabinet3D.WIN_LINE.color_of(roles[i]).srgb_to_linear()
		lcd.put_role(["color", "color_2", "color_3"][i], Vector3(c.r, c.g, c.b))
	var time := CONFIG.big_time if big else CONFIG.time
	lcd.keep_live(CONFIG.delay + time)
	_strength = (CONFIG.big_amount if big else CONFIG.amount) * (CONFIG.calm if FxSettings.reduce_flashing else 1.0)
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_interval(CONFIG.delay)
	_tween.tween_callback(func() -> void:
		lcd.put_role("amount", _strength)
		_around_hero(color, big))
	_tween.tween_method(func(v: float) -> void: lcd.put_role("t", v), 0.0, 1.0, time)
	_tween.tween_callback(_stop)


## 次の回転が始まった: 目押しの邪魔にならないよう、すぐ消す。
func finish() -> void:
	if not playing:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_method(func(v: float) -> void: stage.lcd.put_role("amount", _strength * v), 1.0, 0.0, CONFIG.cut_time)
	_tween.tween_callback(_stop)


func _stop() -> void:
	if _tween:
		_tween.kill()
		_tween = null
	playing = false
	stage.lcd.put_role("amount", 0.0)


## 映像の中の主人公が、揃った役の光をまとう。
func _around_hero(color: Color, big: bool) -> void:
	var field := stage.field
	var at := field.ally_center()
	BattleVfx.light(field.fx_layer, at + Vector3(0.4, 0.9, 0.8), color, FxSettings.flash_amount(CONFIG.light_energy) * (1.4 if big else 1.0), 5.0, 0.9)
	if FxSettings.vfx_quality > 0:
		BattleVfx.motes(field.fx_layer, at - Vector3(0, 0.5, 0), 0.9, CONFIG.motes * (2 if big else 1), color, 1.0, 1.8)
