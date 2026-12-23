class_name AfEnchantFx
extends Node3D
## 部位の強化（+1 / +2 / +3）と、全部位 +3 のエンチャント覚醒を、部品の表面の光で見せる。見た目だけで、結果には関わらない。

const SHEEN := preload("res://shaders/af_enchant.gdshader")
const AURA := preload("res://shaders/af_aura.gdshader")
const RUNNING := 0.45                     # リールの回転中の明るさ（目押しの邪魔をしない）

var running := false
var _slots: Dictionary = {}               # 部位 → { mats, sparks, level, shown, burst }
var _skins: Array[Array] = []             # [重ねる板, もとの部品]
var _calm := 1.0


## parts: [{ node, gain, aura }]。gain は表面の光の強さ、aura は輪郭の炎の大きさ（0 なら無し）。
func bind(slot: StringName, parts: Array, tint: Color, sparks_at: Array[Vector3]) -> void:
	var mats: Array[ShaderMaterial] = []
	for p: Dictionary in parts:
		var m := ShaderMaterial.new()
		m.shader = SHEEN
		m.set_shader_parameter("gain", p.gain)
		for k: String in ["hole_a", "hole_b", "flat_xy"]:
			if p.has(k):
				m.set_shader_parameter(k, p[k])
		mats.append(m)
		if p.aura > 0.0:
			var a := ShaderMaterial.new()
			a.shader = AURA
			a.set_shader_parameter("size", p.aura)
			for k: String in ["hole_a", "hole_b", "flat_xy"]:
				if p.has(k):
					a.set_shader_parameter(k, p[k])
			if p.has("aura_hole"):                    # 操作台の炎は、ボタンの文字の前を横切らせない
				a.set_shader_parameter("hole_b", p.aura_hole)
			m.next_pass = a
			mats.append(a)
		# 部品の material_overlay は RUSH の昇格が使うので、同じ形を重ねて描く
		var host: MeshInstance3D = p.node
		var skin := MeshInstance3D.new()
		skin.name = "Enchant"
		skin.material_override = m
		skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		skin.layers = host.layers
		host.add_child(skin)
		_skins.append([skin, host])
	for m in mats:
		m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	var sparks: Array[CPUParticles3D] = []
	for at in sparks_at:
		sparks.append(_sparks(at, tint))
	_slots[slot] = {"mats": mats, "sparks": sparks, "level": 0, "shown": 0.0, "burst": 0.0}


## 0〜3 が強化値、4 がエンチャント覚醒。
func set_level(slot: StringName, level: int, now := false) -> void:
	var s: Dictionary = _slots[slot]
	if level > s.level and not now:
		s.burst = 1.0
	s.level = level
	if now:
		s.shown = float(level)
	for p: CPUParticles3D in s.sparks:
		p.emitting = level >= 2
		p.visible = level >= 2
		p.amount = 6 if level < 3 else 14


func _process(delta: float) -> void:
	var cab := get_parent().get_parent() as Cabinet3D
	if cab != null and cab.machine != null:
		running = cab.machine.state != SlotMachine.State.IDLE
	_calm = move_toward(_calm, RUNNING if running else 1.0, delta * 4.0)
	for pair in _skins:
		if pair[0].mesh != pair[1].mesh:
			pair[0].mesh = pair[1].mesh
	for s: Dictionary in _slots.values():
		s.shown = move_toward(s.shown, float(s.level), delta * 1.6)
		s.burst = move_toward(s.burst, 0.0, delta * 1.5)
		for m: ShaderMaterial in s.mats:
			m.set_shader_parameter("level", s.shown)
			m.set_shader_parameter("burst", s.burst * s.burst)
			m.set_shader_parameter("calm", _calm)


func _sparks(at: Vector3, tint: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.022, 0.050)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft()
	q.material = m
	p.mesh = q
	p.position = at
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX      # 部品の奥側からだけ立てる（文字の前を通さない）
	p.emission_box_extents = Vector3(0.15, 0.02, 0.015)
	p.position = at + Vector3(0, 0.05, -0.17)
	p.direction = Vector3.UP
	p.spread = 8.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.06
	p.initial_velocity_max = 0.16
	p.lifetime = 1.4
	p.preprocess = 1.4
	var g := Gradient.new()
	g.set_color(0, Color(tint.lerp(Color.WHITE, 0.6), 0.0))
	g.set_color(1, Color(tint, 0.0))
	g.add_point(0.2, Color(tint.lerp(Color.WHITE, 0.5), 0.9))
	p.color_ramp = g
	add_child(p)
	return p


static func _soft() -> ImageTexture:
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var a := clampf(1.0 - Vector2(x - 15.5, y - 15.5).length() / 15.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)
