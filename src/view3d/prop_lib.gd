class_name PropLib
extends RefCounted
## 遺跡の小物の部品箱。見た目だけ。
## 形は assets/models/ruin/<組>.glb、塗りは assets/art/ruin/<組>.png（assetforge-ai ブランチの engine/ で作る、D-089）。どの部品も足元の中心が原点、手前が +Z、単位は m。
## 組に無い部品（つまみの 2 つ）だけは、以前の assets/models/props/props.glb（tools/blender/build_props.py）から出す。
##   PropLib.place(親, &"pillar", Vector3(0, 0, 0), 30.0)        … 名前で 1 つ置く（向きは Y の度、最後は拡大率）
##   PropLib.scatter(親, &"grass_tuft", [Transform3D…])           … 同じ部品を大量に並べる（MultiMesh）
##   PropLib.flame(親, 位置, 大きさ) / embers / leaves / motes     … 炎・火の粉・舞う葉・光の粒
## 材質は GLB の中の名前（stone・wood・brass …）から選ぶ。同じ材質は全部品で 1 つを共有する。

const PAINT := preload("res://shaders/af_paint.gdshader")
const LIB := "res://assets/models/props/props.glb"
## 遺跡の部品の組。1 組が 1 枚の塗りを共有し、はじめて使うときに読む。
const RUIN := {
	"hall": [&"wall_arch", &"pillar", &"pillar_glyph"],
	"relics": [&"gear_giant", &"gear_a", &"brazier", &"banner"],
	"debris": [&"curb", &"pillar_broken", &"wall_low", &"rubble_a", &"rubble_b", &"rubble_c", &"crystal_teal", &"stele"],
	"green": [&"ginkgo_tree", &"bush", &"ivy", &"grass_tuft"],
	"nature": [&"round_tree", &"ginkgo_branch", &"flowers", &"moss_edge", &"fallen_leaves", &"rock_a", &"rock_b", &"pebbles", &"crystal_purple", &"crystal_shard"],
	"walls": [&"wall_ruin", &"arch_gate", &"cliff_wall", &"floor_tile"],
	"gate": [&"seal_gate", &"seal_disc", &"gear_b", &"steps", &"dais", &"plinth"],
	"treasure": [&"chest_base", &"chest_lid", &"coin_pile", &"coins_scatter", &"vase_a", &"vase_b", &"goblet"],
	"camp": [&"tent", &"campfire", &"pot_tripod", &"log_seat", &"backpack", &"bedroll", &"crate", &"barrel", &"lantern"],
	"forge": [&"furnace", &"anvil", &"hammer", &"workbench", &"tools_set", &"tool_rack"],
	"shop": [&"shop_shelf", &"shop_awning"],
	"wares": [&"item_stand", &"item_potion", &"item_board", &"item_reel"],
	"merchant": [&"merchant_body", &"merchant_head", &"merchant_arm"],
	"map": [&"map_room", &"map_parapet", &"map_bridge", &"map_step", &"map_post"],
	"marks": [&"marker_battle", &"marker_elite", &"marker_shop", &"marker_rest", &"marker_treasure", &"marker_event"],
}
## 組ごとの苔の量（書いていない組は 1.0）。小さく映る所と、道具や商品の並ぶ所は控えめ。
const MOSS := {"map": 0.42, "marks": 0.5, "forge": 0.6, "gate": 0.62, "shop": 0.62, "walls": 0.8, "nature": 0.8}
## 塗りの画像を貼る材質。番号は af_paint.gdshader の kind。
const PAINTED: Array[String] = ["af_stone", "af_metal", "af_enamel", "af_leaf", "af_cloth"]
## 塗りの画像を使わない材質（色は頂点か計算で決まる）。
const PLAIN: Array[String] = ["af_glow", "af_crystal", "af_foliage", "af_floor"]
const TEAL := Color(0.30, 0.95, 0.85)
const WARM := Color(1.0, 0.62, 0.26)

## 材質ごとの値（prop.gdshader のパラメータ）。detail は肌の画像。
const SOLID := {
	"stone": {"detail": "stone", "detail_mix": 1.0, "detail_scale": 0.42, "moss": 0.62},
	"stone_dark": {"detail": "stone", "detail_mix": 1.0, "detail_scale": 0.42, "moss": 0.4, "tint": Vector3(0.62, 0.74, 0.74)},
	"soil": {"detail": "stone", "detail_mix": 1.0, "detail_scale": 1.1, "moss": 0.9},
	"wood": {"detail": "wood", "detail_mix": 0.9, "detail_scale": 0.9, "rim": 0.15},
	"bark": {"detail": "wood", "detail_mix": 1.0, "detail_scale": 1.6, "moss": 0.25},
	"brass": {"detail": "stone", "detail_mix": 0.45, "detail_scale": 0.9, "metal": 1.0, "gloss": 0.6},
	"gold": {"detail": "stone", "detail_mix": 0.2, "detail_scale": 0.9, "metal": 1.0, "gloss": 1.0, "glow": 0.12},
	"iron": {"detail": "stone", "detail_mix": 0.5, "detail_scale": 1.2, "metal": 0.8, "gloss": 0.5},
	"steel": {"metal": 0.9, "gloss": 1.0, "rim": 0.5},
	"cloth": {"detail": "wood", "detail_mix": 0.22, "detail_scale": 2.6, "sway": 0.10, "rim": 0.3},
	"leather": {"detail": "stone", "detail_mix": 0.5, "detail_scale": 1.6, "gloss": 0.12},
	"ceramic": {"detail": "stone", "detail_mix": 0.35, "detail_scale": 0.9, "gloss": 0.5},
	"glass": {"gloss": 1.2, "inner": 0.45, "rim": 0.6},
	"paint": {"detail": "stone", "detail_mix": 0.25, "detail_scale": 1.0},
	"crystal_purple": {"gloss": 0.7, "inner": 0.40, "rim": 0.5},
	"crystal_teal": {"gloss": 0.7, "inner": 0.45, "rim": 0.5},
	"glow_teal": {"glow": 1.9},
	"glow_warm": {"glow": 2.6},
	"glow_red": {"glow": 3.0},
	"glow_purple": {"glow": 3.4, "tint": Vector3(1.0, 0.8, 1.0)},
	"map_link": {"glow": 1.0},
}
const LEAF := {
	"leaf_gold": {"leaf": "leaf_gold", "sway": 0.05},
	"leaf_green": {"leaf": "leaf_green", "sway": 0.04},
	"leaf_one": {"leaf": "leaf_one", "sway": 0.0},
	"grass": {"sway": 0.07, "cut": 0.0},
}

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}


## 部品の形。初めて呼んだときに、その部品の組を読んで材質を差し替えておく。
static func mesh_of(prop: StringName) -> Mesh:
	if not _meshes.has(prop):
		var group := ""
		for g: String in RUIN:
			if prop in RUIN[g]:
				group = g
		_load_parts(group)
	assert(_meshes.has(prop), "部品がありません: %s" % prop)
	return _meshes.get(prop)


static func _load_parts(group: String) -> void:
	var root: Node = (load(LIB if group == "" else "res://assets/models/ruin/%s.glb" % group) as PackedScene).instantiate()
	var own := {}   # 塗りの材質は組ごとに 1 つずつ
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if _meshes.has(StringName(mi.name)):
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null:
				continue
			var key := src.resource_name
			if not own.has(key):
				own[key] = _painted(group, key) if key in PAINTED else material(key)
			mi.mesh.surface_set_material(i, own[key])
		_meshes[StringName(mi.name)] = mi.mesh
	root.free()


static func _painted(group: String, key: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PAINT
	m.set_shader_parameter("paint", load("res://assets/art/ruin/%s.png" % group))
	m.set_shader_parameter("kind", PAINTED.find(key))
	m.set_shader_parameter("moss", MOSS.get(group, 1.0))
	return m


static func names() -> Array:
	var list: Array = []
	for g: String in RUIN:
		list.append_array(RUIN[g])
	return list


## 共有の材質。1 か所だけ変えたいときは duplicate() して surface_override に入れる。
static func material(key: String) -> ShaderMaterial:
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	var def: Dictionary
	if key in PLAIN:
		m.shader = load("res://shaders/%s.gdshader" % key)
	elif LEAF.has(key):
		m.shader = preload("res://shaders/prop_leaf.gdshader")
		def = LEAF[key]
	else:
		m.shader = preload("res://shaders/prop.gdshader")
		def = SOLID.get(key, {})
		if def.is_empty():
			push_warning("材質の定義がありません: %s" % key)
	for k: String in def:
		var v: Variant = def[k]
		if k == "detail":
			v = load("res://assets/art/props/%s_detail.png" % v)
		elif k == "leaf":
			v = load("res://assets/art/props/%s.png" % v)
		m.set_shader_parameter(k, v)
	_materials[key] = m
	return m


static func place(parent: Node3D, prop: StringName, pos: Vector3, yaw: float = 0.0, size: Variant = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh_of(prop)
	mi.position = pos
	mi.rotation_degrees.y = yaw
	mi.scale = size if size is Vector3 else Vector3.ONE * float(size)
	parent.add_child(mi)
	return mi


## 部品のうち、名前が key の材質を mat に差し替える。"stone" は塗りの石にも効く（色の tint だけが mat のものになる）。
static func use_material(mi: MeshInstance3D, key: String, mat: ShaderMaterial) -> void:
	for i in mi.mesh.get_surface_count():
		var own := mi.mesh.surface_get_material(i) as ShaderMaterial
		if own == material(key):
			mi.set_surface_override_material(i, mat)
		elif key == "stone" and own.shader == PAINT and int(own.get_shader_parameter("kind")) == 0:
			if mat.shader != PAINT:
				mat.shader = PAINT
				for q: String in ["paint", "kind", "moss"]:
					mat.set_shader_parameter(q, own.get_shader_parameter(q))
			mi.set_surface_override_material(i, mat)


## この部品のうち、名前が key の材質だけを別の値にする（部屋ごとに光り方を変えるなど）。変えた材質を返す。
static func own_material(mi: MeshInstance3D, key: String) -> ShaderMaterial:
	for i in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(i) == material(key):
			var m := material(key).duplicate() as ShaderMaterial
			mi.set_surface_override_material(i, m)
			return m
	return null


## 同じ部品をまとめて並べる。
static func scatter(parent: Node3D, prop: StringName, places: Array[Transform3D], shadow: bool = false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh_of(prop)
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi


static func at(pos: Vector3, yaw: float = 0.0, size: float = 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)).scaled(Vector3.ONE * size), pos)


# ---- 空気 ----

## 薄暗い遺跡の空気。日差しではなく、灯りと結晶が照らす（人間の指示「雰囲気暗めの」「白飛びしてる」2026-12-22）。
## 明るい所は FILMIC でなだらかに抑え、白く飛ばさない。
static func gloom(env: Environment, ambient: Color, haze: Color, exposure: float = 0.80) -> void:
	env.background_mode = Environment.BG_COLOR
	env.background_color = haze
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = exposure
	env.tonemap_white = 2.4
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_hdr_threshold = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 1.8
	env.fog_light_color = haze


# ---- 火・粒・光 ----

## 炎（板 3 枚）と火の粉。size は炎の高さ（m）。violet で紫の炎。
static func flame(parent: Node3D, pos: Vector3, size: float, sparks: bool = true, violet: bool = false) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	for i in 3:
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.0)
		q.center_offset = Vector3(0, 0.5, 0)
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/prop_flame.gdshader")
		m.set_shader_parameter("noise_tex", load("res://assets/art/props/flame_noise.png"))
		m.set_shader_parameter("seed", float(i) * 0.37 + pos.x * 0.13)
		m.set_shader_parameter("energy", [1.25, 0.8, 0.8][i])
		if violet:
			m.set_shader_parameter("core", Color(0.98, 0.90, 1.0))
			m.set_shader_parameter("body", Color(0.66, 0.36, 1.0))
			m.set_shader_parameter("edge", Color(0.30, 0.10, 0.75))
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = [Vector3.ZERO, Vector3(-0.17, 0, 0.05), Vector3(0.18, 0, -0.04)][i] * size
		mi.scale = Vector3(0.80, 1.0, 1.0) * size * [1.0, 0.66, 0.60][i]
		root.add_child(mi)
	if sparks:
		var e := embers(root, 14, Vector3(0.18, 0.05, 0.18) * size, size, Color(0.75, 0.45, 1.0) if violet else Color(1.0, 0.55, 0.18))
		e.position = Vector3(0, size * 0.4, 0)
	return root


## 丸く光る小さな粒の材質。
static func dot_material(color: Color) -> StandardMaterial3D:
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.25, Color(1, 1, 1, 0.9))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	return m


static func _particles(parent: Node3D, amount: int, life: float, extents: Vector3, size: float, mat: Material) -> CPUParticles3D:
	var ps := CPUParticles3D.new()
	ps.amount = amount
	ps.lifetime = life
	ps.preprocess = life
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ps.emission_box_extents = extents
	ps.scale_amount_min = 0.5
	ps.scale_amount_max = 1.2
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	ps.mesh = q
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color.WHITE)
	fade.add_point(0.75, Color.WHITE)
	ps.color_ramp = fade
	parent.add_child(ps)
	return ps


## 火の粉。丸く小さく、上へ昇りながら消える。
static func embers(parent: Node3D, amount: int, extents: Vector3, rise: float, color: Color = Color(1.0, 0.55, 0.18)) -> CPUParticles3D:
	var ps := _particles(parent, amount, 2.2, extents, 0.05, dot_material(color))
	ps.direction = Vector3.UP
	ps.spread = 24.0
	ps.gravity = Vector3(0.10, 0.25, 0)
	ps.initial_velocity_min = 0.35 * rise
	ps.initial_velocity_max = 0.95 * rise
	return ps


## 舞う銀杏の葉。葉の絵を貼り、くるくる回りながら落ちる。
static func leaves(parent: Node3D, amount: int, pos: Vector3, extents: Vector3, size: float = 0.17) -> CPUParticles3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/art/props/leaf_one.png")
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.35
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var ps := _particles(parent, amount, 7.0, extents, size, m)
	ps.color_ramp = null
	ps.position = pos
	ps.direction = Vector3(0.4, -1, 0.2)
	ps.spread = 30.0
	ps.gravity = Vector3(0.18, -0.35, 0)
	ps.initial_velocity_min = 0.15
	ps.initial_velocity_max = 0.55
	ps.angle_min = 0.0
	ps.angle_max = 360.0
	ps.angular_velocity_min = -110.0
	ps.angular_velocity_max = 110.0
	return ps


## 漂う光の粒（日差しの埃・魔力）。
static func motes(parent: Node3D, amount: int, pos: Vector3, extents: Vector3, color: Color, size: float = 0.06) -> CPUParticles3D:
	var ps := _particles(parent, amount, 6.0, extents, size, dot_material(color))
	ps.position = pos
	ps.direction = Vector3(0.3, 1, 0)
	ps.spread = 80.0
	ps.gravity = Vector3.ZERO
	ps.initial_velocity_min = 0.03
	ps.initial_velocity_max = 0.16
	return ps


## 差し込む日差しの筋（加算の板）。
static func sun_shaft(parent: Node3D, pos: Vector3, size: Vector2, tilt: float, color: Color) -> MeshInstance3D:
	var gx := Gradient.new()
	gx.set_color(0, Color(1, 1, 1, 0))
	gx.set_color(1, Color(1, 1, 1, 0))
	gx.add_point(0.5, Color.WHITE)
	var t := GradientTexture2D.new()
	t.gradient = gx
	t.width = 64
	t.height = 4
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/prop_shaft.gdshader")
	m.set_shader_parameter("band", t)
	m.set_shader_parameter("color", color)
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees.z = tilt
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func omni(parent: Node3D, color: Color, energy: float, pos: Vector3, reach: float, shadow: bool = false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.shadow_enabled = shadow
	l.position = pos
	parent.add_child(l)
	return l
