class_name CharacterStage3D
extends SceneView3D
## 主人公を選ぶ画面の 3D。全員が遺跡の祭壇に立ち、選んだ 1 人が前へ出て、的の石碑に必殺技を見せる。見た目だけ。

const HEIGHT := 1.75
const FRONT := Vector3(0.15, 0.0, 0.0)
const TARGET := Vector3(2.0, 0.0, -5.2)
const CAM := [Vector3(1.75, 1.55, 6.3), Vector3(1.75, 1.02, 0.0), 36.0]       # 位置、見る点、画角
const CAM_SHOW := [Vector3(2.7, 1.0, 7.0), Vector3(2.7, 2.3, -2.4), 44.0]    # 必殺技を見せるとき

var heroes: Array[PlayerCharacter3D] = []
var picked := -1
## 必殺技を見せている最中か。
var showing := false

var _fx: Node3D
var _cam: Camera3D
var _env: Environment
var _spot: SpotLight3D
var _rim: OmniLight3D
var _target: Node3D
var _cam_mix := 0.0
var _shake := 0.0
var _token := 0
var _move: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	setup_view()
	var world := Node3D.new()
	_vp.add_child(world)
	_env = Environment.new()
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_depth_begin = 9.0
	_env.fog_depth_end = 34.0
	_env.fog_density = 0.85
	PropLib.gloom(_env, Color(0.34, 0.50, 0.72), Color(0.05, 0.12, 0.15), 0.66)
	var we := WorldEnvironment.new()
	we.environment = _env
	world.add_child(we)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-46, -32, 0)
	moon.light_color = Color(0.58, 0.74, 1.0)
	moon.light_energy = 0.20
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 26.0
	world.add_child(moon)
	_cam = Camera3D.new()
	world.add_child(_cam)
	_cam.current = true
	_build_hall(world)
	_spot = SpotLight3D.new()
	_spot.position = Vector3(1.4, 4.6, 4.2)
	_spot.light_color = Color(1.0, 0.90, 0.76)
	_spot.light_energy = 4.0
	_spot.spot_range = 11.0
	_spot.spot_angle = 24.0
	_spot.spot_attenuation = 0.8
	_spot.shadow_enabled = true
	world.add_child(_spot)
	_spot.look_at(FRONT + Vector3(0, 0.9, 0), Vector3.UP)
	_rim = PropLib.omni(world, Color.WHITE, 1.6, FRONT + Vector3(0.9, 1.9, -1.3), 2.6)
	_fx = Node3D.new()
	world.add_child(_fx)
	for path in PlayerCharacter3D.ROSTER.slice(0, PlayerCharacter3D.open_count()):
		var c: PlayerCharacter3D = (load(PlayerCharacter3D.SCENE) as PackedScene).instantiate()
		c.follows_selection = false
		c.data = load(path)
		c.height = HEIGHT
		world.add_child(c)
		c.hold_own()
		heroes.append(c)


func _build_hall(world: Node3D) -> void:
	var far := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(80, 45)
	far.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/art/backgrounds/ruins_hall_far.png")
	m.albedo_color = Color(0.12, 0.24, 0.29)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	far.material_override = m
	far.position = Vector3(0, 7.5, -40)
	world.add_child(far)
	var tiles: Array[Transform3D] = []
	for x in 5:
		for z in 3:
			tiles.append(PropLib.at(Vector3(-14.0 + 8.0 * x, 0, 4.0 - 8.0 * z)))
	PropLib.scatter(world, &"floor_tile", tiles)
	for i in 5:
		PropLib.place(world, &"wall_arch", Vector3(-10.0 + 6.4 * i, 0, -11.5 - 0.5 * absf(i - 2)), 0.0, 1.35)
	for x: float in [-3.6, 7.2]:
		PropLib.place(world, &"pillar_glyph", Vector3(x, 0, -4.6), 0.0, 1.2)
	PropLib.place(world, &"pillar_broken", Vector3(-4.6, 0, -1.6), 40.0, 1.1)
	PropLib.place(world, &"crystal_teal", Vector3(-3.5, 0, -3.0), 20.0, 1.0)
	PropLib.place(world, &"crystal_purple", Vector3(5.6, 0, -5.4), -30.0, 1.0)
	for at: Vector3 in [Vector3(-3.0, 0, -6.6), Vector3(5.0, 0, -8.0)]:
		PropLib.place(world, &"brazier", at, 0.0, 1.0)
		PropLib.flame(world, at + Vector3(0, 1.15, 0), 0.5)
		PropLib.omni(world, PropLib.WARM, 1.8, at + Vector3(0, 1.8, 0.6), 6.0)
	_target = Node3D.new()
	_target.position = TARGET
	world.add_child(_target)
	PropLib.place(_target, &"stele", Vector3.ZERO, 0.0, 1.0)
	PropLib.motes(world, 36, Vector3(1, 2.2, -1), Vector3(6, 2.0, 4.0), Color(0.60, 0.90, 1.0, 0.45), 0.04)


## 後ろで待つ場所。選んでいない人が増えても、左の奥から並ぶ。
func _wait_place(order: int) -> Vector3:
	return Vector3(-1.75 - 0.9 * order, 0.0, -1.9 - 0.7 * order)


## i 番の人を前へ出す。
func pick(i: int, instant: bool = false) -> void:
	stop()
	picked = i
	if _move:
		_move.kill()
	_move = null if instant else create_tween().set_parallel()
	var order := 0
	for k in heroes.size():
		var h := heroes[k]
		var to := FRONT if k == i else _wait_place(order)
		if k != i:
			order += 1
		var yaw := 0.16 if k == i else 0.55
		if instant:
			h.position = to
			h.rotation.y = yaw
			h.play_stance()
		else:
			h.play_move(4.0)
			_move.tween_property(h, "position", to, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
			_move.tween_property(h, "rotation:y", yaw, 0.30)
			_move.tween_callback(h.play_stance).set_delay(0.34)
	var color := heroes[i].data.color
	_rim.light_color = color
	UltimateFx.sigil(_fx, FRONT + Vector3(0, 0.03, 0), 1.35, color, 1.6, Vector3.UP, 0.3)
	BattleVfx.motes(_fx, FRONT, 1.1, 26, color, 1.4, 1.6)


## 見せている途中の必殺技をやめて、もとの姿へ戻す。
func stop() -> void:
	_token += 1
	showing = false
	for c in _fx.get_children():
		c.queue_free()
	if picked >= 0:
		var h := heroes[picked]
		h.position = FRONT
		h.rotation.y = 0.16
		h.play_stance()


## 選んでいる人の必殺技を見せる。style は UltimateData.style。
func show_ultimate(style: StringName) -> void:
	stop()
	if _move:
		_move.custom_step(1.0)
	showing = true
	var token := _token
	var h := heroes[picked]
	h.rotation.y = _yaw_to(TARGET, h.position)
	if style == &"meteor":
		await _meteor(h, token)
	elif style == &"gun":
		await _gun(h, token)
	else:
		await _blade(h, token)
	if token == _token:
		stop()


func _yaw_to(to: Vector3, from: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)


func _wait(seconds: float, token: int) -> bool:
	await get_tree().create_timer(seconds).timeout
	return token == _token and is_visible_in_tree()


func _fly(h: PlayerCharacter3D, to: Vector3, seconds: float, token: int) -> bool:
	var from := h.position
	var t := 0.0
	while t < 1.0:
		await get_tree().process_frame
		if token != _token:
			return false
		t = minf(t + get_process_delta_time() / seconds, 1.0)
		h.position = from.lerp(to, t)
		h.rotation.y = _yaw_to(TARGET, h.position)
	return true


func _blade(h: PlayerCharacter3D, token: int) -> void:
	var color := h.data.color
	var at := TARGET + Vector3(0, 1.4, 0)
	var facing := ((TARGET - FRONT) * Vector3(1, 0, 1)).normalized()
	h.play_battle(&"iai_ready")
	BattleVfx.gather(_fx, FRONT + Vector3(0, 1.0, 0), 1.8, 60, color, 0.5)
	AudioManager.play(&"battle_charge", -6.0)
	if not await _wait(0.45, token):
		return
	UltimateFx.leap(_fx, FRONT, color)
	AudioManager.play(&"ult_leap", -3.0)
	h.play_battle(&"rise", 0.0)
	if not await _fly(h, FRONT.lerp(TARGET, 0.5) + Vector3(0, 3.6, 0), 0.32, token):
		return
	var right := facing.cross(Vector3.UP)
	for i in 5:
		var side := 1.0 if i % 2 == 0 else -1.0
		if not await _fly(h, at - facing * 1.7 + right * side * 1.4 + Vector3(0, 0.3 + 0.3 * (i % 3), 0), 0.07, token):
			return
		h.play_battle(&"air_a" if i % 2 == 0 else &"air_b", 0.0)
		if not await _wait(0.05, token):
			return
		UltimateFx.air_cut(_fx, at, facing, _cam.global_basis.x, color, i)
		AudioManager.play(&"ult_slash", -6.0, 1.0 + 0.05 * i)
		_struck(0.35, side)
		if not await _wait(0.09, token):
			return
	h.play_battle(&"dive", 0.04)
	var near := TARGET - facing * 1.7
	if not await _fly(h, near + Vector3(0, 4.6, 0), 0.16, token) or not await _wait(0.16, token):
		return
	if not await _fly(h, near, 0.08, token):
		return
	h.play_battle(&"land", 0.0)
	UltimateFx.sky_split(_fx, TARGET, at, facing, color)
	AudioManager.play(&"ult_dive", -2.0)
	_struck(1.0, 1.0)
	await _wait(1.1, token)


func _meteor(h: PlayerCharacter3D, token: int) -> void:
	var color := h.data.color
	h.play_battle(&"chant")
	AudioManager.play(&"meteor_chant", -3.0)
	UltimateFx.sigil(_fx, FRONT + Vector3(0, 0.04, 0), 2.0, color, 2.4, Vector3.UP, 0.32)
	BattleVfx.motes(_fx, FRONT, 1.8, 50, color, 1.8, 2.4)
	BattleVfx.gather(_fx, FRONT + Vector3(0.4, 2.1, 0), 2.0, 60, color, 0.8)
	if not await _wait(0.75, token):
		return
	var sky := TARGET + Vector3(-0.3, 6.4, -3.0)
	var fall := (TARGET - sky).normalized()
	UltimateFx.sigil(_fx, sky, 3.1, color, 2.0, -fall, 0.3)
	UltimateFx.sigil(_fx, sky - fall, 1.9, Color(1.0, 0.66, 0.30), 1.8, -fall, 0.35)
	if not await _wait(0.65, token):
		return
	h.play_battle(&"call_star", 0.0)
	AudioManager.play(&"meteor_fall", -3.0)
	UltimateFx.meteor(_fx, sky - fall * 4.0, TARGET + Vector3(0, 1.2, 0), 2.7, 0.8)
	UltimateFx.shards(_fx, TARGET, 5, 3.2, 0.8)
	_shake = maxf(_shake, 0.25)
	if not await _wait(0.8, token):
		return
	UltimateFx.impact(_fx, TARGET, 2.6)
	AudioManager.play(&"meteor_impact", -2.0)
	_struck(1.0, 1.0)
	await _wait(1.3, token)


func _gun(h: PlayerCharacter3D, token: int) -> void:
	var color := h.data.color
	h.play_battle(&"gun_up")
	AudioManager.play(&"gun_load", -3.0)
	if not await _wait(0.70, token):
		return
	h.play_battle(&"gun_aim")
	if not await _wait(0.30, token):
		return
	var gun := h.socket(&"hand_r").get_child(0) as Node3D
	for i in 26:
		var tip: Vector3 = gun.global_transform * (gun.get_meta(&"tip") as Vector3)
		var last := i == 25
		var to := TARGET + Vector3(FxSettings.rng.randf_range(-0.45, 0.45), 1.35 + FxSettings.rng.randf_range(-0.6, 0.6), 0.3)
		var way := (to - tip).normalized()
		h.kick(1.6 if last else 0.8)
		GunFx.muzzle(_fx, tip, way, way.cross(Vector3.UP), 1.6 if last else 0.7)
		GunFx.tracer(_fx, tip, to, color, 0.05, 1.6 if last else 0.8)
		AudioManager.play(&"gun_blast" if last else &"gun_shot", -5.0, 1.0 if last else FxSettings.rng.randf_range(0.94, 1.06))
		if not await _wait(0.05, token):
			return
		GunFx.hit(_fx, to, -way, color, 1.0 if last else 0.4)
		if last:
			UltimateFx.impact(_fx, TARGET, 2.2, true)
			AudioManager.play(&"gun_shells", -5.0)
		_struck(1.0 if last else 0.18, 1.0 if i % 2 == 0 else -1.0)
		if i == 24 and not await _wait(0.25, token):
			return
	await _wait(1.0, token)


## 的の石碑が揺れる。
func _struck(power: float, side: float) -> void:
	_shake = maxf(_shake, 0.25 + 0.6 * power)
	var tw := _target.create_tween()
	tw.tween_property(_target, "rotation:z", 0.10 * power * side, 0.03)
	tw.tween_property(_target, "rotation:z", 0.0, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_cam_mix = lerpf(_cam_mix, 1.0 if showing else 0.0, 1.0 - exp(-delta * 5.0))
	_shake = move_toward(_shake, 0.0, delta * 1.8)
	var amount := _shake * _shake * FxSettings.shake_amount(0.16)
	var off := Vector3(sin(Time.get_ticks_msec() * 0.071), cos(Time.get_ticks_msec() * 0.093), 0) * amount
	_cam.fov = lerpf(CAM[2], CAM_SHOW[2], _cam_mix)
	_cam.position = (CAM[0] as Vector3).lerp(CAM_SHOW[0], _cam_mix) + off
	_cam.look_at((CAM[1] as Vector3).lerp(CAM_SHOW[1], _cam_mix) + off * 0.5, Vector3.UP)
