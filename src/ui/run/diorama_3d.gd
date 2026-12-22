class_name Diorama3D
extends SubViewportContainer
## ランの画面の情景（画面の左側に見える立体の小景）。画面ごとにコンセプトを変える。
## camp = 焚き火と野営地、vault = 古代文明の宝物庫、forge = 古代機関の鍛冶工房、altar = 謎の石碑と祭壇、
## bench = スロット筐体の整備台、gate = 巨大な封印の間。見た目だけで、結果には関わらない。

var theme_name: StringName = &""
var _centered := false

var _vp: SubViewport
var _world: Node3D
var _set: Node3D
var _cam: Camera3D
var _sun: DirectionalLight3D
var _env: Environment
var _time := 0.0
var _spin: Array[Node3D] = []
var _flicker: Array[OmniLight3D] = []
var _flames: Array[Node3D] = []
var _bob: Array[Node3D] = []
var _stone: StandardMaterial3D
var _brass: StandardMaterial3D


func _ready() -> void:
	stretch = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	add_child(_vp)
	_world = Node3D.new()
	_vp.add_child(_world)
	_stone = Prim3D.textured("res://assets/art/textures/stone_mossy.png", Color(0.95, 0.95, 0.92), 0.3)
	_brass = Prim3D.textured("res://assets/art/textures/brass_engraved.png", Color(1.0, 0.86, 0.55), 0.5, 0.6, 0.4)
	_env = Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.40, 0.66, 0.92)
	sky_mat.sky_horizon_color = Color(1.0, 0.92, 0.74)
	sky_mat.ground_horizon_color = Color(0.86, 0.90, 0.82)
	sky_mat.ground_bottom_color = Color(0.40, 0.62, 0.62)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.80, 0.86, 0.95)
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.glow_enabled = true
	_env.glow_intensity = 0.35
	_env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = _env
	_world.add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
	_sun.light_color = Color(1.0, 0.90, 0.72)
	_sun.shadow_enabled = true
	_world.add_child(_sun)
	_cam = Camera3D.new()
	_cam.fov = 38.0
	_world.add_child(_cam)
	_cam.current = true


## 情景を切り替える（同じなら何もしない）。
func show_theme(name: StringName, centered: bool = false) -> void:
	if name == theme_name and _set != null and centered == _centered:
		return
	theme_name = name
	_centered = centered
	if _set != null:
		_world.remove_child(_set)
		_set.queue_free()
	_spin.clear()
	_flicker.clear()
	_flames.clear()
	_bob.clear()
	_set = Node3D.new()
	_world.add_child(_set)
	# 情景は画面の左寄りに見せる（右側には選択肢の石板が来る）
	if centered and name != &"camp":
		# 画面下部の選択肢より上に、宝箱・石碑・門の中心を合わせる。
		var height := 0.0 if name == &"vault" else (0.7 if name == &"altar" else 1.4)
		_cam.position = Vector3(-0.8, 2.9, 8.6)
		_cam.look_at(Vector3(-0.8, height, 0.5), Vector3.UP)
	elif centered:
		# 主役を画面中央のやや上に（下には操作が来る）
		_cam.position = Vector3(-0.6, 2.7, 8.6)
		_cam.look_at(Vector3(-0.6, -0.55, 1.2), Vector3.UP)
	else:
		_cam.position = Vector3(2.6, 2.6, 9.0)
		_cam.look_at(Vector3(2.6, 1.5, 0.0), Vector3.UP)
	var dusk: bool = name == &"camp"
	_sun.light_energy = 0.35 if dusk else 1.0
	_sun.light_color = Color(0.70, 0.74, 1.0) if dusk else Color(1.0, 0.90, 0.72)
	_env.ambient_light_energy = 0.30 if dusk else 0.6
	var sky_mat: ProceduralSkyMaterial = _env.sky.sky_material
	sky_mat.sky_top_color = Color(0.10, 0.14, 0.34) if dusk else Color(0.40, 0.66, 0.92)
	sky_mat.sky_horizon_color = Color(0.86, 0.48, 0.36) if dusk else Color(1.0, 0.92, 0.74)
	_ground()
	match name:
		&"camp": _camp()
		&"vault": _vault()
		&"forge": _forge()
		&"altar": _altar()
		&"bench": _bench()
		_: _gate()
	_leaves()


func _ground() -> void:
	Prim3D.box(_set, Vector3(30, 1.0, 14), _stone, Vector3(0, -0.5, 0))
	# 奥の崩れた壁と柱
	Prim3D.box(_set, Vector3(9.0, 3.2, 0.9), _stone, Vector3(-0.5, 1.6, -3.0))
	Prim3D.box(_set, Vector3(2.4, 1.2, 0.9), _stone, Vector3(-3.2, 3.8, -3.0))
	for x: float in [-5.2, 3.6]:
		Prim3D.box(_set, Vector3(0.9, 5.4, 0.9), _stone, Vector3(x, 2.7, -2.6))
		Prim3D.box(_set, Vector3(1.2, 0.3, 1.2), _stone, Vector3(x, 5.5, -2.6))
		Prim3D.box(_set, Vector3(0.1, 2.6, 0.03), Prim3D.glow(Color(0.30, 0.95, 0.85), 2.2), Vector3(x, 2.8, -2.13))


func _leaves() -> void:
	var ps := CPUParticles3D.new()
	ps.amount = 22
	ps.lifetime = 6.0
	ps.preprocess = 6.0
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ps.emission_box_extents = Vector3(7, 2.5, 1.0)
	ps.position = Vector3(0, 4.0, 0.5)
	ps.gravity = Vector3(0.3, -0.6, 0)
	ps.initial_velocity_max = 0.4
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.08)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(1.0, 0.80, 0.22)
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = pm
	ps.mesh = q
	_set.add_child(ps)


func _fire(pos: Vector3, size: float) -> void:
	var f := Node3D.new()
	f.position = pos
	_set.add_child(f)
	Prim3D.cyl(f, 0.0, 0.34 * size, 1.0 * size, Prim3D.glow(Color(1.0, 0.45, 0.08), 3.0), Vector3(0, 0.5 * size, 0), 8)
	Prim3D.cyl(f, 0.0, 0.2 * size, 0.66 * size, Prim3D.glow(Color(1.0, 0.88, 0.35), 4.0), Vector3(0, 0.36 * size, 0), 8)
	_flames.append(f)
	_flicker.append(Prim3D.light(_set, Color(1.0, 0.6, 0.25), 3.0, pos + Vector3(0, 1.0, 0.3), 9.0))


## 焚き火と野営地。
func _camp() -> void:
	var wood := Prim3D.flat(Color(0.34, 0.20, 0.10))
	for i in 8:
		var a := TAU * float(i) / 8.0
		Prim3D.box(_set, Vector3(0.34, 0.24, 0.34), _stone, Vector3(-0.6 + cos(a) * 0.75, 0.12, 1.2 + sin(a) * 0.75), Vector3(0, i * 29.0, 0))
	for i in 3:
		Prim3D.cyl(_set, 0.09, 0.09, 1.2, wood, Vector3(-0.6, 0.22, 1.2), 6, Vector3(74, i * 60.0, 0))
	_fire(Vector3(-0.6, 0.25, 1.2), 1.2)
	# 天幕
	var cloth := Prim3D.flat(Color(0.24, 0.26, 0.56), 0.9)
	for s: float in [-1.0, 1.0]:
		Prim3D.box(_set, Vector3(2.6, 0.06, 2.4), cloth, Vector3(-3.4 + 0.85 * s, 1.0, -0.4), Vector3(0, 0, -50.0 * s))
	Prim3D.cyl(_set, 0.05, 0.05, 2.8, wood, Vector3(-3.4, 1.85, -0.4), 6, Vector3(90, 0, 0))
	# 丸太の腰かけと荷物
	Prim3D.cyl(_set, 0.28, 0.28, 1.8, wood, Vector3(1.2, 0.28, 1.6), 10, Vector3(0, 30, 90))
	Prim3D.box(_set, Vector3(0.8, 0.6, 0.6), Prim3D.flat(Color(0.42, 0.28, 0.14)), Vector3(-1.9, 0.3, -0.2), Vector3(0, 20, 0))
	Prim3D.cyl(_set, 0.2, 0.2, 0.9, Prim3D.flat(Color(0.62, 0.50, 0.34)), Vector3(-1.9, 0.78, -0.2), 10, Vector3(0, 20, 90))
	# 鍋
	Prim3D.cyl(_set, 0.3, 0.22, 0.3, Prim3D.flat(Color(0.16, 0.16, 0.18), 0.5, 0.6), Vector3(0.5, 0.15, 0.4))
	# 焚き火にあたる主人公
	var hero := PlayerCharacter3D.create(1.9)
	hero.position = Vector3(-2.0, 0.0, 1.3)
	hero.rotation_degrees.y = 38.0
	_set.add_child(hero)


## 古代文明の宝物庫。
func _vault() -> void:
	var gold := Prim3D.flat(Color(1.0, 0.78, 0.22), 0.3, 0.85)
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.7, 0.2)
	gold.emission_energy_multiplier = 0.3
	# 台座と宝箱
	Prim3D.cyl(_set, 1.5, 1.7, 0.4, _stone, Vector3(-0.8, 0.2, 0.6), 8)
	var chest := Node3D.new()
	chest.position = Vector3(-0.8, 0.4, 0.6)
	chest.rotation_degrees.y = 18.0
	_set.add_child(chest)
	Prim3D.box(chest, Vector3(1.6, 0.8, 1.0), gold, Vector3(0, 0.4, 0))
	var lid := Node3D.new()
	lid.position = Vector3(0, 0.8, -0.5)
	lid.rotation_degrees.x = -50.0
	chest.add_child(lid)
	Prim3D.cyl(lid, 0.5, 0.5, 1.6, gold, Vector3(0, 0.0, 0.5), 14, Vector3(0, 0, 90))
	Prim3D.box(chest, Vector3(1.66, 0.1, 1.06), Prim3D.flat(Color(0.45, 0.25, 0.08), 0.5, 0.6), Vector3(0, 0.78, 0))
	Prim3D.box(chest, Vector3(1.3, 0.3, 0.7), Prim3D.glow(Color(1.0, 0.9, 0.5), 4.0), Vector3(0, 0.75, 0))
	_flicker.append(Prim3D.light(_set, Color(1.0, 0.82, 0.35), 2.6, Vector3(-0.8, 1.8, 1.2), 6.0))
	# 金貨の山と壺
	for i in 14:
		var a := float(i) * 2.4
		Prim3D.cyl(_set, 0.12, 0.12, 0.04, gold, Vector3(-0.8 + cos(a) * (1.0 + 0.06 * i), 0.44 + 0.02 * (i % 3), 0.6 + sin(a) * (0.9 + 0.05 * i)), 10, Vector3(i * 7.0, 0, i * 5.0))
	for p: Vector3 in [Vector3(-3.4, 0, 0.2), Vector3(1.4, 0, -0.6)]:
		Prim3D.ball(_set, 0.5, Prim3D.flat(Color(0.30, 0.62, 0.66), 0.5), p + Vector3(0, 0.45, 0), Vector3(1, 0.9, 1))
		Prim3D.cyl(_set, 0.26, 0.2, 0.24, Prim3D.flat(Color(0.86, 0.80, 0.66), 0.6), p + Vector3(0, 0.95, 0))
	# 壁の回路と紋様
	var circle := StandardMaterial3D.new()
	circle.albedo_texture = load("res://assets/art/textures/magic_circle.png")
	circle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	circle.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	circle.albedo_color = Color(0.30, 0.95, 0.85, 0.8)
	var q := QuadMesh.new()
	q.size = Vector2(2.6, 2.6)
	var c := Prim3D.mesh(_set, q, circle, Vector3(-0.8, 2.0, -2.52))
	_spin.append(c)


## 古代機関の鍛冶工房。
func _forge() -> void:
	var iron := Prim3D.flat(Color(0.20, 0.20, 0.24), 0.45, 0.7)
	# 炉
	Prim3D.box(_set, Vector3(2.6, 2.6, 1.6), _stone, Vector3(-3.0, 1.3, -1.4))
	Prim3D.box(_set, Vector3(1.4, 1.0, 0.2), Prim3D.glow(Color(1.0, 0.42, 0.10), 4.0), Vector3(-3.0, 0.9, -0.6))
	Prim3D.cyl(_set, 0.4, 0.55, 2.4, _stone, Vector3(-3.0, 3.6, -1.6), 8)
	_flicker.append(Prim3D.light(_set, Color(1.0, 0.5, 0.2), 3.2, Vector3(-2.6, 1.2, 0.6), 8.0))
	# 金床と槌
	Prim3D.box(_set, Vector3(0.8, 0.7, 0.6), _stone, Vector3(-0.3, 0.35, 1.0))
	Prim3D.box(_set, Vector3(1.3, 0.3, 0.5), iron, Vector3(-0.3, 0.85, 1.0))
	Prim3D.cyl(_set, 0.0, 0.2, 0.6, iron, Vector3(0.55, 0.85, 1.0), 8, Vector3(0, 0, -90))
	var hammer := Node3D.new()
	hammer.position = Vector3(-0.2, 1.05, 1.0)
	hammer.rotation_degrees = Vector3(0, 30, 70)
	_set.add_child(hammer)
	Prim3D.cyl(hammer, 0.04, 0.04, 1.0, Prim3D.flat(Color(0.4, 0.26, 0.12)), Vector3(0, 0.5, 0), 6)
	Prim3D.box(hammer, Vector3(0.5, 0.26, 0.26), iron, Vector3(0, 1.0, 0))
	# 赤く焼けたリールのコマ
	Prim3D.box(_set, Vector3(0.5, 0.08, 0.36), Prim3D.glow(Color(1.0, 0.55, 0.15), 3.0), Vector3(-0.45, 1.04, 1.0))
	# 歯車
	_spin.append(Prim3D.gear(_set, 1.5, _brass, Vector3(1.6, 3.0, -2.4), 14))
	var small := Prim3D.gear(_set, 0.8, _brass, Vector3(-0.3, 4.0, -2.4), 10)
	small.set_meta(&"dir", -1.9)
	_spin.append(small)


## 謎の石碑と祭壇。
func _altar() -> void:
	var purple := Prim3D.glow(Color(0.66, 0.36, 0.95), 1.4)
	for i in 3:
		Prim3D.cyl(_set, 2.2 - 0.4 * i, 2.3 - 0.4 * i, 0.25, _stone, Vector3(-0.8, 0.125 + 0.25 * i, 0.4), 8)
	var stele := Node3D.new()
	stele.position = Vector3(-0.8, 0.75, 0.4)
	_set.add_child(stele)
	Prim3D.cyl(stele, 0.36, 0.8, 2.4, purple, Vector3(0, 1.2, 0), 6)
	Prim3D.cyl(stele, 0.0, 0.36, 0.7, purple, Vector3(0, 2.75, 0), 6)
	Prim3D.box(stele, Vector3(0.3, 0.3, 0.02), Prim3D.glow(Color(1.0, 0.9, 1.0), 4.0), Vector3(0, 1.5, 0.62), Vector3(0, 0, 45))
	_bob.append(stele)
	_flicker.append(Prim3D.light(_set, Color(0.7, 0.4, 1.0), 2.6, Vector3(-0.8, 2.0, 1.6), 7.0))
	# 浮かぶ欠片
	for i in 5:
		var a := TAU * float(i) / 5.0
		var shard := Prim3D.cyl(_set, 0.0, 0.14, 0.4, purple, Vector3(-0.8 + cos(a) * 1.7, 2.2 + 0.3 * sin(a * 2.0), 0.4 + sin(a) * 1.2), 5, Vector3(i * 40.0, 0, 20))
		_bob.append(shard)
	# 祭壇の燭台
	for x: float in [-2.9, 1.3]:
		Prim3D.cyl(_set, 0.1, 0.18, 1.2, _brass, Vector3(x, 0.6, 1.4), 8)
		Prim3D.ball(_set, 0.14, Prim3D.glow(Color(0.8, 0.5, 1.0), 4.0), Vector3(x, 1.32, 1.4))


## スロット筐体の整備台。
func _bench() -> void:
	var wood := Prim3D.textured("res://assets/art/textures/wood_walnut.png", Color(0.9, 0.8, 0.7), 0.5)
	Prim3D.box(_set, Vector3(4.4, 0.24, 2.0), wood, Vector3(-0.8, 1.0, 0.4))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			Prim3D.box(_set, Vector3(0.24, 1.0, 0.24), wood, Vector3(-0.8 + 1.9 * sx, 0.5, 0.4 + 0.75 * sz))
	var path := "res://assets/models/slot_cabinet_shrine.glb"
	if ResourceLoader.exists(path):
		var cab: Node3D = (load(path) as PackedScene).instantiate()
		cab.position = Vector3(-1.2, 1.12, 0.3)
		cab.rotation_degrees.y = 20.0
		cab.scale = Vector3.ONE * 0.62
		_set.add_child(cab)
	# 工具と部品
	var iron := Prim3D.flat(Color(0.25, 0.25, 0.30), 0.4, 0.7)
	Prim3D.box(_set, Vector3(0.9, 0.06, 0.12), iron, Vector3(0.7, 1.16, 1.0), Vector3(0, 25, 0))
	Prim3D.cyl(_set, 0.05, 0.05, 0.7, Prim3D.flat(Color(0.4, 0.26, 0.12)), Vector3(0.9, 1.17, 0.5), 6, Vector3(90, -40, 0))
	var g := Prim3D.gear(_set, 0.3, _brass, Vector3(0.4, 1.16, 0.3), 8)
	g.rotation_degrees.x = 90.0
	Prim3D.ball(_set, 0.16, Prim3D.glow(Color(0.30, 0.95, 0.85), 2.5), Vector3(1.05, 1.28, 0.9))
	_spin.append(Prim3D.gear(_set, 1.1, _brass, Vector3(2.2, 3.4, -2.4), 12))
	_flicker.append(Prim3D.light(_set, Color(1.0, 0.85, 0.55), 1.6, Vector3(-0.5, 3.0, 2.0), 7.0))


## 巨大な封印の間。
func _gate() -> void:
	Prim3D.box(_set, Vector3(8.0, 6.4, 1.0), _stone, Vector3(-0.8, 3.2, -2.2))
	_spin.append(Prim3D.gear(_set, 2.3, _brass, Vector3(-0.8, 3.0, -1.6), 16))
	Prim3D.cyl(_set, 1.6, 1.6, 0.2, Prim3D.flat(Color(0.10, 0.30, 0.30), 0.4, 0.5), Vector3(-0.8, 3.0, -1.66), 24, Vector3(90, 0, 0))
	Prim3D.ball(_set, 0.4, Prim3D.glow(Color(1.0, 0.18, 0.22), 5.0), Vector3(-0.8, 3.0, -1.45))
	_flicker.append(Prim3D.light(_set, Color(1.0, 0.25, 0.25), 3.0, Vector3(-0.8, 3.0, 0.2), 8.0))
	for i in 4:
		Prim3D.box(_set, Vector3(4.0, 0.22, 0.6), _stone, Vector3(-0.8, 0.11 + 0.22 * i, 1.4 - 0.55 * i))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	for s in _spin:
		s.rotation.z += delta * float(s.get_meta(&"dir", 1.0)) * 0.3
	for i in _flicker.size():
		var l := _flicker[i]
		if not l.has_meta(&"base"):
			l.set_meta(&"base", l.light_energy)
		l.light_energy = float(l.get_meta(&"base")) * (1.0 + 0.12 * sin(_time * 11.0 + i) + 0.08 * sin(_time * 17.3))
	for f in _flames:
		f.scale = Vector3(1.0 + 0.12 * sin(_time * 13.0), 1.0 + 0.2 * sin(_time * 9.0), 1.0)
	for i in _bob.size():
		var b := _bob[i]
		if not b.has_meta(&"y"):
			b.set_meta(&"y", b.position.y)
		b.position.y = float(b.get_meta(&"y")) + 0.12 * sin(_time * 1.4 + i * 1.3)
		b.rotation.y += delta * 0.3
