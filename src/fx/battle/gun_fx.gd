class_name GunFx
extends RefCounted
## 銃の見た目の部品（発射炎・曳光弾・薬莢・着弾）。部品は BattleVfx を使う。

const FLASH := Color(1.0, 0.72, 0.30)
const BRASS := Color(0.86, 0.60, 0.22)


## 銃口の炎と煙。along: 撃つ向き、right: 薬莢の飛ぶ向き。
static func muzzle(parent: Node3D, at: Vector3, along: Vector3, right: Vector3, power: float = 1.0) -> void:
	BattleVfx.star(parent, at + along * 0.12, 1.1 + 0.6 * power, FLASH, 0.07)
	BattleVfx.glow(parent, at + along * 0.10, 0.9 + 0.5 * power, FLASH, 0.10)
	BattleVfx.sparks(parent, at, along, 7 + int(6 * power), 13.0, FLASH, 12.0, 0.16, 0.7)
	BattleVfx.light(parent, at + along * 0.3, FLASH, 0.9 + 0.7 * power, 3.5, 0.08)
	shell(parent, at - along * 0.75, right)


## 曳光弾。from から to へ seconds で飛ぶ細い光の筋。
static func tracer(parent: Node3D, from: Vector3, to: Vector3, color: Color, seconds: float, size: float = 1.0) -> void:
	var way := to - from
	if way.length() < 0.05:
		return
	var length := minf(1.7, way.length() * 0.5)
	var mi := MeshInstance3D.new()
	mi.mesh = BattleVfx._cached("tracer", func() -> CylinderMesh:
		var c := CylinderMesh.new()
		c.top_radius = 0.030
		c.bottom_radius = 0.006
		c.height = 1.0
		c.radial_segments = 8
		c.rings = 1
		return c)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color.lerp(Color(1.0, 0.95, 0.80), 0.55)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var dir := way.normalized()
	mi.global_basis = Basis(Quaternion(Vector3.UP, dir)).scaled_local(Vector3(size, length, size))
	mi.global_position = from + dir * length * 0.5
	var tw := mi.create_tween().set_ignore_time_scale(true)
	tw.tween_property(mi, "global_position", to - dir * length * 0.5, seconds)
	tw.tween_callback(mi.queue_free)


## 薬莢が 1 つ、横へ跳ねて落ちる。
static func shell(parent: Node3D, at: Vector3, right: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = BattleVfx._cached("shell", func() -> CylinderMesh:
		var c := CylinderMesh.new()
		c.top_radius = 0.013
		c.bottom_radius = 0.017
		c.height = 0.085
		c.radial_segments = 10
		c.rings = 1
		var brass := StandardMaterial3D.new()
		brass.albedo_color = BRASS
		brass.metallic = 0.8
		brass.roughness = 0.3
		c.material = brass
		return c)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = at
	var rng := FxSettings.rng
	var speed := right.normalized() * rng.randf_range(1.3, 2.1) + Vector3(0, rng.randf_range(1.8, 2.7), 0)
	var spin := Vector3(rng.randf_range(-14, 14), rng.randf_range(-14, 14), rng.randf_range(-14, 14))
	var tw := mi.create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(t: float) -> void:
		mi.global_position = at + speed * t + Vector3(0, -4.9 * t * t, 0)
		mi.rotation = spin * t, 0.0, 0.75, 0.75)
	tw.tween_callback(mi.queue_free)


## 着弾: 短い火花と欠けら。
static func hit(parent: Node3D, at: Vector3, back: Vector3, color: Color, power: float) -> void:
	BattleVfx.star(parent, at, 1.3 + 1.6 * power, color.lerp(FLASH, 0.4), 0.13)
	BattleVfx.sparks(parent, at, back + Vector3(0, 0.4, 0), 12 + int(16 * power), 10.0, color.lerp(FLASH, 0.35), 45.0, 0.34)
	BattleVfx.ring(parent, at, 1.4 + 1.8 * power, color, 0.20)
	if power > 0.5:
		BattleVfx.debris(parent, at, back + Vector3(0, 0.6, 0), 8, 6.0, 0.13, 0.8)
