class_name ShopView3D
extends SubViewportContainer
## ショップ（遺跡の行商人）。左に行商人、右に石の棚（2 段）。商品は立体で並べ、値札・選択枠・詳細は上に重ねる。
## 商品・価格・説明・売り切れは RunState.shop_items() から毎回読む（画像に焼き込まない）。
## ここでは結果を決めない。買う・出るは signal で外へ渡す。

signal buy_requested(index: int)
signal leave_requested
signal equipment_requested

const GOLD := Color(1.0, 0.80, 0.30)
const RARITY_NAMES := {&"common": "コモン", &"uncommon": "アンコモン", &"rare": "レア", &"epic": "エピック", &"legendary": "レジェンダリー", &"cursed": "呪い"}
const RARITY_COLORS := {&"common": Color(0.85, 0.85, 0.80), &"uncommon": Color(0.45, 0.90, 0.60), &"rare": Color(0.40, 0.70, 1.0),
	&"epic": Color(0.75, 0.45, 1.0), &"legendary": Color(1.0, 0.78, 0.25), &"cursed": Color(0.90, 0.25, 0.35)}
const KIND_NAMES := {&"relic": "レリック", &"heal": "消耗品", &"equipment": "装備", &"reel": "リール改造"}
const SLOT_NAMES := {&"cabinet": "筐体", &"core_board": "魔導基板", &"lever": "レバー", &"button": "停止ボタン"}

var run: RunState
var items: Array = []
var selected := 0

var _vp: SubViewport
var _world: Node3D
var _cam: Camera3D
var _time := 0.0
var _slots: Array = []        # { root, base, plaque, price, sold, index }
var _key := ""
var _merchant: Node3D
var _head: Node3D
var _eyes: Array[Node3D] = []
var _arm: Node3D
var _canopy: Node3D
var _gear: Node3D
var _lantern: OmniLight3D
var _blink := 2.0
var _mood := 0.0             # >0 のあいだ目を細める（にっこり）
var _hover := -1
var _stone: StandardMaterial3D
var _brass: StandardMaterial3D
var _overlay: Control
var _brackets: Control
var _name: Label
var _info: Label
var _detail: Label
var _price: Label
var _buy: Button
var _hp: Label
var _gold: Label
var _speech: Label
var _speech_box: PanelContainer
var _react: Tween


func _ready() -> void:
	stretch = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	add_child(_vp)
	_world = Node3D.new()
	_vp.add_child(_world)
	_stone = StandardMaterial3D.new()
	_stone.albedo_texture = load("res://assets/art/textures/stone_mossy.png")
	_stone.albedo_color = Color(0.95, 0.95, 0.92)
	_stone.roughness = 0.92
	_stone.uv1_triplanar = true
	_stone.uv1_world_triplanar = true
	_stone.uv1_scale = Vector3(0.3, 0.3, 0.3)
	_brass = StandardMaterial3D.new()
	_brass.albedo_texture = load("res://assets/art/textures/brass_engraved.png")
	_brass.albedo_color = Color(1.0, 0.86, 0.55)
	_brass.metallic = 0.6
	_brass.roughness = 0.4
	_brass.uv1_triplanar = true
	_brass.uv1_scale = Vector3(0.5, 0.5, 0.5)
	_build_scene()
	_build_merchant()
	_build_overlay()


# ---- 外から ----

func show_shop(p_run: RunState) -> void:
	run = p_run
	items = run.shop_items()
	var key := ""
	for it: Dictionary in items:
		key += "%s|%s," % [it.get("kind", ""), it.get("label", "")]
	if key != _key:
		_key = key
		_rebuild_items()
		selected = 0
		say("いらっしゃい。見ていっておくれ。")
	for s: Dictionary in _slots:
		var it: Dictionary = items[int(s.index)]
		var sold: bool = it.get("sold", false)
		if sold and not s.sold:
			s.sold = true
			(s.root as Node3D).visible = false
		(s.sold_label as Label3D).visible = sold
	_hp.text = "♥ %d / %d" % [run.hp, run.max_hp]
	_gold.text = "◎ %d" % run.gold
	_refresh_detail()


func select(index: int) -> void:
	if index < 0 or index >= items.size() or index == selected:
		return
	selected = index
	_refresh_detail()


func move_selection(dx: int, dy: int) -> void:
	if items.is_empty():
		return
	var cols := _cols()
	var i := selected
	if dy != 0:
		i = i + cols * dy
		if i < 0 or i >= items.size():
			i = selected
	else:
		i = posmod(i + dx, items.size())
	select(i)


func buy_selected() -> void:
	buy_requested.emit(selected)


## 買えた・買えなかったの反応。ok のとき index の商品が手前へ飛ぶ。
func react_buy(index: int, ok: bool, error: String = "") -> void:
	if _react:
		_react.kill()
	_react = create_tween()
	if ok:
		say("まいど。良い買い物だよ。")
		_mood = 1.2
		_react.tween_property(_merchant, "rotation:x", 0.42, 0.14)
		_react.tween_property(_merchant, "rotation:x", 0.0, 0.22)
		_fly_item(index)
		_fly_coins()
	else:
		say("おっと、%s。" % (error if error != "" else "それは売れないよ"))
		for i in 3:
			_react.tween_property(_head, "rotation:y", 0.35, 0.06)
			_react.tween_property(_head, "rotation:y", -0.35, 0.06)
		_react.tween_property(_head, "rotation:y", 0.0, 0.06)


func react_leave() -> void:
	say("またおいで。")
	if _react:
		_react.kill()
	_react = create_tween()
	_react.tween_property(_arm, "rotation:z", -1.9, 0.12)
	_react.tween_property(_arm, "rotation:z", -1.3, 0.1)
	_react.tween_property(_arm, "rotation:z", -1.9, 0.1)
	_react.tween_property(_arm, "rotation:z", -0.9, 0.12)


func say(text: String) -> void:
	_speech.text = text


# ---- 3D ----

func _flat(color: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := _flat(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(parent, b, mat, pos, rot_deg)


func _cyl(parent: Node3D, top: float, bottom: float, height: float, mat: Material, pos: Vector3, sides: int = 14, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = sides
	return _mesh(parent, c, mat, pos, rot_deg)


func _ball(parent: Node3D, radius: float, mat: Material, pos: Vector3, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	return _mesh(parent, s, mat, pos, Vector3.ZERO, scl)


func _build_scene() -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.40, 0.66, 0.92)
	sky_mat.sky_horizon_color = Color(1.0, 0.92, 0.74)
	sky_mat.ground_horizon_color = Color(0.86, 0.90, 0.82)
	sky_mat.ground_bottom_color = Color(0.40, 0.62, 0.62)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.86, 0.95)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
	sun.light_color = Color(1.0, 0.90, 0.72)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	_world.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 38.0
	_cam.position = Vector3(0.3, 3.1, 12.2)
	_world.add_child(_cam)
	_cam.look_at(Vector3(0.3, 1.7, 0.0), Vector3.UP)
	_cam.current = true
	# 遠景（受け取った背景画を奥に置く。手前はすべて立体）
	var far := QuadMesh.new()
	far.size = Vector2(46, 26)
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = load("res://assets/art/backgrounds/ruins_hall_far.png")
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mesh(_world, far, fm, Vector3(0.6, 6.0, -22.0))
	# 床と棚の壁
	_box(_world, Vector3(30, 1.0, 12), _stone, Vector3(0, -0.2, 0))
	_box(_world, Vector3(8.6, 4.6, 1.0), _stone, Vector3(2.6, 2.4, -1.2))
	for y: float in [0.95, 2.85]:
		_box(_world, Vector3(8.2, 0.34, 1.5), _stone, Vector3(2.6, y - 0.17, -0.1))
		_box(_world, Vector3(7.6, 0.05, 0.03), _glow(Color(0.30, 0.95, 0.85), 2.0), Vector3(2.6, y - 0.36, 0.66))
	_box(_world, Vector3(8.2, 0.9, 1.5), _stone, Vector3(2.6, 0.35, -0.1))
	for sx: float in [-1.0, 1.0]:
		_box(_world, Vector3(0.7, 5.6, 1.6), _stone, Vector3(2.6 + 4.4 * sx, 2.8, -0.3))
		_box(_world, Vector3(0.95, 0.3, 1.8), _stone, Vector3(2.6 + 4.4 * sx, 5.7, -0.3))
	# 行商人の天幕
	_canopy = Node3D.new()
	_canopy.position = Vector3(-4.4, 4.9, -0.2)
	_world.add_child(_canopy)
	_box(_canopy, Vector3(4.6, 0.08, 3.2), _flat(Color(0.20, 0.22, 0.52), 0.9), Vector3.ZERO, Vector3(-22, 0, -6))
	_box(_canopy, Vector3(4.6, 0.3, 0.05), _flat(Color(0.86, 0.66, 0.26), 0.6, 0.4), Vector3(0.05, -0.55, 1.5), Vector3(0, 0, -6))
	for sx: float in [-1.0, 1.0]:
		_cyl(_world, 0.07, 0.07, 5.0, _flat(Color(0.40, 0.25, 0.12)), Vector3(-4.4 + 2.15 * sx, 2.5, 1.0), 8)
	# 歯車
	_gear = Node3D.new()
	_gear.position = Vector3(-2.0, 3.0, -1.2)
	_world.add_child(_gear)
	var t := TorusMesh.new()
	t.inner_radius = 0.85
	t.outer_radius = 1.15
	_mesh(_gear, t, _brass, Vector3.ZERO, Vector3(90, 0, 0))
	for i in 12:
		var a := TAU * float(i) / 12.0
		_box(_gear, Vector3(0.24, 0.28, 0.2), _brass, Vector3(cos(a) * 1.22, sin(a) * 1.22, 0), Vector3(0, 0, rad_to_deg(a) + 90.0))
	for i in 3:
		_box(_gear, Vector3(1.9, 0.12, 0.1), _brass, Vector3.ZERO, Vector3(0, 0, 60.0 * i))
	# ランタン
	var lan := Node3D.new()
	lan.position = Vector3(-6.0, 0.3, 1.8)
	_world.add_child(lan)
	_box(lan, Vector3(0.42, 0.08, 0.42), _brass, Vector3(0, 0.04, 0))
	_box(lan, Vector3(0.3, 0.42, 0.3), _glow(Color(1.0, 0.75, 0.3), 3.0), Vector3(0, 0.3, 0))
	_cyl(lan, 0.0, 0.28, 0.2, _brass, Vector3(0, 0.62, 0), 4, Vector3(0, 45, 0))
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.72, 0.35)
	_lantern.omni_range = 5.0
	_lantern.position = Vector3(0, 0.5, 0.3)
	lan.add_child(_lantern)
	# 壺
	for p: Vector3 in [Vector3(-2.3, 0.3, 1.6), Vector3(7.3, 0.3, 1.2)]:
		_ball(_world, 0.42, _flat(Color(0.30, 0.62, 0.66), 0.5), p + Vector3(0, 0.38, 0), Vector3(1, 0.9, 1))
		_cyl(_world, 0.22, 0.16, 0.2, _flat(Color(0.86, 0.80, 0.66), 0.6), p + Vector3(0, 0.8, 0))
	# 落ち葉と光の粒
	for def: Array in [[Color(1.0, 0.80, 0.22), 26, Vector3(0.3, -0.6, 0), Vector2(0.11, 0.08), 6.0], [Color(1.0, 0.95, 0.7, 0.8), 30, Vector3(0, 0.08, 0), Vector2(0.05, 0.05), 5.0]]:
		var ps := CPUParticles3D.new()
		ps.amount = def[1]
		ps.lifetime = def[4]
		ps.preprocess = def[4]
		ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		ps.emission_box_extents = Vector3(8, 2.5, 1.0)
		ps.position = Vector3(0.6, 4.0, 0.8)
		ps.gravity = def[2]
		ps.direction = Vector3(0.3, -0.2, 0)
		ps.spread = 60.0
		ps.initial_velocity_min = 0.1
		ps.initial_velocity_max = 0.4
		var q := QuadMesh.new()
		q.size = def[3]
		var pm := StandardMaterial3D.new()
		pm.albedo_color = def[0]
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		q.material = pm
		ps.mesh = q
		_world.add_child(ps)


## 行商人: フクロウの真鍮の仮面、紺のフード、金の目。小柄で丸い。
func _build_merchant() -> void:
	_merchant = Node3D.new()
	_merchant.position = Vector3(-4.3, 0.3, 0.9)
	_merchant.rotation_degrees.y = 14.0
	_world.add_child(_merchant)
	var navy := _flat(Color(0.16, 0.19, 0.46), 0.85)
	var trim := _flat(Color(0.92, 0.72, 0.28), 0.5, 0.5)
	_ball(_merchant, 1.0, navy, Vector3(0, 1.0, 0), Vector3(1.05, 1.1, 0.95))
	var hem := TorusMesh.new()
	hem.inner_radius = 0.86
	hem.outer_radius = 0.98
	_mesh(_merchant, hem, trim, Vector3(0, 0.34, 0))
	# 鞄と巻物
	_box(_merchant, Vector3(1.1, 1.2, 0.6), _flat(Color(0.38, 0.24, 0.13)), Vector3(-0.25, 1.3, -0.85))
	_cyl(_merchant, 0.3, 0.3, 1.3, _flat(Color(0.62, 0.50, 0.34)), Vector3(-0.25, 2.1, -0.85), 12, Vector3(0, 0, 90))
	# 襟巻き
	var scarf := TorusMesh.new()
	scarf.inner_radius = 0.42
	scarf.outer_radius = 0.72
	_mesh(_merchant, scarf, _flat(Color(0.95, 0.62, 0.16), 0.9), Vector3(0, 1.82, 0.05), Vector3.ZERO, Vector3(1, 0.8, 1))
	# 頭
	_head = Node3D.new()
	_head.position = Vector3(0, 2.3, 0.05)
	_merchant.add_child(_head)
	_ball(_head, 0.78, navy, Vector3(0, 0.05, -0.05), Vector3(1.0, 1.0, 0.95))
	_cyl(_head, 0.0, 0.3, 0.5, navy, Vector3(0, 0.85, -0.15), 8, Vector3(-18, 0, 0))
	_ball(_head, 0.6, _flat(Color(0.05, 0.05, 0.07), 1.0), Vector3(0, 0.0, 0.22))
	# 仮面（額・くちばし・羽の眉）
	_box(_head, Vector3(0.98, 0.3, 0.1), _brass, Vector3(0, 0.2, 0.76))
	for sx: float in [-1.0, 1.0]:
		_box(_head, Vector3(0.6, 0.16, 0.1), _brass, Vector3(0.34 * sx, 0.42, 0.72), Vector3(0, 0, 24.0 * sx))
		var ring := TorusMesh.new()
		ring.inner_radius = 0.17
		ring.outer_radius = 0.25
		_mesh(_head, ring, _brass, Vector3(0.27 * sx, 0.02, 0.76), Vector3(90, 0, 0))
		var eye := Node3D.new()
		eye.position = Vector3(0.27 * sx, 0.02, 0.76)
		_head.add_child(eye)
		_ball(eye, 0.16, _glow(Color(1.0, 0.82, 0.25), 3.5), Vector3.ZERO, Vector3(1, 1, 0.5))
		_eyes.append(eye)
	_cyl(_head, 0.13, 0.0, 0.36, _brass, Vector3(0, -0.16, 0.86), 4, Vector3(20, 45, 0))
	_box(_head, Vector3(0.1, 0.1, 0.04), _glow(Color(0.30, 0.95, 0.85), 2.5), Vector3(0, 0.34, 0.82), Vector3(0, 0, 45))
	# 腕（棚を示す）
	_arm = Node3D.new()
	_arm.position = Vector3(0.75, 1.55, 0.3)
	_arm.rotation.z = -0.9
	_merchant.add_child(_arm)
	var cap := CapsuleMesh.new()
	cap.radius = 0.17
	cap.height = 0.95
	_mesh(_arm, cap, navy, Vector3(0, 0.45, 0))
	_ball(_arm, 0.2, _flat(Color(0.10, 0.09, 0.10)), Vector3(0, 0.98, 0))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.5)
	light.light_energy = 0.7
	light.omni_range = 3.0
	light.position = Vector3(0.3, 2.4, 1.6)
	_merchant.add_child(light)


func _cols() -> int:
	return maxi((items.size() + 1) / 2, 3)


func _slot_pos(i: int) -> Vector3:
	var cols := _cols()
	var row := i / cols
	var col := i % cols
	var span := 6.4
	var x := 2.6 - span * 0.5 + span * (float(col) + 0.5) / float(cols)
	return Vector3(x, 2.85 if row == 0 else 0.95, 0.0)


func _rebuild_items() -> void:
	for s: Dictionary in _slots:
		(s.base as Node3D).queue_free()
		(s.plaque as Control).queue_free()
	_slots.clear()
	var size := minf(1.25, 6.4 / float(_cols()) * 0.72)
	for i in items.size():
		var it: Dictionary = items[i]
		var base := Node3D.new()
		base.position = _slot_pos(i)
		_world.add_child(base)
		var root := Node3D.new()
		base.add_child(root)
		_build_item(root, it, size)
		var sold := Label3D.new()
		sold.text = "SOLD OUT"
		sold.font_size = 64
		sold.pixel_size = 0.006
		sold.outline_size = 16
		sold.modulate = Color(0.85, 0.80, 0.70)
		sold.outline_modulate = Color(0.15, 0.10, 0.05)
		sold.position = Vector3(0, 0.5, 0.2)
		sold.rotation_degrees.z = -8.0
		sold.visible = false
		base.add_child(sold)
		# 値札（2D。位置は毎フレーム棚に合わせる）
		var plaque := PanelContainer.new()
		plaque.add_theme_stylebox_override("panel", UiSkin.plate(8))
		plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var price := Label.new()
		price.add_theme_font_size_override("font_size", 30)
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		price.custom_minimum_size.x = 110
		plaque.add_child(price)
		_overlay.add_child(plaque)
		_overlay.move_child(plaque, 0)
		_slots.append({"root": root, "base": base, "plaque": plaque, "price": price, "sold": false, "sold_label": sold, "index": i, "size": size})


## 商品 1 つの立体。種類ごとに形を変える。
func _build_item(root: Node3D, it: Dictionary, size: float) -> void:
	var kind: StringName = it.get("kind", &"")
	var rarity: StringName = it.get("rarity", &"common")
	var holder := Node3D.new()
	root.add_child(holder)
	match kind:
		&"equipment":
			var d: Dictionary = run.loadout.catalog.describe(it.get("id", &""))
			rarity = d.get("rarity", rarity)
			var slot: StringName = d.get("slot_kind", &"button")
			var path: String = {&"lever": "res://assets/models/tripo/lever_tripo.glb", &"button": "res://assets/models/tripo/button_tripo.glb",
				&"cabinet": "res://assets/models/tripo/stone_shrine_front.glb"}.get(slot, "")
			if path != "" and ResourceLoader.exists(path):
				var model: Node3D = (load(path) as PackedScene).instantiate()
				holder.add_child(model)
				_fit(holder, model, size)
			else:
				# 魔導基板
				_box(holder, Vector3(size * 0.9, size * 0.62, 0.08), _flat(Color(0.10, 0.34, 0.32), 0.4, 0.4), Vector3(0, size * 0.42, 0), Vector3(-12, 0, 0))
				for k in 4:
					_box(holder, Vector3(size * 0.7, 0.03, 0.03), _glow(Color(0.30, 0.95, 0.85), 2.5), Vector3(0, size * (0.22 + 0.13 * k), 0.06), Vector3(-12, 0, 0))
				_ball(holder, size * 0.1, _glow(GOLD, 2.5), Vector3(0, size * 0.42, 0.09))
			var glow: Color = d.get("glow", Color(0, 0, 0, 0))
			if glow.a > 0.0:
				var l := OmniLight3D.new()
				l.light_color = glow
				l.light_energy = 1.4
				l.omni_range = 1.6
				l.position = Vector3(0, size * 0.6, 0.5)
				holder.add_child(l)
		&"relic":
			var arts := ["relic_crystal", "relic_ginkgo", "relic_pocket_watch"]
			var sp := Sprite3D.new()
			sp.texture = load("res://assets/art/relics/%s.png" % arts[absi(hash(str(it.get("id", it.get("label", ""))))) % arts.size()])
			sp.pixel_size = size / float(sp.texture.get_height())
			sp.position = Vector3(0, size * 0.55, 0)
			sp.shaded = false
			sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			holder.add_child(sp)
			_cyl(holder, size * 0.34, size * 0.4, 0.1, _brass, Vector3(0, 0.05, 0))
		&"reel":
			# リールの筒と、対象の絵柄
			var paper := StandardMaterial3D.new()
			paper.albedo_texture = load("res://assets/art/textures/reel_paper.png")
			_cyl(holder, size * 0.4, size * 0.4, size * 0.8, paper, Vector3(0, size * 0.45, 0), 20, Vector3(0, 0, 90))
			for sx: float in [-1.0, 1.0]:
				_cyl(holder, size * 0.45, size * 0.45, 0.08, _brass, Vector3(size * 0.42 * sx, size * 0.45, 0), 20, Vector3(0, 0, 90))
			var sym := str(it.get("arg", ""))
			var tex_path := "res://assets/art/symbols/%s.png" % sym
			if not ResourceLoader.exists(tex_path):
				tex_path = "res://assets/art/symbols/wild.png"
			var sp := Sprite3D.new()
			sp.texture = load(tex_path)
			sp.pixel_size = size * 0.5 / float(sp.texture.get_height())
			sp.position = Vector3(0, size * 0.45, size * 0.42)
			sp.shaded = false
			holder.add_child(sp)
		_:
			# 霊薬
			_ball(holder, size * 0.34, _glow(Color(0.35, 0.90, 0.40), 0.9), Vector3(0, size * 0.36, 0))
			_cyl(holder, size * 0.1, size * 0.14, size * 0.3, _flat(Color(0.80, 0.95, 0.85), 0.2), Vector3(0, size * 0.75, 0))
			_cyl(holder, size * 0.12, size * 0.1, size * 0.12, _flat(Color(0.55, 0.38, 0.20)), Vector3(0, size * 0.95, 0))
			_cyl(holder, size * 0.3, size * 0.34, 0.08, _brass, Vector3(0, 0.04, 0))
	# レアリティの光の粒
	if rarity != &"common":
		var ps := CPUParticles3D.new()
		ps.amount = {&"uncommon": 6, &"rare": 10, &"epic": 16, &"legendary": 24, &"cursed": 14}.get(rarity, 6)
		ps.lifetime = 1.6
		ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		ps.emission_sphere_radius = size * 0.5
		ps.position = Vector3(0, size * 0.5, 0.2)
		ps.gravity = Vector3(0, 0.5, 0)
		ps.initial_velocity_max = 0.15
		var q := QuadMesh.new()
		q.size = Vector2(0.07, 0.07)
		var pm := StandardMaterial3D.new()
		pm.albedo_color = RARITY_COLORS.get(rarity, Color.WHITE)
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		q.material = pm
		ps.mesh = q
		root.add_child(ps)


## 受け取ったモデルを棚の大きさに合わせ、底を棚の面に置く。
func _fit(holder: Node3D, model: Node3D, size: float) -> void:
	var box := AABB()
	var first := true
	for mi: Node in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var b: AABB = (model.global_transform.affine_inverse() * m.global_transform) * m.get_aabb() if m.is_inside_tree() else m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return
	var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	var k := size / maxf(longest, 0.001)
	model.scale = Vector3.ONE * k
	model.position = Vector3(-box.get_center().x * k, -box.position.y * k, -box.get_center().z * k)


func _fly_item(index: int) -> void:
	for s: Dictionary in _slots:
		if int(s.index) != index:
			continue
		var root: Node3D = s.root
		var ghost: Node3D = root.duplicate()
		(s.base as Node3D).add_child(ghost)
		ghost.visible = true
		var tw := create_tween().set_parallel(true)
		tw.tween_property(ghost, "global_position", Vector3(0.6, 1.2, 7.5), 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(ghost, "scale", Vector3.ONE * 1.5, 0.38)
		tw.chain().tween_callback(ghost.queue_free)


func _fly_coins() -> void:
	var from := _gold.global_position + _gold.size * 0.5
	var to := _screen_pos(_merchant.global_position + Vector3(0, 1.4, 0))
	for i in 7:
		var c := UiCoin.new()
		c.position = from
		_overlay.add_child(c)
		var tw := create_tween()
		tw.tween_interval(0.03 * i)
		tw.tween_property(c, "position", to + Vector2(randf_range(-20, 20), randf_range(-20, 20)), 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(c.queue_free)


func _screen_pos(world: Vector3) -> Vector2:
	return _cam.unproject_position(world) * (size / Vector2(_vp.size))


# ---- 重ねる 2D ----

func _plate_label(text: String, font: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", color)
	return l


func _build_overlay() -> void:
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_brackets = ShopBrackets.new()
	_brackets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_brackets)
	# 上: 店の名前、HP、ゴールド
	var title := PanelContainer.new()
	title.add_theme_stylebox_override("panel", UiSkin.plate(16))
	title.position = Vector2(28, 22)
	title.add_child(_plate_label("遺跡の行商人", 40, UiSkin.GOLD_LIGHT))
	_overlay.add_child(title)
	var right := HBoxContainer.new()
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.position = Vector2(-28, 22)
	right.add_theme_constant_override("separation", 12)
	_overlay.add_child(right)
	for which in 2:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UiSkin.plate(16))
		var l := _plate_label("", 34, UiSkin.INK if which == 0 else UiSkin.GOLD_LIGHT)
		p.add_child(l)
		right.add_child(p)
		if which == 0:
			_hp = l
		else:
			_gold = l
	# 行商人のひとこと
	_speech_box = PanelContainer.new()
	_speech_box.add_theme_stylebox_override("panel", UiSkin.plate(12))
	_speech_box.position = Vector2(60, 118)
	_speech = _plate_label("", 24, UiSkin.INK)
	_speech_box.add_child(_speech)
	_overlay.add_child(_speech_box)
	# 下: 選んだ商品の詳細と購入
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UiSkin.panel(26))
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_left = 16
	bar.offset_right = -16
	bar.offset_bottom = -12
	bar.custom_minimum_size.y = 172
	_overlay.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	bar.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 420
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(left)
	_name = _plate_label("", 40, UiSkin.GOLD_LIGHT)
	left.add_child(_name)
	_info = _plate_label("", 22, UiSkin.TURQUOISE)
	left.add_child(_info)
	_detail = _plate_label("", 22, UiSkin.INK)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_detail)
	_price = _plate_label("", 36, UiSkin.GOLD_LIGHT)
	_price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_price)
	_buy = _make_button("購入", 34, Vector2(230, 78), buy_selected)
	row.add_child(_buy)
	var side := VBoxContainer.new()
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 8)
	row.add_child(side)
	side.add_child(_make_button("整備台", 22, Vector2(150, 46), func() -> void: equipment_requested.emit()))
	side.add_child(_make_button("戻る", 22, Vector2(150, 46), func() -> void: leave_requested.emit()))


func _make_button(text: String, font: int, min_size: Vector2, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", font)
	UiSkin.style_button(b)
	b.pressed.connect(on_press)
	return b


func _refresh_detail() -> void:
	if items.is_empty() or selected >= items.size():
		return
	var it: Dictionary = items[selected]
	var kind: StringName = it.get("kind", &"")
	var sold: bool = it.get("sold", false)
	_name.text = str(it.get("label", ""))
	var info := str(KIND_NAMES.get(kind, ""))
	var lines := PackedStringArray([str(it.get("description", ""))])
	if kind == &"equipment":
		var d: Dictionary = run.loadout.catalog.describe(it.get("id", &""))
		var slot: StringName = d.get("slot_kind", &"")
		info = "%s　%s" % [RARITY_NAMES.get(d.get("rarity", &"common"), ""), SLOT_NAMES.get(slot, "")]
		var view: Dictionary = run.equipment_view()
		# いまの装備との比較
		var now := PackedStringArray()
		for sl: Dictionary in view.get("slots", []):
			if String(sl.slot).begins_with(String(slot)):
				now.append(str(sl.label) + ("+%d" % int(sl.upgrade) if int(sl.upgrade) > 0 else "") if int(sl.item) >= 0 else "空き")
		lines.append("いまの%s：%s" % [SLOT_NAMES.get(slot, "装備"), "、".join(now)])
		if str(d.get("set_label", "")) != "":
			var have := 0
			for st: Dictionary in view.get("sets", []):
				if st.id == d.get("set_id", &""):
					have = int(st.count)
			lines.append("シリーズ「%s」　いま %d 部位、付けると %d 部位" % [d.set_label, have, have + 1])
	elif it.has("rarity"):
		info = "%s　%s" % [RARITY_NAMES.get(it.rarity, ""), info]
	_info.text = info
	_detail.text = "\n".join(lines)
	var can: bool = it.get("affordable", false) and not sold
	_price.text = "売り切れ" if sold else "◎ %d" % int(it.get("price", 0))
	_price.add_theme_color_override("font_color", UiSkin.GOLD_LIGHT if (can or sold) else UiSkin.BAD)
	_buy.disabled = sold


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _cam == null:
		return
	_time += delta
	# 行商人の待機: 呼吸・まばたき・腕
	_merchant.scale = Vector3(1.0, 1.0 + 0.02 * sin(_time * 2.2), 1.0)
	_blink -= delta
	_mood = maxf(_mood - delta, 0.0)
	var lid := 1.0
	if _blink < 0.12:
		lid = 0.1
	if _blink < 0.0:
		_blink = randf_range(2.0, 4.5)
	if _mood > 0.0:
		lid = 0.3
	for e in _eyes:
		e.scale.y = lerpf(e.scale.y, lid, 0.5)
	if _react == null or not _react.is_running():
		_arm.rotation.z = -0.9 + 0.08 * sin(_time * 1.6)
		_head.rotation.z = 0.05 * sin(_time * 0.9)
	_canopy.rotation.x = 0.03 * sin(_time * 1.3)
	_canopy.rotation.z = 0.02 * sin(_time * 0.9 + 1.0)
	_gear.rotation.z += delta * 0.25
	_lantern.light_energy = 1.6 + 0.3 * sin(_time * 11.0) + 0.2 * sin(_time * 17.3)
	# 商品: 選択・ホバーで少し浮く。値札は棚の下へ
	for s: Dictionary in _slots:
		var i := int(s.index)
		var root: Node3D = s.root
		var lift := 0.0
		if i == selected:
			lift = 0.16 + 0.03 * sin(_time * 3.0)
		elif i == _hover:
			lift = 0.10
		root.position.y = lerpf(root.position.y, lift, 1.0 - exp(-delta * 12.0))
		root.rotation.y = lerpf(root.rotation.y, 0.35 * sin(_time * 1.2) if i == selected else 0.0, 0.1)
		var it: Dictionary = items[i] if i < items.size() else {}
		var plaque: PanelContainer = s.plaque
		var sold: bool = it.get("sold", false)
		plaque.visible = not sold
		var price: Label = s.price
		price.text = "◎ %d" % int(it.get("price", 0))
		price.add_theme_color_override("font_color", UiSkin.GOLD_LIGHT if it.get("affordable", false) else UiSkin.BAD)
		var sp := _screen_pos((s.base as Node3D).global_position + Vector3(0, -0.2, 0.75))
		plaque.position = sp - Vector2(plaque.size.x * 0.5, 0)
		if i == selected:
			var half: float = float(s.size) * 0.62
			var a := _screen_pos((s.base as Node3D).global_position + Vector3(-half, half * 2.0 + 0.1, 0.3))
			var b := _screen_pos((s.base as Node3D).global_position + Vector3(half, -0.02, 0.3))
			(_brackets as ShopBrackets).rect = Rect2(a, b - a)
			_brackets.queue_redraw()


func _slot_at(pos: Vector2) -> int:
	for s: Dictionary in _slots:
		var half: float = float(s.size) * 0.62
		var a := _screen_pos((s.base as Node3D).global_position + Vector3(-half, half * 2.0 + 0.1, 0.3))
		var b := _screen_pos((s.base as Node3D).global_position + Vector3(half, -0.45, 0.3))
		if Rect2(a, b - a).has_point(pos):
			return int(s.index)
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _slot_at((event as InputEventMouseMotion).position)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover >= 0 else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var i := _slot_at((event as InputEventMouseButton).position)
		if i >= 0:
			accept_event()
			if i == selected and (event as InputEventMouseButton).double_click:
				buy_selected()
			else:
				select(i)
