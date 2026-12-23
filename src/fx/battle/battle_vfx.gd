class_name BattleVfx
extends RefCounted
## 戦場の VFX の部品（斬撃の弧・閃光・火花・破片・土煙・地割れ・気の柱・落雷・岩柱）。どれも出して、終わると自分で消える。
## 見た目だけで、結果には関与しない。組み合わせ方（どの技で何を出すか）は BattleHitFx が決める。

const ARC := preload("res://shaders/battle/slash_arc.gdshader")
const CARD := preload("res://shaders/battle/flash_card.gdshader")
const CRACK := preload("res://shaders/battle/ground_crack.gdshader")
const COLUMN := preload("res://shaders/battle/energy_column.gdshader")
const BOLT := preload("res://shaders/battle/bolt_ribbon.gdshader")

static var _arc_mesh: ArrayMesh
static var _tube: CylinderMesh
static var _rock: ArrayMesh
static var _smoke: ImageTexture
static var _cache: Dictionary = {}


static func _v(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


static func _shader(shader: Shader, color: Color, power: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("tint", _v(color))
	m.set_shader_parameter("power", power)
	m.set_shader_parameter("seed", FxSettings.rng.randf() * 10.0)
	return m


static func _put(parent: Node3D, mesh: Mesh, mat: Material, xf: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = xf
	return mi


static func _run(mi: MeshInstance3D, mat: ShaderMaterial, seconds: float, delay: float = 0.0) -> Tween:
	mat.set_shader_parameter("progress", 0.0)
	mi.visible = delay <= 0.0
	var tw := mi.create_tween().set_ignore_time_scale(true)
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(mi.show)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, maxf(seconds, 0.05))
	tw.tween_callback(mi.queue_free)
	return tw


# ---------------------------------------------------------------- 斬撃

## 立体の斬撃の弧。center を中心に、facing（敵へ向かう向き）へふくらむ。roll: 傾き（度。0 = 左から右への水平、90 = 上から下）。
static func slash(parent: Node3D, center: Vector3, facing: Vector3, radius: float, roll: float, color: Color, seconds: float = 0.42, power: float = 1.0, delay: float = 0.0) -> void:
	if _arc_mesh == null:
		_arc_mesh = _build_arc()
	var mat := _shader(ARC, color, power)
	var f := facing.normalized()
	var b := Basis.looking_at(f, Vector3.UP) * Basis(Vector3.FORWARD, deg_to_rad(roll))
	var mi := _put(parent, _arc_mesh, mat, Transform3D(b.scaled_local(Vector3(radius, radius, radius)), center))
	_run(mi, mat, seconds, delay)
	# 刃が抜けたあと、わずかに広がる
	var tw := mi.create_tween().set_ignore_time_scale(true)
	tw.tween_interval(delay)
	tw.tween_property(mi, "scale", mi.scale * 1.12, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## 200 度の帯。わずかに反らせて、斜めから見ても線にならないようにする。
static func _build_arc() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 56
	var rows := 4
	for i in n + 1:
		var x := float(i) / n
		var a := deg_to_rad(-104.0 + 208.0 * x)
		for k in rows + 1:
			var y := float(k) / rows
			var r := lerpf(0.46, 1.0, y)
			st.set_uv(Vector2(x, y))
			st.add_vertex(Vector3(sin(a) * r, (1.0 - y) * 0.13, -cos(a) * r))
	for i in n:
		for k in rows:
			var o := i * (rows + 1) + k
			for v: int in [o, o + 1, o + rows + 1, o + 1, o + rows + 2, o + rows + 1]:
				st.add_index(v)
	return st.commit()


# ---------------------------------------------------------------- 閃光

static func _card(parent: Node3D, at: Vector3, size: Vector2, mode: float, color: Color, seconds: float, power: float, roll: float, delay: float = 0.0) -> ShaderMaterial:
	var mat := _shader(CARD, color, power)
	mat.set_shader_parameter("mode", mode)
	mat.set_shader_parameter("roll", roll)
	var quad: QuadMesh = _cached("quad", func() -> QuadMesh:
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		return q)
	var mi := _put(parent, quad, mat, Transform3D(Basis.from_scale(Vector3(size.x, size.y, 1.0)), at))
	mi.extra_cull_margin = maxf(size.x, size.y)
	_run(mi, mat, seconds, delay)
	return mat


static func star(parent: Node3D, at: Vector3, size: float, color: Color, seconds: float = 0.26, power: float = 1.0, delay: float = 0.0) -> void:
	_card(parent, at, Vector2(size * 1.5, size), 0.0, color, seconds, power, FxSettings.rng.randf_range(-0.5, 0.5), delay)


static func ring(parent: Node3D, at: Vector3, size: float, color: Color, seconds: float = 0.34, delay: float = 0.0) -> void:
	_card(parent, at, Vector2.ONE * size, 1.0, color, seconds, 0.8, 0.0, delay)


static func glow(parent: Node3D, at: Vector3, size: float, color: Color, seconds: float = 0.4, power: float = 1.0) -> void:
	_card(parent, at, Vector2.ONE * size, 2.0, color, seconds, power, 0.0)


## 図柄の幻影が大きく浮かぶ。
static func phantom(parent: Node3D, at: Vector3, size: float, tex: Texture2D, color: Color, seconds: float = 0.8, power: float = 1.0) -> void:
	_card(parent, at, Vector2.ONE * size, 3.0, color, seconds, power, 0.0).set_shader_parameter("tex", tex)


## 一瞬だけまわりを照らす光。
static func light(parent: Node3D, at: Vector3, color: Color, energy: float, reach: float, seconds: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	parent.add_child(l)
	l.global_position = at
	var tw := l.create_tween().set_ignore_time_scale(true)
	tw.tween_property(l, "light_energy", 0.0, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)


# ---------------------------------------------------------------- 粒

static func _cached(key: String, make: Callable) -> Variant:
	if not _cache.has(key):
		_cache[key] = make.call()
	return _cache[key]


## kind: 粒の種類。種類ごとに最初の材質を 1 つ残しておく。使う粒が無くなるとエンジンがシェーダーを捨て、
## 次に出す瞬間に作り直して画面が引っかかるため。
static func _emit(kind: String, parent: Node3D, at: Vector3, amount: int, life: float, pm: ParticleProcessMaterial, mesh: Mesh, explosive: float = 1.0) -> GPUParticles3D:
	_cached("keep_" + kind, func() -> ParticleProcessMaterial: return pm)
	var p := GPUParticles3D.new()
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = explosive
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.visibility_aabb = AABB(Vector3(-9, -3, -9), Vector3(18, 14, 18))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.get_tree().create_timer(life * 2.0 + 0.2, true, false, true).timeout.connect(p.queue_free)
	return p


static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p: Vector2 in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t


static func _ramp(colors: Array, offsets: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	g.offsets = PackedFloat32Array(offsets)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


## 飛ぶ向きに伸びる火花。direction へ spread 度の広がりで。
static func sparks(parent: Node3D, at: Vector3, direction: Vector3, amount: int, speed: float, color: Color, spread: float = 60.0, life: float = 0.45, size: float = 1.0) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.direction = direction
	pm.spread = spread
	pm.initial_velocity_min = speed * 0.25
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -7.0, 0)
	pm.damping_min = speed * 0.7
	pm.damping_max = speed * 1.3
	pm.scale_min = 0.4 * size
	pm.scale_max = 1.2 * size
	pm.lifetime_randomness = 0.5
	pm.particle_flag_align_y = true
	pm.scale_curve = _cached("spark_curve", func() -> CurveTexture: return _curve([Vector2(0, 1), Vector2(0.6, 0.6), Vector2(1, 0)]))
	pm.color_ramp = _ramp([color.lerp(Color.WHITE, 0.45), color, Color(color.r, color.g, color.b, 0.0)], [0.0, 0.35, 1.0])
	_emit("sparks", parent, at, amount, life, pm, _cached("spark_mesh", func() -> Mesh:
		# 縦に細長い 2 枚の板（どこから見ても線に見える）
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for s: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			for q: Array in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
				st.set_uv(Vector2(q[0] * 0.5 + 0.5, q[1]))
				st.add_vertex(s * float(q[0]) * 0.028 + Vector3(0, (float(q[1]) - 0.5) * 0.62, 0))
		var m := _add_material(SparkBurst3D._dot_texture())
		m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		st.set_material(m)
		return st.commit()))


static func _add_material(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.7, 1.7, 1.7)
	m.albedo_texture = tex
	m.disable_fog = true
	# カメラのすぐ前の粒は消す（大きな白い玉に見えないように）
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 0.8
	m.distance_fade_max_distance = 2.6
	return m


## ふわりと昇る光の粒。reach の円の中から。
static func motes(parent: Node3D, at: Vector3, reach: float, amount: int, color: Color, life: float = 1.1, rise: float = 2.0) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = reach
	pm.emission_ring_inner_radius = reach * 0.3
	pm.emission_ring_height = 0.2
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = rise * 0.5
	pm.initial_velocity_max = rise * 1.4
	pm.gravity = Vector3(0, 0.6, 0)
	pm.orbit_velocity_min = 0.0
	pm.scale_min = 0.4
	pm.scale_max = 1.3
	pm.lifetime_randomness = 0.4
	pm.color_ramp = _ramp([Color(color.r, color.g, color.b, 0.0), color, Color(color.r, color.g, color.b, 0.0)], [0.0, 0.2, 1.0])
	_emit("motes", parent, at, amount, life, pm, _dot_quad(0.075), 0.55)


static func _dot_quad(size: float) -> QuadMesh:
	return _cached("dot%.2f" % size, func() -> QuadMesh:
		var q := QuadMesh.new()
		q.size = Vector2.ONE * size
		q.material = _add_material(SparkBurst3D._dot_texture())
		return q)


## まわりから 1 点へ吸い込まれる光（溜め）。
static func gather(parent: Node3D, at: Vector3, reach: float, amount: int, color: Color, life: float = 0.5) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = reach
	pm.gravity = Vector3.ZERO
	pm.radial_velocity_min = -reach / life * 1.05
	pm.radial_velocity_max = -reach / life * 0.95
	pm.radial_velocity_curve = null
	pm.orbit_velocity_min = 0.0
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	pm.color_ramp = _ramp([Color(color.r, color.g, color.b, 0.0), color, color.lerp(Color.WHITE, 0.7)], [0.0, 0.35, 1.0])
	_emit("gather", parent, at, amount, life, pm, _dot_quad(0.065), 0.35)


## 土煙。床を這って広がる。
static func dust(parent: Node3D, at: Vector3, reach: float, amount: int, color: Color = Color(0.50, 0.46, 0.40), life: float = 1.0, up: float = 0.5) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = reach * 0.22
	pm.emission_ring_inner_radius = 0.0
	pm.emission_ring_height = 0.1
	pm.direction = Vector3.UP
	pm.spread = 30.0
	pm.initial_velocity_min = up * 0.4
	pm.initial_velocity_max = up * 1.6
	pm.radial_velocity_min = reach * 0.9
	pm.radial_velocity_max = reach * 2.2
	pm.gravity = Vector3(0, 0.35, 0)
	pm.damping_min = reach * 1.5
	pm.damping_max = reach * 2.6
	pm.angle_max = 360.0
	pm.angular_velocity_min = -50.0
	pm.angular_velocity_max = 50.0
	pm.scale_min = 0.6 + reach * 0.12
	pm.scale_max = 1.2 + reach * 0.30
	pm.scale_curve = _cached("dust_curve", func() -> CurveTexture: return _curve([Vector2(0, 0.35), Vector2(0.3, 0.8), Vector2(1, 1.25)]))
	pm.color_ramp = _ramp([Color(color.r, color.g, color.b, 0.0), Color(color.r, color.g, color.b, 0.42), Color(color.r, color.g, color.b, 0.0)], [0.0, 0.12, 1.0])
	pm.lifetime_randomness = 0.35
	_emit("dust", parent, at, amount, life, pm, _cached("dust_mesh", func() -> Mesh:
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = _smoke_texture()
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 0.5
		q.material = m
		return q), 0.95)


## もくもくした煙の形（手続きで作る）。
static func _smoke_texture() -> ImageTexture:
	if _smoke != null:
		return _smoke
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.045
	n.fractal_octaves = 4
	var img := Image.create_empty(96, 96, true, Image.FORMAT_RGBA8)
	for y in 96:
		for x in 96:
			var r := Vector2(x - 47.5, y - 47.5).length() / 47.5
			var v := n.get_noise_2d(x, y) * 0.5 + 0.5
			var a := smoothstep(0.98, 0.25, r + (v - 0.5) * 0.7)
			var lit := clampf(0.72 + (v - 0.5) * 0.9 - (y - 48) / 160.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(lit, lit, lit, a))
	img.generate_mipmaps()
	_smoke = ImageTexture.create_from_image(img)
	return _smoke


## 石の破片。はね上がって落ちる。
static func debris(parent: Node3D, at: Vector3, direction: Vector3, amount: int, speed: float, size: float = 0.2, life: float = 1.1, spread: float = 48.0) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.5
	pm.direction = direction
	pm.spread = spread
	pm.initial_velocity_min = speed * 0.45
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -13.0, 0)
	pm.particle_flag_rotate_y = false
	pm.angle_max = 360.0
	pm.angular_velocity_min = -500.0
	pm.angular_velocity_max = 500.0
	pm.scale_min = size * 0.35
	pm.scale_max = size * 1.3
	pm.scale_curve = _cached("rock_curve", func() -> CurveTexture: return _curve([Vector2(0, 1), Vector2(0.8, 1), Vector2(1, 0)]))
	_emit("debris", parent, at, amount, life, pm, _rock_mesh())


static func _rock_mesh() -> ArrayMesh:
	if _rock == null:
		_rock = _build_rock(0.5, 0.5, 3)
	return _rock


## いびつな多面体の石。
static func _build_rock(width: float, height: float, seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var rings: Array = []
	for k in 4:
		var y: float = [-0.5, -0.18, 0.2, 0.5][k]
		var r: float = [0.55, 1.0, 0.8, 0.22][k]
		var ring_pts: Array[Vector3] = []
		for i in 6:
			var a := TAU * i / 6.0 + k * 0.4
			ring_pts.append(Vector3(cos(a) * r * width * rng.randf_range(0.75, 1.15), y * height * 2.0 * rng.randf_range(0.9, 1.1), sin(a) * r * width * rng.randf_range(0.75, 1.15)))
		rings.append(ring_pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for k in 3:
		for i in 6:
			var j := (i + 1) % 6
			for v: Vector3 in [rings[k][i], rings[k][j], rings[k + 1][j], rings[k][i], rings[k + 1][j], rings[k + 1][i]]:
				st.add_vertex(v)
	for i in range(1, 5):
		for v: Vector3 in [rings[3][0], rings[3][i], rings[3][i + 1]]:
			st.add_vertex(v)
	st.generate_normals()
	st.set_material(RuinProps.stone(Color(0.40, 0.44, 0.45), 0.5, false))
	return st.commit()


# ---------------------------------------------------------------- 床と柱

static func crack(parent: Node3D, at: Vector3, size: float, color: Color, seconds: float = 2.2) -> void:
	var mat := _shader(CRACK, color, 1.0)
	var plane: PlaneMesh = _cached("plane", func() -> PlaneMesh:
		var p := PlaneMesh.new()
		p.size = Vector2.ONE * 2.0
		return p)
	var y := parent.global_position.y + 0.035 + FxSettings.rng.randf() * 0.01
	var b := Basis(Vector3.UP, FxSettings.rng.randf() * TAU).scaled(Vector3(size, 1.0, size))
	_run(_put(parent, plane, mat, Transform3D(b, Vector3(at.x, y, at.z))), mat, seconds)


## 立ちのぼる気や炎。height の高さまで吹き上がる。
static func column(parent: Node3D, at: Vector3, radius: float, height: float, color: Color, seconds: float = 0.9, power: float = 1.0, delay: float = 0.0) -> void:
	if _tube == null:
		_tube = CylinderMesh.new()
		_tube.top_radius = 1.25
		_tube.bottom_radius = 0.9
		_tube.height = 1.0
		_tube.radial_segments = 28
		_tube.rings = 1
		_tube.cap_top = false
		_tube.cap_bottom = false
	var mat := _shader(COLUMN, color, power)
	var base := Vector3(at.x, parent.global_position.y + height * 0.5, at.z)
	var mi := _put(parent, _tube, mat, Transform3D(Basis.from_scale(Vector3(radius, height, radius)), base))
	_run(mi, mat, seconds, delay)


## 床から突き上がる岩の柱。
static func pillars(parent: Node3D, at: Vector3, count: int, reach: float, height: float) -> void:
	var cam := parent.get_viewport().get_camera_3d()
	var eye := cam.global_position - at if cam != null else Vector3.BACK
	for i in count:
		var a := TAU * i / count + FxSettings.rng.randf_range(-0.3, 0.3)
		if Vector2(cos(a), sin(a)).dot(Vector2(eye.x, eye.z).normalized()) > 0.55:
			continue   # カメラとの間には出さない（敵が隠れる）
		var d := reach * FxSettings.rng.randf_range(0.65, 1.1)
		var h := height * FxSettings.rng.randf_range(0.55, 1.15)
		var mi := MeshInstance3D.new()
		mi.mesh = _cached("pillar%d" % (i % 3), func() -> ArrayMesh: return _build_rock(0.42, 0.5, 11 + i % 3))
		parent.add_child(mi)
		var foot := Vector3(at.x + cos(a) * d, parent.global_position.y, at.z + sin(a) * d)
		var lean := Basis(Vector3(-sin(a), 0, cos(a)), -0.42) * Basis(Vector3.UP, a * 3.0)
		mi.global_transform = Transform3D(lean.scaled_local(Vector3(1.0, h, 1.0)), foot - Vector3(0, h * 0.7, 0))
		var tw := mi.create_tween().set_ignore_time_scale(true)
		tw.tween_interval(0.02 * i)
		tw.tween_property(mi, "global_position", foot + Vector3(0, h * 0.22, 0), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.75)
		tw.tween_property(mi, "global_position", foot - Vector3(0, h * 0.8, 0), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)


# ---------------------------------------------------------------- 雷

## 折れ曲がる稲妻。from から to へ。何度か形を変えてまたたく。
static func bolt(parent: Node3D, from: Vector3, to: Vector3, width: float, color: Color, seconds: float = 0.34, branches: int = 4, delay: float = 0.0, power: float = 1.0) -> void:
	var mat := _shader(BOLT, color, power)
	var mi := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 30.0
	parent.add_child(mi)
	var a := mi.to_local(from)
	var b := mi.to_local(to)
	var flicks := 5
	var tw := mi.create_tween().set_ignore_time_scale(true)
	if delay > 0.0:
		tw.tween_interval(delay)
	for i in flicks:
		tw.tween_callback(func() -> void:
			var cam := mi.get_viewport().get_camera_3d()
			var eye := mi.to_local(cam.global_position) if cam != null else Vector3(0, 0, 10)
			mesh.clear_surfaces()
			mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			var fade: float = [1.0, 0.55, 1.0, 0.7, 0.35][i]
			_jag(mesh, a, b, width * (1.0 if i < 3 else 0.6), eye, fade, branches)
			mesh.surface_end())
		tw.tween_interval(seconds / flicks)
	tw.tween_callback(mi.queue_free)


static func _jag(mesh: ImmediateMesh, a: Vector3, b: Vector3, width: float, eye: Vector3, alpha: float, branches: int) -> void:
	var rng := FxSettings.rng
	var pts: Array[Vector3] = [a, b]
	var sway := a.distance_to(b) * 0.13
	while pts.size() < 18:
		var next: Array[Vector3] = []
		for i in pts.size() - 1:
			next.append(pts[i])
			next.append((pts[i] + pts[i + 1]) * 0.5 + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.5, 0.5), rng.randf_range(-1, 1)) * sway)
		next.append(pts.back())
		pts = next
		sway *= 0.52
	for i in pts.size() - 1:
		var w0 := width
		var w1 := width
		var side0 := (pts[i + 1] - pts[i]).cross(eye - pts[i]).normalized()
		for q: Array in [[pts[i], -1, w0], [pts[i], 1, w0], [pts[i + 1], 1, w1], [pts[i], -1, w0], [pts[i + 1], 1, w1], [pts[i + 1], -1, w1]]:
			mesh.surface_set_color(Color(1, 1, 1, alpha))
			mesh.surface_set_uv(Vector2(float(q[1]) * 0.5 + 0.5, 0.0))
			mesh.surface_add_vertex((q[0] as Vector3) + side0 * float(q[1]) * float(q[2]))
	for k in branches:
		var i := rng.randi_range(2, pts.size() - 4)
		var dir := (b - a).normalized().lerp(Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.3), rng.randf_range(-1, 1)), 0.62)
		_jag(mesh, pts[i], pts[i] + dir * a.distance_to(b) * rng.randf_range(0.14, 0.34), width * 0.45, eye, alpha * 0.7, 0)


## 体の表面を走る放電。
static func arcs(parent: Node3D, center: Vector3, reach: float, count: int, color: Color, seconds: float = 0.6) -> void:
	var rng := FxSettings.rng
	for i in count:
		var a := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-0.6, 1)).normalized() * reach
		var b := a.rotated(Vector3(rng.randf(), 1, rng.randf()).normalized(), rng.randf_range(0.6, 1.3)) * rng.randf_range(0.8, 1.15)
		bolt(parent, center + a, center + b, 0.09, color, 0.16, 1, seconds * i / count)
