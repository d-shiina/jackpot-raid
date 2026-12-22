class_name BattleField3D
extends Node3D
## 3D の戦場（運命機関の遺跡の広場）。筐体と同じ World3D の離れた場所に置き、上部液晶（BattleLcd3D）と全画面の戦闘が同じものを映す。
## 見せ方だけで、戦闘の結果には関与しない。並びとカメラの構図は BattleStageConfig（data/battle_stage.tres）。

const GROUND := preload("res://shaders/battle_ground.gdshader")
const SKY := preload("res://shaders/battle_sky.gdshader")
const FAR_TEX := "res://assets/art/backgrounds/ruins_hall_far.png"
const LEAF_TEX := "res://assets/art/relics/relic_ginkgo.png"

var config: BattleStageConfig
var enemy: Boss3D
var ally: PlayerCharacter3D
## この戦場を映すカメラに付ける環境（空気遠近の霧を含む）。
var environment: Environment
## 命中の粒などを置く場所。
var fx_layer: Node3D
var ally_markers: Array[Marker3D] = []
var enemy_markers: Array[Marker3D] = []

## 演出用の時間の倍率（VISUAL_SLOW）。草・葉・歯車に掛かる。
var time_scale: float = 1.0
var _time := 0.0
var _gear: Node3D
var _motes: GPUParticles3D
var _lamps: Array[OmniLight3D] = []


func setup(p_config: BattleStageConfig, base_env: Environment) -> void:
	config = p_config
	environment = base_env.duplicate()
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = config.fog_color
	environment.fog_depth_begin = 14.0
	environment.fog_depth_end = 58.0
	environment.fog_density = 0.55
	_build_sky()
	_build_ground()
	_build_ruins()
	_build_lights()
	_build_motes()
	for p in config.ally_positions:
		ally_markers.append(_marker("Ally", p))
	for p: Vector3 in config.enemy_points(1):
		enemy_markers.append(_marker("Enemy", p))
	enemy = Boss3D.new()
	enemy.name = "EnemyModel"
	enemy.height = config.enemy_height
	enemy.position = enemy_markers[0].position
	var face := Node3D.new()   # 向きは親で持つ（Boss3D は自分の回転を動きに使う）
	face.name = "EnemyFacing"
	add_child(face)
	face.position = enemy.position
	enemy.position = Vector3.ZERO
	face.rotation.y = atan2(ally_markers[0].position.x - face.position.x, ally_markers[0].position.z - face.position.z)
	face.add_child(enemy)
	ally = PlayerCharacter3D.create(config.ally_height)
	ally.name = "Ally"
	add_child(ally)
	ally.position = ally_markers[0].position
	ally.rotation.y = _ally_yaw()
	fx_layer = Node3D.new()
	add_child(fx_layer)


## 味方から敵を見る向き（PlayerCharacter3D は +Z が前）。
func _ally_yaw() -> float:
	var d := enemy_markers[0].position - ally_markers[0].position
	return atan2(d.x, d.z)


func reset_ally() -> void:
	ally.position = ally_markers[0].position
	ally.rotation.y = _ally_yaw()
	ally.play_idle()


## 敵の体の中心（ワールド座標）。
func enemy_center() -> Vector3:
	return to_global(enemy_markers[0].position + Vector3(0.0, config.enemy_height * 0.48, 0.0))


func ally_center() -> Vector3:
	return to_global(ally_markers[0].position + Vector3(0.0, config.ally_height * 0.6, 0.0))


## 構図をワールド座標で返す。
func shot(name: StringName) -> Dictionary:
	var s := config.shot(name)
	return {"pos": to_global(s.pos), "target": to_global(s.target), "fov": s.fov}


func _process(delta: float) -> void:
	_time += delta * time_scale
	_gear.rotation.z = _time * 0.035
	_motes.speed_scale = time_scale
	for i in _lamps.size():
		_lamps[i].light_energy = config.lamp_energy * (1.0 + 0.07 * sin(_time * 7.3 + i * 2.1) + 0.04 * sin(_time * 13.7 + i))


func _marker(prefix: String, at: Vector3) -> Marker3D:
	var m := Marker3D.new()
	m.name = "%s_%d" % [prefix, get_child_count()]
	m.position = at
	add_child(m)
	return m


## 遠景の絵を円筒の内側に、鏡写しでつないで貼る。
func _build_sky() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radius := 78.0
	var span := deg_to_rad(90.0)      # 絵 1 枚ぶんの角度（4 枚で 1 周。鏡写しで継ぎ目が合う）
	var height := radius * span * 9.0 / 16.0
	var top := 4.0 + height * 0.31    # 絵の水平線（上から約 31%）を目の高さへ
	var steps := 16
	for tile in 4:
		for i in steps:
			for row in 3:
				# 1 段目が絵の全体。その上は空の部分（上から 5.5%）を折り返しながら、空の色へ溶かす
				var y0: float = top - height if row == 0 else top + height * [0.0, 0.0, 0.16][row]
				var y1: float = top + height * [0.0, 0.16, 1.2][row]
				var v0: float = [1.0, 0.0, 0.055][row]
				var v1: float = [0.0, 0.055, 0.055][row]
				var q := []
				var f0: float = [0.0, 0.0, 1.0][row]
				var f1: float = [0.0, 1.0, 1.0][row]
				for k: Array in [[i, y0, v0, f0], [i, y1, v1, f1], [i + 1, y1, v1, f1], [i + 1, y0, v0, f0]]:
					var u := float(k[0]) / steps
					# 中央の絵が敵の奥（-Z）に来るようにする
					var a := -PI * 0.5 - span * 0.5 + (tile + u) * span
					q.append([Vector3(cos(a) * radius, k[1], sin(a) * radius), Vector2(u if tile % 2 == 0 else 1.0 - u, k[2]), Color(k[3], 0, 0)])
				for n: int in [0, 1, 2, 0, 2, 3]:
					st.set_uv(q[n][1])
					st.set_color(q[n][2])
					st.add_vertex(q[n][0])
	var m := ShaderMaterial.new()
	m.shader = SKY
	m.set_shader_parameter("tex", load(FAR_TEX))
	m.set_shader_parameter("grade", config.backdrop_tint)
	var mi := RuinProps.add(self, st.commit(), m, Vector3.ZERO)
	mi.name = "Sky"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_ground() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 17.0
	disc.bottom_radius = 13.0
	disc.height = 5.0
	disc.radial_segments = 64
	var mat := ShaderMaterial.new()
	mat.shader = GROUND
	mat.set_shader_parameter("tex", load(RuinProps.STONE_TEX))
	mat.set_shader_parameter("glyphs", load("res://assets/art/textures/glyph_sheet.png"))
	RuinProps.add(self, disc, mat, Vector3(0, -2.5, 0)).name = "Ground"
	# 味方側の低い段（奥行きを出す）
	var step := RuinProps.stone(Color(0.78, 0.80, 0.78), 0.3)
	for i in 14:
		var a := deg_to_rad(200.0 + i * 11.0)
		var at := Vector3(cos(a) * 12.6, 0.14, sin(a) * 12.6)
		RuinProps.add(self, RuinProps.bevel_box(Vector3(2.3, 0.42, 1.0), 0.06), step, at, Vector3(0, -rad_to_deg(a) + 90.0, 0))


func _build_ruins() -> void:
	var tilt := Node3D.new()
	tilt.position = Vector3(-7.5, 2.4, -19.0)
	tilt.rotation_degrees = Vector3(-8.0, 22.0, 0.0)
	add_child(tilt)
	_gear = PropLib.place(tilt, &"gear_giant", Vector3.ZERO, 0.0, 1.35)
	for e: Array in [
		# [部品, 位置, 向き（度）, 大きさ]
		[&"arch_gate", Vector3(8.4, 0, -12.0), -28.0, 1.0],
		[&"wall_arch", Vector3(-1.0, 0, -15.6), 4.0, 0.9],
		[&"pillar_glyph", Vector3(-6.6, 0, -9.2), 10.0, 1.05],
		[&"pillar", Vector3(-10.4, 0, -5.4), 30.0, 1.0],
		[&"pillar_glyph", Vector3(12.0, 0, -5.0), -40.0, 1.05],
		[&"pillar_broken", Vector3(-3.4, 0, -12.6), 0.0, 1.0],
		[&"pillar_broken", Vector3(-9.6, 0, 1.6), 70.0, 0.9],
		[&"pillar_broken", Vector3(9.8, 0, 0.6), 15.0, 0.9],
		[&"pillar_broken", Vector3(-7.8, 0, 8.6), 15.0, 1.0],
		[&"wall_ruin", Vector3(3.4, 0, -13.2), 6.0, 1.0],
		[&"wall_low", Vector3(-6.4, 0, -12.6), -10.0, 1.1],
		[&"wall_ruin", Vector3(-12.2, 0, -1.6), 84.0, 0.9],
		[&"wall_low", Vector3(12.2, 0, -8.4), -40.0, 1.1],
		[&"wall_ruin", Vector3(10.6, 0, 5.4), -70.0, 0.9],
		[&"crystal_teal", Vector3(-5.4, 0, -8.0), 0.0, 1.6],
		[&"crystal_teal", Vector3(6.6, 0, -8.6), 90.0, 1.4],
		[&"crystal_teal", Vector3(-8.2, 0, 4.2), 40.0, 1.1],
		[&"crystal_teal", Vector3(8.6, 0, 3.0), 160.0, 1.0],
		[&"round_tree", Vector3(-13.2, 0, -8.2), 0.0, 1.35],
		[&"ginkgo_tree", Vector3(-9.6, 0, -11.6), 40.0, 1.05],
		[&"round_tree", Vector3(-14.4, 0, -2.4), 120.0, 1.2],
		[&"ginkgo_tree", Vector3(13.4, 0, -10.6), 200.0, 1.2],
		[&"round_tree", Vector3(14.4, 0, -1.4), 60.0, 1.1],
		[&"ginkgo_tree", Vector3(4.6, 0, -15.8), 90.0, 0.95],
		[&"rubble_a", Vector3(-4.2, 0, -10.8), 0.0, 1.0],
		[&"rubble_b", Vector3(5.0, 0, -10.8), 30.0, 1.1],
		[&"rubble_c", Vector3(9.4, 0, -2.6), 80.0, 0.9],
		[&"rubble_a", Vector3(-10.4, 0, 5.4), 140.0, 1.0],
		[&"bush", Vector3(-11.4, 0, -9.4), 0.0, 1.2],
		[&"bush", Vector3(1.4, 0, -13.8), 70.0, 1.0],
		[&"bush", Vector3(11.0, 0, -9.8), 140.0, 1.2],
	]:
		PropLib.place(self, e[0], e[1], e[2], e[3])
	# 遠くに浮かぶ島（空気遠近で薄くなる）
	for e: Array in [[Vector3(-26, 3, -38), 5.0], [Vector3(24, 6, -44), 6.0], [Vector3(9, 11, -52), 3.6]]:
		var island := Node3D.new()
		island.position = e[0]
		island.scale = Vector3.ONE * float(e[1])
		add_child(island)
		RuinProps.add(island, RuinProps.blob(1, 0.5), RuinProps.stone(Color(0.62, 0.66, 0.68), 0.6), Vector3(0, -0.62, 0), Vector3.ZERO, Vector3(1.0, 0.75, 0.9))
		RuinProps.add(island, RuinProps.blob(2, 0.2), RuinProps.toon(Color(0.46, 0.60, 0.26)), Vector3(0, -0.02, 0), Vector3.ZERO, Vector3(1.02, 0.18, 0.92))
		PropLib.place(island, &"pillar", Vector3(0.2, 0.05, 0.1), 0.0, 0.16)
	# 草: 外周に多く、石畳の継ぎ目に少し。中央の戦う場所は空ける
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	var tufts: Array[Transform3D] = []
	while tufts.size() < 700:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 16.6
		var keep := smoothstep(8.6, 13.5, r) if r > 8.6 else 0.012
		if rng.randf() < keep:
			tufts.append(PropLib.at(Vector3(cos(a) * r, 0.0, sin(a) * r), rng.randf() * 360.0, rng.randf_range(0.8, 1.5)))
	PropLib.scatter(self, &"grass_tuft", tufts)


## 灯火（暖色の点光源）と、結晶の照り返し。薄暗い広場の主役の光。
func _build_lights() -> void:
	for at in config.lamp_positions:
		var stand := PropLib.place(self, &"brazier", at, 0.0, 1.15)
		PropLib.flame(stand, Vector3(0, 1.22, 0), 0.85)
		_lamps.append(PropLib.omni(self, config.lamp_color, config.lamp_energy, at + Vector3(0, 2.1, 0), config.lamp_range))
	for at: Vector3 in [Vector3(-4.4, 3.0, -5.8), Vector3(5.4, 2.8, -6.4)]:
		PropLib.omni(self, config.crystal_color, config.crystal_energy, at, 6.0)


func _build_motes() -> void:
	_motes = GPUParticles3D.new()
	_motes.amount = 40
	_motes.lifetime = 9.0
	_motes.preprocess = 9.0
	_motes.position = Vector3(0, 4.5, -1.0)
	_motes.visibility_aabb = AABB(Vector3(-14, -7, -14), Vector3(28, 14, 28))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(10, 2.5, 9)
	pm.direction = Vector3(1.0, -0.6, 0.2)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 0.8
	pm.gravity = Vector3(0.05, -0.10, 0.0)
	pm.angle_max = 360.0
	pm.angular_velocity_min = -90.0
	pm.angular_velocity_max = 90.0
	pm.scale_min = 0.7
	pm.scale_max = 1.5
	_motes.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.17, 0.17)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = load(LEAF_TEX)
	m.disable_fog = true
	# カメラのすぐ前を横切る葉は消す（敵や数字を隠さない）
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 2.0
	m.distance_fade_max_distance = 5.0
	quad.material = m
	_motes.draw_pass_1 = quad
	add_child(_motes)
