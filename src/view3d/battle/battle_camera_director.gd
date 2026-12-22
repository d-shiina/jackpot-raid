class_name BattleCameraDirector
extends Node
## 筐体の画面と 3D 戦場の行き来、戦場の中の構図を受け持つ。構図と時間は BattleStageConfig（data/battle_stage.tres）。
## 突入: 祭壇が沈み、背景に広がる戦場の映像が全体の構図へ動く。沈み切った瞬間に、同じ構図の戦場のカメラへ入れ替える。
## 見せ方だけで、結果には関与しない。

enum View { SLOT, DIVING, FIELD, RETURNING }

signal view_changed(view: View)

var view: View = View.SLOT
## 演出の速さの倍率（スキップ中は大きくなる）。
var rate: float = 1.0
var stage: SlotStage3D
var config: BattleStageConfig
var _tween: Tween


func setup(p_stage: SlotStage3D) -> void:
	stage = p_stage
	config = p_stage.BATTLE_CONFIG


func in_field() -> bool:
	return view == View.FIELD


## 祭壇を沈めて、全画面の戦場へ出る。出た瞬間に arrived を呼ぶ。stretch は長さの倍率（大当たりの突入）。かかる時間（秒）を返す。
func dive(arrived: Callable = Callable(), stretch: float = 1.0) -> float:
	_kill()
	var time := config.dive_time * stretch / maxf(rate * config.speed, 0.01)
	_set_view(View.DIVING)
	stage.battle_camera.enter_battlefield()
	stage.lcd.set_live(true)
	stage.lcd.set_clear(true, time)
	var rig := stage.camera
	rig.stop_shake()
	rig.set_dof(0.0, 7.0, time * 0.5)
	var p := stage.lcd.dive_pose()
	rig.set_home(p.pos, p.target, p.fov, time, Tween.TRANS_QUAD, Tween.EASE_IN)
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_interval(time)
	_tween.tween_callback(func() -> void:
		_show_field()
		# 突き抜けた勢いのまま少し前へ進んで止まる
		var s := stage.field.shot(&"WIDE")
		var ahead: Vector3 = (s.target - s.pos).normalized() * 1.5
		rig.set_home(s.pos + ahead, s.target, s.fov, config.emerge_time / maxf(rate * config.speed, 0.01), Tween.TRANS_CUBIC, Tween.EASE_OUT)
		if arrived.is_valid():
			arrived.call())
	return time


## 祭壇がせり上がって、筐体の操作の構図へ戻る。戻り切ったら done を呼ぶ。
func leave(done: Callable = Callable()) -> void:
	_kill()
	var k := maxf(rate * config.speed, 0.01)
	var rig := stage.camera
	rig.stop_shake()
	_set_view(View.RETURNING)
	stage.lcd.set_running(true)
	stage.lcd.set_live(true)
	stage.lcd.set_clear(true, 0.0)
	var s := stage.field.shot(&"WIDE")
	rig.set_home(s.pos, s.target, s.fov, config.return_in_time / k, Tween.TRANS_SINE, Tween.EASE_IN)
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_interval(config.return_in_time / k)
	_tween.tween_callback(func() -> void:
		var p := stage.lcd.dive_pose()
		_show_slot()
		rig.set_home(p.pos, p.target, p.fov, 0.0)
		stage.lcd.set_clear(false, config.return_out_time / k)
		stage.battle_camera.leave_battlefield(config.return_out_time / k))
	_tween.tween_interval(config.return_out_time / k)
	_tween.tween_callback(func() -> void:
		stage.lcd.set_live(false)
		_set_view(View.SLOT)
		if done.is_valid():
			done.call())


## 戦場の構図へ。duration 0 で切り替え（カット）、負なら設定の時間。
func shot(name: StringName, duration: float = -1.0) -> void:
	if view != View.FIELD:
		return
	var s := stage.field.shot(name)
	var time := (config.cut_time if duration < 0.0 else duration) / maxf(rate * config.speed, 0.01)
	stage.camera.set_home(s.pos, s.target, s.fov, time)


## いまの構図のまま、狙いへ寄る（着弾の軽いズーム）。amount は距離の割合。
func push(amount: float, duration: float) -> void:
	if view != View.FIELD or amount <= 0.0:
		return
	var rig := stage.camera
	rig.set_home(rig.home_position.lerp(rig.home_target, amount), rig.home_target, rig.home_fov, duration / maxf(rate * config.speed, 0.01), Tween.TRANS_CUBIC, Tween.EASE_OUT)


## すぐ戦場を映す（登場演出の始まり）。
func jump_to_field(name: StringName) -> void:
	_kill()
	stage.battle_camera.enter_battlefield()
	stage.camera.set_dof(0.0, 7.0, 0.01)
	_show_field()
	shot(name, 0.0)


## すぐ筐体の画面へ戻す（スキップ・やり直し・次の戦闘）。
func jump_to_slot() -> void:
	_kill()
	_show_slot()
	stage.lcd.set_running(true)
	stage.lcd.set_live(false)
	stage.lcd.set_clear(false, 0.0)
	stage.battle_camera.leave_battlefield(0.0)
	_set_view(View.SLOT)


func _show_field() -> void:
	stage.camera.environment = stage.field.environment
	var s := stage.field.shot(&"WIDE")
	stage.camera.set_home(s.pos, s.target, s.fov, 0.0)
	stage.set_cabinet_visible(false)
	stage.lcd.set_running(false)
	_set_view(View.FIELD)


func _show_slot() -> void:
	stage.camera.environment = null
	stage.set_cabinet_visible(true)


func _set_view(v: View) -> void:
	if view == v:
		return
	view = v
	view_changed.emit(v)


func _kill() -> void:
	if _tween:
		_tween.kill()
		_tween = null
