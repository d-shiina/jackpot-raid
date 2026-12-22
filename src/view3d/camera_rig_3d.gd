class_name CameraRig3D
extends Camera3D
## 演出用の機能を持つカメラ。
##
## 通常時（目押し中）は固定。動かすのは演出のときだけで、どの動きも reset_view() で元に戻る。
## 揺れは位置を動かさず h_offset / v_offset とわずかな回転で付けるので、
## ドリーやパンと重ねても破綻しない。
##
## スローモーションは Engine.time_scale を変えるが、スロットのロジック時刻は実時間で進むため
## 目押しの判定には影響しない（見た目の動きだけが遅くなる）。

@export var max_shake: Vector2 = Vector2(0.035, 0.028)
@export var max_roll: float = 0.012

var home_position: Vector3
var home_target: Vector3
var home_fov: float

var _target: Vector3
var _trauma := 0.0
var _decay := 1.6
var _time := 0.0
var _noise := FastNoiseLite.new()
var _tween: Tween
var _dof_tween: Tween
var _driven := false
var _time_tween: Tween


## 定位置を決める。position から target を見る。
func setup(p_position: Vector3, p_target: Vector3, p_fov: float) -> void:
	home_position = p_position
	home_target = p_target
	home_fov = p_fov
	position = p_position
	_target = p_target
	fov = p_fov
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 1.0
	_noise.seed = FxSettings.rng.randi()
	var attr := CameraAttributesPractical.new()
	attr.dof_blur_far_enabled = false
	attr.dof_blur_amount = 0.0
	attributes = attr
	_apply_look()


## 定位置そのものを変えて、そこへ移る（戦闘カメラの構図の切り替え）。duration 0 で即座に。
func set_home(p_position: Vector3, p_target: Vector3, p_fov: float, duration: float = 0.35,
		trans: Tween.TransitionType = Tween.TRANS_SINE, p_ease: Tween.EaseType = Tween.EASE_IN_OUT) -> void:
	home_position = p_position
	home_target = p_target
	home_fov = p_fov
	if duration <= 0.0:
		if _tween:
			_tween.kill()
		position = p_position
		_target = p_target
		fov = p_fov
		_apply_look()
		return
	var tw := _move().set_parallel(true).set_ignore_time_scale(true)
	tw.tween_property(self, "position", p_position, duration).set_trans(trans).set_ease(p_ease)
	tw.tween_property(self, "_target", p_target, duration).set_trans(trans).set_ease(p_ease)
	tw.tween_property(self, "fov", p_fov, duration).set_trans(trans).set_ease(p_ease)


## 揺れをすぐ止める（目押しが始まるとき）。
func stop_shake() -> void:
	_trauma = 0.0
	h_offset = 0.0
	v_offset = 0.0
	rotation.z = 0.0


## カメラシェイク。intensity は 0..1 程度。
func shake(intensity: float = 0.5, duration: float = 0.35) -> void:
	var amount := FxSettings.shake_amount(intensity)
	if amount <= 0.0:
		return
	_trauma = clampf(maxf(_trauma, amount), 0.0, 1.5)
	_decay = _trauma / maxf(duration, 0.05)


## ズーム（画角の変更）。
func zoom_to(p_fov: float, duration: float = 0.5) -> void:
	_move().tween_property(self, "fov", p_fov, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## ドリー（カメラ自体の移動）とパン（注視点の移動）。
func move_to(p_position: Vector3, p_target: Vector3, duration: float = 0.8) -> void:
	var tw := _move().set_parallel(true)
	tw.tween_property(self, "position", p_position, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "_target", p_target, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 注視点へ向かって寄る。amount は 0..1（1 で注視点まで）。
func dolly_in(amount: float = 0.35, duration: float = 1.2, p_target: Vector3 = Vector3.INF) -> void:
	var tgt := home_target if p_target == Vector3.INF else p_target
	move_to(home_position.lerp(tgt, clampf(amount, 0.0, 0.9)), tgt, duration)


## 演出の時刻から直接動かす（祝福演出が毎フレーム呼ぶ）。approach は定位置から注視点へ寄る割合（負で引く）、zoom は画角の差（度）。
func drive(approach: float, zoom: float) -> void:
	if _tween:
		_tween.kill()
		_tween = null
	_driven = true
	position = home_position + (home_target - home_position) * approach
	_target = home_target
	fov = clampf(home_fov + zoom, 10.0, 90.0)


## drive() をやめて定位置へ戻す。動かしていなければ何もしない。
func release_drive() -> void:
	if _driven:
		_driven = false
		position = home_position
		_target = home_target
		fov = home_fov


## 定位置へ戻す。
func reset_view(duration: float = 0.6) -> void:
	var tw := _move().set_parallel(true)
	tw.tween_property(self, "position", home_position, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "_target", home_target, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "fov", home_fov, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	set_dof(0.0, 0.0, duration)


## 被写界深度。amount 0 で無効。focus_distance より遠くがぼける。
func set_dof(amount: float, focus_distance: float = 2.6, duration: float = 0.5) -> void:
	if not FxSettings.dof_enabled:
		amount = 0.0
	var attr := attributes as CameraAttributesPractical
	if _dof_tween:
		_dof_tween.kill()
	if amount > 0.0:
		attr.dof_blur_far_enabled = true
		attr.dof_blur_far_distance = focus_distance
		attr.dof_blur_far_transition = 1.5
	_dof_tween = create_tween()
	_dof_tween.tween_property(attr, "dof_blur_amount", amount, maxf(duration, 0.01))
	if amount <= 0.0:
		_dof_tween.tween_callback(func() -> void: attr.dof_blur_far_enabled = false)


## スローモーション。hold 秒（実時間）だけ scale 倍速にして元へ戻す。
func slow_motion(scale: float = 0.3, hold: float = 0.8, ease_time: float = 0.25) -> void:
	if _time_tween:
		_time_tween.kill()
	# time_scale が変わっても実時間で進むよう、スケールを無視するトゥイーンにする
	_time_tween = create_tween().set_ignore_time_scale(true)
	_time_tween.tween_property(Engine, "time_scale", scale, ease_time)
	_time_tween.tween_interval(hold)
	_time_tween.tween_property(Engine, "time_scale", 1.0, ease_time)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	_apply_look()
	if _trauma <= 0.0:
		h_offset = 0.0
		v_offset = 0.0
		return
	# 揺れはスローモーション中も実時間で減衰させる
	var real_delta := delta / maxf(Engine.time_scale, 0.01)
	_time += real_delta
	_trauma = maxf(_trauma - _decay * real_delta, 0.0)
	var power := _trauma * _trauma
	var t := _time * 38.0
	h_offset = _noise.get_noise_2d(t, 0.0) * max_shake.x * power
	v_offset = _noise.get_noise_2d(0.0, t) * max_shake.y * power
	rotation.z = _noise.get_noise_2d(t, 77.0) * max_roll * power


func _apply_look() -> void:
	if position.distance_squared_to(_target) > 0.0001:
		look_at(_target, Vector3.UP)


func _move() -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	return _tween
