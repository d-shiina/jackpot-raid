class_name AttackFx3D
extends Node3D
## 当たりの攻撃を、敵の前に斬撃・稲妻・盾・輪として見せる（見た目だけ。結果には関与しない）。
## 形は成立役、色と癖（回数・速さ・大きさ）は筐体の系統、規模は与えたダメージで決める。
## 敵の手前（筐体より奥）に出すので、リールの絵柄には重ならない。

const SHADER := preload("res://shaders/attack_slash.gdshader")
const CONFIG: EquipVfxConfig = preload("res://data/equip_vfx.tres")
const SHAPES := {&"slash": 0.0, &"bolt": 1.0, &"shield": 2.0, &"ring": 3.0}

## 敵の中心（ワールド座標）。SlotStage3D が置く。
var target := Vector3(0.0, 4.0, -3.0)
## 系統のない斬撃の色と、明るさ。全画面の戦場では役の色を付け、暗い背景で白く飛ばないよう抑える（BattlePresenter が決める）。
var plain_tint := Color(1.0, 0.92, 0.62)
var gain := 2.2
## 確認用: 0 以上なら動かさず、この進み具合で止めたまま出す（静止画の撮影用）。
var freeze_progress := -1.0


## symbol: 成立役、element: 系統、power: 0..1（ダメージの大きさ）。
func play(symbol: StringName, element: StringName, power: float) -> void:
	var style: Dictionary = CONFIG.attack_styles.get(element, CONFIG.attack_styles[&"none"])
	var el: Dictionary = CONFIG.elements.get(element, CONFIG.elements[&"none"])
	var shape: StringName = style.get("shape", CONFIG.attack_shapes.get(symbol, &"slash"))
	var count: int = style.count
	for i in count:
		var delay: float = style.gap * i
		var roll: float = deg_to_rad(-25.0 + style.roll * i)
		_spawn(shape, el, style, power, delay, roll)


func _spawn(shape: StringName, el: Dictionary, style: Dictionary, power: float, delay: float, roll: float) -> void:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	var size: float = (2.4 + 2.6 * clampf(power, 0.0, 1.0)) * style.size
	quad.size = Vector2(size, size * (1.6 if shape == &"bolt" else 1.0))
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var tint: Color = el.tint
	var tint2: Color = el.tint2
	if el.name == "無":
		# 系統なし（古代の筐体）は光の斬撃
		tint = plain_tint
		if gain < 2.0:
			tint2 = plain_tint.lerp(Color.WHITE, 0.35)
	mat.set_shader_parameter("gain", gain)
	mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	mat.set_shader_parameter("tint2", Vector3(tint2.r, tint2.g, tint2.b))
	mat.set_shader_parameter("noise_amount", el.noise)
	mat.set_shader_parameter("shape", SHAPES.get(shape, 0.0))
	mat.set_shader_parameter("seed", FxSettings.rng.randf() * 10.0)
	mat.set_shader_parameter("progress", 0.0)
	mi.material_override = mat
	mi.position = target + Vector3(0.0, 0.6 if shape == &"bolt" else 0.0, 1.4)
	mi.rotation.z = roll if shape == &"slash" else 0.0
	mi.visible = false
	add_child(mi)
	if freeze_progress >= 0.0:
		mi.visible = true
		mat.set_shader_parameter("progress", freeze_progress)
		return
	var time: float = 0.34 / maxf(style.speed, 0.1)
	var tw := mi.create_tween().set_ignore_time_scale(true)
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_callback(func() -> void: mi.visible = true)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, time)
	tw.tween_callback(mi.queue_free)
