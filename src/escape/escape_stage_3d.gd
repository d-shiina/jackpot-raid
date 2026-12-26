class_name EscapeStage3D
extends SceneView3D
## 脱出ゲームの部屋（立体）。物の配置・主人公の歩き・調べられる場所の当たりだけを持ち、謎の答えは知らない（EscapeLogic）。
## 部品は PropLib。数を数える謎があるので、壺・木箱・樽・歯車は EscapeLogic.COUNTS と同じ数だけ置く（足すときは _count_props）。

signal arrived(id: StringName)

const HERO := "res://data/characters/sakai.tres"
const HERO_HEIGHT := 1.75
const WALK := 2.6
const RUN := 4.2
## 縦の画角（16:9 のとき）。それより縦長の画面では、左右が切れないように横の広さのほうをそろえる。
const FOV := 38.0
const CAM_POS := Vector3(0, 6.1, 11.6)
const CAM_LOOK := Vector3(0, 1.45, -1.0)
## 歩ける範囲（x は左右、z は奥と手前）。
const BOUNDS := Rect2(-5.9, -3.9, 11.8, 7.2)
const CRYSTAL_X: Array[float] = [-2.1, -0.72, 0.72, 2.1]
## 数える物の置き場所（位置・向き・大きさ）。
const VASES := [[&"vase_a", Vector3(-3.3, 0, -4.2), 0.0, 1.05], [&"vase_b", Vector3(3.3, 0, -4.2), 20.0, 1.05], [&"vase_a", Vector3(6.0, 0, -0.9), 40.0, 1.0]]
const CRATES := [[Vector3(6.0, 0, 2.2), 8.0], [Vector3(5.1, 0, 2.5), -12.0], [Vector3(5.65, 0.79, 2.3), 24.0], [Vector3(-5.35, 0, 3.0), 10.0], [Vector3(-4.45, 0, 3.4), -18.0]]
const BARRELS := [[Vector3(5.1, 0, -0.35), 0.0], [Vector3(-5.9, 0, 1.7), 0.0]]
const GEARS := [[Vector3(-4.5, 3.75, -4.7), Vector3.ZERO, 1.0], [Vector3(4.5, 3.75, -4.7), Vector3.ZERO, 1.0],
	[Vector3(-6.3, 0.85, 0.35), Vector3(0, 90, 0), 0.85], [Vector3(3.7, 0.06, 3.3), Vector3(-90, 0, 0), 0.8]]

var busy := false   # 扉が開く間など、歩かせない
## 調べられる場所。id → {name, box（当たり）, stand（立つ所）}
var spots: Dictionary[StringName, Dictionary] = {}
var hover: StringName = &"":
	set(value):
		if value != hover:
			hover = value
			_ring_on(value)

var _world: Node3D
var _cam: Camera3D
var _hero: PlayerCharacter3D
var _blocks: Array[Vector3] = []   # 通れない円（x, z, 半径）
var _target: StringName = &""
var _goal := Vector3.INF
var _stuck := 0.0
var _keys := Vector2.ZERO
var _walking := false
var _ring: MeshInstance3D
var _disc: MeshInstance3D
var _beyond: MeshInstance3D
var _beyond_light: OmniLight3D
var _lid: MeshInstance3D
var _mural_mat: StandardMaterial3D
var _lantern: Node3D
var _lantern_light: OmniLight3D
var _carried := false
var _crystal_lights: Array[OmniLight3D] = []
var _medals: Array[MeshInstance3D] = []
var _gears: Array[Node3D] = []
var _reel_faces: Array[MeshInstance3D] = []
var _shake := 0.0
var _time := 0.0
var _cam_tween: Tween
var _cam_pos := CAM_POS
var _cam_look := CAM_LOOK


func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	setup_view()
	_world = Node3D.new()
	_vp.add_child(_world)
	_build_air()
	_build_shell()
	_build_door()
	_build_puzzles()
	_count_props()
	_hero = (load(PlayerCharacter3D.SCENE) as PackedScene).instantiate()
	_hero.follows_selection = false
	_hero.data = load(HERO)
	_hero.height = HERO_HEIGHT
	_hero.position = Vector3(0, 0, 2.6)
	_world.add_child(_hero)
	_cam = Camera3D.new()
	_world.add_child(_cam)
	_cam.current = true
	_place_camera()


# ---- 部屋 ----

func _build_air() -> void:
	var env := Environment.new()
	PropLib.gloom(env, Color(0.46, 0.52, 0.66), Color(0.03, 0.05, 0.07), 0.80)
	env.ambient_light_energy = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-56, 24, 0)
	sun.light_color = Color(1.0, 0.88, 0.70)
	sun.light_energy = 0.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 26.0
	sun.shadow_blur = 1.5
	_world.add_child(sun)


func _build_shell() -> void:
	var tiles: Array[Transform3D] = []
	for x in 2:
		for z in 2:
			tiles.append(PropLib.at(Vector3(-4.0 + 8.0 * x, 0, -2.6 + 8.0 * z)))
	PropLib.scatter(_world, &"floor_tile", tiles)
	var walls: Array[Transform3D] = []
	for x: float in [-5.0, 0.0, 5.0]:
		walls.append(PropLib.at(Vector3(x, 0, -5.5)))
	for s: float in [-1.0, 1.0]:
		for i in 3:
			walls.append(PropLib.at(Vector3(7.3 * s, 0, -2.9 + 5.0 * i), -90.0 * s))
	PropLib.scatter(_world, &"wall_arch", walls)
	# 壁のくぼみの奥（外へは抜けられない）
	var back := QuadMesh.new()
	back.size = Vector2(16, 6)
	var dark := Prim3D.textured("res://assets/art/props/stone_detail.png", Color(0.20, 0.21, 0.24), 0.4)
	Prim3D.mesh(_world, back, dark, Vector3(0, 3, -5.75))
	for s: float in [-1.0, 1.0]:
		Prim3D.mesh(_world, back, dark, Vector3(7.55 * s, 3, 0), Vector3(0, -90 * s, 0))
	for s: float in [-1.0, 1.0]:
		PropLib.place(_world, &"pillar", Vector3(6.6 * s, 0, -4.9), 0.0, 1.1)
	PropLib.motes(_world, 40, Vector3(0, 2.4, 0), Vector3(6, 2.2, 4), Color(1.0, 0.85, 0.55, 0.6), 0.04)


func _build_door() -> void:
	var k := 0.56
	PropLib.place(_world, &"seal_gate", Vector3(0, 0, -4.7), 0.0, k)
	_disc = PropLib.place(_world, &"seal_disc", Vector3(0, 3.6 * k, -4.4), 0.0, 1.12 * k)
	var m := Prim3D.glow(Color(1.0, 0.90, 0.68), 1.0)
	var q := CylinderMesh.new()
	q.top_radius = 1.25
	q.bottom_radius = 1.25
	q.height = 0.02
	_beyond = Prim3D.mesh(_world, q, m, Vector3(0, 3.6 * k, -4.75), Vector3(90, 0, 0))
	_beyond.visible = false
	_beyond_light = PropLib.omni(_world, Color(1.0, 0.92, 0.75), 0.0, Vector3(0, 2.6, -3.9), 7.0)
	_beyond_light.light_specular = 0.0   # 黒い髪が白く飛ばないように
	# 扉の前にはめるメダル（はめるまで見えない）
	for i in 3:
		var c := CylinderMesh.new()
		c.top_radius = 0.24
		c.bottom_radius = 0.24
		c.height = 0.07
		var col: Color = EscapeRoom.MEDAL_COLORS[i]
		var a := PI / 2 + TAU * i / 3.0
		var mi := Prim3D.mesh(_disc, c, Prim3D.flat(col, 0.3, 0.6), Vector3(cos(a) * 0.95, sin(a) * 0.95, 0.32), Vector3(90, 0, 0))
		mi.visible = false
		_medals.append(mi)
	_spot(EscapeLogic.DOOR, "丸い扉", Vector3(0, 2.0, -4.4), Vector3(2.9, 3.6, 0.8), Vector3(0, 0, -3.5))
	for s: float in [-1.0, 1.0]:
		var p := Vector3(2.45 * s, 0, -3.7)
		PropLib.place(_world, &"brazier", p, 0.0, 0.95)
		PropLib.flame(_world, p + Vector3(0, 1.15, 0), 0.8)
		PropLib.omni(_world, PropLib.WARM, 1.9, p + Vector3(0, 2.2, 0.7), 8.0, s < 0.0)
		_spot(&"brazier_l" if s < 0.0 else &"brazier_r", "かがり火", p + Vector3(0, 0.9, 0), Vector3(0.9, 1.9, 0.9), p + Vector3(-0.35 * s, 0, 1.0))
		_block(p, 0.5)


func _build_puzzles() -> void:
	# 石碑
	var st := Vector3(-4.8, 0, -3.7)
	PropLib.place(_world, &"stele", st, 16.0, 0.82)
	_block(st, 0.95)
	_spot(&"stele", "石碑", st + Vector3(0, 1.3, 0), Vector3(1.9, 2.7, 0.9), st + Vector3(0.45, 0, 1.5))
	# 動かないスロット機
	var mc := Vector3(4.75, 0, -3.5)
	var cab: Node3D = (load("res://assets/models/slot_cabinet_shrine.glb") as PackedScene).instantiate()
	cab.position = mc
	cab.rotation_degrees.y = -14.0
	cab.scale = Vector3.ONE * 1.25
	_world.add_child(cab)
	_build_reels(cab)
	_block(mc, 1.25)
	_spot(EscapeLogic.DIALS, "古いスロット機", mc + Vector3(0, 1.2, 0), Vector3(2.6, 2.5, 1.6), mc + Vector3(-0.45, 0, 1.85))
	# 数字錠の宝箱
	var ch := Vector3(-3.7, 0, 1.9)
	var chest := Node3D.new()
	chest.position = ch
	chest.rotation_degrees.y = 24.0
	_world.add_child(chest)
	PropLib.place(chest, &"chest_base", Vector3.ZERO, 0.0, 0.85)
	_lid = PropLib.place(chest, &"chest_lid", Vector3(0, 0.80, -0.5) * 0.85, 0.0, 0.85)
	_block(ch, 0.85)
	_spot(EscapeLogic.CHEST, "数字錠の宝箱", ch + Vector3(0, 0.6, 0), Vector3(1.7, 1.25, 1.2), ch + Vector3(1.0, 0, 0.95))
	# メモの台
	var mm := Vector3(3.7, 0, 1.0)
	PropLib.place(_world, &"plinth", mm, -8.0, 0.85)
	var paper := BoxMesh.new()
	paper.size = Vector3(0.46, 0.015, 0.6)
	Prim3D.mesh(_world, paper, Prim3D.flat(Color("efe2bd")), mm + Vector3(0, 0.63, 0), Vector3(0, 14, 0))
	_block(mm, 0.7)
	_spot(&"memo", "メモ", mm + Vector3(0, 0.45, 0), Vector3(1.1, 0.95, 1.0), mm + Vector3(-0.7, 0, 0.85))
	# 消えたランタン
	_lantern = Node3D.new()
	_lantern.position = Vector3(2.2, 0, 1.5)
	_world.add_child(_lantern)
	PropLib.place(_lantern, &"lantern", Vector3.ZERO, 0.0, 0.8)
	_lantern_light = PropLib.omni(_lantern, Color(1.0, 0.72, 0.36), 0.0, Vector3(0, 0.4, 0.2), 5.0)
	_spot(&"lantern", "消えたランタン", _lantern.position + Vector3(0, 0.35, 0), Vector3(0.7, 0.9, 0.7), _lantern.position + Vector3(-0.6, 0, 0.0))
	# 左の壁の絵
	_mural_mat = StandardMaterial3D.new()
	_mural_mat.albedo_texture = _paint(EscapeMural.new(), Vector2i(960, 640))
	_mural_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mural_mat.albedo_color = Color(0.028, 0.027, 0.032)
	var q := QuadMesh.new()
	q.size = Vector2(3.0, 2.0)
	Prim3D.mesh(_world, q, _mural_mat, Vector3(-6.45, 2.3, -1.0), Vector3(0, 66, 0))
	var frame := BoxMesh.new()
	frame.size = Vector3(3.24, 2.24, 0.16)
	Prim3D.mesh(_world, frame, Prim3D.flat(Color(0.30, 0.18, 0.10)), Vector3(-6.45, 2.3, -1.0) - Vector3(0.914, 0, 0.407) * 0.1, Vector3(0, 66, 0))
	_spot(&"mural", "暗い壁画", Vector3(-6.0, 2.3, -1.5), Vector3(0.9, 2.0, 1.6), Vector3(-5.2, 0, -0.7))
	# 4 つの水晶
	for i in 4:
		var p := Vector3(CRYSTAL_X[i], 0, -1.15 if i in [1, 2] else -0.75)
		PropLib.place(_world, &"plinth", p, 0.0, 0.58)
		PropLib.place(_world, &"crystal_teal" if i % 2 == 0 else &"crystal_purple", p + Vector3(0, 0.46, -0.05), 40.0 * i, 0.42)
		_crystal_lights.append(PropLib.omni(_world, EscapeMural.TINTS[i], 0.0, p + Vector3(0, 1.1, 0.4), 2.6))
		var mark := EscapeMark.new()
		mark.kind = i
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = _paint(mark, Vector2i(192, 192))
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.86, 0.86, 0.86)
		var card := QuadMesh.new()
		card.size = Vector2(0.46, 0.46)
		Prim3D.mesh(_world, card, mat, p + Vector3(0, 0.27, 0.42), Vector3(-14, 0, 0))
		_block(p, 0.5)
		_spot(crystal_id(i), "%sの水晶" % EscapeLogic.CRYSTAL_NAMES[i], p + Vector3(0, 0.6, 0), Vector3(0.85, 1.25, 0.8), p + Vector3(0, 0, 0.95))


## スロット機の窓に並ぶ 3 つの絵柄。
func _build_reels(cab: Node3D) -> void:
	for i in 3:
		var q := QuadMesh.new()
		q.size = Vector2(0.4, 0.62)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.7, 0.7, 0.7)
		_reel_faces.append(Prim3D.mesh(cab, q, m, Vector3(-0.42 + 0.42 * i, 1.12, 0.30)))
	set_reels(EscapeLogic.DIAL_START)


## 機械の窓の絵柄（EscapeLogic.DIAL_SYMBOLS の番号）。
func set_reels(values: Array[int]) -> void:
	for i in 3:
		var art := EscapeWheels.Face.new()
		art.symbol = EscapeLogic.DIAL_SYMBOLS[values[i]]
		(_reel_faces[i].material_override as StandardMaterial3D).albedo_texture = _paint(art, Vector2i(160, 248))


func _count_props() -> void:
	for v: Array in VASES:
		PropLib.place(_world, v[0], v[1], v[2], v[3])
		_block(v[1], 0.5)
	for c: Array in CRATES:
		PropLib.place(_world, &"crate", c[0], c[1])
		if c[0].y == 0.0:
			_block(c[0], 0.6)
	for b: Array in BARRELS:
		PropLib.place(_world, &"barrel", b[0], b[1])
		_block(b[0], 0.55)
	for g: Array in GEARS:
		var mi := PropLib.place(_world, &"gear_a", g[0], 0.0, g[2])
		mi.rotation_degrees = g[1]
		_gears.append(mi)


## Control に描いた絵を 1 回だけ撮って、立体の面に貼る画像にする。
func _paint(art: Control, px: Vector2i) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = px
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	art.size = px
	vp.add_child(art)
	add_child(vp)
	return vp.get_texture()


func _block(p: Vector3, r: float) -> void:
	_blocks.append(Vector3(p.x, p.z, r))


func _spot(id: StringName, label: String, center: Vector3, box: Vector3, stand: Vector3) -> void:
	spots[id] = {"name": label, "box": AABB(center - box * 0.5, box), "stand": stand}


static func crystal_id(i: int) -> StringName:
	return StringName("crystal_%d" % i)


# ---- 歩く・調べる ----

## 押している方向（右が +x、手前が +y）。
func steer(dir: Vector2) -> void:
	_keys = dir
	if dir != Vector2.ZERO:
		_target = &""
		_goal = Vector3.INF


## その場所の前まで歩き、着いたら arrived を出す。
func go_to(id: StringName) -> void:
	if busy or not spots.has(id):
		return
	_target = id
	_goal = spots[id].stand
	_stuck = 0.0


## 床の上の点まで歩く。
func go_to_point(at: Vector2) -> void:
	var from := _cam.project_ray_origin(_to_vp(at))
	var dir := _cam.project_ray_normal(_to_vp(at))
	if dir.y > -0.05:
		return
	_target = &""
	_goal = from + dir * (-from.y / dir.y)
	_goal = Vector3(clampf(_goal.x, BOUNDS.position.x, BOUNDS.end.x), 0, clampf(_goal.z, BOUNDS.position.y, BOUNDS.end.y))
	_stuck = 0.0


func is_moving() -> bool:
	return _walking


## 画面の点にある場所。重なったら、手前（カメラに近い）を選ぶ。
func pick(at: Vector2) -> StringName:
	var best := &""
	var near := INF
	for id in spots:
		if not screen_rect(id).has_point(at):
			continue
		var d := _cam.global_position.distance_to((spots[id].box as AABB).get_center())
		if d < near:
			near = d
			best = id
	return best


func screen_rect(id: StringName) -> Rect2:
	var box: AABB = spots[id].box
	var r := Rect2(_to_ui(box.get_endpoint(0)), Vector2.ZERO)
	for i in range(1, 8):
		r = r.expand(_to_ui(box.get_endpoint(i)))
	return r


## 歩いて近づいたとき、手の届く場所。
func nearest() -> StringName:
	var best := &""
	var near := 1.15
	for id in spots:
		var d := _flat(_hero.position).distance_to(_flat(spots[id].stand))
		if d < near:
			near = d
			best = id
	return best


func remove_spot(id: StringName) -> void:
	spots.erase(id)
	if hover == id:
		hover = &""


func _process(delta: float) -> void:
	_time += delta
	for i in 2:
		_gears[i].rotation.z = _time * (0.25 if i == 0 else -0.25)
	_step(delta)
	_carry()
	_place_camera()
	if _ring != null and _ring.visible:
		_ring.position.y = 0.04 + 0.02 * sin(_time * 5.0)


func _step(delta: float) -> void:
	if _hero == null or busy:
		return
	var here := _hero.position
	var want := Vector2.ZERO
	var speed := RUN
	if _keys != Vector2.ZERO:
		want = _keys.limit_length(1.0)
	elif _goal != Vector3.INF:
		var to := _flat(_goal) - _flat(here)
		if to.length() < 0.12 or _stuck > 0.6:
			_arrive()
			return
		want = to.normalized()
		speed = minf(RUN if to.length() > 2.2 else WALK, to.length() / delta)   # 行きすぎない（コマ落ちしたとき）
	if want == Vector2.ZERO:
		if _walking:
			_walking = false
			_hero.play_idle()
		return
	var next := _flat(here) + want * speed * delta
	for b in _blocks:
		var away := next - Vector2(b.x, b.y)
		var gap := b.z + 0.28 - away.length()
		if gap > 0.0:
			# 正面からぶつかったときも止まらず、横へ回り込む
			var out := away.normalized() if away.length() > 0.001 else Vector2.DOWN
			var side := out.orthogonal()
			next += out * gap + side * signf(side.dot(want) + 0.001) * gap * 0.8
	next = next.clamp(BOUNDS.position, BOUNDS.end)
	var moved := next.distance_to(_flat(here))
	_stuck = _stuck + delta if moved < speed * delta * 0.25 else 0.0
	_hero.position = Vector3(next.x, 0, next.y)
	_face(want, delta * 12.0)
	_walking = true
	_hero.play_move(maxf(speed, WALK))


func _arrive() -> void:
	_goal = Vector3.INF
	_walking = false
	_hero.play_idle()
	if _target == &"":
		return
	var id := _target
	_target = &""
	face_spot(id)
	arrived.emit(id)


## 調べる物のほうを向く。
func face_spot(id: StringName) -> void:
	if not spots.has(id):
		return
	var to := _flat((spots[id].box as AABB).get_center()) - _flat(_hero.position)
	if to.length() > 0.05:
		create_tween().tween_property(_hero, "rotation:y", _hero.rotation.y + angle_difference(_hero.rotation.y, atan2(to.x, to.y)), 0.2)


func _face(dir: Vector2, weight: float) -> void:
	_hero.rotation.y = lerp_angle(_hero.rotation.y, atan2(dir.x, dir.y), minf(weight, 1.0))


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _to_ui(p: Vector3) -> Vector2:
	return _cam.unproject_position(p) * size / Vector2(_vp.size)


func _to_vp(p: Vector2) -> Vector2:
	return p * Vector2(_vp.size) / size


func _ring_on(id: StringName) -> void:
	if _ring == null:
		var t := TorusMesh.new()
		t.inner_radius = 0.40
		t.outer_radius = 0.47
		_ring = Prim3D.mesh(_world, t, Prim3D.glow(Color(1.0, 0.82, 0.4), 1.2), Vector3.ZERO)
		_ring.scale.y = 0.25
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = id != &""
	if id != &"":
		_ring.position = spots[id].stand


# ---- カメラ ----

func _place_camera() -> void:
	if _cam == null:
		return
	var wide := size.x * 9.0 >= size.y * 16.0
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT if wide else Camera3D.KEEP_WIDTH
	_cam.fov = FOV if wide else rad_to_deg(2.0 * atan(tan(deg_to_rad(FOV * 0.5)) * 16.0 / 9.0))
	var drift := _hero.position.x * 0.10 if _cam_pos == CAM_POS else 0.0
	var quake := Vector3(sin(_time * 61.0), sin(_time * 47.0), 0) * _shake * 0.06
	_cam.position = _cam_pos + Vector3(drift, 0, 0) + quake
	_cam.look_at(_cam_look + Vector3(drift, 0, 0))


func _move_camera(pos: Vector3, look: Vector3, seconds: float) -> void:
	if _cam_tween:
		_cam_tween.kill()
	_cam_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_property(self, "_cam_pos", pos, seconds)
	_cam_tween.tween_property(self, "_cam_look", look, seconds)


# ---- 謎が動かすもの ----

func take_lantern() -> void:
	_carried = true
	remove_spot(&"lantern")


func light_lantern() -> void:
	create_tween().tween_property(_lantern_light, "light_energy", 1.6, 0.4)
	PropLib.flame(_lantern, Vector3(0, 0.16, 0), 0.24, false)


## ランタンは手の高さに、いつもまっすぐ下げる。
func _carry() -> void:
	if not _carried:
		return
	var hand := _hero.socket(&"hand_r")
	if hand != null:
		_lantern.global_position = hand.global_position + Vector3(0, -0.66, 0)


func light_mural() -> void:
	create_tween().tween_property(_mural_mat, "albedo_color", Color(0.92, 0.88, 0.80), 0.9)
	spots[&"mural"].name = "壁画"


func light_crystal(i: int) -> void:
	create_tween().tween_property(_crystal_lights[i], "light_energy", 3.0, 0.2)


func reset_crystals() -> void:
	for l in _crystal_lights:
		create_tween().tween_property(l, "light_energy", 0.0, 0.35)


func open_chest() -> void:
	var tw := create_tween()
	tw.tween_property(_lid, "rotation_degrees:x", -70.0, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func put_medals() -> void:
	for i in 3:
		var tw := create_tween()
		tw.tween_interval(0.28 * i)
		tw.tween_property(_medals[i], "visible", true, 0.0)


func cheer() -> void:
	_hero.play_victory()


func calm() -> void:
	if not _walking:
		_hero.play_idle()


## 扉が転がって開き、主人公が光の中へ歩いていく。終わるまで待てる。
func play_escape() -> void:
	busy = true
	hover = &""
	_walking = false
	_hero.play_idle()
	var a := _hero.position
	_hero.rotation.y = PI
	_beyond.visible = true
	_move_camera(Vector3(0, 2.7, 5.2), Vector3(0, 1.75, -4.4), 1.8)
	_shake = 1.0
	var tw := create_tween()
	tw.tween_interval(0.1)
	for m in _medals:   # メダルが押し込まれてから動く（転がるときに柱へ突き出さない）
		tw.parallel().tween_property(m, "position:z", 0.0, 0.4)
	tw.tween_property(_disc, "position:x", 2.75, 1.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(_disc, "rotation:z", -2.75 / (2.16 * _disc.scale.x), 1.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(_beyond_light, "light_energy", 0.5, 1.9)
	tw.tween_property(self, "_shake", 0.0, 0.2)
	await tw.finished
	# ふり返って喜んでから、外へ
	var turn := create_tween()
	turn.tween_property(_hero, "position", Vector3(0, 0, -2.4), maxf(a.distance_to(Vector3(0, 0, -2.4)) / WALK, 0.2))
	_hero.play_move(WALK)
	await turn.finished
	_hero.rotation.y = 0.0
	_hero.play_victory()
	await get_tree().create_timer(2.0).timeout
	_hero.rotation.y = PI
	_hero.play_move(WALK)
	var out := create_tween()
	out.tween_property(_hero, "position", Vector3(0, 0.55, -4.6), 1.1)
	await out.finished
	_hero.visible = false
	_lantern.visible = false
