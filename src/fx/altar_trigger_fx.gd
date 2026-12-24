class_name AltarTriggerFx
extends Node
## 運命解放のレバーと、必殺技の封印ボタンを動かしたときの演出（D-106）。結果にも入力にも関わらず、何も待たせない。
## ・運命解放: 魔力の計器から光が玉へ流れ込み、叩きつけた瞬間に祭壇全体が目を覚ます
## ・必殺技: 光の帯が液晶の中の主人公へ飛び、足元に陣が開いて、武器に力が宿ったままになる

var stage: SlotStage3D
var presenter: BattlePresenter
var _mana := PowerStream3D.new()
var _bond := PowerStream3D.new()
var _flows: Array[Dictionary] = []       # { stream, speed, tail_at, t }
var _queue: Array[Dictionary] = []
var _surge: Tween
var _was_active := false


func setup(p_stage: SlotStage3D, p_presenter: BattlePresenter) -> void:
	stage = p_stage
	presenter = p_presenter
	var engine := stage.cabinet.engine
	for s: PowerStream3D in [_mana, _bond]:
		stage.add_child(s)
	_mana.from = engine.mana_dial.center
	_mana.to = engine.fate_lever.knob_point
	_mana.leave = Vector2(-0.01, 0.05)
	_mana.enter = Vector2(0.05, 0.02)
	_mana.width = 0.007
	_mana.spread = 0.012
	_bond.from = engine.seal.cap_point
	_bond.to = _hero_in_lcd
	_bond.leave = Vector2(0.0, 0.26)
	_bond.enter = Vector2(0.05, 0.22)
	_bond.width = 0.013
	_bond.spread = 0.024


## 運命解放を発動した。slammed: レバーを叩きつけた瞬間に呼ぶ（題字）。
func release(slammed: Callable) -> void:
	var engine := stage.cabinet.engine
	var slam := engine.CONFIG.fate_slam_at
	engine.fate_lever.pull()
	AudioManager.play(&"fate_pull", -2.0)
	_flow(_mana, [Color(0.30, 0.89, 0.81), Color(1.0, 0.86, 0.50)], slam * 0.7, slam * 0.5)
	_after(slam, _slam)
	_after(slam, slammed)


func _slam() -> void:
	var engine := stage.cabinet.engine
	engine.wake_circuits(2.0)
	stage.cabinet.flash_gems(2.0)
	stage.flash.flash(Color(0.55, 1.0, 0.92), FxSettings.flash_amount(0.35), 0.45)
	stage.camera.shake(0.55, 0.30)
	stage.lcd.pulse(0.9)
	engine.surge_color = Color(0.36, 0.95, 0.85)
	_stop_surge()
	_surge = create_tween().set_ignore_time_scale(true)
	_surge.tween_property(engine, "surge", 1.0, 0.10)
	_surge.tween_interval(0.35)
	_surge.tween_property(engine, "surge", 0.0, 0.85).set_trans(Tween.TRANS_SINE)
	_surge.tween_callback(engine.end_surge)


## 必殺技を予約した。
func arm(color: Color) -> void:
	stage.cabinet.engine.seal.press()
	AudioManager.play(&"seal_press", -1.0)
	stage.camera.shake(0.30, 0.22)
	stage.lcd.keep_live(1.6)
	_flow(_bond, [color, color.lerp(Color.WHITE, 0.5)], 0.30, 0.22)
	_after(0.26, _bestow.bind(color))


func _bestow(color: Color) -> void:
	var field := stage.field
	var foot := presenter.fx.ally_foot()
	AudioManager.play(&"power_receive", -4.0)
	field.ally.play_battle(&"chant", 0.08)
	presenter.power.kindle(color)
	UltimateFx.sigil(field.fx_layer, foot + Vector3(0, 0.05, 0), 1.7, color, 1.3)
	BattleVfx.column(field.fx_layer, foot, 0.8, 3.4, color, 0.8, 0.55)
	BattleVfx.ring(field.fx_layer, field.ally_center(), 3.0, color, 0.42)
	BattleVfx.motes(field.fx_layer, foot, 1.0, 24, color, 0.9, 2.2)
	stage.lcd.pulse(0.5)


## 予約を取り消した。
func disarm() -> void:
	AudioManager.play(&"seal_cancel", -4.0)
	_drop(_bond)
	presenter.power.calm()
	stage.lcd.keep_live(0.8)


## やり直し・次の戦闘・画面の切り替わり。
func reset() -> void:
	_hand_over()
	stage.cabinet.engine.fate_lever.settle()
	stage.cabinet.engine.seal.settle()


## 戦闘の演出が始まった。祭壇の目覚め（surge）は、ここから BattlePresenter が使う。
func _hand_over() -> void:
	_queue.clear()
	_drop(_mana)
	_drop(_bond)
	if _surge != null and _surge.is_valid():
		_stop_surge()
		stage.cabinet.engine.end_surge()


func _stop_surge() -> void:
	if _surge != null:
		_surge.kill()
		_surge = null


func _after(seconds: float, action: Callable) -> void:
	_queue.append({"t": seconds, "call": action})


## 帯を流す。reach 秒で届き、stay 秒あとから尾が追いかける。
func _flow(stream: PowerStream3D, colors: Array[Color], reach: float, stay: float) -> void:
	_drop(stream)
	stream.colors = colors
	_flows.append({"stream": stream, "speed": 1.0 / maxf(reach, 0.05), "stay": stay, "t": 0.0})


func _drop(stream: PowerStream3D) -> void:
	_flows = _flows.filter(func(f: Dictionary) -> bool: return f.stream != stream)
	stream.clear()


## 液晶に映っている主人公の体の位置（ボタンと同じ奥行きの点）。
func _hero_in_lcd() -> Vector3:
	var cam := stage.camera
	var depth := maxf(-(cam.global_transform.affine_inverse() * stage.cabinet.engine.seal.cap_point()).z, 1.0)
	return cam.project_position(stage.lcd.project(stage.field.ally_center()), depth)


func _process(delta: float) -> void:
	if stage == null:
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	if presenter.active and not _was_active:
		_hand_over()
	_was_active = presenter.active
	for q in _queue:
		q.t -= real
	while not _queue.is_empty() and float(_queue[0].t) <= 0.0:
		(_queue.pop_front().call as Callable).call()
	for f: Dictionary in _flows.duplicate():
		f.t += real
		var s: PowerStream3D = f.stream
		s.head = minf(f.t * f.speed, PowerStream3D.END)
		s.tail = maxf(f.t - f.stay, 0.0) * f.speed
		s.step(real)
		if s.tail >= PowerStream3D.END:
			_drop(s)
