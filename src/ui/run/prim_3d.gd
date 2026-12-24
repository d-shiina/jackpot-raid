class_name Prim3D
extends RefCounted
## 箱・円柱・球を置く小さな道具（ランの画面の情景づくり用）。見た目だけ。


static func flat(color: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := flat(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func textured(path: String, tint: Color, scale: float, metal: float = 0.0, rough: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path)
	m.albedo_color = tint
	m.metallic = metal
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	return m


static func mesh(parent: Node3D, m: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return mesh(parent, b, mat, pos, rot_deg)


static func cyl(parent: Node3D, top: float, bottom: float, height: float, mat: Material, pos: Vector3, sides: int = 14, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = sides
	return mesh(parent, c, mat, pos, rot_deg)


static func ball(parent: Node3D, radius: float, mat: Material, pos: Vector3, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	return mesh(parent, s, mat, pos, Vector3.ZERO, scl)


static func light(parent: Node3D, color: Color, energy: float, pos: Vector3, reach: float = 5.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.position = pos
	parent.add_child(l)
	return l


## 歯車（輪・歯・スポーク）。返すノードを回す。
static func gear(parent: Node3D, radius: float, mat: Material, pos: Vector3, teeth: int = 12) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	parent.add_child(g)
	var t := TorusMesh.new()
	t.inner_radius = radius * 0.72
	t.outer_radius = radius
	mesh(g, t, mat, Vector3.ZERO, Vector3(90, 0, 0))
	for i in teeth:
		var a := TAU * float(i) / float(teeth)
		box(g, Vector3(radius * 0.2, radius * 0.24, radius * 0.16), mat, Vector3(cos(a) * radius * 1.05, sin(a) * radius * 1.05, 0), Vector3(0, 0, rad_to_deg(a) + 90.0))
	for i in 3:
		box(g, Vector3(radius * 1.6, radius * 0.1, radius * 0.08), mat, Vector3.ZERO, Vector3(0, 0, 60.0 * i))
	return g
