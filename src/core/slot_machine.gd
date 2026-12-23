class_name SlotMachine
extends RefCounted
## 3リールスロットの進行ロジック。ノードにも描画にも依存しない。
##
## 時刻はすべて呼び出し側が渡す「ロジック時刻（マイクロ秒）」。
## 操作（レバーオン・停止）に時刻を添えて渡すので、同じ操作列からは必ず同じ結果になる。
## 演出はこのクラスのシグナルを聞くだけで、結果には影響できない。

signal lever_pulled(time_usec: int, lock_usec: int)
signal reel_started(reel: int)
signal stop_enabled
signal reel_stop_accepted(reel: int, info: Dictionary)
signal reel_stopped(reel: int, index: int)
signal all_reels_stopped(indices: PackedInt32Array)

enum State { IDLE, STARTING, READY, }

const REEL_COUNT := 3

var config: SlotConfig
var reels: Array[ReelModel] = []
var state: State = State.IDLE
## 滑りコマ数を決める関数。func(reel: int, press_pos_mk: int, base_index: int) -> int
## Phase 1B で内部抽選に基づくリール制御をここへ差し込む。未設定なら滑りなし。
var slip_provider: Callable
## プレイヤーが選んだ基準の速度（コマ/秒）。0 なら config.reel_speed。次のレバーオンから反映する（回転中のリールには触らない）。
var base_koma_per_sec: float = 0.0
## 定速（コマ/秒）への倍率。デバッグ用。次のレバーオンから反映。
var speed_scale: float = 1.0
## 次のレバーオンでのリールごとの速度（%）。ASSIST_SLOW などのゲーム効果が使う（100 = 通常）。
## レバーオンで反映したあと 100 に戻る。演出の設定では変えない。
var next_speed_percent: PackedInt32Array = PackedInt32Array([100, 100, 100])
## 操作ログ。[時刻, 操作名, 引数] の配列。リプレイ検証用。
var input_log: Array = []

var _started: Array[bool] = [false, false, false]
var _begin_times: PackedInt64Array = PackedInt64Array([0, 0, 0])
var _stop_enable_time: int = 0
var _last_lever_time: int = -1000000000000
var _stop_order: Array[int] = []
var _base_speed: int = 0
var _speed_percent: PackedInt32Array = PackedInt32Array([100, 100, 100])


func _init(p_config: SlotConfig) -> void:
	config = p_config
	for i in REEL_COUNT:
		var n := config.strips[i].length() if i < config.strips.size() else 21
		reels.append(ReelModel.new(n, 0))


## 次のレバーオンで使う基準の速度（コマ/秒）。装備や敵の補正（%）はこれに掛かる。
func koma_per_sec() -> float:
	return (base_koma_per_sec if base_koma_per_sec > 0.0 else config.reel_speed) * speed_scale


## 配列（config.strips）の長さが変わったあとに、リールのモデルを作り直す（リール改造の確定後。待機中だけ）。
func rebuild_reels() -> bool:
	if state != State.IDLE:
		return false
	reels.clear()
	for i in REEL_COUNT:
		var n := config.strips[i].length() if i < config.strips.size() else 21
		reels.append(ReelModel.new(n, 0))
	return true


## レバーオン。lock_usec を指定すると、その時間だけ回転開始を遅らせる
## （フリーズ・逆回転などの始動演出のための時間。演出の中身はここでは扱わない）。
func lever_on(t: int, lock_usec: int = 0) -> bool:
	if state != State.IDLE:
		return false
	if t - _last_lever_time < config.min_game_interval_ms * 1000:
		return false
	_last_lever_time = t
	input_log.append([t, &"lever", lock_usec])
	var speed := int(round(koma_per_sec() * ReelModel.MK))
	_base_speed = speed
	var accel := config.accel_time_ms * 1000
	var latest_cruise := 0
	for i in REEL_COUNT:
		var delay := config.start_delay_ms[i] if i < config.start_delay_ms.size() else 0
		_begin_times[i] = t + lock_usec + delay * 1000
		_speed_percent[i] = clampi(next_speed_percent[i], 1, 1000) if i < next_speed_percent.size() else 100
		reels[i].start(_begin_times[i], speed * _speed_percent[i] / 100, accel)
		_started[i] = false
		latest_cruise = maxi(latest_cruise, reels[i].cruise_time())
	_stop_enable_time = latest_cruise + config.stop_enable_delay_ms * 1000
	_stop_order.clear()
	next_speed_percent = PackedInt32Array([100, 100, 100])
	state = State.STARTING
	lever_pulled.emit(t, lock_usec)
	advance(t)
	return true


## 停止操作。受け付けたら true。
## manual: プレイヤー自身の操作か。自動停止・演出による強制停止は false で呼ぶ（魔力ゲージの対象外になる）。
func stop_reel(reel: int, t: int, manual: bool = true) -> bool:
	advance(t)
	if state != State.READY or reel < 0 or reel >= REEL_COUNT:
		return false
	var model := reels[reel]
	if not model.can_stop(t):
		return false
	# 滑りを決めるために、まず滑りなしの停止位置を求める。
	var probe := model.pos_mk_at(t)
	var base_index := posmod((probe + ReelModel.MK - 1) / ReelModel.MK, model.strip_len)
	var slip := 0
	if slip_provider.is_valid():
		slip = clampi(int(slip_provider.call(reel, probe, base_index)), 0, config.max_slip)
	var info := model.request_stop(t, slip)
	if info.is_empty():
		return false
	info["order"] = _stop_order.size()
	info["manual"] = manual
	_stop_order.append(reel)
	input_log.append([t, &"stop", reel])
	reel_stop_accepted.emit(reel, info)
	advance(t)
	return true


## 回転中（停止操作の前）のリールの速度を、時刻 t から通常の percent % に変える（ASSIST_SLOW）。
## 変えられたら true。位置は t で連続し、目押し判定は押した時刻の位置で行うので表示と判定は一致したまま。
func set_reel_speed_percent(reel: int, t: int, percent: int) -> bool:
	if state == State.IDLE or reel < 0 or reel >= REEL_COUNT:
		return false
	var p := clampi(percent, 1, 1000)
	if reels[reel].change_speed(t, _base_speed * p / 100):
		_speed_percent[reel] = p
		return true
	return false


## 回っているリールを、いまの base_koma_per_sec の速さへすぐに変える（練習モード用）。位置は t で連続し、リールごとの % は保つ。
func apply_base_speed(t: int) -> void:
	var speed := int(round(koma_per_sec() * ReelModel.MK))
	if state == State.IDLE or speed == _base_speed:
		return
	_base_speed = speed
	for i in REEL_COUNT:
		reels[i].change_speed(t, _base_speed * _speed_percent[i] / 100)


## リールのいまの速度（%）。
func reel_speed_percent(reel: int) -> int:
	return _speed_percent[reel]


## ロジックを時刻 t まで進め、発生した出来事をシグナルで通知する。
func advance(t: int) -> void:
	if state == State.IDLE:
		return
	for i in REEL_COUNT:
		if not _started[i] and t >= _begin_times[i]:
			_started[i] = true
			reel_started.emit(i)
	if state == State.STARTING and t >= _stop_enable_time:
		state = State.READY
		stop_enabled.emit()
	if state == State.READY:
		# 停止時刻の早い順に通知する（1回の advance で複数止まっても順序が安定するように）。
		var order: Array[int] = []
		for i in REEL_COUNT:
			if reels[i].state == ReelModel.State.STOPPING and t >= reels[i].stop_time():
				order.append(i)
		order.sort_custom(func(a: int, b: int) -> bool:
			var ta := reels[a].stop_time()
			var tb := reels[b].stop_time()
			return ta < tb or (ta == tb and a < b))
		for i in order:
			reels[i].advance(t)
			reel_stopped.emit(i, reels[i].stopped_index())
		if _all_stopped():
			state = State.IDLE
			all_reels_stopped.emit(result_indices())


func can_lever(t: int) -> bool:
	return state == State.IDLE and t - _last_lever_time >= config.min_game_interval_ms * 1000


func can_stop(reel: int, t: int) -> bool:
	return state == State.READY and reels[reel].can_stop(t)


func is_reel_spinning(reel: int) -> bool:
	return reels[reel].state != ReelModel.State.STOPPED


func result_indices() -> PackedInt32Array:
	var out := PackedInt32Array()
	for r in reels:
		out.append(r.stopped_index())
	return out


## 停止中の出目。[リール][段] の絵柄ID。段は 0=上段, 1=中段, 2=下段。
func visible_symbols() -> Array:
	var out := []
	for i in REEL_COUNT:
		var p := reels[i].stopped_index()
		var strip := config.strips[i]
		out.append([strip.symbol_at(p + 1), strip.symbol_at(p), strip.symbol_at(p - 1)])
	return out


func stop_order() -> Array[int]:
	return _stop_order.duplicate()


func _all_stopped() -> bool:
	for r in reels:
		if r.state != ReelModel.State.STOPPED:
			return false
	return true
