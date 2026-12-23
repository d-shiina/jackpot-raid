class_name EnemyRig3D
extends Node3D
## 骨と動きの付いた敵のモデル（assets/models/enemies/<id>.glb、tools/blender/build_enemy.py で作る）。
## 動きの再生・溜まり具合・発光だけを受け持つ。いつ何を見せるかは Boss3D が決める。

const DIR := "res://assets/models/enemies/%s.glb"
const LOOPS: Array[StringName] = [&"idle", &"broken"]
## 当たる瞬間（秒）。build_enemy.py のキーと合わせる。
const IMPACT := {&"attack": 0.5, &"heavy": 0.8}
## 敵 → 溜まり具合 0〜1 のときの Charge の骨の大きさ。
const CHARGE_SIZE := {&"mosslim": Vector2(0.78, 1.22), &"mol": Vector2(0.94, 1.16)}
## 敵 → 発光の強さ（溜まり具合 0 と 1）。ふだんは控えめ、溜まるほど強い。
const GLOW := {&"mimic": Vector2(0.25, 0.7), &"mol": Vector2(0.38, 0.85)}

var id: StringName
var player: AnimationPlayer
var _skeleton: Skeleton3D
var _charge_bone := -1
var _charge := 0.0
var _charge_shown := 0.0
var _mats: Array[BaseMaterial3D] = []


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
	if rig._charge_bone >= 0:
		rig._free_charge_bone()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():   # 同じ敵が並んでも、発光は 1 体ずつ変える
			var mat: BaseMaterial3D = mi.mesh.surface_get_material(i).duplicate()
			mi.set_surface_override_material(i, mat)
			rig._mats.append(mat)
	rig.player.play(&"idle")
	rig.advance(0.0, 1.0)
	return rig


## 動きを始める。blend は前の姿からつなぐ秒数。
func play(clip: StringName, blend: float = 0.08) -> void:
	if LOOPS.has(clip) and player.current_animation == clip:
		return
	player.stop(true)
	player.play(clip, blend)


func length(clip: StringName) -> float:
	return player.get_animation(clip).length


## 蓄積・満腹度など、溜まり具合（0〜1）。
func set_charge(rate: float) -> void:
	_charge = clampf(rate, 0.0, 1.0)


## delta 秒進める。glow: Boss3D の目の明るさ（攻撃の溜めで強く、倒れると 0）。
func advance(delta: float, glow: float) -> void:
	player.advance(delta)
	_charge_shown = lerpf(_charge_shown, _charge, 1.0 - exp(-delta * 5.0))
	if _charge_bone >= 0 and CHARGE_SIZE.has(id):
		var k: Vector2 = CHARGE_SIZE[id]
		_skeleton.set_bone_pose_scale(_charge_bone, Vector3.ONE * lerpf(k.x, k.y, _charge_shown))
	var g: Vector2 = GLOW.get(id, Vector2.ZERO)
	for m in _mats:
		m.emission_energy_multiplier = lerpf(g.x, g.y, _charge_shown) * glow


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


## Charge の骨に書き出された動きを外す（大きさはゲーム側が決める）。
func _free_charge_bone() -> void:
	for n in player.get_animation_list():
		var a := player.get_animation(n)
		for t in range(a.get_track_count() - 1, -1, -1):
			if a.track_get_path(t).get_concatenated_subnames() == "Charge":
				a.remove_track(t)
