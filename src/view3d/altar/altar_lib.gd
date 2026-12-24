class_name AltarLib
extends RefCounted
## 祭壇の部品箱。形は assets/models/altar/altar.glb（tools/blender/build_altar.py で作る）。
## 名前は「部位_シリーズ」。材質は GLB の中の名前から、ここの表で割り当てる。光る材質は使う側が複製して持つ。

const LIBS: Array[String] = ["res://assets/models/altar/altar.glb", "res://assets/models/altar/altar_triggers.glb"]   # 2 つめは build_altar_triggers.py
const CRYSTAL := preload("res://shaders/altar_crystal.gdshader")
const CIRCUIT := preload("res://shaders/altar_circuit.gdshader")
const RUNE := preload("res://shaders/altar_rune.gdshader")
const CIRCLE := preload("res://shaders/altar_circle.gdshader")
const RIPPLE := preload("res://shaders/altar_ripple.gdshader")
const SHEET := preload("res://assets/art/textures/glyph_sheet.png")
const SERIES: Array[StringName] = [&"shrine", &"thunder", &"blood", &"bastion", &"maw", &"orrery"]
## 操作台の面（build_altar.py の DECK）。部品はこの上に、面の向きに合わせて載る。
const DECK_POS := Vector3(0.0, 0.6675, 0.605)
const DECK_DEG := 38.5
const CORE_X := -0.90
const BUTTON_X := [-0.484, 0.0, 0.484]
const BOARD_X := 1.60
const RACK := Vector3(-0.985, 0.842, 0.400)
const SOCKET_DX := 0.128
## 右の台に載る 2 つの仕掛け（必殺技の封印ボタン、運命解放のレバー）の位置。
const SEAL := Vector3(0.985, 0.842, 0.400)
const LEVER := Vector3(1.320, 0.842, 0.400)
const TRIGGER_SIZE := 1.30

const SOLID := {
	"a_stone": {"detail": "stone", "detail_mix": 0.85, "detail_scale": 1.5, "moss": 0.16, "rim": 0.30},
	"a_armor": {"tint": Vector3(0.62, 0.62, 0.70), "detail": "stone", "detail_mix": 0.30, "detail_scale": 2.0, "metal": 0.55, "gloss": 0.8, "rim": 0.55},
	"a_obsid": {"detail": "stone", "detail_mix": 0.25, "detail_scale": 2.0, "metal": 0.35, "gloss": 1.4, "rim": 0.7},
	"a_steel": {"detail": "stone", "detail_mix": 0.45, "detail_scale": 2.2, "metal": 0.65, "gloss": 0.7, "rim": 0.45},
	"a_dark": {"detail": "stone", "detail_mix": 0.4, "detail_scale": 2.0},
	"a_moss": {"detail": "stone", "detail_mix": 0.6, "detail_scale": 5.0, "rim": 0.3},
	"gold": {"detail": "stone", "detail_mix": 0.30, "detail_scale": 2.4, "metal": 1.0, "gloss": 1.0, "glow": 0.10},
	"ascend": {"metal": 0.35, "gloss": 1.3, "rim": 0.8, "glow": 0.06},
	"brass": {"detail": "stone", "detail_mix": 0.55, "detail_scale": 2.4, "metal": 1.0, "gloss": 0.7},
	"iron": {"detail": "stone", "detail_mix": 0.5, "detail_scale": 2.4, "metal": 0.9, "gloss": 0.7},
	"gem": {"gloss": 1.2, "inner": 0.45, "glow": 0.55, "rim": 0.6},
	"emblem": {"metal": 0.6, "gloss": 1.0, "glow": 0.5, "rim": 0.6},
}

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}


static func mesh_of(part: String) -> Mesh:
	if _meshes.is_empty():
		for lib in LIBS:
			var root: Node = (load(lib) as PackedScene).instantiate()
			for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
				for i in mi.mesh.get_surface_count():
					mi.mesh.surface_set_material(i, material(mi.mesh.surface_get_material(i).resource_name))
				_meshes[String(mi.name)] = mi.mesh
			root.free()
	assert(_meshes.has(part), "祭壇の部品がありません: %s" % part)
	return _meshes.get(part)


static func material(key: String) -> ShaderMaterial:
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	match key:
		"shell": m.shader = CRYSTAL
		"circuit": m.shader = CIRCUIT
		"rune":
			m.shader = RUNE
			m.set_shader_parameter("sheet", SHEET)
		_:
			m.shader = preload("res://shaders/prop.gdshader")
			assert(SOLID.has(key), "祭壇の材質がありません: %s" % key)
			for k: String in SOLID[key]:
				m.set_shader_parameter(k, load("res://assets/art/props/%s_detail.png" % SOLID[key][k]) if k == "detail" else SOLID[key][k])
	_materials[key] = m
	return m


static func place(parent: Node3D, node_name: String, part: String, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh_of(part)
	mi.position = pos
	parent.add_child(mi)
	return mi


## 部品の形だけを差し替える（装備の変更）。自分で持っていた材質は外れる。
static func swap(mi: MeshInstance3D, part: String) -> void:
	for i in mi.get_surface_override_material_count():
		mi.set_surface_override_material(i, null)
	mi.mesh = mesh_of(part)


## その部品だけの材質を持たせて返す（光らせる・色を変えるため）。
static func own(mi: MeshInstance3D, key: String) -> ShaderMaterial:
	for i in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(i) == material(key):
			var m := material(key).duplicate() as ShaderMaterial
			mi.set_surface_override_material(i, m)
			return m
	return null


## 加算の板（魔法陣・波紋）。上を向く。
static func disc(parent: Node3D, node_name: String, shader: Shader, size: float, pos: Vector3) -> ShaderMaterial:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.orientation = PlaneMesh.FACE_Y
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = q
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = shader
	if shader == CIRCLE:
		m.set_shader_parameter("sheet", SHEET)
	mi.material_override = m
	parent.add_child(mi)
	return m


## 右の台の仕掛けの銘板の文字（操作のキーと名前）。
static func nameplate(parent: Node3D, text: String) -> Label3D:
	var l := Label3D.new()
	l.name = "Name"
	l.text = text
	l.font = GameTheme.serif()
	l.font_size = 64
	l.pixel_size = 0.00060
	l.outline_size = 14
	l.outline_modulate = Color(0.02, 0.05, 0.06)
	l.shaded = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.position = Vector3(0, 0.020, 0.0800)
	parent.add_child(l)
	return l


static func vec(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


## 操作台の面の上の点（x, 高さ, 手前向き）を、祭壇の座標へ。
static func deck_transform(x: float, z: float = 0.0, h: float = 0.0) -> Transform3D:
	var b := Basis(Vector3.RIGHT, deg_to_rad(DECK_DEG))
	return Transform3D(b, DECK_POS + b * Vector3(x, h, z))


## 時刻 at を過ぎたら 1、手前なら 0。
static func since(at: float, t: float) -> float:
	return 1.0 if t >= at else 0.0
