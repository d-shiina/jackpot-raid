class_name ReelModel
extends RefCounted
## リール1本の回転ロジック。描画とは無関係に、時刻（マイクロ秒）から位置を解析的に求める。
##
## 位置の単位は mk（ミリコマ = 1/1000 コマ）。すべて整数演算で行うので、
## 同じ入力時刻からは描画フレームレートに関係なく必ず同じ結果になる。
##
## 流れ: STOPPED → (start) → 待機 → 加速 → 定速 → (request_stop) → 定速のまま目標コマまで → STOPPED

const MK := 1000

enum State { STOPPED, RUNNING, STOPPING }

var strip_len: int = 21
var state: State = State.STOPPED

var _rest_mk: int = 0          # 停止中の位置（0 .. strip_len*MK-1、常にコマ境界）
var _speed: int = 28000        # 定速（mk/秒）
var _accel_usec: int = 380000  # 加速にかかる時間
var _t_begin: int = 0          # 加速開始時刻
var _t_cruise: int = 0         # 定速到達時刻
var _cruise_base_mk: int = 0   # 定速到達時の位置（巻き戻しなしの通し位置）
var _t_stop: int = 0           # 停止完了時刻
var _target_mk: int = 0        # 停止目標（通し位置）


func _init(p_strip_len: int = 21, start_index: int = 0) -> void:
	strip_len = p_strip_len
	_rest_mk = posmod(start_index, strip_len) * MK


## 回転を開始する。t_begin は加速を始める時刻。
func start(t_begin: int, speed_mk_per_sec: int, accel_usec: int) -> void:
	assert(state == State.STOPPED)
	_speed = maxi(speed_mk_per_sec, 1)
	_accel_usec = maxi(accel_usec, 1)
	_t_begin = t_begin
	_t_cruise = t_begin + _accel_usec
	# 等加速度で進む距離 = 速度 × 時間 / 2
	_cruise_base_mk = _rest_mk + _speed * _accel_usec / 2000000
	state = State.RUNNING


## 定速に達していて停止操作を受け付けられるか。
func can_stop(t: int) -> bool:
	return state == State.RUNNING and t >= _t_cruise


## 停止操作。slip は滑りコマ数。受け付けたら結果の Dictionary、不可なら空を返す。
## press_pos_mk: 押した瞬間の位置 / base_index: 滑りなしで止まるコマ
## target_index: 実際に止まるコマ / stop_time: 停止完了時刻
func request_stop(t: int, slip: int) -> Dictionary:
	if not can_stop(t):
		return {}
	var press := _unwrapped_at(t)
	# 押した瞬間に中段へ向かっているコマ（次のコマ境界）が最短の停止位置。
	var base_koma := (press + MK - 1) / MK  # 切り上げ（位置は常に 0 以上）
	var target_koma := base_koma + maxi(slip, 0)
	_target_mk = target_koma * MK
	var remain := _target_mk - _cruise_base_mk
	_t_stop = _t_cruise + (remain * 1000000 + _speed - 1) / _speed  # 切り上げ
	state = State.STOPPING
	return {
		"press_pos_mk": posmod(press, strip_len * MK),
		"base_index": posmod(base_koma, strip_len),
		"slip": maxi(slip, 0),
		"target_index": posmod(target_koma, strip_len),
		"stop_time": _t_stop,
	}


## 時刻 t まで進める。この呼び出しで停止が完了したら true。
func advance(t: int) -> bool:
	if state == State.STOPPING and t >= _t_stop:
		_rest_mk = posmod(_target_mk, strip_len * MK)
		state = State.STOPPED
		return true
	return false


## 時刻 t の位置（mk、0 .. strip_len*MK-1）。
func pos_mk_at(t: int) -> int:
	return posmod(_unwrapped_at(t), strip_len * MK)


## 時刻 t の速度（mk/秒）。ブラーなど演出用。
func velocity_at(t: int) -> int:
	match state:
		State.STOPPED:
			return 0
		State.STOPPING:
			if t >= _t_stop:
				return 0
	if t <= _t_begin:
		return 0
	if t < _t_cruise:
		return _speed * (t - _t_begin) / _accel_usec
	return _speed


## 定速中のリールの速度を時刻 t から変える（ASSIST_SLOW）。位置は t で途切れずにつながる。
## 停止操作の前（RUNNING かつ定速到達後）だけ。変えられたら true。
## t より後の位置は新しい速度で解析的に求まるので、目押し判定と表示はそのまま一致する。
func change_speed(t: int, speed_mk_per_sec: int) -> bool:
	if state != State.RUNNING or t < _t_cruise:
		return false
	var pos := _unwrapped_at(t)
	_cruise_base_mk = pos
	_t_cruise = t
	_speed = maxi(speed_mk_per_sec, 1)
	return true


## いまの定速（mk/秒）。
func cruise_speed() -> int:
	return _speed


func stopped_index() -> int:
	return _rest_mk / MK


func cruise_time() -> int:
	return _t_cruise


func stop_time() -> int:
	return _t_stop


## 停止中のリールの位置を直接変更する（デバッグ・リール改造用）。
func set_rest_index(index: int) -> void:
	assert(state == State.STOPPED)
	_rest_mk = posmod(index, strip_len) * MK


func _unwrapped_at(t: int) -> int:
	if state == State.STOPPED:
		return _rest_mk
	if state == State.STOPPING and t >= _t_stop:
		return _target_mk
	if t <= _t_begin:
		return _rest_mk
	if t < _t_cruise:
		var dt := t - _t_begin
		return _rest_mk + _speed * dt / 1000 * dt / (_accel_usec * 2000)
	return _cruise_base_mk + _speed * (t - _t_cruise) / 1000000
