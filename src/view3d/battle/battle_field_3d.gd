class_name BattleField3D
extends Node3D
## 3D の戦場（運命機関の遺跡の広場）。筐体と同じ World3D の離れた場所に置き、上部液晶（BattleLcd3D）と全画面の戦闘が同じものを映す。
## 見せ方だけで、戦闘の結果には関与しない。並びとカメラの構図は BattleStageConfig（data/battle_stage.tres）。

const GROUND := preload("res://shaders/battle_ground.gdshader")
const MAX_ENEMIES := 3
const LEAF_TEX := "res://assets/art/relics/relic_ginkgo.png"

var config: BattleStageConfig
## 敵のモデル（最大 3 体。使わないものは隠す）。enemy は、いま構図と演出の中心にしている 1 体。
var enemies: Array[Boss3D] = []
## 敵ごとの、変異とレア敵の見た目。
var auras: Array[EnemyAura3D] = []
var enemy: Boss3D:
	get: return enemies[focus]
var focus := 0
var count := 1
var ally: PlayerCharacter3D
## この戦場を映すカメラに付ける環境（空気遠近の霧を含む）。
var environment: Environment
## 命中の粒などを置く場所。
var fx_layer: Node3D
## 主人公がいま手にしている武器（assets/models/weapons/ の名前と、そのノード）。
var weapon: Node3D
var _weapon_name := ""
static var _weapons := {}
## 協力の仲間（番号 1 から順）。立ち位置は ally_markers[番号]。
var mates: Array[PlayerCharacter3D] = []
## 真の間は、カメラの前をふさぐ仲間も隠さない（全員を見せる構図）。
var show_all_mates := false
var ally_markers: Array[Marker3D] = []
var enemy_markers: Array[Marker3D] = []

## 演出用の時間の倍率（VISUAL_SLOW）。草・葉・歯車に掛かる。
var time_scale: float = 1.0
var _time := 0.0
var _dim := 0.0
var _dim_tween: Tween
var _ambient := 0.0
var _gear: Node3D
var _motes: GPUParticles3D
var _lamps: Array[OmniLight3D] = []
var _beam: SpotLight3D


func setup(p_config: BattleStageConfig, base_env: Environment) -> void:
	config = p_config
	environment = base_env.duplicate()
	environment.ambient_light_energy *= config.field_ambient
	_ambient = environment.ambient_light_energy
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.background_color = config.haze_color
	environment.fog_light_color = config.haze_color
	environment.fog_depth_begin = 12.0
	environment.fog_depth_end = 34.0
	environment.fog_density = 0.82
	_build_ground()
	_build_ruins()
	_build_lights()
	_build_motes()
	for p in config.ally_positions:
		ally_markers.append(_marker("Ally", p))
	for i in MAX_ENEMIES:
		enemy_markers.append(_marker("Enemy", Vector3.ZERO))   # 向きと大きさは印で持つ（Boss3D は自分の回転を動きに使う）
		var e := Boss3D.new()
		e.name = "EnemyModel%d" % i
		e.height = config.enemy_height
		enemy_markers[i].add_child(e)
		enemies.append(e)
		var aura := EnemyAura3D.new()
		enemy_markers[i].add_child(aura)
		auras.append(aura)
	set_enemy_count(1)
	ally = PlayerCharacter3D.create(config.ally_height)
	ally.name = "Ally"
	add_child(ally)
	ally.position = ally_markers[0].position
	ally.rotation.y = ally_yaw()
	fx_layer = Node3D.new()
	add_child(fx_layer)
	reset_ally()


## 味方から敵を見る向き（PlayerCharacter3D は +Z が前）。
func ally_yaw() -> float:
	var d := enemy_markers[focus].position - ally_markers[0].position
	return atan2(d.x, d.z)


## 敵の数に合わせて並べ直す。数が多いほど小さくする。
func set_enemy_count(n: int) -> void:
	count = clampi(n, 1, MAX_ENEMIES)
	focus = 0
	var points := config.enemy_points(count)
	for i in MAX_ENEMIES:
		var m := enemy_markers[i]
		m.visible = i < count
		enemies[i].set_process(m.visible)
		if not m.visible:
			continue
		m.position = points[i]
		m.scale = Vector3.ONE * config.crowd_scale[count - 1]
		m.rotation.y = atan2(ally_markers[0].position.x - m.position.x, ally_markers[0].position.z - m.position.z)


## 敵 i の全高（メートル）。
func enemy_size(i: int = -1) -> float:
	var k := focus if i < 0 else i
	return config.enemy_height * enemy_markers[k].scale.y * enemies[k].look_scale


func reset_ally() -> void:
	ally.position = ally_markers[0].position
	ally.rotation.y = ally_yaw()
	arm(ally.data.weapon)
	ally.play_stance()


## 協力の仲間を並べる。
func set_mates(list: Array[AllyData]) -> void:
	for m in mates:
		m.queue_free()
	mates.clear()
	for i in list.size():
		var m: PlayerCharacter3D = (load(PlayerCharacter3D.SCENE) as PackedScene).instantiate()
		m.follows_selection = false
		m.data = load("res://data/characters/%s.tres" % list[i].character)
		m.tint = list[i].tint
		m.height = config.ally_height
		m.name = "Mate%d" % (i + 1)
		add_child(m)
		m.hold(weapon_scene(m.data.weapon if m.is_magic() or not list[i].front else "skull_hammer").instantiate())
		mates.append(m)
		reset_mate(i)


func reset_mate(i: int) -> void:
	var at := ally_markers[i + 1].position
	var d := enemy_markers[focus].position - at
	mates[i].position = at
	mates[i].rotation = Vector3(0, atan2(d.x, d.z), 0)
	mates[i].play_stance()


## 人の体の中心（0 は主人公、1 からは仲間）。
func member_center(member: int) -> Vector3:
	return ally_center() if member <= 0 or member > mates.size() else to_global(mates[member - 1].position + Vector3(0.0, config.ally_height * 0.6, 0.0))


## 寄りの構図で、カメラのすぐ前に立つ仲間を隠す（主人公と敵をふさがない）。
func clear_view(camera: Camera3D, target: Vector3) -> void:
	var from := camera.global_position
	var line := target - from
	for i in mates.size():
		var c := member_center(i + 1)
		var along := (c - from).dot(line.normalized())
		var off := (c - from - line.normalized() * along).length()
		mates[i].visible = show_all_mates or along < 0.0 or along > line.length() or off > (1.7 if along < 3.4 else 0.9)


## 武器のモデル。持ち替えるたびにファイルから読み直すと攻撃の途中で引っかかるので、読んだものを残す。
static func weapon_scene(name: String) -> PackedScene:
	if not _weapons.has(name):
		_weapons[name] = load("res://assets/models/weapons/%s.glb" % name)
	return _weapons[name]


## 武器を持ち替える。
func arm(name: String) -> void:
	if _weapon_name == name and is_instance_valid(weapon) and weapon.is_inside_tree():
		return
	_weapon_name = name
	weapon = weapon_scene(name).instantiate()
	ally.hold(weapon)


## 敵の体の中心（ワールド座標）。番号を省くと、いま中心にしている敵。
func enemy_center(i: int = -1) -> Vector3:
	var k := focus if i < 0 else i
	return to_global(enemy_markers[k].position + Vector3(0.0, enemy_size(k) * 0.48, 0.0))


func ally_center() -> Vector3:
	return to_global(ally_markers[0].position + Vector3(0.0, config.ally_height * 0.6, 0.0))


## 構図をワールド座標で返す。敵を狙う構図は 1 体のときの立ち位置で決めてあるので、中心にしている敵のずれだけ動かす。
func shot(name: StringName) -> Dictionary:
	var s := config.shot(name)
	var pos: Vector3 = s.pos
	var target: Vector3 = s.target
	if config.enemy_shots.has(name):
		var off: Vector3 = enemy_markers[focus].position - config.enemy_points(1)[0]
		off.y = (enemy_size() - config.enemy_height) * 0.30   # 小さい敵は少し見下ろす
		target += off
		off.y = 0.0
		pos += off * clampf((5.0 - pos.z) / 5.0, 0.0, 0.8)   # 敵に近いカメラほど一緒に動く
	return {"pos": to_global(pos), "target": to_global(target), "fov": s.fov}


## 筐体の画面の構図。並びの最後の敵をリールの右に大きく、ほかの敵をリールの上に、全身が見えるように画角とずらしを決める。
## カメラは振らずに映す範囲だけをずらす（shift）。画面の端に立つ敵がゆがまない。
## reel_corner はリールの枠の右上の角（画面に対する割合）、aspect は画面の横 ÷ 縦。
func slot_shot(reel_corner: Vector2, aspect: float) -> Dictionary:
	var s: Dictionary = config.shot(&"SLOT" if count == 1 else &"SLOT_CROWD").duplicate()
	var out := _fit_slot(s, reel_corner, aspect)
	# 主人公がいつも同じあたりに立つように、カメラを横へずらして合わせ直す
	var near := absf(ally_markers[0].position.z - s.pos.z)
	var far := absf(enemy_markers[count - 1].position.z - s.pos.z)
	for step in 5:
		var want: float = (config.slot_ally_x - 0.5) * 2.0 * tan(deg_to_rad(out.fov) * 0.5) * aspect + out.shift.x
		var x := clampf(s.pos.x + ((ally_markers[0].position.x - s.pos.x) / near - want) / (1.0 / near - 1.0 / far), config.slot_camera_x.x, config.slot_camera_x.y)
		s.target.x += x - s.pos.x
		s.pos.x = x
		out = _fit_slot(s, reel_corner, aspect)
	return out


func _fit_slot(s: Dictionary, reel_corner: Vector2, aspect: float) -> Dictionary:
	var t := tan(deg_to_rad(s.fov) * 0.5)
	var t_min := tan(deg_to_rad(config.slot_fov.x) * 0.5)
	var t_max := tan(deg_to_rad(config.slot_fov.y) * 0.5)
	var last := count - 1
	var top := config.slot_top if count == 1 else config.slot_top_crowd
	var base := config.slot_side_feet if count == 1 else reel_corner.y
	var view := Basis.looking_at((s.target as Vector3) - s.pos, Vector3.UP).inverse()
	var rects: Array[Rect2] = []
	for i in count:
		rects.append(_view_rect(i, s.pos, view))
	var side := rects[last]
	var shift := Vector2.ZERO
	for step in 16:
		# 足元が下の端に、最後の敵の左端がリールの枠のすぐ右に来るようにずらす
		shift = Vector2(side.position.x - (reel_corner.x - 0.5) * 2.0 * t * aspect, -INF)
		var high := -INF
		var left := INF
		for i in count:
			var feet := config.slot_side_feet if i == last else reel_corner.y
			shift.y = maxf(shift.y, rects[i].end.y - (feet - 0.5) * 2.0 * t)
			high = maxf(high, -rects[i].position.y)
			if i != last:
				left = minf(left, rects[i].position.x)
		# いちばん高い頭・右端・左端が範囲に収まる画角
		var need := maxf((high + shift.y + (base - 0.5) * 2.0 * t) / (base - top), side.size.x / (config.slot_side_right - reel_corner.x) / aspect)
		if count > 1:
			need = maxf(need, (side.position.x - left) / (reel_corner.x - config.slot_crowd_left) / aspect)
		t = clampf(need * 0.5, t_min, t_max)
	return {"pos": to_global(s.pos), "target": to_global(s.target), "fov": rad_to_deg(atan(t) * 2.0), "shift": Vector2(shift.x, -shift.y)}


## カメラから見た敵 i の体の範囲（正面からの傾き。x は右、y は下が正）。
func _view_rect(i: int, pos: Vector3, view: Basis) -> Rect2:
	var box := enemies[i].bounds()
	var r := Rect2()
	for k in 8:
		var q := view * (enemy_markers[i].transform * box.get_endpoint(k) - pos)
		var at := Vector2(q.x, -q.y) / -q.z
		r = Rect2(at, Vector2.ZERO) if k == 0 else r.expand(at)
	return r


## 必殺技の間、まわりの光を落とす。amount 0 で元へ戻す。
func set_dim(amount: float, seconds: float) -> void:
	if _dim_tween:
		_dim_tween.kill()
	_dim_tween = create_tween().set_ignore_time_scale(true)
	_dim_tween.tween_method(func(v: float) -> void:
		_dim = v
		environment.ambient_light_energy = _ambient * (1.0 - v)
		_beam.light_energy = config.beam_energy * (1.0 - v)
		FigureLook.set_studio(1.0 - v), _dim, amount, maxf(seconds, 0.01))


func _process(delta: float) -> void:
	_time += delta * time_scale
	_gear.rotation.z = _time * 0.035
	_motes.speed_scale = time_scale
	for a in auras:
		a.time_scale = time_scale
	for i in _lamps.size():
		_lamps[i].light_energy = config.lamp_energy * (1.0 - _dim) * (1.0 + 0.07 * sin(_time * 7.3 + i * 2.1) + 0.04 * sin(_time * 13.7 + i))


func _marker(prefix: String, at: Vector3) -> Marker3D:
	var m := Marker3D.new()
	m.name = "%s_%d" % [prefix, get_child_count()]
	m.position = at
	add_child(m)
	return m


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
	var ground := RuinProps.add(self, disc, mat, Vector3(0, -2.5, 0))
	ground.name = "Ground"
	# 味方側の低い段（奥行きを出す）
	var step := RuinProps.stone(Color(0.78, 0.80, 0.78), 0.3)
	for i in 14:
		var a := deg_to_rad(200.0 + i * 11.0)
		var at := Vector3(cos(a) * 12.6, 0.14, sin(a) * 12.6)
		RuinProps.add(self, RuinProps.bevel_box(Vector3(2.3, 0.42, 1.0), 0.06), step, at, Vector3(0, -rad_to_deg(a) + 90.0, 0))


## 広間の壁・大歯車・崩れた柱や瓦礫。奥の右には、天井の穴の下で育った銀杏が 1 本。
func _build_ruins() -> void:
	RuinHall.shell(self, 18.6, 26.0)
	RuinHall.arcade(self, Vector3.ZERO, 15.2, -90.0, 270.0, 18)
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):   # ここまでに置いた床・段・壁
		mi.layers = RuinHall.LAYER
	var tilt := Node3D.new()
	tilt.position = Vector3(-3.6, 5.2, -13.4)
	tilt.rotation_degrees = Vector3(-4.0, 12.0, 0.0)
	add_child(tilt)
	_gear = PropLib.place(tilt, &"gear_giant", Vector3.ZERO, 0.0, 1.05)
	for e: Array in [
		# [部品, 位置, 向き（度）, 大きさ]
		[&"pillar_broken", Vector3(-7.4, 0, -9.4), 0.0, 1.0],
		[&"pillar_broken", Vector3(10.4, 0, -5.2), 40.0, 1.1],
		[&"pillar_broken", Vector3(-10.6, 0, 1.6), 70.0, 1.0],
		[&"pillar_broken", Vector3(10.8, 0, 3.6), 15.0, 1.0],
		[&"wall_low", Vector3(3.2, 0, -12.0), 6.0, 1.1],
		[&"wall_low", Vector3(-11.4, 0, -4.6), 70.0, 1.1],
		[&"stele", Vector3(-9.4, 0, -6.6), 40.0, 1.3],
		[&"crystal_teal", Vector3(-5.6, 0, -8.2), 0.0, 1.6],
		[&"crystal_teal", Vector3(7.0, 0, -8.8), 90.0, 1.5],
		[&"crystal_teal", Vector3(-9.0, 0, 4.4), 40.0, 1.2],
		[&"crystal_teal", Vector3(9.4, 0, 0.4), 160.0, 1.1],
		[&"ginkgo_tree", Vector3(9.0, 0, -9.8), 200.0, 1.0],
		[&"rubble_a", Vector3(-3.4, 0, -11.0), 0.0, 1.2],
		[&"rubble_b", Vector3(5.2, 0, -10.6), 30.0, 1.1],
		[&"rubble_c", Vector3(10.2, 0, -2.4), 80.0, 1.0],
		[&"rubble_a", Vector3(-10.8, 0, 6.6), 140.0, 1.1],
		[&"rubble_b", Vector3(-11.6, 0, -1.4), 200.0, 1.2],
		[&"gear_a", Vector3(4.6, 0.5, -11.0), 20.0, 1.1],
		[&"bush", Vector3(11.4, 0, -7.6), 140.0, 1.0],
	]:
		PropLib.place(self, e[0], e[1], e[2], e[3])
	# 天井の穴から落ちる青白い光の筋
	for e: Array in [[Vector3(8.4, 7.0, -9.4), 3.4, -10.0], [Vector3(6.6, 7.0, -10.4), 1.8, -14.0], [Vector3(-8.0, 7.0, -10.6), 1.6, 12.0]]:
		PropLib.sun_shaft(self, e[0], Vector2(e[1], 15.0), e[2], config.shaft_color)
	# 草は光の落ちる所と壁ぎわに少しだけ
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	var tufts: Array[Transform3D] = []
	while tufts.size() < 190:
		var at := Vector3(rng.randf_range(-14.0, 14.0), 0, rng.randf_range(-14.0, 14.0))
		var r := Vector2(at.x, at.z).length()
		var lit := 1.0 - smoothstep(2.0, 5.5, at.distance_to(Vector3(9.0, 0, -9.4)))
		if r > 8.6 and r < 14.4 and rng.randf() < maxf(lit, 0.10):
			tufts.append(PropLib.at(at, rng.randf() * 360.0, rng.randf_range(0.7, 1.3)))
	PropLib.scatter(self, &"grass_tuft", tufts)


## 灯火（暖色の点光源）と、結晶の照り返し。薄暗い広場の主役の光。
func _build_lights() -> void:
	for at in config.lamp_positions:
		var stand := PropLib.place(self, &"brazier", at, 0.0, 1.15)
		PropLib.flame(stand, Vector3(0, 1.22, 0), 0.85)
		_lamps.append(PropLib.omni(self, config.lamp_color, config.lamp_energy, at + Vector3(0, 2.1, 0), config.lamp_range))
	for at: Vector3 in [Vector3(-4.4, 3.0, -5.8), Vector3(5.4, 2.8, -6.4)]:
		PropLib.omni(self, config.crystal_color, config.crystal_energy, at, 6.0)
	_build_beam()
	# 大歯車の裏と、銀杏に落ちる光
	PropLib.omni(self, config.crystal_color, config.gear_back_energy, Vector3(-3.6, 5.4, -14.2), 9.0)
	PropLib.omni(self, config.moon_color, 1.6, Vector3(8.0, 6.0, -8.4), 7.0)


## 広場の中央へ落ちる月の光と、その筋。
func _build_beam() -> void:
	_beam = SpotLight3D.new()
	_beam.light_color = config.beam_color
	_beam.light_energy = config.beam_energy
	_beam.spot_range = 34.0
	_beam.spot_attenuation = 0.0
	_beam.spot_angle = config.beam_angle
	_beam.spot_angle_attenuation = 1.6
	_beam.shadow_enabled = true
	_beam.shadow_blur = 0.8
	add_child(_beam)
	_beam.transform = Transform3D(Basis.looking_at(config.beam_to - config.beam_from), config.beam_from)
	var mid := config.beam_from.lerp(config.beam_to, 0.52)
	var dir := config.beam_from - config.beam_to
	var tilt := -rad_to_deg(atan2(dir.x, dir.y))
	for e: Array in [[-1.5, 2.2, 0.8], [0.5, 3.4, 1.0], [2.4, 1.3, 0.7]]:
		var c := config.beam_shaft_color
		c.a *= e[2]
		var shaft := PropLib.sun_shaft(self, mid + Vector3(e[0], 0.0, -1.5), Vector2(e[1], dir.length()), tilt, c)
		(shaft.material_override as ShaderMaterial).set_shader_parameter("fade", 0.35)


func _build_motes() -> void:
	_motes = GPUParticles3D.new()
	_motes.amount = 14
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
