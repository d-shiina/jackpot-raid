class_name TitleStage3D
extends SceneView3D
## タイトルの 3D。月夜の雲海に、リールの埋まった塔（スパイア）がそびえ、手前の崩れた足場から主人公たちが見上げる。見た目だけ。
## 塔の形は tools/blender/build_spire.py、空と雲は受け取った遠景の絵を夜に塗り替えたもの。
## リールは本編と同じ Reel3D。ゆっくり回って 1 本ずつ止まり、7 がそろうと塔が輝く（抽選とは無関係）。

const SPIRE := "res://assets/models/props/spire.glb"
const PICTURE := "res://assets/art/backgrounds/ruins_hall_far.png"
const SYMBOLS: SymbolSet = preload("res://data/symbol_set.tres")
const REEL_FX: ReelFxConfig = preload("res://data/reel_fx_config.tres")
const WIN_LINE: WinLineConfig = preload("res://data/win_line.tres")
const FOV := 44.0
const CAM_POS := Vector3(0.0, 2.65, 0.0)
const CAM_PITCH := 4.6
const SPIRE_POS := Vector3(17.5, -12.6, -70.0)
const SPIRE_SCALE := 0.95
const REEL_Y := 19.0          # build_spire.py の REEL_Y
## リールは本編の筐体と同じ寸法で作り、塔の窓の大きさまで拡大する。
const REEL_R := 0.4108
const REEL_W := 0.296
const REEL_PITCH := 0.321
const REEL_SCALE := 7.27
const DRUM_KOMA := 11
const WINDOW_HALF := 0.385
## 1 周の時刻表（秒）: 回り始め、各リールの停止、次の回転まで。
const SPIN_AT := 4.0
const STOP_AT: Array[float] = [7.0, 8.1, 9.4]
const LOOP := 17.0
const SPEED := 13.0           # コマ毎秒

var _cam: Camera3D
var _halo: Node3D
var _halo2: Node3D
var _core: Node3D
var _core_light: OmniLight3D
var _win_light: OmniLight3D
var _gears: Array[Node3D] = []
var _reels: Array[Reel3D] = []
var _sevens: Array[int] = []
var _pos: Array[float] = [0.0, 0.0, 0.0]
var _stopped: Array[bool] = [true, true, true]
var _time := 0.0
var _clock := 0.0
var _flare := 0.0
var _look := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	setup_view()
	var world := Node3D.new()
	_vp.add_child(world)
	var env := Environment.new()
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 18.0
	env.fog_depth_end = 190.0
	env.fog_density = 0.62
	PropLib.gloom(env, Color(0.36, 0.56, 0.74), Color(0.05, 0.17, 0.22), 0.86)
	env.glow_intensity = 0.62
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	# 月明かり（右の奥から）と、手前を起こす弱い光
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-34, 38, 0)
	moon.light_color = Color(0.55, 0.78, 1.0)
	moon.light_energy = 0.85
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 120.0
	world.add_child(moon)
	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.far = 400.0
	world.add_child(_cam)
	_cam.position = CAM_POS
	_cam.rotation_degrees.x = CAM_PITCH
	_cam.current = true
	_build_sky(world)
	_build_spire(world)
	_build_ledge(world)


## 絵を夜へ塗り替えた空と、奥から手前へ重なる雲。
func _build_sky(world: Node3D) -> void:
	var tex: Texture2D = load(PICTURE)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/title_sky.gdshader")
	m.set_shader_parameter("picture", tex)
	_board(world, Vector2(338, 190), Vector3(0, 22, -190), m)
	# [奥行き, 幅, 高さ, 下端, 使う範囲, 流れ, ずらし, 明るさ, 塔の灯り]
	for c: Array in [
			[-84.0, 190.0, 24.0, -20.0, Vector4(0.0, 0.70, 1.0, 0.29), 0.0016, 0.2, 0.86, 0.10],
			[-56.0, 130.0, 15.0, -14.0, Vector4(0.0, 0.72, 1.0, 0.27), -0.0024, 0.7, 1.0, 0.30],
			[-34.0, 84.0, 9.0, -9.6, Vector4(0.0, 0.74, 1.0, 0.25), 0.0036, 0.45, 0.78, 0.12]]:
		var cm := ShaderMaterial.new()
		cm.shader = preload("res://shaders/title_cloud.gdshader")
		cm.set_shader_parameter("picture", tex)
		cm.set_shader_parameter("region", c[4])
		cm.set_shader_parameter("drift", c[5])
		cm.set_shader_parameter("offset", c[6])
		cm.set_shader_parameter("light", Vector3(0.33, 0.56, 0.56) * float(c[7]))
		cm.set_shader_parameter("warm", Vector3(0.55, 0.32, 0.12) * float(c[8]))
		_board(world, Vector2(c[1], c[2]), Vector3(0, float(c[3]) + float(c[2]) * 0.5, c[0]), cm)


func _board(world: Node3D, area: Vector2, pos: Vector3, mat: Material) -> void:
	var q := QuadMesh.new()
	q.size = area
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)


func _build_spire(world: Node3D) -> void:
	var root := Node3D.new()
	root.position = SPIRE_POS
	root.scale = Vector3.ONE * SPIRE_SCALE
	root.rotation_degrees.y = -17.0
	world.add_child(root)
	var model: Node3D = (load(SPIRE) as PackedScene).instantiate()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _night(mi.mesh.surface_get_material(i).resource_name))
	root.add_child(model)
	_halo = model.find_child("spire_halo", true, false)
	_core = model.find_child("spire_core", true, false)
	_halo.position.y = 36.0
	_core.position.y = 36.2
	_halo2 = _halo.duplicate()
	_halo2.position.y = 43.5
	_halo2.scale = Vector3.ONE * 0.52
	_halo.get_parent().add_child(_halo2)
	_core_light = PropLib.omni(root, PropLib.TEAL, 7.0, Vector3(0, 36.2, 1.0), 13.0)
	# 窓の灯り（前の石と枠を下から照らす）
	_win_light = PropLib.omni(root, Color(1.0, 0.68, 0.34), 4.0, Vector3(0, REEL_Y - 3.0, 8.6), 8.5)
	PropLib.omni(root, PropLib.WARM, 2.2, Vector3(0, 6.5, 9.0), 7.0)
	PropLib.omni(root, PropLib.WARM, 2.0, Vector3(0, 27.5, 6.0), 5.5)
	# 塔の脇で回る大歯車
	for g: Array in [[Vector3(-8.6, 14.0, -1.5), 1.0, 7.0], [Vector3(8.8, 10.5, -2.0), 0.85, -9.0]]:
		var gear := PropLib.place(root, &"gear_giant", g[0], 0.0, g[1])
		gear.set_meta("speed", g[2])
		_gears.append(gear)
	_build_reels(root)


## 塔の石は、月明かりに沈む青い石にする（ほかの画面と共有の材質は変えない）。
func _night(key: String) -> Material:
	var m := PropLib.material(key)
	if key != "stone":
		return m
	m = m.duplicate()
	m.set_shader_parameter("tint", Vector3(0.62, 0.72, 0.80))
	m.set_shader_parameter("detail_scale", 0.20)
	m.set_shader_parameter("moss", 0.40)
	return m


func _build_reels(root: Node3D) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(0, REEL_Y, 5.35 - REEL_R * REEL_SCALE)
	holder.scale = Vector3.ONE * REEL_SCALE
	root.add_child(holder)
	var atlas := SymbolAtlas.build(SYMBOLS)
	var strips: Array[ReelStrip] = CharacterKit.load_id(CharacterKit.DEFAULT).strips
	for i in 3:
		var reel := Reel3D.new()
		reel.position = Vector3((i - 1) * REEL_PITCH, 0, 0)
		holder.add_child(reel)
		reel.drum_koma = DRUM_KOMA
		reel.clip_range = Vector2(-WINDOW_HALF, WINDOW_HALF)
		reel.setup(strips[i], SYMBOLS, atlas, REEL_FX, REEL_R, REEL_W)
		reel.apply_win_config(WIN_LINE)
		_reels.append(reel)
		var at := maxi(strips[i].symbols.find(&"seven"), 0)
		_sevens.append(at)
		_pos[i] = float(at)
		reel.display(_pos[i], 0.0)


## 手前の崩れた足場。右に主人公たち、左は文字を置くので暗く静かに。
func _build_ledge(world: Node3D) -> void:
	var tiles: Array[Transform3D] = []
	for x in 5:
		tiles.append(PropLib.at(Vector3(-16.0 + 8.0 * x, 0, -5.4)))
	PropLib.scatter(world, &"floor_tile", tiles, true)
	for r: Array in [[&"wall_low", Vector3(-5.6, 0, -8.8), 6.0, 0.8], [&"rubble_b", Vector3(-0.9, 0, -8.9), 30.0, 0.6],
			[&"pillar_broken", Vector3(6.7, 0, -9.0), 30.0, 0.95], [&"rubble_a", Vector3(4.9, 0, -8.7), 0.0, 0.7]]:
		PropLib.place(world, r[0], r[1], r[2], r[3])
	PropLib.place(world, &"crystal_teal", Vector3(-2.9, 0, -9.0), 20.0, 0.36)
	PropLib.omni(world, PropLib.TEAL, 1.3, Vector3(-2.7, 0.7, -8.3), 2.6)
	PropLib.place(world, &"lantern", Vector3(0.55, 0, -8.7), 25.0, 0.8)
	PropLib.omni(world, PropLib.WARM, 1.9, Vector3(0.75, 0.75, -8.2), 4.6)
	var grass: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 46:
		grass.append(PropLib.at(Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(-9.2, -6.2)), rng.randf_range(0, 360), rng.randf_range(0.5, 1.0)))
	PropLib.scatter(world, &"grass_tuft", grass)
	# 塔を見上げる 2 人（後ろ姿。少しだけ顔が見える向き）
	var places := [[Vector3(1.75, 0, -8.5), 168.0], [Vector3(2.95, 0, -8.5), 204.0]]
	for i in mini(PlayerCharacter3D.ROSTER.size(), places.size()):
		var c: PlayerCharacter3D = (load(PlayerCharacter3D.SCENE) as PackedScene).instantiate()
		c.follows_selection = false
		c.data = load(PlayerCharacter3D.ROSTER[i])
		c.height = 1.72
		c.position = places[i][0]
		c.rotation_degrees.y = places[i][1]
		world.add_child(c)
		c.hold_own()
		c.play_idle()
	PropLib.motes(world, 40, Vector3(2, 2.6, -9), Vector3(9, 3.0, 4.0), Color(0.55, 0.95, 0.90, 0.55), 0.05)
	PropLib.leaves(world, 12, Vector3(2, 6.5, -9), Vector3(9, 1.5, 3), 0.15)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_spin(delta)
	_flare = move_toward(_flare, 0.0, delta / 5.0)
	_halo.rotation = Vector3(sin(_time * 0.31) * 0.05 + 0.10, _time * 0.10, 0.06)
	_halo2.rotation = Vector3(-0.08, -_time * 0.17, 0.05)
	_core.rotation.y = _time * 0.5
	_core.position.y = 36.2 + sin(_time * 0.9) * 0.25
	for g in _gears:
		g.rotation_degrees.z = _time * float(g.get_meta("speed"))
	_core_light.light_energy = 7.0 + sin(_time * 1.3) + 9.0 * _flare
	_win_light.light_energy = 4.0 + 8.0 * _flare
	# マウスに合わせて、ごくわずかに視点がずれる
	var want := Vector2.ZERO
	if size.x > 1.0 and not FxSettings.reduce_flashing:
		want = ((get_local_mouse_position() / size) - Vector2(0.5, 0.5)).clampf(-0.5, 0.5)
	_look = _look.lerp(want, 1.0 - exp(-2.5 * delta))
	_cam.position = CAM_POS + Vector3(_look.x * 0.7 + sin(_time * 0.17) * 0.12, -_look.y * 0.25 + sin(_time * 0.23) * 0.05, 0)


func _spin(delta: float) -> void:
	_clock += delta
	if _clock >= LOOP:
		_clock -= LOOP
	for i in 3:
		var reel := _reels[i]
		var spinning: bool = _clock >= SPIN_AT + 0.12 * i and _clock < STOP_AT[i]
		if spinning:
			if _stopped[i]:
				_stopped[i] = false
				reel.clear_highlights()
				reel.play_start_kick()
			_pos[i] += SPEED * delta
			reel.display(_pos[i], SPEED)
		elif not _stopped[i]:
			_stopped[i] = true
			_pos[i] = float(_sevens[i])
			reel.display(_pos[i], 0.0)
			reel.play_stop_bounce(1.0)
			if i == 2:
				_flare = 1.0
				for k in 3:
					# 揃った 7 が読めるよう、7 は光らせず上下の段を沈める
					for off in [-2, -1, 1, 2]:
						_reels[k].set_symbol_dim(_sevens[k] + off, 0.75)
