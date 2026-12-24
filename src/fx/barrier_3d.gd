class_name Barrier3D
extends Node3D
## 敵の攻撃を受け止める魔法障壁。戦場で、味方と敵のあいだに立つ六角の板（見せ方だけ）。
## kind: perfect（完全防御。強く光る）/ partial（一部防御。亀裂が入る）/ guard（ブロックを得た合図）
## 親は戦場（BattleField3D）。`place()` で立てる位置と向きを決めてから `play()` を呼ぶ。

const SHADER := preload("res://shaders/battle_barrier.gdshader")
const SIZE := 3.4

var _mat: ShaderMaterial
var _tween: Tween


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(SIZE, SIZE)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	visible = false


## 味方（ally）の少し前に、敵（foe）へ向けて立てる。どちらもワールド座標。
func place(ally: Vector3, foe: Vector3) -> void:
	var dir := foe - ally
	dir.y = 0.0
	dir = dir.normalized()
	global_position = ally + dir * 1.05 + Vector3(0, 0.25, 0)
	look_at(global_position + dir, Vector3.UP)


func play(kind: StringName) -> void:
	clear()
	var perfect := kind == &"perfect"
	_mat.set_shader_parameter("tint", Color(0.72, 1.0, 0.96) if perfect else Color(0.42, 0.80, 1.0))
	_mat.set_shader_parameter("crack", 1.0 if kind == &"partial" else 0.0)
	_mat.set_shader_parameter("seed", FxSettings.rng.randf() * 50.0)
	_mat.set_shader_parameter("wave", 0.0)
	_set_power(0.0)
	scale = Vector3.ONE * 0.6
	visible = true
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_method(_set_power, 0.0, 1.0 if perfect else 0.75, 0.06)
	_tween.tween_property(self, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(v: float) -> void: _mat.set_shader_parameter("wave", v), 0.0, 1.0, 0.45)
	_tween.set_parallel(false)
	_tween.tween_method(_set_power, 1.0 if perfect else 0.75, 0.0, 0.22)
	_tween.tween_callback(func() -> void: visible = false)


## すぐに消す（早送り・筐体へ戻るとき）。
func clear() -> void:
	if _tween:
		_tween.kill()
	visible = false


func _set_power(v: float) -> void:
	_mat.set_shader_parameter("power", v)
