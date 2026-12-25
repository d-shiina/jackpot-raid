extends RefCounted
## 抽選される「物」。平らな絵ではなく、色と形で見分ける立体。
## 仮の形（箱・円柱・球の組み合わせ）で、見分けやすさだけを優先している。

enum { SWORD, SHIELD, BOLT, GEM, HEART, SEVEN }

const NAMES := ["剣", "盾", "雷", "宝石", "ハート", "７"]
const COLORS := [
	Color(0.70, 0.95, 1.00), Color(0.25, 0.55, 1.00), Color(1.00, 0.85, 0.15),
	Color(0.75, 0.35, 1.00), Color(1.00, 0.40, 0.60), Color(1.00, 0.16, 0.10),
]
const GOLD := Color(0.95, 0.74, 0.30)

static var _halo_tex: Texture2D


static func mat(c: Color, glow := 0.5, metal := 0.35, rough := 0.35) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = glow
	return m


static func _part(parent: Node3D, mesh: Mesh, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


static func _cyl(top: float, bottom: float, h: float, seg := 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func _ball(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 16
	s.rings = 8
	return s


static func halo_tex() -> Texture2D:
	if _halo_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.9))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.35))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 128
		t.height = 128
		_halo_tex = t
	return _halo_tex


## 立体の物を 1 つ作る。node.get_meta("kind") で種類、"halo" で後光。
static func make(kind: int, size := 1.0) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var c: Color = COLORS[kind]
	var gold := mat(GOLD, 0.25, 0.8, 0.3)
	match kind:
		SWORD:
			var steel := mat(c, 0.7, 0.7, 0.2)
			_part(body, _box(Vector3(0.16, 0.86, 0.05)), steel, Vector3(0, 0.22, 0))
			_part(body, _cyl(0.0, 0.115, 0.2, 4), steel, Vector3(0, 0.75, 0), Vector3(0, 45, 0), Vector3(1, 1, 0.32))
			_part(body, _box(Vector3(0.5, 0.09, 0.1)), gold, Vector3(0, -0.24, 0))
			_part(body, _cyl(0.045, 0.045, 0.26), mat(Color(0.3, 0.18, 0.1), 0.0, 0.0, 0.8), Vector3(0, -0.4, 0))
			_part(body, _ball(0.075), gold, Vector3(0, -0.56, 0))
			body.rotation_degrees.z = -28.0
		SHIELD:
			_part(body, _cyl(0.5, 0.5, 0.09, 6), gold, Vector3.ZERO, Vector3(90, 0, 0))
			_part(body, _cyl(0.4, 0.4, 0.13, 6), mat(c, 0.6, 0.4, 0.3), Vector3.ZERO, Vector3(90, 0, 0))
			_part(body, _ball(0.13), gold, Vector3(0, 0, 0.07))
		BOLT:
			var y := mat(c, 1.3, 0.1, 0.4)
			_part(body, _box(Vector3(0.2, 0.52, 0.1)), y, Vector3(0.1, 0.34, 0), Vector3(0, 0, -28))
			_part(body, _box(Vector3(0.46, 0.13, 0.1)), y, Vector3(0.0, 0.05, 0), Vector3(0, 0, 12))
			_part(body, _cyl(0.0, 0.13, 0.6, 4), y, Vector3(-0.1, -0.3, 0), Vector3(0, 45, 200), Vector3(1, 1, 0.5))
		GEM:
			var g := mat(c, 0.9, 0.2, 0.1)
			_part(body, _cyl(0.0, 0.36, 0.42, 6), g, Vector3(0, 0.21, 0))
			_part(body, _cyl(0.36, 0.0, 0.62, 6), g, Vector3(0, -0.31, 0))
			body.position.y = 0.05
		HEART:
			var h := mat(c, 0.7, 0.1, 0.3)
			_part(body, _ball(0.27), h, Vector3(-0.2, 0.16, 0))
			_part(body, _ball(0.27), h, Vector3(0.2, 0.16, 0))
			_part(body, _cyl(0.4, 0.0, 0.56, 4), h, Vector3(0, -0.2, 0), Vector3(0, 0, 0), Vector3(1.0, 1, 0.55))
		SEVEN:
			var tm := TextMesh.new()
			tm.text = "7"
			tm.font_size = 150
			tm.pixel_size = 0.01
			tm.depth = 0.16
			tm.font = load("res://font/ZenKakuGothicNew-Bold.ttf")
			_part(body, tm, mat(c, 1.2, 0.2, 0.3), Vector3(0, 0.0, 0))
			var back := TextMesh.new()
			back.text = "7"
			back.font_size = 150
			back.pixel_size = 0.01
			back.depth = 0.06
			back.font = tm.font
			_part(body, back, gold, Vector3(0, 0, -0.03), Vector3.ZERO, Vector3(1.1, 1.06, 1))
	var halo := Sprite3D.new()
	halo.name = "Halo"
	halo.texture = halo_tex()
	halo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	halo.pixel_size = 0.012
	halo.modulate = Color(c.r, c.g, c.b, 0.06)
	halo.shaded = false
	halo.no_depth_test = false
	halo.render_priority = -1
	halo.transparency = 0.0
	root.add_child(halo)
	root.scale = Vector3.ONE * size
	root.set_meta("kind", kind)
	root.set_meta("size", size)
	return root


## 目立たせる度合い（0 ふつう、1 狙い目、2 金色の祝福）。
static func highlight(node: Node3D, level: float, gold := false) -> void:
	if not is_instance_valid(node):
		return
	var halo: Sprite3D = node.get_node("Halo")
	var c: Color = GOLD if gold else COLORS[node.get_meta("kind")]
	halo.modulate = Color(c.r, c.g, c.b, clampf(0.06 + 0.3 * level, 0.0, 1.0))
	halo.pixel_size = 0.012 * (1.0 + 0.35 * level)


static func dim(node: Node3D, on: bool) -> void:
	if not is_instance_valid(node):
		return
	var halo: Sprite3D = node.get_node("Halo")
	halo.visible = not on
	var s: float = node.get_meta("size")
	node.scale = Vector3.ONE * s * (0.7 if on else 1.0)
