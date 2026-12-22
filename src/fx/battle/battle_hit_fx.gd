class_name BattleHitFx
extends Node
## 技ごとの VFX の組み合わせ（溜め・振り・着弾・余韻）。部品は BattleVfx。BattlePresenter が拍に合わせて呼ぶ。見た目だけ。

const RAINBOW: Array[Color] = [Color(1.0, 0.36, 0.40), Color(1.0, 0.70, 0.30), Color(1.0, 0.95, 0.45), Color(0.45, 1.0, 0.60), Color(0.40, 0.80, 1.0), Color(0.75, 0.52, 1.0)]
## 振りの傾き（度）。動きの名前ごと。
const ROLL := {&"slash_a": 52.0, &"slash_b": -14.0, &"slash_c": 88.0, &"thrust": 20.0, &"iai_cut": -36.0}

var field: BattleField3D
var camera: Camera3D
var screen: ScreenImpact
var trail: WeaponTrail3D


func setup(p_field: BattleField3D, p_camera: Camera3D) -> void:
	field = p_field
	camera = p_camera
	screen = ScreenImpact.new()
	add_child(screen)
	trail = WeaponTrail3D.new()
	field.add_child(trail)


func _root() -> Node3D:
	return field.fx_layer


func ally_foot() -> Vector3:
	return field.to_global(Vector3(field.ally.position.x, 0.0, field.ally.position.z))


func enemy_foot() -> Vector3:
	var p := field.enemy_center()
	return Vector3(p.x, field.global_position.y, p.z)


## 味方から敵への水平な向き。
func forward() -> Vector3:
	var d := enemy_foot() - ally_foot()
	return d.normalized() if d.length() > 0.1 else Vector3.FORWARD


## 敵の体の手前の面（着弾点）。
func contact_point(height: float = 0.0) -> Vector3:
	return field.enemy_center() - forward() * 1.0 + Vector3(0, height, 0)


func weapon_tip() -> Vector3:
	return field.weapon.global_transform * Vector3(0, 0.6, 0) if is_instance_valid(field.weapon) else field.ally_center()


func _punch(at: Vector3, power: float, lines: float, color: Color, seconds: float = 0.24) -> void:
	if not camera.is_position_behind(at):
		screen.punch(camera.unproject_position(at), power, lines, color.lerp(Color.WHITE, 0.6), seconds)


# ---------------------------------------------------------------- 駆け込みと溜め

## 踏み切り: 足元の土煙と、後ろへ流れる光。
func dash(color: Color) -> void:
	var at := ally_foot()
	BattleVfx.dust(_root(), at, 1.0, 16, Color(0.52, 0.47, 0.40), 0.7, 0.4)
	BattleVfx.sparks(_root(), at + Vector3(0, 0.5, 0), -forward() + Vector3(0, 0.25, 0), 22, 7.0, color, 16.0, 0.35, 0.8)
	BattleVfx.ring(_root(), at + Vector3(0, 0.8, 0), 2.2, color, 0.28)


## 力を溜める: 足元の魔法陣、立ちのぼる気、吸い込まれる光。level 1〜3。
func charge(color: Color, level: int, seconds: float) -> void:
	var at := ally_foot()
	BattleRing3D.circle(_root(), at, 1.3 + 0.4 * level, color, seconds + 0.5)
	BattleVfx.column(_root(), at, 0.65 + 0.12 * level, 2.4 + 0.8 * level, color, seconds + 0.35, 0.65 + 0.15 * level)
	BattleVfx.gather(_root(), field.ally_center() + Vector3(0, 0.2, 0), 2.6, 40 + 30 * level, color, minf(seconds, 0.6))
	BattleVfx.motes(_root(), at, 1.4, 20 + 14 * level, color, seconds + 0.5, 2.4)
	BattleVfx.light(_root(), field.ally_center() + Vector3(0, 0.4, 0.8), color, 2.2 + 0.6 * level, 6.0, seconds + 0.4)


# ---------------------------------------------------------------- 斬撃

## 剣の 1 振り。振りの弧と、当たった瞬間。
func slash(move: StringName, color: Color, power: float, last: bool) -> void:
	var f := forward()
	var at := contact_point(0.1)
	var radius := 2.5 + 1.5 * power + (0.6 if last else 0.0)
	var roll: float = ROLL.get(move, 30.0)
	var heavy := move == &"slash_c"
	BattleVfx.slash(_root(), at - f * radius * 0.80, f, radius, roll, color, 0.44 if heavy else 0.36)
	BattleVfx.slash(_root(), at - f * radius * 0.72, f, radius * 0.74, roll + 7.0, color.lerp(Color.WHITE, 0.35), 0.28, 0.7, 0.03)
	cut(at, roll, color, power, last)
	if heavy:
		BattleVfx.crack(_root(), at - f * 0.4, 2.2 + 1.6 * power, color, 1.8)
		BattleVfx.dust(_root(), at, 1.7 + power, 22)
		BattleVfx.debris(_root(), Vector3(at.x, field.global_position.y + 0.2, at.z), Vector3.UP, 16 + int(14 * power), 7.5, 0.24)
		BattleRing3D.shockwave(_root(), at, 3.0 + 2.0 * power, color, 0.5)


## 刃が当たったところ: 星・切り口に沿った火花・敵の破片。
func cut(at: Vector3, roll: float, color: Color, power: float, last: bool) -> void:
	var side := camera.global_basis.x.rotated(forward(), -deg_to_rad(roll))
	BattleVfx.star(_root(), at, 2.4 + 2.4 * power + (1.0 if last else 0.0), color, 0.24)
	BattleVfx.glow(_root(), at, 2.6 + 2.0 * power, color, 0.34, 0.75)
	BattleVfx.sparks(_root(), at, side, 26 + int(26 * power), 13.0, color, 14.0, 0.42)
	BattleVfx.sparks(_root(), at, -side, 14 + int(14 * power), 9.0, color, 18.0, 0.36)
	BattleVfx.sparks(_root(), at, -forward() + Vector3(0, 0.5, 0), 16, 7.0, Color(1.0, 0.78, 0.42), 55.0, 0.6, 0.8)
	BattleVfx.debris(_root(), at, -forward() + Vector3(0, 0.7, 0), 6 + int(8 * power), 5.5, 0.16)
	BattleVfx.light(_root(), at - forward() * 0.8, color, 3.0 + 3.0 * power, 7.0, 0.3)
	_punch(at, 0.45 + 0.55 * power + (0.25 if last else 0.0), 0.35 if last else 0.0, color)


# ---------------------------------------------------------------- 雷

## 掲げた剣に雷が集まる。
func call_thunder(color: Color) -> void:
	charge(color, 2, 0.5)
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		BattleVfx.bolt(_root(), weapon_tip() + Vector3(cos(a) * 2.6, 4.2, sin(a) * 1.6), weapon_tip(), 0.10, color, 0.2, 2, 0.05 + 0.07 * i)
	BattleVfx.glow(_root(), weapon_tip(), 1.8, color, 0.5)
	BattleRing3D.circle(_root(), enemy_foot(), 2.9, color, 1.1)


## 落雷。count 本。最後の 1 本が太い。
func thunder(color: Color, power: float, first: bool) -> void:
	var foot := enemy_foot()
	var rng := FxSettings.rng
	var sky := foot + Vector3(rng.randf_range(-1.6, 1.6), 12.0, rng.randf_range(-1.6, 0.6))
	BattleVfx.bolt(_root(), sky, foot, 0.42 + 0.26 * power, color, 0.42, 5)
	for i in 2 + int(2 * power):
		var a := rng.randf() * TAU
		var side := foot + Vector3(cos(a), 0, sin(a)) * rng.randf_range(1.6, 3.4)
		BattleVfx.bolt(_root(), side + Vector3(rng.randf_range(-1, 1), 11.0, rng.randf_range(-1, 1)), side, 0.20, color, 0.24, 2, 0.05 + 0.06 * i)
		BattleVfx.crack(_root(), side, 0.8, color, 1.2)
	var at := contact_point()
	BattleVfx.star(_root(), at, 3.6 + 2.4 * power, color, 0.28)
	BattleVfx.glow(_root(), foot + Vector3(0, 0.4, 0), 6.0, color, 0.45, 0.9)
	BattleVfx.sparks(_root(), foot + Vector3(0, 0.2, 0), Vector3.UP, 50 + int(40 * power), 11.0, color, 68.0, 0.6)
	BattleVfx.arcs(_root(), field.enemy_center(), 1.7, 9, color, 0.75)
	BattleVfx.light(_root(), field.enemy_center() + Vector3(0, 2.2, 2.0), color, 9.0 + 5.0 * power, 14.0, 0.45)
	BattleRing3D.shockwave(_root(), foot, 3.6 + 2.0 * power, color, 0.5)
	if first:
		BattleVfx.crack(_root(), foot, 2.8 + power, color, 2.0)
		BattleVfx.dust(_root(), foot, 2.2, 20, Color(0.50, 0.48, 0.42))
		BattleVfx.debris(_root(), foot + Vector3(0, 0.2, 0), Vector3.UP, 18, 8.0, 0.2)
	_punch(at, 0.7 + 0.5 * power, 0.4, color, 0.28)


# ---------------------------------------------------------------- 大槌

func summon_hammer(color: Color) -> void:
	BattleVfx.star(_root(), weapon_tip(), 2.0, color, 0.3)
	BattleVfx.gather(_root(), weapon_tip(), 1.6, 40, color, 0.22)
	BattleVfx.motes(_root(), ally_foot(), 1.1, 24, color, 0.8, 2.0)
	BattleVfx.dust(_root(), ally_foot(), 1.0, 12)


## 叩きつけ: 地割れ・岩柱・紫の炎・髑髏の幻影。
func smash(color: Color, power: float, phantom: Texture2D) -> void:
	var foot := enemy_foot() - forward() * 0.9
	var at := contact_point(-0.6)
	BattleVfx.slash(_root(), contact_point(0.2) - forward() * 2.6, forward(), 3.4, 90.0, color, 0.38)
	BattleVfx.star(_root(), at, 4.4 + 2.4 * power, color, 0.30)
	BattleVfx.glow(_root(), at, 5.6, color, 0.5, 0.9)
	BattleVfx.crack(_root(), foot, 4.2 + 1.8 * power, color, 2.6)
	BattleVfx.pillars(_root(), enemy_foot(), 9, 2.5, 1.5 + 0.7 * power)
	for i in 3:
		BattleRing3D.shockwave(_root(), foot, 3.4 + 1.8 * i, color.lerp(Color.WHITE, 0.15 * i), 0.45 + 0.12 * i)
	BattleVfx.column(_root(), enemy_foot(), 1.9, 5.2, color, 0.9, 1.0, 0.05)
	BattleVfx.debris(_root(), foot + Vector3(0, 0.2, 0), Vector3.UP, 36 + int(20 * power), 10.5, 0.30, 1.3)
	BattleVfx.dust(_root(), foot, 3.0 + power, 34, Color(0.44, 0.40, 0.44), 1.3, 0.8)
	BattleVfx.sparks(_root(), at, Vector3.UP, 60, 12.0, color, 75.0, 0.7)
	BattleVfx.light(_root(), at + Vector3(0, 1.0, 0) - forward(), color, 9.0, 12.0, 0.5)
	if phantom != null:
		BattleVfx.phantom(_root(), field.enemy_center() + Vector3(0, 1.6, 0), 6.4, phantom, color, 0.95, 0.75)
	_punch(at, 1.15, 0.6, color, 0.34)


# ---------------------------------------------------------------- 必殺技

func palette(symbol: StringName, color: Color, i: int) -> Color:
	return RAINBOW[i % RAINBOW.size()] if symbol == &"rainbow_seven" else color.lerp(Color(1.0, 0.86, 0.5), 0.5 * float(i % 2))


## 止まった時間の中を走る無数の斬撃。1 本ぶん。
func flurry(symbol: StringName, color: Color, i: int) -> void:
	var c := palette(symbol, color, i)
	var roll: float = [38.0, -44.0, 84.0, 8.0, -70.0, 60.0, -18.0, 110.0][i % 8]
	var f := forward()
	var at := contact_point(FxSettings.rng.randf_range(-0.5, 0.7))
	BattleVfx.slash(_root(), at - f * 2.7, f, 3.6 + 0.12 * i, roll, c, 0.40)
	BattleVfx.star(_root(), at + camera.global_basis.x * FxSettings.rng.randf_range(-0.8, 0.8), 1.8, c, 0.18)
	BattleVfx.sparks(_root(), at, camera.global_basis.x.rotated(f, -deg_to_rad(roll)), 18, 14.0, c, 10.0, 0.34)


## 遅れて来る大爆発。
func finale(symbol: StringName, color: Color) -> void:
	var foot := enemy_foot()
	var at := contact_point()
	BattleVfx.star(_root(), at, 9.0, color, 0.42, 1.1)
	BattleVfx.star(_root(), at, 6.0, color.lerp(Color.WHITE, 0.4), 0.30, 1.0, 0.09)
	BattleVfx.glow(_root(), at, 10.0, color, 0.7)
	BattleVfx.ring(_root(), at, 9.0, color, 0.5)
	BattleVfx.ring(_root(), at, 13.0, color.lerp(Color.WHITE, 0.3), 0.7, 0.10)
	for i in 3:
		var c := palette(symbol, color, i * 2)
		BattleVfx.column(_root(), foot, 1.4 + 0.9 * i, 9.0 - 1.8 * i, c, 1.2 + 0.12 * i, 1.0, 0.05 * i)
		BattleVfx.sparks(_root(), at, Vector3.UP, 60, 15.0 - 2.0 * i, c, 80.0, 0.95)
		BattleRing3D.shockwave(_root(), foot, 4.4 + 2.8 * i, c, 0.55 + 0.16 * i)
	BattleVfx.crack(_root(), foot, 6.4, color, 3.2)
	BattleVfx.pillars(_root(), foot, 11, 3.4, 1.9)
	BattleVfx.debris(_root(), foot + Vector3(0, 0.4, 0), Vector3.UP, 70, 13.0, 0.32, 1.5, 60.0)
	BattleVfx.dust(_root(), foot, 4.6, 44, Color(0.50, 0.43, 0.38), 1.6, 1.0)
	BattleVfx.motes(_root(), foot, 4.0, 70, color, 1.8, 3.4)
	BattleVfx.light(_root(), at + Vector3(0, 1.5, 0) - forward() * 1.5, color, 15.0, 18.0, 0.8)
	_punch(at, 1.5, 0.9, color, 0.5)


## BAR: 金の延べ板が 1 枚ずつ降って敵を潰す。i = 0〜2。落ちる長さを返す。
func drop_slab(i: int, tex: Texture2D) -> float:
	var fall := 0.15
	var slab := Node3D.new()
	_root().add_child(slab)
	var body := RuinProps.add(slab, RuinProps.bevel_box(Vector3(2.3, 0.66, 1.15), 0.09), RuinProps.toon(Color(0.52, 0.30, 0.08), {"metal": 0.85, "shade_strength": 0.6, "light_rim": 0.5, "emission": Color(0.9, 0.45, 0.10), "emission_energy": 0.10}), Vector3.ZERO)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var face := Sprite3D.new()
	face.texture = tex
	face.pixel_size = 1.05 / maxf(tex.get_width(), 1.0)
	face.position = Vector3(0, 0, 0.60)
	slab.add_child(face)
	var top := field.enemy_center() + Vector3(0, field.config.enemy_height * 0.02 + 0.54 * i, 0) + Vector3([-0.18, 0.22, 0.0][i], 0, 0) - forward() * 0.75
	var yaw: float = atan2(-forward().x, -forward().z) + [0.18, -0.24, 0.06][i]
	slab.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, [0.5, -0.6, 0.3][i]), top + Vector3(0, 9.0, 0))
	var tw := slab.create_tween().set_ignore_time_scale(true)
	tw.tween_property(slab, "global_position", top, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(slab, "rotation", Vector3(0, yaw, [0.05, -0.06, 0.03][i]), fall)
	tw.tween_interval(0.62 - 0.14 * i)
	tw.tween_property(slab, "scale", Vector3.ONE * 0.01, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(slab.queue_free)
	return fall


func slab_land(i: int, color: Color) -> void:
	var foot := enemy_foot()
	var top := field.enemy_center() + Vector3(0, 0.1 + 0.54 * i, 0)
	BattleVfx.star(_root(), top, 3.6 + i, color, 0.24)
	BattleVfx.sparks(_root(), top, Vector3.UP, 44, 11.0, color, 85.0, 0.6)
	BattleVfx.crack(_root(), foot, 2.8 + 1.2 * i, color, 2.0)
	BattleVfx.dust(_root(), foot, 2.2 + 0.7 * i, 20)
	BattleVfx.debris(_root(), foot + Vector3(0, 0.2, 0), Vector3.UP, 16 + 6 * i, 8.0, 0.24)
	BattleRing3D.shockwave(_root(), foot, 3.4 + 1.4 * i, color, 0.45)
	_punch(top, 0.7 + 0.2 * i, 0.3, color)


# ---------------------------------------------------------------- 支援・敵の攻撃・撃破

func bless(color: Color, strength: float) -> void:
	var at := ally_foot()
	BattleRing3D.circle(_root(), at, 1.7, color, 1.1)
	BattleVfx.column(_root(), at, 0.8, 3.0, color, 0.9, 0.55 + 0.25 * strength)
	BattleVfx.motes(_root(), at, 1.2, 36, color, 1.2, 2.2)
	BattleVfx.ring(_root(), field.ally_center(), 3.0, color, 0.4)
	BattleVfx.light(_root(), field.ally_center() + Vector3(0, 0.4, 0.8), color, 2.6, 5.0, 0.6)


func enemy_windup(color: Color, heavy: bool) -> void:
	BattleVfx.gather(_root(), field.enemy_center() + Vector3(0, 0.6, 0), 3.4, 90 if heavy else 36, color, 0.42)
	BattleVfx.light(_root(), field.enemy_center() - forward() * 1.8, color, 4.0 if heavy else 2.0, 8.0, 0.6)
	if heavy:
		BattleVfx.column(_root(), enemy_foot(), 2.0, 5.0, color, 0.8, 0.7)
		BattleVfx.crack(_root(), enemy_foot(), 3.0, color, 1.4)


## 敵の一撃が主人公に届いた。
func take_hit(amount: int, blocked: int, heavy: bool) -> void:
	var at := field.ally_center() + forward() * 0.5
	var foot := ally_foot() + forward() * 0.4
	if amount > 0:
		var red := Color(1.0, 0.40, 0.28)
		BattleVfx.star(_root(), at, 3.4 if heavy else 2.4, red, 0.26)
		BattleVfx.sparks(_root(), at, -forward() + Vector3(0, 0.6, 0), 40 if heavy else 22, 9.0, red, 48.0, 0.5)
		BattleVfx.slash(_root(), at + forward() * 1.6, -forward(), 2.2, 74.0, red, 0.32)
	if blocked > 0:
		var blue := Color(0.50, 0.82, 1.0)
		BattleVfx.ring(_root(), at, 3.6, blue, 0.36)
		BattleVfx.sparks(_root(), at, forward() + Vector3(0, 0.5, 0), 36, 9.0, blue, 65.0, 0.5)
		BattleVfx.star(_root(), at, 2.6, blue, 0.22)
	if heavy:
		BattleVfx.crack(_root(), foot, 3.2, Color(1.0, 0.45, 0.22), 2.0)
		BattleVfx.debris(_root(), foot + Vector3(0, 0.2, 0), Vector3.UP - forward() * 0.4, 30, 8.5, 0.24)
		BattleVfx.dust(_root(), foot, 2.6, 28)
		BattleRing3D.shockwave(_root(), foot, 4.2, Color(1.0, 0.55, 0.35), 0.5)
	else:
		BattleVfx.dust(_root(), foot, 1.2, 12)
	_punch(at, 1.0 if heavy else 0.55, 0.45 if heavy else 0.0, Color(1.0, 0.6, 0.5) if amount > 0 else Color(0.7, 0.9, 1.0), 0.28)


## 崩れる途中の小さな爆発。
func crumble(color: Color) -> void:
	var rng := FxSettings.rng
	var at := field.enemy_center() + camera.global_basis.x * rng.randf_range(-1.4, 1.4) + Vector3(0, rng.randf_range(-1.2, 1.4), 0)
	BattleVfx.star(_root(), at, 2.2, color, 0.22)
	BattleVfx.sparks(_root(), at, Vector3.UP, 26, 9.0, color, 90.0, 0.5)
	BattleVfx.debris(_root(), at, Vector3.UP, 12, 6.0, 0.26)
	BattleVfx.arcs(_root(), field.enemy_center(), 1.7, 3, color, 0.2)


func burst_down(color: Color) -> void:
	var foot := enemy_foot()
	var at := field.enemy_center()
	BattleVfx.star(_root(), at, 8.0, color, 0.4)
	BattleVfx.ring(_root(), at, 11.0, color, 0.6)
	BattleVfx.glow(_root(), at, 8.0, color, 0.7)
	for i in 2:
		BattleVfx.column(_root(), foot, 1.6 + i, 8.0 - 2.0 * i, color.lerp(Color.WHITE, 0.3 * i), 1.3, 0.9, 0.08 * i)
		BattleRing3D.shockwave(_root(), foot, 5.0 + 3.0 * i, color, 0.6 + 0.15 * i)
	BattleVfx.debris(_root(), at, Vector3.UP, 80, 10.0, 0.42, 1.6, 90.0)
	BattleVfx.dust(_root(), foot, 4.4, 44, Color(0.48, 0.46, 0.42), 1.8, 1.2)
	BattleVfx.motes(_root(), foot, 2.6, 80, color, 2.2, 3.0)
	BattleVfx.light(_root(), at - forward() * 2.0, color, 12.0, 16.0, 0.8)
	_punch(at, 1.3, 0.6, color, 0.45)


## はじめて出す瞬間に引っかからないよう、登場の間に全種類を壁の向こうで 1 回ずつ描いておく。
func warm_up() -> void:
	var r := _root()
	var at := field.to_global(Vector3(0, 3.0, -34.0))
	var c := Color(0.2, 0.5, 0.45)
	BattleVfx.slash(r, at, Vector3.FORWARD, 1.0, 20.0, c, 0.3)
	BattleVfx.star(r, at, 0.5, c)
	BattleVfx.crack(r, at, 0.5, c, 0.3)
	BattleVfx.column(r, at, 0.3, 1.0, c, 0.3)
	BattleVfx.bolt(r, at, at + Vector3.UP, 0.05, c, 0.2, 1)
	BattleVfx.sparks(r, at, Vector3.UP, 4, 2.0, c)
	BattleVfx.motes(r, at, 0.4, 4, c, 0.4)
	BattleVfx.gather(r, at, 0.5, 4, c, 0.3)
	BattleVfx.dust(r, at, 0.4, 3, c, 0.4)
	BattleVfx.debris(r, at, Vector3.UP, 3, 2.0, 0.1, 0.4)
	BattleVfx.pillars(r, at, 3, 0.4, 0.3)
