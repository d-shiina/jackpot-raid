class_name UltimateFx
extends RefCounted
## 必殺技（天翔斬・メテオ）と魔法使いの通常攻撃の VFX。部品は BattleVfx、専用のものはここ。出して、終わると自分で消える。見た目だけ。

const SIGIL := preload("res://shaders/battle/star_sigil.gdshader")
const ROCK := preload("res://shaders/battle/meteor_rock.gdshader")
const TAIL := preload("res://shaders/battle/meteor_tail.gdshader")
const FIRE := Color(1.0, 0.44, 0.12)
const STAR := Color(0.36, 0.62, 1.0)

static var _rock: ArrayMesh
static var _cone: CylinderMesh


# ---------------------------------------------------------------- 魔法陣

## 専用の魔法陣。up: 陣の面の向き。seconds のうち draw の割合で描き上がり、最後に消える。
static func sigil(parent: Node3D, at: Vector3, size: float, color: Color, seconds: float, up: Vector3 = Vector3.UP, draw: float = 0.45) -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * size * 2.0
	mi.mesh = plane
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = SIGIL
	mat.set_shader_parameter("tint", BattleVfx._v(color))
	mat.set_shader_parameter("draw_time", draw)
	mi.material_override = mat
	parent.add_child(mi)
	mi.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up.normalized())), at)
	var tw := mi.create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, maxf(seconds, 0.05))
	tw.tween_callback(mi.queue_free)


# ---------------------------------------------------------------- 隕石

## 隕石が from から to へ落ちる。seconds 後に消える（着弾は impact）。
static func meteor(parent: Node3D, from: Vector3, to: Vector3, size: float, seconds: float) -> void:
	var dir := (to - from).normalized()
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = from
	if _rock == null:
		_rock = BattleVfx._build_rock(0.5, 0.42, 29)
	var body := MeshInstance3D.new()
	body.mesh = _rock
	var rm := ShaderMaterial.new()
	rm.shader = ROCK
	rm.set_shader_parameter("fall", dir)
	body.material_override = rm
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.scale = Vector3.ONE * size
	root.add_child(body)
	if _cone == null:
		_cone = CylinderMesh.new()
		_cone.top_radius = 0.10
		_cone.bottom_radius = 0.56
		_cone.height = 1.0
		_cone.radial_segments = 24
		_cone.rings = 1
		_cone.cap_top = false
		_cone.cap_bottom = false
	for k in 2:
		var tail := MeshInstance3D.new()
		tail.mesh = _cone
		var tm := ShaderMaterial.new()
		tm.shader = TAIL
		tm.set_shader_parameter("power", 1.0 if k == 0 else 0.7)
		tail.material_override = tm
		tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var length := size * (3.6 + 2.2 * k)
		var wide := size * (1.0 + 0.5 * k)
		root.add_child(tail)
		tail.transform = Transform3D(Basis(Quaternion(Vector3.UP, -dir)) * Basis.from_scale(Vector3(wide, length, wide)), -dir * length * 0.5)
	var glow := OmniLight3D.new()
	glow.light_color = FIRE
	glow.light_energy = 3.2
	glow.omni_range = 15.0
	root.add_child(glow)
	var tw := root.create_tween().set_ignore_time_scale(true)
	tw.tween_property(root, "global_position", to, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(body, "rotation", Vector3(2.6, 1.4, 0.8), seconds)
	tw.tween_interval(0.12)   # 着弾の光に包まれるまで残す（先に消えると、何も無い瞬間が見える）
	tw.tween_callback(root.queue_free)


## 小さな星のかけらが、まわりへ散って落ちる。
static func shards(parent: Node3D, at: Vector3, count: int, reach: float, seconds: float) -> void:
	var rng := FxSettings.rng
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.3, 0.3)
		var to := at + Vector3(cos(a), 0, sin(a)) * reach * rng.randf_range(0.6, 1.1)
		meteor(parent, to + Vector3(rng.randf_range(2, 4), rng.randf_range(9, 13), rng.randf_range(-4, -1)), to, rng.randf_range(0.35, 0.65), seconds * rng.randf_range(0.7, 1.0))


## 着弾: 火球 → 火柱 → 地割れ → 三重の衝撃波 → 岩と煙。
## soft: 仲間の短い版。何人ぶんも重なるので、閃光を弱めて白飛びを防ぐ。
static func impact(parent: Node3D, foot: Vector3, height: float, soft: bool = false) -> void:
	var at := foot + Vector3(0, height * 0.4, 0)
	BattleVfx.star(parent, at, 8.0, FIRE, 0.42, 0.9)
	if not soft:
		BattleVfx.star(parent, at, 6.5, Color(1.0, 0.85, 0.6), 0.28, 1.0, 0.06)
	BattleVfx.glow(parent, at, 7.0 if soft else 12.0, FIRE, 0.8, 0.4 if soft else 1.0)
	BattleVfx.ring(parent, at, 11.0, FIRE, 0.5)
	BattleVfx.ring(parent, at, 16.0, STAR, 0.8, 0.12)
	for i in 3:
		BattleVfx.column(parent, foot, 1.5 + 1.1 * i, 10.0 - 2.4 * i, [Color(1.0, 0.72, 0.32), FIRE, Color(0.85, 0.22, 0.10)][i], 1.3 + 0.15 * i, 1.0, 0.04 * i)
		BattleVfx.sparks(parent, at, Vector3.UP, 70, 16.0 - 2.0 * i, [Color(1.0, 0.8, 0.4), FIRE, STAR][i], 82.0, 1.0)
		BattleRing3D.shockwave(parent, foot, 5.0 + 3.4 * i, FIRE if i < 2 else STAR, 0.55 + 0.2 * i)
	BattleVfx.crack(parent, foot, 7.4, FIRE, 3.4)
	BattleVfx.pillars(parent, foot, 12, 3.8, 2.1)
	BattleVfx.debris(parent, foot + Vector3(0, 0.4, 0), Vector3.UP, 90, 14.0, 0.36, 1.7, 65.0)
	BattleVfx.dust(parent, foot, 5.2, 52, Color(0.42, 0.34, 0.30), 1.9, 1.1)
	BattleVfx.motes(parent, foot, 4.4, 80, FIRE, 2.0, 3.0)
	BattleVfx.light(parent, at + Vector3(0, 2.0, 2.0), FIRE, 5.0 if soft else 14.0, 20.0, 0.9)


# ---------------------------------------------------------------- 天翔斬

static func leap(parent: Node3D, foot: Vector3, color: Color) -> void:
	BattleVfx.crack(parent, foot, 2.6, color, 1.6)
	BattleVfx.dust(parent, foot, 2.0, 28)
	BattleVfx.debris(parent, foot + Vector3(0, 0.1, 0), Vector3.UP, 20, 6.5, 0.2)
	BattleVfx.column(parent, foot, 0.8, 7.0, color, 0.8)
	BattleVfx.sparks(parent, foot, Vector3.UP, 60, 13.0, color, 14.0, 0.7)
	BattleRing3D.shockwave(parent, foot, 3.6, color, 0.45)


## 空中の 1 太刀。i ごとに傾きを変える。
static func air_cut(parent: Node3D, at: Vector3, facing: Vector3, right: Vector3, color: Color, i: int) -> void:
	var roll: float = [40.0, -42.0, 76.0, 4.0, -66.0, 58.0, -20.0, 108.0][i % 8]
	BattleVfx.slash(parent, at - facing * 2.3, facing, 3.2 + 0.15 * i, roll, color, 0.42)
	BattleVfx.slash(parent, at - facing * 2.0, facing, 2.4, roll + 8.0, color.lerp(Color.WHITE, 0.4), 0.28, 0.7, 0.03)
	BattleVfx.star(parent, at, 3.0, color, 0.20)
	var side := right.rotated(facing, -deg_to_rad(roll))
	BattleVfx.sparks(parent, at, side, 26, 14.0, color, 12.0, 0.38)
	BattleVfx.sparks(parent, at, -side, 16, 10.0, color, 16.0, 0.34)
	BattleVfx.light(parent, at - facing, color, 5.0, 8.0, 0.25)


## 締めの急降下: 天から地まで届く光の縦一閃。
static func sky_split(parent: Node3D, foot: Vector3, at: Vector3, facing: Vector3, color: Color) -> void:
	BattleVfx.slash(parent, at - facing * 3.0 + Vector3(0, 0.6, 0), facing, 5.4, 88.0, color, 0.55)
	BattleVfx.slash(parent, at - facing * 2.7 + Vector3(0, 0.6, 0), facing, 4.2, 94.0, color.lerp(Color.WHITE, 0.4), 0.38, 0.9, 0.04)
	BattleVfx.star(parent, at, 8.5, color, 0.40, 1.1)
	BattleVfx.glow(parent, at, 8.0, color, 0.6)
	BattleVfx.ring(parent, at, 11.0, color, 0.6)
	for i in 3:
		BattleVfx.column(parent, foot + facing * (1.5 * i - 1.0), 1.0 + 0.3 * i, 9.0 - 1.6 * i, color.lerp(Color.WHITE, 0.15 * i), 1.0, 1.0, 0.06 * i)
		BattleVfx.crack(parent, foot + facing * (1.8 * i - 1.4), 3.6 - 0.5 * i, color, 2.8)
		BattleRing3D.shockwave(parent, foot, 4.4 + 2.6 * i, color, 0.5 + 0.15 * i)
	BattleVfx.sparks(parent, at, Vector3.UP, 90, 15.0, color, 75.0, 0.9)
	BattleVfx.debris(parent, foot + Vector3(0, 0.3, 0), Vector3.UP, 60, 12.0, 0.30, 1.4, 55.0)
	BattleVfx.dust(parent, foot, 4.2, 42, Color(0.48, 0.46, 0.42), 1.5, 0.9)
	BattleVfx.light(parent, at + Vector3(0, 1.2, 0) - facing * 1.5, color, 14.0, 17.0, 0.7)


# ---------------------------------------------------------------- 魔法使いの通常攻撃

## 杖の先から飛ぶ星の弾。seconds で to に届く。
static func shot(parent: Node3D, from: Vector3, to: Vector3, color: Color, seconds: float, size: float = 1.0) -> void:
	var orb := Node3D.new()
	parent.add_child(orb)
	orb.global_position = from
	for k in 2:
		var card := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size * (0.9 if k == 0 else 0.45)
		card.mesh = quad
		var m := BattleVfx._add_material(BattleVfx._cached("star_dot", func() -> GradientTexture2D:
			var g := GradientTexture2D.new()
			g.fill = GradientTexture2D.FILL_RADIAL
			g.fill_from = Vector2(0.5, 0.5)
			g.fill_to = Vector2(1.0, 0.5)
			g.gradient = Gradient.new()
			g.gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
			g.gradient.colors = PackedColorArray([Color.WHITE, Color(0.55, 0.55, 0.55), Color(0, 0, 0)])
			return g)).duplicate() as StandardMaterial3D
		m.albedo_color = color if k == 0 else color.lerp(Color.WHITE, 0.7)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		card.material_override = m
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		orb.add_child(card)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 2.4
	light.omni_range = 4.0
	orb.add_child(light)
	var arc := (to - from).cross(Vector3.UP).normalized() * FxSettings.rng.randf_range(-0.9, 0.9) + Vector3(0, FxSettings.rng.randf_range(0.2, 0.8), 0)
	var step := [0]
	var tw := orb.create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(t: float) -> void:
		orb.global_position = from.lerp(to, t) + arc * sin(PI * t)
		step[0] += 1
		if step[0] % 2 == 0:
			BattleVfx.sparks(parent, orb.global_position, from - to, 5, 2.0, color, 40.0, 0.35, 0.8), 0.0, 1.0, seconds)
	tw.tween_callback(orb.queue_free)


static func cast_flash(parent: Node3D, tip: Vector3, color: Color) -> void:
	BattleVfx.star(parent, tip, 1.8, color, 0.2)
	BattleVfx.glow(parent, tip, 1.5, color, 0.3)
	BattleVfx.sparks(parent, tip, Vector3.UP, 12, 4.0, color, 80.0, 0.3)


## 星の弾が弾ける。
static func shot_hit(parent: Node3D, at: Vector3, foot: Vector3, color: Color, power: float) -> void:
	BattleVfx.star(parent, at, 2.8 + 2.4 * power, color, 0.28)
	BattleVfx.glow(parent, at, 3.0 + 2.0 * power, color, 0.4, 0.8)
	BattleVfx.ring(parent, at, 3.6 + 2.0 * power, color, 0.36)
	BattleVfx.sparks(parent, at, Vector3.UP, 34 + int(30 * power), 10.0, color, 110.0, 0.5)
	BattleVfx.motes(parent, at - Vector3(0, 0.8, 0), 1.2, 18, color, 0.8, 1.6)
	BattleVfx.light(parent, at + Vector3(0, 0.4, 1.0), color, 4.0 + 3.0 * power, 8.0, 0.35)
	if power > 0.55:
		BattleRing3D.shockwave(parent, foot, 3.0 + 1.6 * power, color, 0.45)
		BattleVfx.debris(parent, foot + Vector3(0, 0.2, 0), Vector3.UP, 14, 6.5, 0.18)
