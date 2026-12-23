class_name AfSetFx
extends Node3D
## セットの個数で育つ祭壇の飾りと、その動き。stage は 0・2・3・5。見た目だけで、結果には関わらない。

var stage := 0
var _layers: Array[Dictionary] = []
var _spin: Node3D
var _motes: Array[CPUParticles3D] = []


func build(meshes: Dictionary, core_at: Transform3D, lift: float, tint: Color, leafy: bool) -> void:
	for n: String in meshes:
		var mi := MeshInstance3D.new()
		mi.name = n
		mi.mesh = meshes[n]
		add_child(mi)
		if n.begins_with("rise"):
			mi.position.y = lift
		elif n.begins_with("spin"):
			var holder := Node3D.new()
			remove_child(mi)
			add_child(holder)
			holder.transform = core_at
			holder.add_child(mi)
			_spin = mi
		_layers.append({"node": mi, "need": int(n.get_slice("_", 1)), "home": mi.position, "k": 0.0})
	# 光の粒は、リールの窓に掛からない左右だけに出す
	for sx: float in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.016, 0.016)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = _dot(leafy)
		q.material = m
		p.mesh = q
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.42, 0.05, 0.08)
		p.position = Vector3(1.32 * sx, 0.78, 0.60)
		p.direction = Vector3(-0.5 if leafy else 0.0, 1, 0)
		p.spread = 14.0
		p.gravity = Vector3.ZERO
		p.initial_velocity_min = 0.10
		p.initial_velocity_max = 0.22
		p.lifetime = 4.0
		p.preprocess = 4.0
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.7
		var g := Gradient.new()
		g.set_color(0, Color(tint, 0.0))
		g.set_color(1, Color(tint, 0.0))
		g.add_point(0.25, Color(tint, 0.9))
		g.add_point(0.7, Color(tint.lerp(Color.WHITE, 0.4), 0.7))
		p.color_ramp = g
		add_child(p)
		_motes.append(p)
	set_stage(0, true)


func set_stage(n: int, now := false) -> void:
	stage = n
	for p in _motes:
		p.amount = {0: 1, 2: 10, 3: 18, 5: 34}[n]
		p.emitting = n > 0
		p.visible = n > 0
	if now:
		for l in _layers:
			l.k = 1.0 if l.need <= n else 0.0


func _process(delta: float) -> void:
	for l in _layers:
		l.k = move_toward(l.k, 1.0 if l.need <= stage else 0.0, delta / 0.9)
		var e := 1.0 - pow(1.0 - l.k, 3.0)
		var node: Node3D = l.node
		node.visible = l.k > 0.0
		node.position = l.home + Vector3(0, -0.10 * (1.0 - e), 0)
		node.scale = Vector3.ONE * lerpf(0.86, 1.0, e)
	if _spin != null:
		_spin.rotate_y(delta * 0.5)


static func _dot(star: bool) -> ImageTexture:
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var v := Vector2(x - 15.5, y - 15.5) / 15.5
			var a := clampf(1.0 - v.length(), 0.0, 1.0)
			if not star:
				a = clampf(1.0 - pow(absf(v.x), 0.5) - pow(absf(v.y), 0.5), 0.0, 1.0) * 2.0
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0, 1)))
	return ImageTexture.create_from_image(img)
