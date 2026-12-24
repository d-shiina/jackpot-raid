class_name FateLever3D
extends Node3D
## 運命解放のレバー（祭壇の右の台、D-106）。魔力がたまると玉が目を覚まし、倒すと運命解放。解放中は残りの回転数だけ倒れたまま、1 段ずつ戻る。
## 見た目だけで、発動できるかどうかは持たない（main_3d が SlotGame の状態を渡す）。モデルは tools/blender/build_altar_triggers.py。

const PIVOT := Vector3(0.0, 0.066, 0.030)
const ARM := 0.205
## 倒しきった角度（真上から右へ、度）。
const DOWN := 84.0

var config: AltarFxConfig
## 倒せるだけの魔力があるか / 魔力のたまり具合（必要量を 1 とする）/ 解放中か / 残りの回転と全体。
var ready_on := false
## いま操作を受け付けているか。回転中は、目押しの邪魔にならないよう動きを止める。
var usable := false
var fill := 0.0
var active := false
var left := 0
var total := 3
var dim := 0.0
var plate: MeshInstance3D

var _hinge: Node3D
var _arm: MeshInstance3D
var _knob: MeshInstance3D
var _shell: ShaderMaterial
var _pips: Array[MeshInstance3D] = []
var _pip_mats: Array[ShaderMaterial] = []
var _pip_glow: Array[float] = [0.0, 0.0, 0.0]
var _ripple: ShaderMaterial
var _circle: ShaderMaterial
var _circle_node: Node3D
var _light: OmniLight3D
var _name: Label3D
var _t := 99.0
var _no := 99.0
var _angle := 0.0
var _speed := 0.0
var _seen := 0
var _was_ready := false
var _wake := 0.0
var _lit := 0.0
var _time := 0.0


func build(p_config: AltarFxConfig) -> void:
	config = p_config
	plate = AltarLib.place(self, "Plate", "fate_base_shrine")
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position = PIVOT
	add_child(_hinge)
	_arm = AltarLib.place(_hinge, "Arm", "fate_arm_shrine")
	_knob = AltarLib.place(_hinge, "Knob", "fate_knob_shrine", Vector3(0, ARM, 0))
	_knob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 3:
		var a := deg_to_rad(DOWN * (i + 1) / 3.0)
		var pip := AltarLib.place(self, "Pip%d" % i, "fate_pip_shrine", Vector3(sin(a) * 0.128, PIVOT.y + cos(a) * 0.128, -0.003))
		pip.rotation.x = PI * 0.5
		_pips.append(pip)
	_circle = AltarLib.disc(_knob, "Circle", AltarLib.CIRCLE, 0.20, Vector3.ZERO)
	_circle_node = _knob.get_node("Circle")
	_circle_node.rotation.x = PI * 0.5
	_circle.set_shader_parameter("hole", 0.42)
	_circle.set_shader_parameter("fine", 0.022)
	_ripple = AltarLib.disc(self, "Ripple", AltarLib.RIPPLE, 0.62, Vector3(0, PIVOT.y, 0.07))
	(get_node("Ripple") as Node3D).rotation.x = PI * 0.5
	_light = OmniLight3D.new()
	_light.omni_range = 0.7
	_light.shadow_enabled = false
	_light.position.z = 0.08
	_knob.add_child(_light)
	_name = AltarLib.nameplate(self, "F  運命解放")


func set_look(look: Dictionary, skin: Dictionary) -> void:
	var s: StringName = look.series
	AltarLib.swap(plate, "fate_base_%s" % s)
	AltarLib.swap(_arm, "fate_arm_%s" % s)
	AltarLib.swap(_knob, "fate_knob_%s" % s)
	_shell = AltarLib.own(_knob, "shell")
	_shell.set_shader_parameter("center", Vector3.ZERO)
	_shell.set_shader_parameter("core_size", 0.024)
	_shell.set_shader_parameter("clarity", 0.55)
	_shell.set_shader_parameter("dust_scale", 110.0)
	_pip_mats.clear()
	for p in _pips:
		AltarLib.swap(p, "fate_pip_%s" % s)
		_pip_mats.append(AltarLib.own(p, "gem"))
	_circle.set_shader_parameter("kind", skin.kind)
	for m: ShaderMaterial in [_circle, _ripple]:
		m.set_shader_parameter("color", AltarLib.vec((skin.color as Color).lerp(Color.WHITE, 0.3)))
	_light.light_color = (skin.color as Color).lerp(Color.WHITE, 0.2)


## 倒す。0〜0.38 秒で 1 段ずつ噛み、ひと呼吸おいて、config.fate_slam_at で叩きつける（音 release_start の時刻表）。
func pull() -> void:
	_t = 0.0
	left = total
	_seen = total


## まだ倒せない。少し揺れて止まる。
func refuse() -> void:
	_no = 0.0


## 演出を捨てて、いまの状態の姿にする。
func settle() -> void:
	_t = 99.0
	_no = 99.0
	_seen = left if active else 0
	_angle = _goal()
	_speed = 0.0


## 玉の中心（ワールド座標）。魔力の行き先。
func knob_point() -> Vector3:
	return _knob.global_position


## 押せる範囲の中心と半径（祭壇の座標の長さ）。
func hit_point() -> Vector3:
	return to_global(Vector3(0.030, 0.130, 0.03))


func _goal() -> float:
	return DOWN * float(left) / maxi(total, 1) if active else 0.0


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _shell == null:
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_time += real
	_t += real
	_no += real
	var slam := config.fate_slam_at
	if ready_on and not _was_ready:
		_wake = 1.0
	_was_ready = ready_on
	_wake = move_toward(_wake, 0.0, real * 1.4)
	if active and left < _seen:
		_seen = left
		AudioManager.play(&"fate_notch", -6.0)
	elif not active and _t > slam and _seen > 0:
		_seen = 0
		AudioManager.play(&"fate_back", -4.0)
	var hit := 0.0
	if _t < slam:
		# 3 段の歯を噛みながら下がる → 溜め → 叩きつける
		var k := clampf(_t / (slam * 0.76), 0.0, 1.0) * 3.0
		var step := (floorf(k) + smoothstep(0.45, 1.0, fposmod(k, 1.0))) / 3.0 if k < 3.0 else 1.0
		_angle = 58.0 * step - 7.0 * smoothstep(slam * 0.76, slam * 0.92, _t)
		_angle = lerpf(_angle, DOWN, smoothstep(slam * 0.92, slam, _t))
		_speed = 420.0
	else:
		# ばね: 戻るときも叩きつけたあとも、少し行き過ぎて止まる
		var steps := maxi(ceili(real / 0.008), 1)
		for i in mini(steps, 12):
			var dt := real / steps
			_speed += ((_goal() - _angle) * 420.0 - _speed * 19.0) * dt
			_angle += _speed * dt
			if _angle > DOWN + 5.0:   # 端の止めに当たる
				_angle = DOWN + 5.0
				_speed = -absf(_speed) * 0.35
		hit = exp(-(_t - slam) * 4.5) if _t < 3.0 else 0.0
	var on := 1.0 - 0.7 * dim
	var shiver := 0.9 * sin(_time * 31.0) * maxf(sin(_time * 2.3), 0.0) if ready_on and usable and not FxSettings.reduce_flashing else 0.0
	var no := 6.0 * sin(_no * 42.0) * exp(-_no * 9.0)
	_hinge.rotation.z = -deg_to_rad(_angle + shiver + no)
	var want := (1.0 if active else ((0.85 + 0.15 * sin(_time * 4.0) if usable else 0.55) if ready_on else 0.06 + 0.34 * clampf(fill, 0.0, 1.0))) * on
	_lit = lerpf(_lit, want, 1.0 - exp(-real * 9.0))
	var charge := smoothstep(0.0, slam, _t) if _t < slam else 0.0
	_shell.set_shader_parameter("energy", _lit + 0.7 * charge + 0.6 * hit)
	_shell.set_shader_parameter("core", 0.15 + 0.75 * _lit + 0.9 * charge)
	_shell.set_shader_parameter("swirl", charge)
	_shell.set_shader_parameter("dust", 0.2 + 0.8 * _lit)
	_shell.set_shader_parameter("flash", FxSettings.flash_amount(0.8 * hit + 0.5 * _wake * _wake))
	_knob.scale = Vector3.ONE * (1.0 + 0.10 * charge + 0.18 * hit + 0.12 * _wake)
	var ring := maxf(_wake, 0.45 * _lit if ready_on or active else 0.0)
	_circle_node.visible = ring + hit + charge > 0.01
	_circle.set_shader_parameter("amount", ring + 0.8 * charge + hit)
	_circle.set_shader_parameter("spin", _time * 0.8 + 5.0 * charge)
	_circle_node.scale = Vector3.ONE * (1.0 + 0.5 * _wake + 0.9 * hit)
	_ripple.set_shader_parameter("t", clampf((_t - slam) / 0.55, 0.0, 1.0) if _t >= slam else 1.0)
	_light.light_energy = 0.05 * _lit + 0.15 * charge + 0.40 * hit
	for i in 3:
		var pip := 0.0
		if _t < slam:
			pip = 1.0 if _angle >= DOWN * (i + 1) / 3.0 - 10.0 else 0.0
		elif active:
			pip = 1.0 if left * 3 > i * total else 0.0
		_pip_glow[i] = move_toward(_pip_glow[i], pip, real * 9.0)
		_pip_mats[i].set_shader_parameter("glow", (1.6 * _pip_glow[i] + hit) * on)
		_pip_mats[i].set_shader_parameter("tint", Vector3.ONE * lerpf(0.22, 1.0, _pip_glow[i]))
	_name.modulate = Color(0.62, 0.58, 0.48).lerp(Color(1.0, 0.93, 0.70), clampf(_lit if ready_on or active else 0.2, 0.0, 1.0))
