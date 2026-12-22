class_name RunMap3D
extends SubViewportContainer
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
const GOLD := Color(1.0, 0.80, 0.30)
const TEAL := Color(0.30, 0.95, 0.85)
const TYPE_NAMES := {&"battle": "戦闘", &"elite": "強敵", &"boss": "封印の間", &"shop": "行商人", &"rest": "野営地", &"event": "石碑", &"treasure": "宝物庫"}

var nodes: Array = []
var order_ids: Array[int] = []
## 歩く演出を省いてすぐ選ぶ（自動テスト用）。
var instant := false

var _vp: SubViewport
var _world: Node3D
var _cam: Camera3D
var _player: Node3D
var _rooms: Dictionary = {}     # id -> { root, base_mat, circle_mat, prop, label, pos }
var _links: Array = []          # { a, b, mat, points }
var _key := ""
var _focus := Vector3.ZERO
var _focus_target := Vector3.ZERO
var _sel := -1
var _hover := -1
var _busy := false
var _time := 0.0
var _cols := 5
var _rows := 12
var _spinners: Array[Node3D] = []
var _flames: Array[Node3D] = []
var _stone: StandardMaterial3D
var _stone_dark: StandardMaterial3D
var _brass: StandardMaterial3D
var _walk: Tween


func _ready() -> void:
	stretch = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.handle_input_locally = false
	add_child(_vp)
	_world = Node3D.new()
	_vp.add_child(_world)
	_stone = _stone_material(Color(0.92, 0.93, 0.90))
	_stone_dark = _stone_material(Color(0.42, 0.52, 0.52))
	_brass = StandardMaterial3D.new()
	_brass.albedo_texture = load("res://assets/art/textures/brass_engraved.png")
	_brass.albedo_color = Color(1.0, 0.86, 0.55)
	_brass.metallic = 0.7
	_brass.roughness = 0.38
	_brass.uv1_triplanar = true
	_brass.uv1_scale = Vector3(0.4, 0.4, 0.4)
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
	_flames.clear()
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


func _stone_material(tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/art/textures/stone_mossy.png")
	m.albedo_color = tint
	m.roughness = 0.92
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.22, 0.22, 0.22)
	return m


func _glow_material(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _flat(color: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(parent, b, mat, pos, rot_deg)


func _cyl(parent: Node3D, top: float, bottom: float, height: float, mat: Material, pos: Vector3, sides: int = 12, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	return _mesh(parent, c, mat, pos, rot_deg)


## 手前の広場（出発点）。
func _build_plaza(root: Node3D) -> void:
	var w := float(_cols) * SPX + 4.0
	_box(root, Vector3(w, 0.8, 3.4), _stone, Vector3(0, -RISE - 0.4, SPZ * 0.95 + 0.5))
	_box(root, Vector3(w + 1.0, 10.0, 3.0), _stone_dark, Vector3(0, -RISE - 5.8, SPZ * 0.95 + 0.6))
	for i in _cols + 1:
		var x := (float(i) - float(_cols) * 0.5) * SPX
		_pillar(root, Vector3(x, -RISE, SPZ * 0.95 - 0.9), 1.5)


## 回路の光る小さな石柱。
func _pillar(root: Node3D, pos: Vector3, height: float) -> void:
	_box(root, Vector3(0.5, height, 0.5), _stone, pos + Vector3(0, height * 0.5, 0))
	_box(root, Vector3(0.64, 0.16, 0.64), _stone, pos + Vector3(0, height + 0.08, 0))
	_box(root, Vector3(0.08, height * 0.55, 0.02), _glow_material(TEAL, 2.2), pos + Vector3(0, height * 0.5, 0.26))


## 部屋: 八角の石の床、縁の石、奈落へ伸びる橋脚、床紋様、種類ごとの置物。
func _build_room(root: Node3D, n: Dictionary) -> void:
	var p := _pos(n)
	var boss: bool = n.type == &"boss"
	var r := 3.6 if boss else ROOM_R
	var room := Node3D.new()
	room.position = p
	root.add_child(room)
	var base_mat: StandardMaterial3D = _stone.duplicate()
	_cyl(room, r, r - 0.18, 0.7, base_mat, Vector3(0, -0.35, 0), 8, Vector3(0, 22.5, 0))
	_cyl(room, r * 0.72, r * 0.5, 14.0, _stone_dark, Vector3(0, -7.7, 0), 8, Vector3(0, 22.5, 0))
	# 縁の石（八角の角ごと。前後は通路なので低く）
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var low: bool = absf(sin(ang)) > 0.9
		var h := 0.22 if low else 0.5
		_box(room, Vector3(r * 0.62, h, 0.26), base_mat, Vector3(cos(ang) * (r - 0.16), h * 0.5, sin(ang) * (r - 0.16)), Vector3(0, -rad_to_deg(ang) + 90.0, 0))
	# 床紋様
	var circle_mat := StandardMaterial3D.new()
	circle_mat.albedo_texture = load("res://assets/art/textures/magic_circle.png")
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
	_rooms[int(n.id)] = {"root": room, "base_mat": base_mat, "circle_mat": circle_mat, "prop": prop, "label": label, "pos": p}


func _build_prop(prop: Node3D, type: StringName) -> void:
	match type:
		&"battle":
			# 交差した剣
			for s: float in [-1.0, 1.0]:
				var sword := Node3D.new()
				sword.position = Vector3(0, 0.95, 0)
				sword.rotation_degrees = Vector3(0, 0, 32.0 * s)
				prop.add_child(sword)
				var steel := _flat(Color(0.90, 0.93, 0.97), 0.35, 0.3)
				_box(sword, Vector3(0.16, 1.5, 0.05), steel, Vector3(0, 0.15, 0.03 * s))
				_box(sword, Vector3(0.52, 0.10, 0.12), _brass, Vector3(0, -0.62, 0.03 * s))
				_box(sword, Vector3(0.10, 0.34, 0.10), _flat(Color(0.35, 0.20, 0.10)), Vector3(0, -0.84, 0.03 * s))
			_cyl(prop, 0.55, 0.65, 0.18, _stone, Vector3(0, 0.09, 0), 8)
		&"elite":
			# 赤い守護者の石像
			var red := _flat(Color(0.74, 0.20, 0.16), 0.7)
			_box(prop, Vector3(1.3, 0.3, 1.1), _stone, Vector3(0, 0.15, 0))
			_box(prop, Vector3(0.95, 0.75, 0.7), red, Vector3(0, 0.68, 0))
			_box(prop, Vector3(0.34, 0.5, 0.4), red, Vector3(-0.52, 0.45, 0.25))
			_box(prop, Vector3(0.34, 0.5, 0.4), red, Vector3(0.52, 0.45, 0.25))
			var head := _box(prop, Vector3(0.6, 0.5, 0.52), red, Vector3(0, 1.32, 0.06))
			for s: float in [-1.0, 1.0]:
				_cyl(prop, 0.0, 0.1, 0.45, _flat(Color(0.95, 0.88, 0.70)), Vector3(0.3 * s, 1.72, 0.0), 6, Vector3(0, 0, -24.0 * s))
				_box(head, Vector3(0.12, 0.07, 0.04), _glow_material(Color(1.0, 0.8, 0.2), 3.0), Vector3(0.14 * s, 0.05, 0.27))
		&"treasure":
			# 金色に輝く宝箱
			var gold := _flat(Color(1.0, 0.78, 0.22), 0.3, 0.85)
			gold.emission_enabled = true
			gold.emission = Color(1.0, 0.7, 0.2)
			gold.emission_energy_multiplier = 0.35
			_box(prop, Vector3(1.0, 0.5, 0.66), gold, Vector3(0, 0.25, 0))
			_cyl(prop, 0.33, 0.33, 1.0, gold, Vector3(0, 0.5, 0), 12, Vector3(0, 0, 90))
			_box(prop, Vector3(1.04, 0.08, 0.7), _flat(Color(0.45, 0.25, 0.08), 0.5, 0.6), Vector3(0, 0.5, 0))
			_box(prop, Vector3(0.14, 0.2, 0.06), _glow_material(TEAL, 2.5), Vector3(0, 0.5, 0.36))
			_light(prop, Color(1.0, 0.8, 0.3), 1.6, Vector3(0, 1.2, 0.4))
		&"rest":
			# 燃える焚き火
			for i in 6:
				var a := TAU * float(i) / 6.0
				_box(prop, Vector3(0.24, 0.18, 0.24), _stone, Vector3(cos(a) * 0.5, 0.09, sin(a) * 0.5), Vector3(0, i * 31.0, 0))
			for i in 3:
				_cyl(prop, 0.07, 0.07, 0.8, _flat(Color(0.32, 0.18, 0.08)), Vector3(0, 0.16, 0), 6, Vector3(72, i * 60.0, 0))
			var flame := Node3D.new()
			flame.position = Vector3(0, 0.2, 0)
			prop.add_child(flame)
			_cyl(flame, 0.0, 0.3, 0.9, _glow_material(Color(1.0, 0.45, 0.08), 3.0), Vector3(0, 0.45, 0), 8)
			_cyl(flame, 0.0, 0.17, 0.6, _glow_material(Color(1.0, 0.88, 0.35), 4.0), Vector3(0, 0.34, 0), 8)
			_flames.append(flame)
			_light(prop, Color(1.0, 0.6, 0.25), 2.2, Vector3(0, 1.0, 0))
		&"shop":
			# 紫の天幕の露店
			var wood := _flat(Color(0.42, 0.26, 0.12))
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					_cyl(prop, 0.05, 0.05, 1.5 if sz < 0 else 1.2, wood, Vector3(0.8 * sx, 0.75 if sz < 0 else 0.6, 0.5 * sz), 6)
			_box(prop, Vector3(1.9, 0.07, 1.3), _flat(Color(0.42, 0.26, 0.70), 0.9), Vector3(0, 1.4, 0), Vector3(14, 0, 0))
			_box(prop, Vector3(1.9, 0.22, 0.04), _flat(Color(0.34, 0.20, 0.60), 0.9), Vector3(0, 1.14, 0.64))
			_box(prop, Vector3(1.5, 0.5, 0.5), wood, Vector3(0, 0.25, 0.1))
			for i in 3:
				_cyl(prop, 0.07, 0.1, 0.22, _glow_material([Color(0.3, 0.9, 0.5), Color(0.9, 0.4, 0.3), Color(0.4, 0.6, 1.0)][i], 1.2), Vector3(-0.45 + 0.45 * i, 0.61, 0.1), 8)
			_light(prop, Color(1.0, 0.75, 0.4), 1.0, Vector3(0.7, 1.0, 0.6))
		&"event":
			# 紫に光る石碑
			var purple := _glow_material(Color(0.66, 0.36, 0.95), 1.4)
			_cyl(prop, 0.7, 0.8, 0.2, _stone, Vector3(0, 0.1, 0), 8)
			_cyl(prop, 0.22, 0.52, 1.3, purple, Vector3(0, 0.85, 0), 6)
			_cyl(prop, 0.0, 0.22, 0.4, purple, Vector3(0, 1.7, 0), 6)
			_box(prop, Vector3(0.2, 0.2, 0.02), _glow_material(Color(1.0, 0.9, 1.0), 4.0), Vector3(0, 0.95, 0.4), Vector3(0, 0, 45))
			_light(prop, Color(0.7, 0.4, 1.0), 1.6, Vector3(0, 1.2, 0.5))
		&"boss":
			_build_gate(prop)


func _light(parent: Node3D, color: Color, energy: float, pos: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = 4.0
	l.position = pos
	parent.add_child(l)


## 歯車（歯は箱）。
func _gear(parent: Node3D, radius: float, pos: Vector3, teeth: int) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	parent.add_child(g)
	var disc := Node3D.new()
	g.add_child(disc)
	var t := TorusMesh.new()
	t.inner_radius = radius * 0.72
	t.outer_radius = radius
	t.rings = 24
	t.ring_segments = 8
	_mesh(disc, t, _brass, Vector3.ZERO, Vector3(90, 0, 0))
	for i in teeth:
		var a := TAU * float(i) / float(teeth)
		_box(disc, Vector3(radius * 0.2, radius * 0.24, radius * 0.16), _brass, Vector3(cos(a) * radius * 1.05, sin(a) * radius * 1.05, 0), Vector3(0, 0, rad_to_deg(a) + 90.0))
	for i in 4:
		_box(disc, Vector3(radius * 1.6, radius * 0.1, radius * 0.08), _brass, Vector3.ZERO, Vector3(0, 0, 45.0 * i))
	_spinners.append(disc)
	return g


## ボス: 巨大な古代機関の封印扉。
func _build_gate(prop: Node3D) -> void:
	_box(prop, Vector3(11.0, 7.5, 1.4), _stone, Vector3(0, 3.4, -3.0))
	_box(prop, Vector3(12.0, 0.6, 1.8), _stone, Vector3(0, 7.3, -3.0))
	for sx: float in [-1.0, 1.0]:
		_box(prop, Vector3(1.1, 8.2, 1.7), _stone, Vector3(4.6 * sx, 3.8, -2.6))
		_box(prop, Vector3(0.14, 5.0, 0.04), _glow_material(TEAL, 2.4), Vector3(4.6 * sx, 3.6, -1.73))
		_box(prop, Vector3(0.9, 2.6, 0.06), _flat(Color(0.42, 0.22, 0.55), 0.9), Vector3(3.3 * sx, 5.2, -2.24))
		var side := _gear(prop, 0.95, Vector3(3.2 * sx, 2.2, -2.2), 10)
		side.set_meta(&"dir", -sx)
	var main := _gear(prop, 2.5, Vector3(0, 3.6, -2.2), 16)
	main.set_meta(&"slow", true)
	_cyl(prop, 1.75, 1.75, 0.2, _flat(Color(0.10, 0.30, 0.30), 0.4, 0.5), Vector3(0, 3.6, -2.25), 24, Vector3(90, 0, 0))
	var core := SphereMesh.new()
	core.radius = 0.42
	core.height = 0.84
	_mesh(prop, core, _glow_material(Color(1.0, 0.18, 0.22), 5.0), Vector3(0, 3.6, -2.05))
	_light(prop, Color(1.0, 0.25, 0.25), 3.0, Vector3(0, 3.6, -1.0))
	# 扉へ上がる階段
	for i in 5:
		_box(prop, Vector3(3.2, 0.2, 0.5), _stone, Vector3(0, 0.1 + 0.2 * i, -0.4 - 0.45 * i))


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
	var strip := _glow_material(TEAL, 0.6)
	var holder := Node3D.new()
	root.add_child(holder)
	for i in pts.size() - 1:
		var p := pts[i]
		var q := pts[i + 1]
		var d := q - p
		var seg := Node3D.new()
		seg.position = (p + q) * 0.5
		holder.add_child(seg)
		seg.look_at_from_position(seg.position, q + Vector3(0, 0, 0.0001), Vector3.UP)
		var flat_len := Vector2(d.x, d.z).length()
		if absf(d.y) > 0.05 and absf(d.x) < 0.3:
			# まっすぐの上りは階段にする
			var steps := 4
			for k in steps:
				var t := (float(k) + 0.5) / float(steps)
				_box(holder, Vector3(1.05, 0.26, flat_len / steps + 0.02), _stone, p + d * t + Vector3(0, -0.13 + d.y * (0.5 / steps - 0.0), 0))
		else:
			_box(seg, Vector3(1.05, 0.26, d.length() + 0.5), _stone, Vector3(0, -0.13, 0))
		_box(seg, Vector3(0.12, 0.03, d.length() + 0.3), strip, Vector3(0, 0.03, 0))
		# 欄干
		for sx: float in [-1.0, 1.0]:
			_box(seg, Vector3(0.14, 0.2, d.length() + 0.4), _stone, Vector3(0.52 * sx, 0.08, 0))
		if i > 0:
			_cyl(holder, 0.32, 0.26, 9.0, _stone_dark, p + Vector3(0, -4.7, 0), 6)
			_box(holder, Vector3(0.36, 0.46, 0.36), _stone, p + Vector3(0.62, 0.2, 0))
			_box(holder, Vector3(0.36, 0.46, 0.36), _stone, p + Vector3(-0.62, 0.2, 0))
	_links.append({"a": a, "b": b, "mat": strip, "points": pts})


## 周り: 両脇の石柱と滝、奥の霧、舞う金の葉。
func _build_surroundings(root: Node3D) -> void:
	var half := float(_cols) * SPX * 0.5 + 3.5
	var water := ShaderMaterial.new()
	water.shader = _water_shader()
	for i in _rows / 2 + 2:
		var z := -float(i) * SPZ * 2.0 + 2.0
		for sx: float in [-1.0, 1.0]:
			var h := 5.0 + float((i * 7 + int(sx)) % 4)
			_box(root, Vector3(1.4, h + 14.0, 1.4), _stone, Vector3(half * sx, h * 0.5 - 7.0, z))
			_box(root, Vector3(1.8, 0.4, 1.8), _stone, Vector3(half * sx, h + 0.2, z))
			_box(root, Vector3(0.12, h * 0.5, 0.03), _glow_material(TEAL, 2.2), Vector3(half * sx, h * 0.55, z + 0.72))
			# 柱のあいだの石壁と滝
			_box(root, Vector3(1.0, 16.0, SPZ * 2.0), _stone_dark, Vector3((half + 0.6) * sx, -6.5, z - SPZ))
			var q := QuadMesh.new()
			q.size = Vector2(SPZ * 0.9, 13.0)
			_mesh(root, q, water, Vector3((half - 0.0) * sx, -5.5, z - SPZ), Vector3(0, -90.0 * sx, 0))
	var leaves := CPUParticles3D.new()
	leaves.name = "Leaves"
	leaves.amount = 60
	leaves.lifetime = 7.0
	leaves.preprocess = 7.0
	leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	leaves.emission_box_extents = Vector3(16, 0.5, 12)
	leaves.direction = Vector3(0.4, -1, 0.2)
	leaves.spread = 25.0
	leaves.gravity = Vector3(0.3, -0.5, 0)
	leaves.initial_velocity_min = 0.5
	leaves.initial_velocity_max = 1.2
	leaves.angular_velocity_min = -90.0
	leaves.angular_velocity_max = 90.0
	var lq := QuadMesh.new()
	lq.size = Vector2(0.22, 0.16)
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(1.0, 0.80, 0.22)
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	lm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	lq.material = lm
	leaves.mesh = lq
	root.add_child(leaves)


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
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.36, 0.62, 0.88)
	sky_mat.sky_horizon_color = Color(0.98, 0.90, 0.72)
	sky_mat.ground_horizon_color = Color(0.80, 0.90, 0.84)
	sky_mat.ground_bottom_color = Color(0.22, 0.52, 0.56)
	sky_mat.ground_curve = 0.08
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.86, 0.95)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color(0.34, 0.64, 0.64)
	env.fog_density = 0.004
	env.fog_height = -2.5
	env.fog_height_density = 0.35
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_hdr_threshold = 1.1
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.90, 0.70)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	_world.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_cam.far = 200.0
	_world.add_child(_cam)
	_cam.current = true


## 旅人（プレイヤー）。
func _build_player(root: Node3D) -> void:
	_player = Node3D.new()
	root.add_child(_player)
	var body := CapsuleMesh.new()
	body.radius = 0.2
	body.height = 0.75
	_mesh(_player, body, _flat(Color(0.36, 0.26, 0.18)), Vector3(0, 0.42, 0))
	var head := SphereMesh.new()
	head.radius = 0.19
	head.height = 0.38
	_mesh(_player, head, _flat(Color(0.96, 0.80, 0.66)), Vector3(0, 0.95, 0))
	var hair := SphereMesh.new()
	hair.radius = 0.21
	hair.height = 0.3
	_mesh(_player, hair, _flat(Color(0.88, 0.88, 0.90)), Vector3(0, 1.03, 0.03))
	_box(_player, Vector3(0.5, 0.7, 0.05), _flat(Color(0.98, 0.72, 0.16)), Vector3(0, 0.5, 0.2), Vector3(-12, 0, 0))
	_box(_player, Vector3(0.44, 0.12, 0.3), _flat(Color(0.86, 0.26, 0.18)), Vector3(0, 0.78, 0))
	_cyl(_player, 0.03, 0.03, 1.1, _flat(Color(0.4, 0.26, 0.12)), Vector3(0.3, 0.55, -0.05), 6)
	_light(_player, Color(1.0, 0.9, 0.6), 0.8, Vector3(0, 1.6, 0.4))
	_player.scale = Vector3.ONE * 2.0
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
		var base: StandardMaterial3D = room.base_mat
		var circle: StandardMaterial3D = room.circle_mat
		var root: Node3D = room.root
		root.position = (room.pos as Vector3) + (Vector3(0, -0.6, 0) if blocked else Vector3.ZERO)
		base.albedo_color = Color(0.40, 0.46, 0.50) if blocked else (Color(0.74, 0.80, 0.76) if (seen or here) else Color(0.92, 0.93, 0.90))
		(room.prop as Node3D).visible = not (seen or here) or n.type == &"boss"
		(room.prop as Node3D).scale = Vector3.ONE * (0.8 if blocked else 1.0)
		circle.albedo_color = Color(GOLD, 0.95) if reach else (Color(TEAL, 0.75) if (seen or here) else Color(TEAL, 0.0 if blocked else 0.22))
		circle.emission = GOLD if reach else TEAL
		circle.emission_energy_multiplier = 0.4 if reach else (0.9 if (seen or here) else 0.3)
		var label: Label3D = room.label
		label.visible = reach
		if reach:
			label.text = str(order_ids.find(id) + 1)
	_update_links()
	if not _busy and _player != null:
		_player.position = _current_pos()
		_focus_target = _player.position


func _update_links() -> void:
	var cur := _current_id()
	for l: Dictionary in _links:
		var mat: StandardMaterial3D = l.mat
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
		mat.albedo_color = col
		mat.emission = col
		mat.emission_energy_multiplier = energy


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
	if instant:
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
	from = _player.position
	for p in path:
		var d := from.distance_to(p)
		if d < 0.01:
			continue
		var face := p
		_walk.tween_callback(func() -> void:
			var flat := Vector3(face.x, _player.position.y, face.z)
			if flat.distance_to(_player.position) > 0.05:
				_player.look_at(flat, Vector3.UP, true))
		_walk.tween_property(_player, "position", p, 1.1 * d / maxf(total, 0.01))
		from = p
	_walk.tween_callback(func() -> void:
		picked.emit(id))


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _player == null:
		return
	_time += delta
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
			cm.emission_energy_multiplier = (0.5 + 0.5 * pulse) if hot else (0.25 + 0.2 * pulse)
	for s in _spinners:
		var g := s.get_parent()
		var dir: float = g.get_meta(&"dir", 1.0)
		s.rotation.z += delta * dir * (0.25 if g.has_meta(&"slow") else 0.9)
	for f in _flames:
		f.scale = Vector3(1.0 + 0.12 * sin(_time * 13.0 + f.global_position.x), 1.0 + 0.2 * sin(_time * 9.0 + f.global_position.z), 1.0)
	if _busy:
		_player.position.y += 0.0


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
