class_name FxDirector3D
extends FxDirector
## 3D 版の演出の進行役。基本の反応（音・揺れ・始動演出）は FxDirector のまま使い、
## 3D 空間ならではの演出（カメラ・ランタン・光の粒・魔法陣）をここで足す。

var backdrop: Backdrop3D
## ダメージ数字など 2D の演出を置く層。
var hud_fx: Node

var _extra: Array[Tween] = []


func play(fx_name: StringName) -> bool:
	match fx_name:
		&"cam_zoom": play_camera_zoom()
		&"cam_dolly": play_camera_dolly()
		&"cam_slow": play_slow_motion()
		&"cam_dof": play_depth_of_field()
		&"awaken": play_awaken()
		_: return super.play(fx_name)
	return true


## ズームして戻る。
func play_camera_zoom() -> void:
	var rig: CameraRig3D = camera
	rig.zoom_to(rig.home_fov - 10.0 * intensity, 0.35 / speed)
	_later(0.35 / speed + 0.8 * duration_scale, func() -> void: rig.reset_view(0.5 / speed))


## リールへゆっくり寄って戻る（ドリーイン）。
func play_camera_dolly() -> void:
	var rig: CameraRig3D = camera
	rig.dolly_in(0.30 * intensity, 1.2 / speed, Vector3(0.0, Cabinet3D.REEL_Y, Cabinet3D.REEL_R))
	_later(1.2 / speed + 0.8 * duration_scale, func() -> void: rig.reset_view(0.7 / speed))


func play_slow_motion() -> void:
	(camera as CameraRig3D).slow_motion(clampf(0.5 / maxf(intensity, 0.2), 0.1, 1.0) * 0.6, 1.0 * duration_scale)


## 背景をぼかして筐体を際立たせ、元へ戻す。
func play_depth_of_field() -> void:
	var rig: CameraRig3D = camera
	rig.set_dof(0.12 * intensity, 2.8, 0.4 / speed)
	_later(0.4 / speed + 1.2 * duration_scale, func() -> void: rig.set_dof(0.0, 2.8, 0.5 / speed))


## 空間の覚醒（簡易版）: 魔法陣とランタンと宝石が一斉に強く光る。大当たり演出の土台。
func play_awaken() -> void:
	flash.flash(Color(0.6, 1.0, 0.92), 0.45 * intensity, 0.6)
	camera.shake(0.5 * intensity, 0.5)
	cabinet.flash_gems(1.5 * intensity)
	AudioManager.play(&"impact")
	AudioManager.play(&"glow")
	var tw := _tween()
	tw.tween_method(backdrop.set_circle_energy, 3.0 * intensity, 0.22, 2.5 * duration_scale).set_ease(Tween.EASE_IN)
	var tw2 := _tween()
	tw2.tween_method(backdrop.set_lanterns, 2.2, 1.0, 2.0 * duration_scale)
	for i in 3:
		SparkBurst3D.spawn(fx_layer, cabinet.global_position + Vector3((i - 1) * 0.7, 1.75, 0.4), intensity, 1.1 * duration_scale)


func _spawn_sparks() -> void:
	SparkBurst3D.spawn(fx_layer, cabinet.global_position + Vector3(0.0, Cabinet3D.REEL_Y, 0.75), intensity, 0.9 * duration_scale)


func _spawn_damage(value: int) -> void:
	var cam := camera as Camera3D
	var world: Vector3 = cabinet.global_position + Vector3(0.0, 1.95, 0.0)
	var at := cam.unproject_position(world)
	at += Vector2(FxSettings.rng.randf_range(-120.0, 120.0), FxSettings.rng.randf_range(-20.0, 30.0))
	DamageNumber.spawn(hud_fx, at, -value, intensity, 1.0 * duration_scale)


## フリーズ: 基本の消灯・無音に加えて、ランタン消灯・光の粒の停止・カメラの接近を行う。
func _start_freeze(duration: float) -> void:
	super._start_freeze(duration)
	var rig: CameraRig3D = camera
	var release := maxf(duration - 0.12, 0.05)
	backdrop.motes.speed_scale = 0.0
	var tw := _tween()
	tw.tween_method(backdrop.set_lanterns, 1.0, 0.03, minf(0.4, release * 0.3))
	rig.dolly_in(0.22, release, Vector3(0.0, Cabinet3D.REEL_Y, Cabinet3D.REEL_R))
	rig.set_dof(0.10, 2.8, release * 0.5)
	var end := _tween()
	end.tween_interval(release)
	end.tween_callback(func() -> void:
		backdrop.motes.speed_scale = 1.0
		backdrop.set_lanterns(1.0)
		cabinet.flash_gems(1.5)
		rig.reset_view(0.35)
		var glow := _tween()
		glow.tween_method(backdrop.set_circle_energy, 2.2, 0.22, 1.8))


func _kill_tweens() -> void:
	super._kill_tweens()
	if backdrop:
		backdrop.motes.speed_scale = 1.0
		backdrop.set_lanterns(1.0)
		backdrop.set_circle_energy(0.22)
	if camera is CameraRig3D:
		(camera as CameraRig3D).reset_view(0.2)


func _later(seconds: float, action: Callable) -> void:
	var tw := _tween()
	tw.tween_interval(seconds)
	tw.tween_callback(action)
