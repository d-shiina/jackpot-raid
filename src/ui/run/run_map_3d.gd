class_name RunMap3D
extends SceneView3D
## ランのマップ（斜め上から見下ろす立体の遺跡迷宮）。RunState.map_nodes() をそのまま並べる。
## 下（手前）から上（奥）へ進む。部屋・橋・柱・置物は部品として組み立て、自動生成されたマップに合わせる。
## 選べる部屋は金色の床紋様が光り、マウス・数字キー・ゲームパッドで選ぶと、旅人が歩いてから picked を出す。
## ここでは結果を決めない（選んだ部屋の番号を渡すだけ）。

signal picked(id: int)
## 選択中の部屋が変わった（-1 = なし）。
signal selection_changed(id: int)

const SPX := 5.2
const SPZ := 5.0
const RISE := 0.30
const ROOM_R := 1.75
## 旅人の全高、次の部屋まで歩く時間（秒）、カメラへ顔を見せるための傾き（度）。
const PLAYER_HEIGHT := 3.3
const TRAVEL_TIME := 1.1
const PLAYER_TILT := 20.0
const GOLD := Color(1.0, 0.80, 0.30)
const TEAL := Color(0.30, 0.95, 0.85)
const TYPE_NAMES := {&"battle": "戦闘", &"elite": "強敵", &"boss": "封印の間", &"shop": "行商人", &"rest": "野営地", &"event": "石碑", &"treasure": "宝物庫"}

var nodes: Array = []
var order_ids: Array[int] = []
## 歩く演出を省いてすぐ選ぶ（自動テスト用）。
var instant := false

var _world: Node3D
var _cam: Camera3D
var _player: PlayerCharacter3D
## 旅人の顔を手前から照らす光。
var _player_light: OmniLight3D
## 旅人の向き（Y の回転。ラジアン）。ここへ滑らかに向き直る。
var _face := 0.0
var _yaw := 0.0
var _rooms: Dictionary = {}     # id -> { root, base_mat, circle_mat, prop, label, pos }
var _links: Array = []          # { a, b, mat, points }
var _key := ""
var _focus := Vector3.ZERO
var _focus_target := Vector3.ZERO
var _sel := -1
var _hover := -1
var _busy := false
## 選んでも歩かない（オンラインの投票。決まったら外して travel_to を呼ぶ）。
var vote_only := false
var _time := 0.0
var _cols := 5
var _rows := 12
var _spinners: Array[Node3D] = []
var _walk: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	setup_view()
	_world = Node3D.new()
	_vp.add_child(_world)
	_build_environment()


## マップを渡す。形が変わったときだけ作り直し、それ以外は状態（通過・選べる）だけ更新する。
func show_map(p_nodes: Array, p_order: Array[int]) -> void:
	nodes = p_nodes
	order_ids = p_order
	var key := ""
	for n: Dictionary in nodes:
		key += "%d%s%d%d," % [int(n.id), n.type, int(n.row), int(n.col)]
	if key != _key:
		_key = key
		_rebuild()
	_busy = false
	_update_states()
	if _sel < 0 or not order_ids.has(_sel):
		_select(order_ids[0] if not order_ids.is_empty() else -1)


## 数字キーの n 番目（0 始まり）へ進む。
func go_index(n: int) -> bool:
	if n < 0 or n >= order_ids.size():
		return false
	travel_to(order_ids[n])
	return true


func selected_id() -> int:
	return _sel


func confirm() -> bool:
	if _sel < 0:
		return false
	travel_to(_sel)
	return true


func describe(id: int) -> String:
	var n := _by_id(id)
	return TYPE_NAMES.get(n.get("type", &""), "") if not n.is_empty() else ""


# ---- 配置 ----

func _by_id(id: int) -> Dictionary:
	for n: Dictionary in nodes:
		if int(n.id) == id:
			return n
	return {}


func _pos(n: Dictionary) -> Vector3:
	var row := int(n.row)
	if n.type == &"boss":
		return Vector3(0.0, row * RISE + 0.4, -row * SPZ - 2.5)
	# 同じ列でも段ごとに少しずらして、碁盤の目に見えないようにする（番号から決まる。乱数は使わない）
	var id := int(n.id)
	var jx := float((id * 37) % 11 - 5) * 0.09
	var jz := float((id * 53) % 9 - 4) * 0.10
	return Vector3((float(n.col) - float(_cols - 1) * 0.5) * SPX + jx, row * RISE, -row * SPZ + jz)


func _start_pos() -> Vector3:
	return Vector3(0.0, -RISE, SPZ * 0.95)


func _rebuild() -> void:
	for c in _world.get_children():
		if c.has_meta(&"map_part"):
			_world.remove_child(c)
			c.queue_free()
	_rooms.clear()
	_links.clear()
	_spinners.clear()
	_cols = 1
	_rows = 1
	for n: Dictionary in nodes:
		if n.type != &"boss":
			_cols = maxi(_cols, int(n.col) + 1)
		_rows = maxi(_rows, int(n.row))
	var root := Node3D.new()
	root.set_meta(&"map_part", true)
	_world.add_child(root)
	_build_plaza(root)
	for n: Dictionary in nodes:
		_build_room(root, n)
	for n: Dictionary in nodes:
		for id in n.get("links", []):
			var m := _by_id(int(id))
			if not m.is_empty():
				_build_bridge(root, int(n.id), int(m.id), _pos(n), _pos(m), ROOM_R if n.type != &"boss" else 3.4, ROOM_R if m.type != &"boss" else 3.4)
	for n: Dictionary in nodes:
		if int(n.row) == 0:
			var p := _pos(n)
			_build_bridge(root, -1, int(n.id), Vector3(p.x, -RISE, SPZ * 0.95 - 1.2), p, 0.0, ROOM_R)
	_build_surroundings(root)
	_build_player(root)
	_focus = _player.position
	_focus_target = _focus


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


## 奈落へ伸びる橋脚（ほとんど霧の中）。
func _pier(parent: Node3D, radius: float, top: float, depth: float) -> void:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius * 0.8
	c.height = depth
	c.radial_segments = 10
	c.rings = 1
	_mesh(parent, c, PropLib.material("stone_dark"), Vector3(0, top - depth * 0.5, 0))


## 手前の広場（出発点）。
func _build_plaza(root: Node3D) -> void:
	var tiles: Array[Transform3D] = []
	var cliffs: Array[Transform3D] = []
	var n := ceili((float(_cols) * SPX + 12.0) / 8.0)
	for i in n:
		tiles.append(PropLib.at(Vector3((float(i) - float(n - 1) * 0.5) * 8.0, -RISE, SPZ * 0.95 + 2.8)))
		cliffs.append(PropLib.at(Vector3((float(i) - float(n - 1) * 0.5) * 9.9, -RISE - 6.3, SPZ * 0.95 - 0.5), 180.0))
	PropLib.scatter(root, &"floor_tile", tiles)
	PropLib.scatter(root, &"cliff_wall", cliffs)
	var tufts: Array[Transform3D] = []
	for i in _cols + 1:
		var x := (float(i) - float(_cols) * 0.5) * SPX
		PropLib.place(root, &"pillar_glyph", Vector3(x, -RISE, SPZ * 0.95 - 0.75), 0.0, 0.52)
		PropLib.place(root, &"wall_low", Vector3(x + (1.15 if i <= _cols / 2 else -1.15), -RISE, SPZ * 0.95 - 0.9), 180.0 * (i % 2), 0.55)
		PropLib.place(root, &"bush", Vector3(x + 0.7, -RISE, SPZ * 0.95 - 0.1), i * 71.0, 0.7)
		PropLib.place(root, &"fallen_leaves", Vector3(x - 1.4, -RISE + 0.02, SPZ * 0.95 + 1.6), i * 97.0, 1.1)
		for k in 6:
			tufts.append(PropLib.at(Vector3(x - 0.9 + 0.36 * k, -RISE, SPZ * 0.95 - 0.35 + 0.2 * sin(k * 2.1)), k * 50.0, 0.55))
		if i % 2 == 0:
			PropLib.place(root, &"brazier", Vector3(x + 1.6, -RISE, SPZ * 0.95 + 0.9))
			PropLib.flame(root, Vector3(x + 1.6, -RISE + 1.22, SPZ * 0.95 + 0.9), 0.8)
			PropLib.omni(root, PropLib.WARM, 2.4, Vector3(x + 1.6, 1.4, SPZ * 0.95 + 1.2), 6.0)
	PropLib.scatter(root, &"grass_tuft", tufts)


## 部屋: 円い石畳と縁の低い壁、奈落へ伸びる橋脚、床紋様、種類ごとの置物。
func _build_room(root: Node3D, n: Dictionary) -> void:
	var p := _pos(n)
	var boss: bool = n.type == &"boss"
	var id := int(n.id)
	var r := 3.6 if boss else ROOM_R
	var k := r / 1.80
	var room := Node3D.new()
	room.position = p
	root.add_child(room)
	# この部屋の石だけの材質（通過・行けないときに色を変える）
	var base_mat := PropLib.material("stone").duplicate() as ShaderMaterial
	var floor_mi := PropLib.place(room, &"map_room", Vector3.ZERO, id * 47.0, Vector3(k, 1.0, k))
	PropLib.use_material(floor_mi, "stone", base_mat)
	_pier(room, r * 0.80, -2.6, 12.0)
	# 縁の壁（前後は橋がつくので空ける。手前は置物が隠れないよう低く）
	for i: int in [1, 2, 3, 5, 6, 7]:
		if boss and (i == 3 or i == 5):
			continue
		var wall := PropLib.place(room, &"map_parapet", Vector3.ZERO, 45.0 * i, Vector3(k, 0.62 if i == 1 or i == 7 else 1.0, k))
		PropLib.use_material(wall, "stone", base_mat)
	# 縁からこぼれる蔦と草（部屋ごとに場所を変える）
	for i in 3:
		var a := deg_to_rad(float([62, -62, 118, -118, 90, -90][(id + i * 2 + i / 2) % 6]))
		var out := Vector3(sin(a), 0, cos(a))
		PropLib.place(room, &"ivy", out * (r + 0.10) + Vector3(0, 0.42, 0), rad_to_deg(a), 0.62)
		PropLib.place(room, &"grass_tuft", out * (r - 0.45), id * 31.0 + i * 80.0, 0.5)
	if id % 3 == 0:
		PropLib.place(room, &"bush", Vector3(-r + 0.42, 0, -0.5), id * 60.0, 0.42)
	if id % 2 == 0:
		PropLib.place(room, &"fallen_leaves", Vector3(0.5, 0.02, 0.5), id * 41.0, 0.75)
	# 床紋様
	var circle_mat := StandardMaterial3D.new()
	circle_mat.albedo_texture = load("res://assets/art/textures/magic_circle.png")
	circle_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	circle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	circle_mat.emission_enabled = true
	circle_mat.emission_texture = circle_mat.albedo_texture
	circle_mat.emission = TEAL
	circle_mat.emission_energy_multiplier = 1.0
	circle_mat.albedo_color = Color(TEAL, 0.35)
	var plane := PlaneMesh.new()
	plane.size = Vector2(r * 1.7, r * 1.7)
	_mesh(room, plane, circle_mat, Vector3(0, 0.05, 0))
	var prop := Node3D.new()
	room.add_child(prop)
	_build_prop(prop, n.type)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 96
	label.outline_size = 24
	label.pixel_size = 0.008
	label.modulate = Color(1.0, 0.93, 0.62)
	label.outline_modulate = Color(0.20, 0.12, 0.02)
	label.position = Vector3(0, 0.5, r + 0.25)
	label.visible = false
	room.add_child(label)
	# 進める部屋だけを金色に照らす灯り
	var lamp := PropLib.omni(room, Color(1.0, 0.78, 0.40), 2.4, Vector3(0, 2.4, 1.0), 4.5)
	lamp.visible = false
	_rooms[id] = {"root": room, "base_mat": base_mat, "circle_mat": circle_mat, "prop": prop, "label": label, "pos": p, "lamp": lamp}


func _build_prop(prop: Node3D, type: StringName) -> void:
	if type == &"boss":
		_build_gate(prop)
		return
	PropLib.place(prop, StringName("marker_%s" % type), Vector3.ZERO, 0.0, 1.22)
	match type:
		&"treasure":
			PropLib.omni(prop, Color(1.0, 0.8, 0.3), 2.0, Vector3(0, 1.4, 0.7), 3.5)
			PropLib.motes(prop, 12, Vector3(0, 0.9, 0), Vector3(0.7, 0.5, 0.4), Color(1.0, 0.82, 0.35), 0.10)
		&"rest":
			PropLib.flame(prop, Vector3(0, 0.14, 0.02), 1.2)
			PropLib.omni(prop, PropLib.WARM, 3.0, Vector3(0, 1.1, 0.4), 5.0)
		&"shop":
			PropLib.omni(prop, Color(1.0, 0.75, 0.4), 2.0, Vector3(0.7, 1.2, 1.1), 3.8)
		&"event":
			PropLib.omni(prop, Color(0.7, 0.4, 1.0), 2.2, Vector3(0, 1.2, 0.9), 4.0)
			PropLib.motes(prop, 10, Vector3(0, 1.0, 0), Vector3(0.7, 0.8, 0.5), Color(0.76, 0.5, 1.0), 0.10)


## 回る部品（円盤・歯車）。向きと速さは親の meta（dir / slow）で決める。
func _spinner(parent: Node3D, part: StringName, pos: Vector3, size: float, dir: float, slow: bool) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.set_meta(&"dir", dir)
	if slow:
		holder.set_meta(&"slow", true)
	parent.add_child(holder)
	_spinners.append(PropLib.place(holder, part, Vector3.ZERO, 0.0, size))


## ボス: 巨大な古代機関の封印扉。
func _build_gate(prop: Node3D) -> void:
	var g := Node3D.new()
	g.position = Vector3(0, -0.2, -3.3)
	prop.add_child(g)
	PropLib.place(g, &"seal_gate", Vector3.ZERO)
	_spinner(g, &"gear_a", Vector3(0, 3.6, -0.35), 2.85, 1.0, true)
	_spinner(g, &"seal_disc", Vector3(0, 3.6, 0.1), 1.0, -0.6, true)
	var core := SphereMesh.new()
	core.radius = 0.36
	core.height = 0.72
	var red := PropLib.material("glow_red").duplicate() as ShaderMaterial
	red.set_shader_parameter("tint", Vector3(1.0, 0.18, 0.22))
	_mesh(g, core, red, Vector3(0, 3.6, 0.24))
	PropLib.omni(prop, Color(1.0, 0.25, 0.25), 2.0, Vector3(0, 3.6, -1.4), 5.0)
	for sx: float in [-1.0, 1.0]:
		_spinner(g, &"gear_b", Vector3(3.15 * sx, 1.35, 0.62), 0.8, -sx, false)
		PropLib.place(g, &"banner", Vector3(3.2 * sx, 6.7, 0.75), 0.0, 0.95)
		PropLib.place(g, &"ivy", Vector3(4.6 * sx, 6.9, 1.1), 0.0, 1.3)
		PropLib.place(prop, &"brazier", Vector3(2.3 * sx, 0, -0.9))
		PropLib.flame(prop, Vector3(2.3 * sx, 1.22, -0.9), 0.85)
		PropLib.omni(prop, PropLib.WARM, 2.2, Vector3(2.3 * sx, 2.0, -0.5), 4.0)
	PropLib.place(prop, &"steps", Vector3(0, 0, -1.7), 0.0, Vector3(0.95, 0.9, 0.9))


## 橋: 部屋の縁から出て、途中で折れて次の部屋へ入る石の通路。中央に回路の光。
func _build_bridge(root: Node3D, a: int, b: int, pa: Vector3, pb: Vector3, ra: float, rb: float) -> void:
	var z0 := pa.z - ra
	var z3 := pb.z + rb
	var zm := (z0 + z3) * 0.5
	var pts: Array[Vector3] = [Vector3(pa.x, pa.y, z0 + 0.1)]
	if absf(pa.x - pb.x) > 0.3:
		pts.append(Vector3(pa.x, pa.y, zm + 0.45))
		pts.append(Vector3(pb.x, pb.y, zm - 0.45))
	pts.append(Vector3(pb.x, pb.y, z3 - 0.1))
	# この橋だけの光の材質（通過・選択で色を変える）
	var strip := PropLib.material("map_link").duplicate() as ShaderMaterial
	var holder := Node3D.new()
	root.add_child(holder)
	for i in pts.size() - 1:
		var p := pts[i]
		var q := pts[i + 1]
		var d := q - p
		var length := d.length()
		if length < 0.05:
			continue
		if absf(d.y) > 0.05 and absf(d.x) < 0.3:
			# まっすぐの上りは階段にする
			var steps := maxi(roundi(Vector2(d.x, d.z).length() / 0.42), 2)
			for k in steps:
				var t := (float(k) + 0.5) / float(steps)
				var step := PropLib.place(holder, &"map_step", Vector3(p.x + d.x * t, p.y + d.y * float(k + 1) / float(steps), p.z + d.z * t), 0.0, Vector3(0.84, 0.84, length / steps / 0.5))
				PropLib.use_material(step, "map_link", strip)
		else:
			var seg := Node3D.new()
			holder.add_child(seg)
			seg.look_at_from_position((p + q) * 0.5, q + Vector3(0, 0, 0.0001), Vector3.UP)
			var count := maxi(roundi(length), 1)
			for k in count:
				var piece := PropLib.place(seg, &"map_bridge", Vector3(0, 0, (float(k) + 0.5) * length / count - length * 0.5), 180.0 * (k % 2), Vector3(0.84, 0.84, length / count))
				PropLib.use_material(piece, "map_link", strip)
			if length > 3.0:
				PropLib.place(seg, &"ivy", Vector3(0.62, 0.06, 0.4), 90.0, 0.5)
				PropLib.place(seg, &"ivy", Vector3(-0.62, 0.06, -0.7), -90.0, 0.55)
		if i > 0:
			var post := PropLib.place(holder, &"map_post", p + Vector3(0, 0.015, 0), 0.0, 0.66)
			PropLib.use_material(post, "map_link", strip)
	_links.append({"a": a, "b": b, "mat": strip, "points": pts})


## 周り: 両脇の回廊と滝、谷底の歯車、石柱と銀杏、舞う金の葉。
func _build_surroundings(root: Node3D) -> void:
	var half := float(_cols) * SPX * 0.5 + 3.5
	var water := ShaderMaterial.new()
	water.shader = _water_shader()
	var walls: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var vines: Array[Transform3D] = []
	var trees: Array[Transform3D] = []
	var bushes: Array[Transform3D] = []
	var count := ceili((float(_rows) * SPZ + 26.0) / 10.0)
	for i in count:
		var z := 6.0 - 10.0 * float(i)
		for sx: float in [-1.0, 1.0]:
			var yaw := -90.0 * sx
			var drop := -3.4 - 0.7 * float((i * 5 + int(sx) + 1) % 3)
			var x := (half + 1.4) * sx
			walls.append(PropLib.at(Vector3(x, drop, z), yaw))
			posts.append(PropLib.at(Vector3((half + 0.7) * sx, drop + 2.0, z + 5.0), yaw, 1.25))
			trees.append(PropLib.at(Vector3((half + 1.7) * sx, drop + 5.7, z + 2.4 * sx), i * 77.0, 1.0 + 0.12 * (i % 3)))
			for k in 4:
				vines.append(PropLib.at(Vector3((half + 0.40) * sx, drop + 5.9 - 0.4 * (k % 2), z - 4.2 + 2.7 * k), yaw, 1.3 + 0.3 * (k % 3)))
			for k in 3:
				bushes.append(PropLib.at(Vector3((half + 1.2 + 0.5 * k) * sx, drop + 5.85, z - 4.0 + 2.9 * k), k * 80.0 + i * 33.0, 0.9 + 0.2 * k))
			if (i + int(sx)) % 2 == 0:
				var q := QuadMesh.new()
				q.size = Vector2(2.7, 12.0)
				_mesh(root, q, water, Vector3((half + 0.45) * sx, drop - 4.4, z + 2.5 * sx), Vector3(0, yaw, 0))
	PropLib.scatter(root, &"cliff_wall", walls)
	PropLib.scatter(root, &"pillar_glyph", posts, true)
	PropLib.scatter(root, &"ivy", vines)
	PropLib.scatter(root, &"ginkgo_tree", trees, true)
	PropLib.scatter(root, &"bush", bushes)
	# 谷底: 霧のかかった水面と、そこから立つ古い回廊
	var bed := PlaneMesh.new()
	bed.size = Vector2(half * 2.0 + 60.0, float(_rows) * SPZ + 160.0)
	var mist := ShaderMaterial.new()
	mist.shader = preload("res://shaders/map_abyss.gdshader")
	_mesh(root, bed, mist, Vector3(0, -9.0, -float(_rows) * SPZ * 0.5))
	var arches: Array[Transform3D] = []
	var stumps: Array[Transform3D] = []
	for r in _rows + 1:
		for c in _cols + 1:
			var x := (float(c) - float(_cols) * 0.5) * SPX
			var z := -float(r) * SPZ + 2.4
			var pick := (r * 7 + c * 3) % 5
			if pick < 3:
				arches.append(PropLib.at(Vector3(x, -8.6 - 0.5 * float(pick), z), 0.0, 1.0))
			elif pick == 3:
				stumps.append(PropLib.at(Vector3(x, -7.6, z), r * 40.0, 1.5))
	PropLib.scatter(root, &"wall_arch", arches)
	PropLib.scatter(root, &"pillar_broken", stumps)
	# 沈んだ歯車
	for i in _rows / 3 + 1:
		var gear := PropLib.place(root, &"gear_giant", Vector3(-5.0 + 10.0 * float(i % 2), -4.6, -6.0 - SPZ * 3.0 * i), 0.0, 0.75)
		gear.rotation_degrees = Vector3(-62.0, 20.0 - 40.0 * float(i % 2), 0.0)
	var leaves := PropLib.leaves(root, 60, Vector3.ZERO, Vector3(16, 0.5, 12), 0.30)
	leaves.name = "Leaves"


func _water_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 uv = UV * vec2(14.0, 3.0) + vec2(0.0, -TIME * 0.9);
	float streak = hash(vec2(floor(uv.x), 0.0)) * 0.6 + 0.4;
	float flow = 0.6 + 0.4 * sin(uv.y * 6.0 + hash(vec2(floor(uv.x), 1.0)) * 6.28);
	vec3 col = mix(vec3(0.25, 0.70, 0.72), vec3(0.92, 1.0, 1.0), streak * flow);
	ALBEDO = col;
	ALPHA = (0.35 + 0.45 * streak * flow) * smoothstep(0.0, 0.08, UV.y) * smoothstep(1.0, 0.7, UV.y);
}
"""
	return sh


func _build_environment() -> void:
	var env := Environment.new()
	PropLib.gloom(env, Color(0.42, 0.62, 0.82), Color(0.04, 0.13, 0.16), 0.95)
	env.fog_enabled = true
	env.fog_density = 0.002
	env.fog_height = -3.0
	env.fog_height_density = 0.16
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	sun.light_color = Color(0.62, 0.78, 1.0)
	sun.light_energy = 0.42
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_blur = 1.5
	_world.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_cam.far = 200.0
	_world.add_child(_cam)
	_cam.current = true


## 旅人（プレイヤーキャラクター）。立ち止まっている間はカメラのほうを向く。
func _build_player(root: Node3D) -> void:
	_player = PlayerCharacter3D.create(PLAYER_HEIGHT)
	root.add_child(_player)
	_player_light = PropLib.omni(root, Color(1.0, 0.86, 0.62), 2.2, Vector3.ZERO, 8.0)
	_face = 0.0
	_player.position = _current_pos()


func _current_pos() -> Vector3:
	for n: Dictionary in nodes:
		if n.get("current", false):
			return _pos(n) + (Vector3(0, 0, 1.0) if n.type != &"boss" else Vector3(0, 0, 2.0))
	return _start_pos()


func _current_id() -> int:
	for n: Dictionary in nodes:
		if n.get("current", false):
			return int(n.id)
	return -1


# ---- 状態 ----

func _update_states() -> void:
	var cur := _current_id()
	var cur_row := -1
	if cur >= 0:
		cur_row = int(_by_id(cur).row)
	# いまの場所から行ける先（子孫）
	var ahead := {}
	var stack: Array[int] = []
	if cur >= 0:
		stack.append(cur)
	else:
		for n: Dictionary in nodes:
			if int(n.row) == 0:
				stack.append(int(n.id))
	while not stack.is_empty():
		var id: int = stack.pop_back()
		if ahead.has(id):
			continue
		ahead[id] = true
		for l in _by_id(id).get("links", []):
			stack.append(int(l))
	for n: Dictionary in nodes:
		var id := int(n.id)
		var room: Dictionary = _rooms.get(id, {})
		if room.is_empty():
			continue
		var reach: bool = n.get("reachable", false)
		var seen: bool = n.get("visited", false)
		var here: bool = n.get("current", false)
		var blocked: bool = not reach and not seen and not here and not ahead.has(id)
		var base: ShaderMaterial = room.base_mat
		var circle: StandardMaterial3D = room.circle_mat
		var root: Node3D = room.root
		root.position = (room.pos as Vector3) + (Vector3(0, -0.6, 0) if blocked else Vector3.ZERO)
		base.set_shader_parameter("tint", Vector3(0.46, 0.55, 0.60) if blocked else (Vector3(0.80, 0.87, 0.83) if (seen or here) else Vector3.ONE))
		(room.prop as Node3D).visible = not (seen or here) or n.type == &"boss"
		(room.prop as Node3D).scale = Vector3.ONE * (0.8 if blocked else 1.0)
		circle.albedo_color = Color(GOLD, 0.95) if reach else (Color(TEAL, 0.75) if (seen or here) else Color(TEAL, 0.0 if blocked else 0.22))
		circle.emission = GOLD if reach else TEAL
		circle.emission_energy_multiplier = 0.9 if reach else (0.9 if (seen or here) else 0.3)
		var label: Label3D = room.label
		label.visible = reach
		(room.lamp as OmniLight3D).visible = reach
		if reach:
			label.text = str(order_ids.find(id) + 1)
	_update_links()
	if not _busy and _player != null:
		_player.position = _current_pos()
		_player.play_idle()
		_face = 0.0
		_focus_target = _player.position


func _update_links() -> void:
	var cur := _current_id()
	for l: Dictionary in _links:
		var mat: ShaderMaterial = l.mat
		var na := _by_id(int(l.a))
		var nb := _by_id(int(l.b))
		var a_done: bool = int(l.a) == -1 or na.get("visited", false) or na.get("current", false)
		var b_done: bool = nb.get("visited", false) or nb.get("current", false)
		var open: bool = int(l.a) == cur and nb.get("reachable", false)
		var col := TEAL
		var energy := 0.5
		if open and int(l.b) == _sel:
			col = GOLD
			energy = 5.0
		elif open:
			col = GOLD
			energy = 1.2
		elif a_done and b_done and (int(l.a) != -1 or cur >= 0):
			energy = 2.6
		mat.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
		mat.set_shader_parameter("glow", energy)


func _select(id: int) -> void:
	if id == _sel:
		return
	_sel = id
	_update_links()
	selection_changed.emit(id)


# ---- 入力と移動 ----

func travel_to(id: int) -> void:
	if _busy or not order_ids.has(id):
		return
	_select(id)
	if instant or vote_only:
		picked.emit(id)
		return
	_busy = true
	var path: Array[Vector3] = []
	var cur := _current_id()
	for l: Dictionary in _links:
		if int(l.a) == cur and int(l.b) == id:
			path.assign(l.points)
	var dest: Vector3 = (_rooms[id].pos as Vector3) + (Vector3(0, 0, 0.6) if _by_id(id).type != &"boss" else Vector3(0, 0, 2.0))
	if cur == -1 and not path.is_empty():
		path.insert(0, Vector3(path[0].x, _player.position.y, _player.position.z))
	path.append(dest)
	if _walk:
		_walk.kill()
	_walk = create_tween()
	var total := 0.0
	var from := _player.position
	for p in path:
		total += from.distance_to(p)
		from = p
	_player.play_move(total / TRAVEL_TIME)
	from = _player.position
	for p in path:
		var d := from.distance_to(p)
		if d < 0.01:
			continue
		var face := p
		_walk.tween_callback(func() -> void:
			var to := face - _player.position
			if Vector2(to.x, to.z).length() > 0.05:
				_face = atan2(to.x, to.z))
		_walk.tween_property(_player, "position", p, TRAVEL_TIME * d / maxf(total, 0.01))
		from = p
	_walk.tween_callback(func() -> void:
		_player.play_idle()
		picked.emit(id))


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _player == null:
		return
	_time += delta
	_yaw = lerp_angle(_yaw, _face, 1.0 - exp(-delta * 14.0))
	_player.basis = Basis(Vector3.RIGHT, deg_to_rad(-PLAYER_TILT)) * Basis(Vector3.UP, _yaw)
	_player_light.position = _player.position + Vector3(0, 3.6, 3.2)
	_focus_target = _player.position
	_focus = _focus.lerp(_focus_target, 1.0 - exp(-delta * 4.0))
	var look := Vector3(_focus.x * 0.25, _focus.y, _focus.z - SPZ * 1.7)
	_cam.position = look + Vector3(0, 27.0, 27.0)
	_cam.look_at(look, Vector3.UP)
	var leaves := _world.find_child("Leaves", true, false) as Node3D
	if leaves:
		leaves.position = look + Vector3(0, 7.0, 0)
	# 選べる部屋の床紋様を脈打たせる
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	for n: Dictionary in nodes:
		if n.get("reachable", false) and _rooms.has(int(n.id)):
			var hot: bool = int(n.id) == _sel
			var cm: StandardMaterial3D = _rooms[int(n.id)].circle_mat
			cm.albedo_color = Color(GOLD, (0.85 + 0.15 * pulse) if hot else (0.55 + 0.3 * pulse))
			cm.emission_energy_multiplier = (1.5 + 0.8 * pulse) if hot else (0.8 + 0.4 * pulse)
	for s in _spinners:
		var g := s.get_parent()
		var dir: float = g.get_meta(&"dir", 1.0)
		s.rotation.z += delta * dir * (0.25 if g.has_meta(&"slow") else 0.9)


func _node_at(pos: Vector2) -> int:
	var best := -1
	var best_d := 90.0
	for id in order_ids:
		if not _rooms.has(id):
			continue
		var wp: Vector3 = (_rooms[id].pos as Vector3) + Vector3(0, 0.5, 0)
		if _cam.is_position_behind(wp):
			continue
		var sp := _cam.unproject_position(wp) * (size / Vector2(_vp.size))
		var d := sp.distance_to(pos)
		if d < best_d:
			best_d = d
			best = id
	return best


func _gui_input(event: InputEvent) -> void:
	if _busy:
		return
	if event is InputEventMouseMotion:
		_hover = _node_at((event as InputEventMouseMotion).position)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover >= 0 else Control.CURSOR_ARROW
		if _hover >= 0:
			_select(_hover)
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var id := _node_at((event as InputEventMouseButton).position)
		if id >= 0:
			accept_event()
			travel_to(id)


## 左右で選択を動かす（キーボードの矢印・ゲームパッド）。
func move_selection(step: int) -> void:
	if order_ids.is_empty() or _busy:
		return
	var i := order_ids.find(_sel)
	_select(order_ids[posmod(i + step, order_ids.size())])
