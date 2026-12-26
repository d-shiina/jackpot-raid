class_name Diorama3D
extends SceneView3D
## ランの画面の情景（画面の左側に見える立体の小景）。画面ごとにコンセプトを変える。
## camp = 焚き火と野営地、vault = 古代文明の宝物庫、forge = 古代機関の鍛冶工房、altar = 謎の石碑と祭壇、
## bench = スロット筐体の整備台、gate = 巨大な封印の間。見た目だけで、結果には関わらない。

var theme_name: StringName = &""
var _centered := false
## 整備台の上の祭壇（bench のときだけ）。
var bench_cabinet: Cabinet3D

var _world: Node3D
var _set: Node3D
var _cam: Camera3D
var _sun: DirectionalLight3D
var _env: Environment
var _time := 0.0
var _spin: Array[Node3D] = []
var _flicker: Array[OmniLight3D] = []
var _bob: Array[Node3D] = []
var _far: StandardMaterial3D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	setup_view()
	_world = Node3D.new()
	_vp.add_child(_world)
	_env = Environment.new()
	# 奥ほど空の色に溶ける（空気遠近）。隙間と接地の影は SSAO で足す
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_depth_begin = 9.0
	_env.fog_depth_end = 40.0
	_env.fog_depth_curve = 1.0
	_env.fog_density = 0.85
	var we := WorldEnvironment.new()
	we.environment = _env
	_world.add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
	_sun.light_color = Color(1.0, 0.90, 0.72)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 30.0
	_sun.shadow_blur = 1.5
	_world.add_child(_sun)
	_cam = Camera3D.new()
	_cam.fov = 38.0
	_world.add_child(_cam)
	_cam.current = true
	# 遠景の絵（雲海と遺跡）。いちばん奥だけに置き、手前はすべて立体
	var q := QuadMesh.new()
	q.size = Vector2(80, 45)
	_far = StandardMaterial3D.new()
	_far.albedo_texture = load("res://assets/art/backgrounds/ruins_hall_far.png")
	_far.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_far.disable_fog = true
	var far := MeshInstance3D.new()
	far.mesh = q
	far.material_override = _far
	far.position = Vector3(0, 6.5, -44.0)
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(far)


## 整備台の祭壇に、選んだ装備の見た目を付ける。
func show_equipment(loadout: Loadout) -> void:
	if theme_name == &"bench" and is_instance_valid(bench_cabinet):
		bench_cabinet.apply_equipment(loadout)
		bench_cabinet.engine._process(0.0)
		for l: Light3D in bench_cabinet.find_children("*", "Light3D", true, false):
			l.visible = false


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
	var warm: bool = name == &"camp" or name == &"forge" or name == &"bench"
	var mystic: bool = name == &"altar"
	# 高い所から差す弱い月明かり。主役は灯りと結晶
	_sun.light_energy = 0.30
	_sun.light_color = Color(0.66, 0.62, 1.0) if mystic else Color(0.56, 0.74, 1.0)
	_sun.rotation_degrees = Vector3(-44.0, 30.0 if name == &"camp" else -34.0, 0.0)
	var haze := Color(0.10, 0.12, 0.20) if warm else (Color(0.12, 0.10, 0.24) if mystic else Color(0.07, 0.17, 0.20))
	PropLib.gloom(_env, Color(0.52, 0.50, 0.86) if mystic else Color(0.42, 0.58, 0.82), haze)
	_far.albedo_color = Color(0.26, 0.24, 0.42) if warm or mystic else Color(0.18, 0.34, 0.40)
	_ground()
	match name:
		&"camp": _camp()
		&"vault": _vault()
		&"forge": _forge()
		&"altar": _altar()
		&"bench": _bench()
		_: _gate()
	PropLib.leaves(_set, 20, Vector3(0, 4.4, 0.0), Vector3(8, 2.0, 2.5))
	if name != &"camp":
		PropLib.motes(_set, 40, Vector3(0, 2.4, 0.5), Vector3(7, 2.2, 3.0), Color(0.60, 0.90, 1.0, 0.45), 0.045)
		for i in 3:
			PropLib.sun_shaft(_set, Vector3(-5.2 + 3.1 * i, 3.6, -3.2 + 0.5 * i), Vector2(1.5 + 0.5 * i, 10.0), -24.0, Color(0.42, 0.66, 0.86, 0.10))


# ---- 共通の舞台 ----

## 石畳のテラスと、その向こうの遠い回廊。
func _ground() -> void:
	var tiles: Array[Transform3D] = []
	for x in 5:
		for z in 2:
			tiles.append(PropLib.at(Vector3(-12.8 + 8.0 * x - 4.0 * z, 0, 3.0 - 8.0 * z)))
	PropLib.scatter(_set, &"floor_tile", tiles)
	# 雲海の向こうに霞む回廊
	for i in 7:
		if i != 3:
			PropLib.place(_set, &"wall_arch", Vector3(-24.0 + 8.0 * i, -3.0 - 0.5 * absf(i - 3), -21.0 - 1.2 * absf(i - 3)), 0.0, 1.6)
	PropLib.place(_set, &"gear_giant", Vector3(12.0, 0.6, -19.0), 16.0)
	# テラスの縁の低い壁と茂み
	for i in 6:
		PropLib.place(_set, &"wall_low", Vector3(-10.5 + 4.2 * i, 0, -8.6), 180.0 * (i % 2), Vector3(1.3, 0.9, 1.0))
	_plants([Vector3(-8.6, 0, -7.6), Vector3(-5.2, 0, -7.9), Vector3(1.6, 0, -7.9), Vector3(5.4, 0, -7.7), Vector3(9.0, 0, -7.4)], 1.5)


## 茂みと、そのまわりの草・花。
func _plants(spots: Array, size: float) -> void:
	var bushes: Array[Transform3D] = []
	var tufts: Array[Transform3D] = []
	for i in spots.size():
		var p: Vector3 = spots[i]
		bushes.append(PropLib.at(p, i * 77.0, size))
		for k in 5:
			var a := k * 2.4 + i
			tufts.append(PropLib.at(p + Vector3(cos(a), 0, sin(a)) * size * (0.6 + 0.09 * k), k * 50.0, size * 0.75))
		if i % 2 == 0:
			PropLib.place(_set, &"flowers", p + Vector3(0.75, 0, 0.55) * size, i * 40.0, size * 0.8)
	PropLib.scatter(_set, &"bush", bushes, true)
	PropLib.scatter(_set, &"grass_tuft", tufts)


## 石畳の隙間の草。中央（主役の足元）は空ける。
func _grass(count: int, center: Vector3, clear: float) -> void:
	var tufts: Array[Transform3D] = []
	for i in count:
		# 番号から決まる散らばり（乱数は使わない）
		var p := Vector3(fposmod(sin(i * 12.9898) * 4375.85, 1.0) * 15.0 - 7.5, 0, fposmod(sin(i * 78.233) * 2453.12, 1.0) * 9.5 - 6.3)
		if Vector2(p.x - center.x, p.z - center.z).length() < clear:
			continue
		tufts.append(PropLib.at(p, i * 67.0, 0.45 + 0.35 * fposmod(i * 0.618, 1.0)))
	PropLib.scatter(_set, &"grass_tuft", tufts)


func _ivy(at: Array) -> void:
	var t: Array[Transform3D] = []
	for i in at.size():
		var v: Vector3 = at[i]
		t.append(PropLib.at(v, 0.0, 0.9 + 0.3 * float(i % 3)))
	PropLib.scatter(_set, &"ivy", t)


func _burn(pos: Vector3, size: float, light: float, reach: float, violet: bool = false, shadow: bool = false) -> void:
	PropLib.flame(_set, pos, size, true, violet)
	_flicker.append(PropLib.omni(_set, Color(0.68, 0.42, 1.0) if violet else PropLib.WARM, light, pos + Vector3(0, size * 0.75, 0.25), reach, shadow))


func _brazier(pos: Vector3, violet: bool = false) -> void:
	PropLib.place(_set, &"brazier", pos)
	_burn(pos + Vector3(0, 1.22, 0), 0.8, 2.4, 6.0, violet)


# ---- 画面ごと ----

## 焚き火と野営地。
func _camp() -> void:
	PropLib.place(_set, &"arch_gate", Vector3(2.6, 0, -5.4), -8.0)
	PropLib.place(_set, &"wall_ruin", Vector3(-7.4, 0, -4.6), 12.0, 1.1)
	PropLib.place(_set, &"pillar_broken", Vector3(6.2, 0, -2.6), 40.0)
	PropLib.place(_set, &"ginkgo_tree", Vector3(-5.6, 0, -4.0), 30.0, 1.15)
	PropLib.place(_set, &"round_tree", Vector3(7.6, 0, -5.6), 80.0, 1.2)
	PropLib.place(_set, &"tent", Vector3(-3.7, 0, -0.9), 34.0, 1.12)
	PropLib.place(_set, &"campfire", Vector3(-0.6, 0, 1.2))
	_burn(Vector3(-0.6, 0.14, 1.2), 1.55, 4.2, 11.0, false, true)
	PropLib.place(_set, &"pot_tripod", Vector3(0.95, 0, -0.35), 20.0, 0.95)
	PropLib.place(_set, &"log_seat", Vector3(1.75, 0, 1.45), 58.0)
	PropLib.place(_set, &"log_seat", Vector3(-1.0, 0, -0.75), 172.0, 0.85)
	PropLib.place(_set, &"backpack", Vector3(-2.15, 0, 0.05), 24.0, 0.95)
	PropLib.place(_set, &"crate", Vector3(3.1, 0, -0.9), 18.0)
	PropLib.place(_set, &"barrel", Vector3(4.0, 0, -0.5), 0.0)
	PropLib.place(_set, &"lantern", Vector3(3.1, 0.77, -0.9), 0.0, 0.75)
	_flicker.append(PropLib.omni(_set, PropLib.WARM, 1.0, Vector3(3.1, 1.2, -0.6), 3.0))
	PropLib.place(_set, &"bedroll", Vector3(-3.0, 0, 1.2), 62.0, 0.9)
	PropLib.place(_set, &"rubble_b", Vector3(4.9, 0, -3.8), 200.0)
	PropLib.place(_set, &"fallen_leaves", Vector3(-4.6, 0, 1.6), 0.0, 1.5)
	PropLib.place(_set, &"fallen_leaves", Vector3(2.7, 0, 2.6), 120.0, 1.3)
	_ivy([Vector3(0.35, 3.1, -4.6), Vector3(5.0, 3.0, -5.1), Vector3(-7.6, 2.9, -4.1)])
	_plants([Vector3(5.3, 0, -1.7), Vector3(-6.4, 0, -2.4), Vector3(-0.6, 0, -4.9)], 1.0)
	_grass(46, Vector3(-0.6, 0, 1.0), 2.0)
	# 蛍
	PropLib.motes(_set, 26, Vector3(0, 1.4, -1.5), Vector3(7, 1.2, 2.5), Color(0.75, 1.0, 0.55, 0.9), 0.06)
	# 焚き火にあたる主人公
	var hero := PlayerCharacter3D.create(1.9)
	hero.position = Vector3(-2.0, 0.0, 1.3)
	hero.rotation_degrees.y = 38.0
	_set.add_child(hero)


## 古代文明の宝物庫。
func _vault() -> void:
	for i in 5:
		PropLib.place(_set, &"wall_arch", Vector3(-10.8 + 5.0 * i, 0, -3.6))
	for x: float in [-3.3, 1.7]:
		var b := PropLib.place(_set, &"banner", Vector3(x, 4.7, -2.95), 0.0, 0.95)
		b.name = "Banner%d" % int(x)
	for x: float in [-5.0, 3.4]:
		PropLib.place(_set, &"pillar_glyph", Vector3(x, 0, -1.9), 0.0, 0.9)
		_flicker.append(PropLib.omni(_set, PropLib.TEAL, 1.4, Vector3(x, 1.8, -1.0), 3.5))
	PropLib.place(_set, &"dais", Vector3(-0.8, -0.32, 0.5), 0.0, Vector3(0.92, 0.95, 0.92))
	var chest := Node3D.new()
	chest.position = Vector3(-0.8, 0.39, 0.5)
	chest.rotation_degrees.y = 14.0
	_set.add_child(chest)
	PropLib.place(chest, &"chest_base", Vector3.ZERO)
	var lid := PropLib.place(chest, &"chest_lid", Vector3(0, 0.80, -0.5))
	lid.rotation_degrees.x = -62.0
	PropLib.motes(chest, 36, Vector3(0, 1.5, 0.1), Vector3(0.7, 0.7, 0.4), Color(1.0, 0.80, 0.30), 0.07)
	_flicker.append(PropLib.omni(_set, Color(1.0, 0.80, 0.36), 1.8, Vector3(-0.7, 1.9, 1.2), 4.5))
	PropLib.place(_set, &"coin_pile", Vector3(-2.75, 0, 0.9), 20.0, 1.0)
	PropLib.place(_set, &"coin_pile", Vector3(1.35, 0, 0.2), 140.0, 1.15)
	PropLib.place(_set, &"coins_scatter", Vector3(0.9, 0, 1.7), 10.0)
	PropLib.place(_set, &"goblet", Vector3(-2.5, 0.26, 0.9), 0.0, 0.9).rotation_degrees.z = 16.0
	PropLib.place(_set, &"goblet", Vector3(1.75, 0.22, 0.6), 0.0, 0.9)
	PropLib.place(_set, &"vase_a", Vector3(-3.6, 0, 0.1), 0.0, 1.15)
	PropLib.place(_set, &"vase_b", Vector3(-3.0, 0, -0.9), 30.0, 1.15)
	PropLib.place(_set, &"vase_a", Vector3(2.5, 0, -0.7), 50.0, 1.05)
	PropLib.place(_set, &"vase_b", Vector3(1.8, 0, -1.2), -20.0, 1.2)
	PropLib.place(_set, &"crystal_teal", Vector3(3.0, 0, 0.9), 0.0, 0.7)
	_brazier(Vector3(-4.6, 0, 0.4))
	_brazier(Vector3(3.9, 0, 0.0))
	_ivy([Vector3(-5.6, 5.1, -3.15), Vector3(-0.8, 5.2, -3.1), Vector3(4.6, 5.1, -3.15), Vector3(-6.4, 4.9, -3.1)])
	_grass(30, Vector3(-0.8, 0, 0.6), 2.9)
	# 宝箱の後ろに浮かぶ紋様
	var circle := StandardMaterial3D.new()
	circle.albedo_texture = load("res://assets/art/textures/magic_circle.png")
	circle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	circle.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	circle.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	circle.disable_fog = true
	circle.albedo_color = Color(0.20, 0.75, 0.66, 0.75)
	var q := QuadMesh.new()
	q.size = Vector2(3.6, 3.6)
	_spin.append(Prim3D.mesh(_set, q, circle, Vector3(-0.8, 2.3, -1.5)))


## 古代機関の鍛冶工房。
func _forge() -> void:
	PropLib.place(_set, &"wall_ruin", Vector3(0.9, 0, -3.4), 0.0, 1.25)
	PropLib.place(_set, &"wall_ruin", Vector3(-6.2, 0, -3.2), 180.0, 1.3)
	PropLib.place(_set, &"wall_ruin", Vector3(5.9, 0, -3.6), 180.0, 1.2)
	PropLib.place(_set, &"furnace", Vector3(-3.1, 0, -1.6), 12.0)
	_burn(Vector3(-2.96, 0.25, -1.0), 1.0, 4.0, 9.0)
	PropLib.place(_set, &"anvil", Vector3(-0.35, 0, 1.0), 14.0)
	var h := PropLib.place(_set, &"hammer", Vector3(0.42, 0.0, 1.55))
	h.rotation_degrees = Vector3(-14, 24, 24)
	_flicker.append(PropLib.omni(_set, PropLib.WARM, 1.1, Vector3(-0.3, 1.5, 1.4), 2.6))
	PropLib.embers(_set, 16, Vector3(0.2, 0.05, 0.1), 0.9).position = Vector3(-0.4, 1.1, 1.0)
	PropLib.place(_set, &"tool_rack", Vector3(0.5, 1.5, -2.98))
	PropLib.place(_set, &"barrel", Vector3(-1.3, 0, -1.9))
	PropLib.place(_set, &"crate", Vector3(1.1, 0, -1.7), 20.0)
	PropLib.place(_set, &"crate", Vector3(1.15, 0.77, -1.75), -8.0, 0.7)
	PropLib.place(_set, &"rubble_c", Vector3(-4.9, 0, 0.3), 40.0, 0.7)
	_gears(Vector3(1.75, 4.1, -3.9), 1.55)
	_ivy([Vector3(-5.6, 3.2, -2.7), Vector3(2.6, 3.1, -2.95)])
	_plants([Vector3(2.2, 0, -2.4), Vector3(-5.6, 0, -1.4)], 0.9)
	_grass(36, Vector3(-0.8, 0, 0.6), 1.7)


## かみ合う大小の歯車。
func _gears(center: Vector3, radius: float) -> void:
	_spin.append(PropLib.place(_set, &"gear_a", center, 0.0, radius))
	var small := PropLib.place(_set, &"gear_b", center + Vector3(-radius * 1.30, radius * 0.92, 0.0), 0.0, radius * 0.66)
	small.set_meta(&"dir", -1.6)
	_spin.append(small)


## 謎の石碑と祭壇。
func _altar() -> void:
	PropLib.place(_set, &"dais", Vector3(-0.8, 0, 0.3))
	var stele := PropLib.place(_set, &"stele", Vector3(-0.8, 0.74, 0.2), 0.0, 0.92)
	_flicker.append(PropLib.omni(_set, Color(0.66, 0.40, 1.0), 2.4, Vector3(-0.8, 2.2, 1.8), 6.5))
	stele.name = "Stele"
	for i in 7:
		var a := TAU * float(i) / 7.0 + 0.3
		var sh := PropLib.place(_set, &"crystal_shard", Vector3(-0.8 + cos(a) * 1.9, 2.5 + 0.5 * sin(a * 2.0), 0.2 + sin(a) * 1.3), i * 40.0, 0.7 + 0.12 * (i % 4))
		sh.rotation_degrees.z = 14.0 - 6.0 * (i % 5)
		_bob.append(sh)
	# 石碑を囲む柱
	var ring := [[&"pillar", -5.9, -2.6], [&"pillar_broken", -3.9, -4.4], [&"pillar", -1.9, -5.4], [&"pillar", 0.5, -5.4], [&"pillar_broken", 2.5, -4.4], [&"pillar", 4.4, -2.6]]
	for i in ring.size():
		PropLib.place(_set, ring[i][0], Vector3(ring[i][1], 0, ring[i][2]), i * 53.0, 1.05)
	for p: Array in [[Vector3(-3.6, 0, -0.9), 0.95], [Vector3(2.1, 0, -1.1), 0.9], [Vector3(-3.2, 0, 1.7), 0.5], [Vector3(1.9, 0, 1.6), 0.55]]:
		PropLib.place(_set, &"crystal_purple", p[0], (p[0] as Vector3).x * 90.0, p[1])
	_brazier(Vector3(-3.6, 0, 0.7), true)
	_brazier(Vector3(2.0, 0, 0.7), true)
	PropLib.place(_set, &"rubble_a", Vector3(-5.0, 0, -0.6), 0.0, 0.8)
	PropLib.place(_set, &"rubble_b", Vector3(3.9, 0, -0.9), 140.0, 0.9)
	PropLib.motes(_set, 50, Vector3(-0.8, 2.0, 0.4), Vector3(2.8, 1.8, 1.5), Color(0.76, 0.50, 1.0), 0.07)
	_plants([Vector3(-5.6, 0, -1.6), Vector3(4.6, 0, -1.5)], 0.9)
	_grass(40, Vector3(-0.8, 0, 0.3), 2.7)


## スロット筐体の整備台。
func _bench() -> void:
	PropLib.place(_set, &"wall_ruin", Vector3(-3.4, 0, -2.6), 0.0, 1.3)
	PropLib.place(_set, &"wall_ruin", Vector3(1.9, 0, -2.7), 180.0, 1.2)
	PropLib.place(_set, &"wall_ruin", Vector3(-8.3, 0, -2.8), 180.0, 1.3)
	PropLib.place(_set, &"workbench", Vector3(-0.8, 0, 0.4))
	# 整備中の祭壇（戦闘と同じモデル。動かさない）
	var cab := Cabinet3D.new()
	bench_cabinet = cab
	cab.input_enabled = false
	cab.process_mode = Node.PROCESS_MODE_DISABLED
	cab.position = Vector3(-1.15, 0.99, 0.10)
	cab.rotation_degrees.y = 14.0
	cab.scale = Vector3.ONE * 0.46
	_set.add_child(cab)
	cab.engine._process(0.0)   # 休んでいる見た目にそろえる
	for l: Light3D in cab.find_children("*", "Light3D", true, false):
		l.visible = false
	PropLib.place(_set, &"tools_set", Vector3(0.45, 1.10, 0.75), 8.0, 1.1)
	PropLib.place(_set, &"lantern", Vector3(0.95, 1.10, -0.05), 0.0, 0.85)
	_flicker.append(PropLib.omni(_set, PropLib.WARM, 3.0, Vector3(0.7, 2.0, 0.9), 7.0))
	PropLib.place(_set, &"tool_rack", Vector3(-3.2, 1.7, -2.12), 0.0, 1.05)
	PropLib.place(_set, &"crate", Vector3(-3.6, 0, 0.1), 14.0)
	PropLib.place(_set, &"barrel", Vector3(-4.5, 0, -0.5))
	PropLib.place(_set, &"crate", Vector3(-3.65, 0.77, 0.05), -12.0, 0.65)
	PropLib.place(_set, &"crystal_teal", Vector3(1.9, 0, -0.9), 0.0, 0.75)
	_gears(Vector3(1.6, 4.0, -3.3), 1.35)
	_ivy([Vector3(-5.2, 3.3, -2.1), Vector3(0.6, 2.9, -2.2)])
	_plants([Vector3(-5.6, 0, -1.3), Vector3(2.4, 0, -1.6)], 0.9)
	_grass(36, Vector3(-0.8, 0, 0.6), 2.3)


## 巨大な封印の間。
func _gate() -> void:
	var g := Node3D.new()
	g.position = Vector3(-0.8, 0, -3.4)
	g.scale = Vector3.ONE * 0.86
	_set.add_child(g)
	PropLib.place(g, &"seal_gate", Vector3.ZERO)
	_spin.append(PropLib.place(g, &"gear_a", Vector3(0, 3.6, -0.35), 0.0, 2.85))
	var disc := PropLib.place(g, &"seal_disc", Vector3(0, 3.6, 0.1))
	disc.set_meta(&"dir", -0.4)
	_spin.append(disc)
	var core := Prim3D.ball(g, 0.36, Prim3D.glow(Color(1.0, 0.16, 0.20), 3.2), Vector3(0, 3.6, 0.22))
	core.name = "Core"
	_flicker.append(PropLib.omni(_set, Color(1.0, 0.28, 0.26), 2.0, Vector3(-0.8, 3.4, -1.2), 6.0))
	for sx: float in [-1.0, 1.0]:
		var side := PropLib.place(g, &"gear_b", Vector3(3.15 * sx, 1.35, 0.62), 0.0, 0.8)
		side.set_meta(&"dir", 1.8 * sx)
		_spin.append(side)
		PropLib.place(g, &"banner", Vector3(3.2 * sx, 6.7, 0.75), 0.0, 0.95)
		_brazier(Vector3(-0.8 + 2.7 * sx, 0, -0.6))
		PropLib.place(_set, &"pillar_glyph", Vector3(-0.8 + 6.6 * sx, 0, -2.2))
		PropLib.place(_set, &"ginkgo_tree", Vector3(-0.8 + 8.4 * sx, 0, -4.4), 60.0 * sx, 1.2)
	PropLib.place(_set, &"steps", Vector3(-0.8, 0, -1.5), 0.0, Vector3(1.15, 0.8, 1.0))
	PropLib.place(_set, &"rubble_a", Vector3(3.6, 0, -0.9), 0.0, 0.8)
	PropLib.place(_set, &"rubble_c", Vector3(-5.2, 0, -0.7), 60.0, 0.8)
	_ivy([Vector3(-3.4, 6.2, -2.95), Vector3(1.9, 6.2, -2.95), Vector3(-5.3, 6.5, -1.9)])
	_plants([Vector3(-4.6, 0, -1.7), Vector3(3.0, 0, -1.8), Vector3(5.2, 0, -1.4)], 1.0)
	_grass(40, Vector3(-0.8, 0, 0.0), 2.2)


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
	for i in _bob.size():
		var b := _bob[i]
		if not b.has_meta(&"y"):
			b.set_meta(&"y", b.position.y)
		b.position.y = float(b.get_meta(&"y")) + 0.12 * sin(_time * 1.4 + i * 1.3)
		b.rotation.y += delta * 0.3
