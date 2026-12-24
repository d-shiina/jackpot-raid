class_name EnemyRig3D
extends Node3D
## 骨と動きの付いた敵のモデル（assets/models/enemies/<id>.glb、tools/blender/build_enemy.py で作る）。
## 動きの再生・溜まり具合・発光だけを受け持つ。いつ何を見せるかは Boss3D が決める。

const DIR := "res://assets/models/enemies/%s.glb"
## 影を落とす形の粗さ。小さいほど粗い（1 で見えている体と同じ）。
const SHADOW_LOD := 0.2
const LOOPS: Array[StringName] = [&"idle", &"broken"]
## 当たる瞬間（秒）。build_enemy.py のキーと合わせる。
const IMPACT := {&"attack": 0.5, &"heavy": 0.8}
## 敵 → 溜まり具合 0〜1 のときの Charge の骨の大きさ。
const CHARGE_SIZE := {&"mosslim": Vector2(0.78, 1.22), &"mol": Vector2(0.94, 1.16), &"odds_eater": Vector2(0.62, 1.34)}
## 敵 → 発光の強さ（溜まり具合 0 と 1）。ふだんは控えめ、溜まるほど強い。
const GLOW := {&"mimic": Vector2(0.25, 0.7), &"mol": Vector2(0.38, 0.85), &"mol_second": Vector2(0.30, 0.75), &"scrap_golem": Vector2(0.55, 1.8),
	&"float_eye": Vector2(0.30, 0.8), &"odds_eater": Vector2(0.06, 0.32), &"lamp_wisp": Vector2(0.34, 0.6), &"ordia_final": Vector2(0.45, 1.0)}
## 敵 → 回り続ける部品。[骨, 軸, ふだんの速さ, 溜まりきったときに足す速さ]（回転/秒）。攻撃の溜めの間も速くなり、崩れるとほぼ止まる。
const SPIN := {
	&"gear_rat": [[&"Wheel", Vector3(-1, 0, 0), 0.12, 2.2]],
	&"float_eye": [[&"Ring1", Vector3(0, 0, 1), 0.05, 0.3], [&"Ring2", Vector3(0.494, 0.867, 0.067), -0.10, -0.4]],
	&"scrap_golem": [[&"Core", Vector3(0, 0, -1), 0.05, 1.6]],
	&"clock_bird": [[&"Hands", Vector3(0, 0, -1), 0.10, 0.0]],
	&"fate_warden": [[&"ShieldOuter", Vector3(0.783, 0, 0.622), 0.03, 0.0], [&"ShieldInner", Vector3(0.783, 0, 0.622), -0.07, 0.0]],
	&"time_executor": [[&"Dial", Vector3(0, 0, -1), 0.03, 0.12]],
	&"lamp_wisp": [[&"Orb1", Vector3(0, 1, 0), 0.10, 0.0], [&"Orb2", Vector3(0, 1, 0), -0.13, 0.0], [&"Orb3", Vector3(0, 1, 0), 0.08, 0.0]],
	&"mol_second": [[&"Gear", Vector3(0, 0, -1), 0.12, 0.9]],
	&"ordia": [[&"RingA", Vector3(-0.234, -0.868, -0.438), 0.05, 0.0], [&"RingB", Vector3(0.137, 0.870, 0.473), 0.07, 0.0], [&"Halo", Vector3(0, 0, 1), 0.03, 0.0], [&"Debris", Vector3(0, 1, 0), 0.0, 0.0]],
	&"ordia_final": [[&"Reel1", Vector3(1, 0, 0), 0.10, 0.0], [&"Reel2", Vector3(1, 0, 0), -0.14, 0.0], [&"Reel3", Vector3(1, 0, 0), 0.18, 0.0], [&"Core", Vector3(0, 1, 0), 0.10, 0.0]],
}
## ゆっくり漂うだけの部品。[骨, 上下の幅, 1 往復の秒数, 左右へ振れる角度（度）]
const DRIFT := {
	&"ordia": [[&"Debris", 0.018, 5.2, 7.0]],
	&"ordia_final": [[&"LeftShell", 0.022, 4.6, 4.0], [&"RightShell", 0.022, 5.4, -4.0]],
}
## 正体を隠している敵 → 隠している間の姿。はじめて攻撃する・攻撃を受けると本来の姿になる（Boss3D）。
const DISGUISE := {&"mimic": &"mimic_box"}
## 図鑑で見比べられる別の姿。
const FORMS := {
	&"mimic": [[&"mimic", "本性"], [&"mimic_box", "擬態"]],
	&"mol": [[&"mol", "第1形態"], [&"mol_second", "第2形態"]],
	&"ordia": [[&"ordia", "第1形態"], [&"ordia_final", "最終形態"]],
}
## 煙突や歯車から噴く蒸気。[骨, 位置（モデルの座標）の並び, 噴き始める溜まり具合]（Body の骨は、同じ名前のメッシュがあるため取り込みで Body_2 になる）
const STEAM := {
	&"gear_rat": [&"Body_2", [Vector3(0.0, 0.72, 0.05)], 0.95],
	&"scrap_golem": [&"Torso", [Vector3(-0.10, 1.0, -0.02), Vector3(0.20, 1.0, -0.02)], 0.30],
}

var id: StringName
var player: AnimationPlayer
## 口や腹のリール（ミミック・モール第 2 形態）。無い敵では null。
var reels: EnemyReels3D
var _skeleton: Skeleton3D
var _charge_bone := -1
var _charge := 0.0
var _charge_shown := 0.0
var _mats: Array[Material] = []
var _angles := PackedFloat32Array()
var _spin_bones := PackedInt32Array()
var _time := 0.0
var _steam: Array[GPUParticles3D] = []
## 構えたまま待つか（コケガニの石殻、番人の反撃の構え）。
var _hold := false
## いまの合図（時間窃盗・視覚干渉）と、残り秒。
var _cue: StringName
var _cue_left := 0.0
var _aim := 0.0
## ランプウィスプの残りの灯火。
var _orbs := 3
var _orb_size := PackedFloat32Array([1.0, 1.0, 1.0])
## 針の角度（時の執行者）。いまと目標、ラジアン。
var _hand := 0.0
var _hand_to := 0.0
## 盾を失ったか（運命の番人）。0〜1 で消えていく。
var _lost := 0.0
var _lost_to := 0.0


static func exists(enemy_id: StringName) -> bool:
	return ResourceLoader.exists(DIR % enemy_id)


static func create(enemy_id: StringName) -> EnemyRig3D:
	var rig := EnemyRig3D.new()
	rig.id = enemy_id
	rig.name = "Rig"
	var model: Node3D = (load(DIR % enemy_id) as PackedScene).instantiate()
	rig.add_child(model)
	rig.player = model.find_child("AnimationPlayer", true, false)
	rig.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL   # 時間は Boss3D が進める
	for n in LOOPS:
		rig.player.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	rig._skeleton = model.find_child("Skeleton3D", true, false)
	rig._charge_bone = rig._skeleton.find_bone("Charge")
	var own: Array[StringName] = [&"Charge", &"Pupil", &"Needles", &"Pendulum"]   # ゲーム側が決める骨
	for s: Array in SPIN.get(enemy_id, []):
		own.append(s[0])
		rig._spin_bones.append(rig._skeleton.find_bone(s[0]))
		rig._angles.append(0.0)
	for d: Array in DRIFT.get(enemy_id, []):
		own.append(d[0])
	rig._free_bones(own)
	rig._add_steam()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():   # 同じ敵が並んでも、発光は 1 体ずつ変える
			var mat := FigureLook.make_paint(mi.mesh.surface_get_material(i))
			mi.set_surface_override_material(i, mat)
			rig._mats.append(mat)
		rig._cast_rough(mi)
	rig.reels = EnemyReels3D.attach(rig._skeleton, enemy_id)   # 上の発光の対象に入れないよう、あとで付ける
	rig.player.play(&"idle")
	rig.advance(0.0, 1.0)
	return rig


## 影だけを、粗い形の写しから落とす。影は 1 コマに何度も描き直され、描く面の半分以上を占めるため。見えている体の細かさは変わらない。
func _cast_rough(mi: MeshInstance3D) -> void:
	var caster := MeshInstance3D.new()
	caster.name = "%sShadow" % mi.name
	caster.mesh = mi.mesh
	caster.skin = mi.skin
	caster.transform = mi.transform
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	caster.lod_bias = SHADOW_LOD
	mi.add_sibling(caster)
	caster.skeleton = caster.get_path_to(_skeleton)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 動きを始める。blend は前の姿からつなぐ秒数。
func play(clip: StringName, blend: float = 0.08) -> void:
	if LOOPS.has(clip) and player.current_animation == clip:
		return
	player.stop(true)
	player.play(clip, blend)


func length(clip: StringName) -> float:
	return player.get_animation(clip).length


## 待機の姿: ふだんは idle、構えている間は防御の姿で止まる。
func rest(broken: bool) -> void:
	if broken:
		play(&"broken", 0.25)
	elif _hold:
		if player.assigned_animation != &"guard":
			play(&"guard", 0.25)
	else:
		play(&"idle", 0.25)


## 蓄積・満腹度など、溜まり具合（0〜1）。
func set_charge(rate: float) -> void:
	_charge = clampf(rate, 0.0, 1.0)


## 戦闘の状態を姿に写す（省いた項目は変えない）。
## hold: 構えたまま待つ　lost: 盾を失った　tick: 大技までに刻んだ数（時計の針が 1 つ 30 度進む）
func set_state(state: Dictionary) -> void:
	_hold = state.get("hold", _hold)
	_lost_to = 1.0 if state.get("lost", _lost_to > 0.5) else 0.0
	if state.has("tick"):
		_hand_to = -deg_to_rad(30.0) * int(state.tick)


## 固有の行動の合図。steal: 時計の針が逆回りする　gaze: 瞳孔が縦に細くなり、輪が照準の形にそろう　heal: 灯火を 1 つ放つ
func cue(kind: StringName, seconds: float = 1.6) -> void:
	_cue = kind
	_cue_left = seconds
	if kind == &"heal_ally" and id == &"lamp_wisp":
		_orbs = maxi(_orbs - 1, 0)


## 合図・灯火・針・構えを、戦闘の始めの状態に戻す。
func reset() -> void:
	_cue = &""
	_cue_left = 0.0
	_hold = false
	_orbs = 3
	_lost = 0.0
	_lost_to = 0.0
	_hand = 0.0
	_hand_to = 0.0
	set_charge(0.0)
	if reels != null:
		reels.reset()


## delta 秒進める。glow: Boss3D の目の明るさ（攻撃の溜めで強く、崩れると弱く、倒れると 0）。
func advance(delta: float, glow: float) -> void:
	player.advance(delta)
	if _hold and player.current_animation == &"guard" and player.current_animation_position > 0.5:
		player.seek(0.5, true)   # 構えきった姿で止める
	_time += delta
	_cue_left = maxf(_cue_left - delta, 0.0)
	var soft := 1.0 - exp(-delta * 5.0)
	_charge_shown = lerpf(_charge_shown, _charge, soft)
	if _charge_bone >= 0 and CHARGE_SIZE.has(id):
		var k: Vector2 = CHARGE_SIZE[id]
		_skeleton.set_bone_pose_scale(_charge_bone, Vector3.ONE * lerpf(k.x, k.y, _charge_shown))
	var g: Vector2 = GLOW.get(id, Vector2.ZERO)
	for m in _mats:
		FigureLook.set_glow(m, lerpf(g.x, g.y, _charge_shown) * glow)
	_turn_parts(delta, glow)
	_own_moves(delta, soft)
	for p in _steam:
		p.emitting = _charge_shown >= float(STEAM[id][2]) and glow > 0.5
	if reels != null:
		reels.advance(delta, glow)


## 回り続ける部品と、漂う部品。
func _turn_parts(delta: float, glow: float) -> void:
	var list: Array = SPIN.get(id, [])
	var power := clampf(glow, 0.0, 1.0) * (1.0 + 4.0 * maxf(glow - 1.0, 0.0))   # 崩れていると遅く、攻撃の溜めで速い
	for i in list.size():
		var speed := (float(list[i][2]) + float(list[i][3]) * _charge_shown) * power
		if _cue == &"steal" and _cue_left > 0.0:
			speed = -1.6
		_angles[i] = fposmod(_angles[i] + speed * TAU * delta, TAU)
		_skeleton.set_bone_pose_rotation(_spin_bones[i], _rest(_spin_bones[i]) * Quaternion((list[i][1] as Vector3).normalized(), _angles[i]))
	for d: Array in DRIFT.get(id, []):
		var b := _skeleton.find_bone(d[0])
		var wave := sin(_time * TAU / float(d[2]))
		_skeleton.set_bone_pose_position(b, _skeleton.get_bone_rest(b).origin + Vector3(0, float(d[1]) * wave, 0))
		_skeleton.set_bone_pose_rotation(b, _rest(b) * Quaternion(Vector3.UP, deg_to_rad(float(d[3])) * sin(_time * TAU / float(d[2]) * 0.7)))


## 敵ごとの固有の動き。
func _own_moves(delta: float, soft: float) -> void:
	match id:
		&"float_eye":
			_aim = lerpf(_aim, 1.0 if _cue == &"gaze" and _cue_left > 0.0 else 0.0, soft)
			_skeleton.set_bone_pose_scale(_skeleton.find_bone("Pupil"), Vector3(1.0, 1.0, 1.0).lerp(Vector3(0.34, 1.7, 1.0), _aim))
			if _aim > 0.01:   # 2 本の輪が正面を向いて重なり、照準器の形になる
				var tilted: Vector3 = (SPIN[id][1][1] as Vector3).normalized()
				var facing := [Quaternion.IDENTITY, Quaternion(tilted, Vector3.BACK)]
				for i in 2:
					var b := _spin_bones[i]
					_skeleton.set_bone_pose_rotation(b, _skeleton.get_bone_pose_rotation(b).slerp(_rest(b) * facing[i], _aim))
		&"clock_bird":   # 振り子は羽ばたき（1.6 秒で 2 往復）と同じ拍で揺れる
			var b := _skeleton.find_bone("Pendulum")
			_skeleton.set_bone_pose_rotation(b, _rest(b) * Quaternion(Vector3.BACK, 0.32 * sin(_time * TAU / 0.8)))
		&"lamp_wisp":
			for i in 3:
				_orb_size[i] = lerpf(_orb_size[i], 1.0 if i < _orbs else 0.0, soft)
				_skeleton.set_bone_pose_scale(_spin_bones[i], Vector3.ONE * maxf(_orb_size[i], 0.001))
		&"time_executor":
			_hand = move_toward(_hand, _hand_to, delta * 2.4)
			var b := _skeleton.find_bone("Needles")
			_skeleton.set_bone_pose_rotation(b, _rest(b) * Quaternion(Vector3.BACK, _hand))
		&"fate_warden":   # 盾が砕けると、その力が鍵の剣へ移って大剣になる
			_lost = move_toward(_lost, _lost_to, delta * 2.0)
			if _lost > 0.0:
				_skeleton.set_bone_pose_scale(_skeleton.find_bone("Shield"), Vector3.ONE * maxf(1.0 - _lost, 0.001))
				var sword := _skeleton.find_bone("Sword")
				_skeleton.set_bone_pose_scale(sword, _skeleton.get_bone_pose_scale(sword) * (1.0 + 0.34 * _lost))


func _rest(bone: int) -> Quaternion:
	return _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()


## 倒れたときに中身を吐き出す（ミミックの金貨）。
func spill() -> void:
	if id != &"mimic":
		return
	var p := GPUParticles3D.new()
	p.amount = 46
	p.lifetime = 1.5
	p.one_shot = true
	p.explosiveness = 0.72
	p.position = position + Vector3(0.0, 0.55, 0.30) * scale.y
	p.visibility_aabb = AABB(Vector3(-9, -5, -9), Vector3(18, 14, 18))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.5
	pm.direction = Vector3(0.0, 0.8, 1.0)
	pm.spread = 34.0
	pm.initial_velocity_min = 3.5
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3(0, -12.0, 0)
	pm.angle_max = 360.0
	pm.angular_velocity_min = -720.0
	pm.angular_velocity_max = 720.0
	pm.scale_min = 0.7
	pm.scale_max = 1.2
	p.process_material = pm
	var coin := CylinderMesh.new()
	coin.top_radius = 0.13
	coin.bottom_radius = 0.13
	coin.height = 0.035
	coin.radial_segments = 14
	coin.rings = 1
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.76, 0.28)
	gold.metallic = 0.6
	gold.roughness = 0.35
	gold.emission_enabled = true
	gold.emission = Color(0.9, 0.55, 0.12)
	gold.emission_energy_multiplier = 0.35
	coin.material = gold
	p.draw_pass_1 = coin
	get_parent().add_child(p)   # 粒の大きさがモデルの倍率に引きずられないよう、外に置く
	p.finished.connect(p.queue_free)
	p.emitting = true


## 書き出された動きのうち、ゲーム側が決める骨のぶんを外す。
func _free_bones(names: Array[StringName]) -> void:
	for n in player.get_animation_list():
		var a := player.get_animation(n)
		for t in range(a.get_track_count() - 1, -1, -1):
			if names.has(StringName(a.track_get_path(t).get_concatenated_subnames())):
				a.remove_track(t)


func _add_steam() -> void:
	if not STEAM.has(id):
		return
	var bone: StringName = STEAM[id][0]
	var origin := _skeleton.get_bone_global_rest(_skeleton.find_bone(bone)).affine_inverse()
	var hook := BoneAttachment3D.new()
	hook.bone_name = bone
	_skeleton.add_child(hook)
	for at: Vector3 in STEAM[id][1]:
		var p := GPUParticles3D.new()
		p.amount = 16
		p.lifetime = 1.1
		p.emitting = false
		p.position = origin * at
		p.visibility_aabb = AABB(Vector3(-1.5, -1, -1.5), Vector3(3, 4, 3))
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.UP
		pm.spread = 14.0
		pm.initial_velocity_min = 2.2
		pm.initial_velocity_max = 3.6
		pm.gravity = Vector3(0, 0.6, 0)
		pm.damping_min = 1.4
		pm.damping_max = 2.2
		pm.scale_min = 0.6
		pm.scale_max = 1.2
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.35))
		grow.add_point(Vector2(1, 1.0))
		var gt := CurveTexture.new()
		gt.curve = grow
		pm.scale_curve = gt
		var fade := Gradient.new()
		fade.colors = PackedColorArray([Color(0.92, 0.90, 0.86, 0.34), Color(0.8, 0.8, 0.8, 0.0)])
		var ft := GradientTexture1D.new()
		ft.gradient = fade
		pm.color_ramp = ft
		p.process_material = pm
		var puff := QuadMesh.new()
		puff.size = Vector2.ONE * 0.75
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.vertex_color_use_as_albedo = true
		var soft := GradientTexture2D.new()
		soft.fill = GradientTexture2D.FILL_RADIAL
		soft.fill_from = Vector2(0.5, 0.5)
		soft.fill_to = Vector2(1.0, 0.5)
		soft.width = 64
		soft.height = 64
		var g := Gradient.new()
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
		soft.gradient = g
		mat.albedo_texture = soft
		puff.material = mat
		p.draw_pass_1 = puff
		hook.add_child(p)
		_steam.append(p)
