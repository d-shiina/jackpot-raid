class_name BattleCameraController
extends Node
## 戦闘フェーズに応じてカメラの構図を切り替える係。戦闘ロジックからは切り離してあり、
## 表示側（main_3d.gd）が「いま何を見せたいか」を伝えるだけ。結果には関与しない。
##
## 決まり: 操作中（PLAYER_SPIN）はカメラを固定する。レバーを引いた瞬間にほかの構図にいたら、
## 待たせずにすぐ操作の構図へ切り替える（入力はカメラの移動を待たない）。

## BATTLEFIELD は 3D 戦場を全画面で見せている間（構図は BattleCameraDirector が決める）。
enum State { PLAYER_SPIN, SPECTATING, JACKPOT, AWAKENING, BATTLEFIELD }

signal state_changed(state: State)

var config: BattleCameraConfig
var rig: CameraRig3D
var state: State = State.PLAYER_SPIN

var _return_tween: Tween


func setup(p_rig: CameraRig3D, p_config: BattleCameraConfig) -> void:
	rig = p_rig
	config = p_config
	go(State.PLAYER_SPIN, 0.0)
	rig.get_viewport().size_changed.connect(func() -> void:
		if state == State.PLAYER_SPIN:
			go(State.PLAYER_SPIN, 0.0))


## 16:9 より縦に長い画面（MacBook の 16:10 など）では、画角を広げて横に映る幅を保つ（祭壇の左右が切れないように）。
static func fit_fov(view: Viewport, fov: float) -> float:
	var size := view.get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) * maxf(16.0 / 9.0 / aspect, 1.0)))


static func state_name(s: State) -> StringName:
	return StringName(State.keys()[s])


## 構図を切り替える。duration < 0 なら設定の通常時間。0 なら即座に切り替える。
func go(p_state: State, duration: float = -1.0) -> void:
	_cancel_return()
	state = p_state
	var shot: Dictionary = config.shots.get(state_name(p_state), {})
	if shot.is_empty():
		return
	var time := config.transition_time if duration < 0.0 else duration
	rig.set_home(shot.pos, shot.target, fit_fov(rig.get_viewport(), shot.fov), time)
	rig.set_dof(shot.get("dof", 0.0), shot.get("focus", 7.0), maxf(time, 0.01))
	state_changed.emit(state)


## 一時的に別の構図を見せ、hold 秒後に操作の構図へ戻る。途中でレバーを引けば on_lever() がすぐ戻す。
func show_then_return(p_state: State, hold: float) -> void:
	go(p_state)
	_return_tween = create_tween().set_ignore_time_scale(true)
	_return_tween.tween_interval(config.transition_time + hold)
	_return_tween.tween_callback(func() -> void: go(State.PLAYER_SPIN))


## レバーが引かれた: 目押しが始まるので、どこにいてもすぐ操作の構図へ。揺れも止める。
func on_lever() -> void:
	if state != State.PLAYER_SPIN:
		go(State.PLAYER_SPIN, 0.0)
	rig.stop_shake()


## 3D 戦場へ移る。以後、戻るまでこの係は構図を動かさない。
func enter_battlefield() -> void:
	_cancel_return()
	state = State.BATTLEFIELD
	state_changed.emit(state)


## 3D 戦場から操作の構図へ戻る。
func leave_battlefield(duration: float) -> void:
	go(State.PLAYER_SPIN, duration)


func is_player_view() -> bool:
	return state == State.PLAYER_SPIN


func _cancel_return() -> void:
	if _return_tween:
		_return_tween.kill()
		_return_tween = null
