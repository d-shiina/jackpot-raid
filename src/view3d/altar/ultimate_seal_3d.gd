class_name UltimateSeal3D
extends Node3D
## 必殺技の封印ボタン（祭壇の右の台、D-106）。魔力が足りると 6 枚の蓋が花のように開き、主人公の色の結晶がせり上がる。
## 押すと沈んだまま灯り続け（予約）、もう一度押すと戻る。戦闘で放ったあとは蓋が閉じる。
## 見た目だけで、押せるかどうかは持たない（main_3d が SlotGame の状態を渡す）。モデルは tools/blender/build_altar_triggers.py。

const PETALS := 6
const FACE_Y := 0.112
const TILT := 52.0

var config: AltarFxConfig
## 押せるだけの魔力があるか / いま操作を受け付けているか（回転中は脈を止める）/ 予約してあるか / 魔力のたまり具合。
var ready_on := false
var usable := false
var reserved := false
var fill := 0.0
var dim := 0.0
var base: MeshInstance3D

var _face: Node3D
var _pivot: Node3D
var _cap: MeshInstance3D
var _marks := {}
var _hinges: Array[Node3D] = []
var _petals: Array[MeshInstance3D] = []
var _gems: Array[ShaderMaterial] = []
var _shell: ShaderMaterial
var _rune: ShaderMaterial
var _emblem: Array[ShaderMaterial] = []
var _ripple: ShaderMaterial
var _circle: ShaderMaterial
var _circle_node: Node3D
var _light: OmniLight3D
var _name: Label3D
var _color := Color(0.12, 0.92, 0.74)
var _open := 0.0
var _speed := 0.0
var _opened := false
var _down := 0.0
var _t := 99.0
var _no := 99.0
var _wake := 0.0
var _lit := 0.0
var _hold := 0.0
var _time := 0.0
var _spin := 0.0


func build(p_config: AltarFxConfig) -> void:
	config = p_config
	base = AltarLib.place(self, "Base", "ult_base_shrine")
	_face = Node3D.new()
	_face.name = "Face"
	_face.position.y = FACE_Y
	_face.rotation.x = deg_to_rad(TILT)
	add_child(_face)
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	_face.add_child(_pivot)
	for style: StringName in [&"blade", &"meteor"]:
		var m := AltarLib.place(_pivot, "Mark_%s" % style, "ult_mark_%s" % style, Vector3(0, 0.026, 0))
		m.scale = Vector3(1.55, 1.0, 1.55)
		_emblem.append(AltarLib.own(m, "emblem"))
		_marks[style] = m
	_cap = AltarLib.place(_pivot, "Cap", "ult_cap")
	_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shell = AltarLib.own(_cap, "shell")
	_shell.set_shader_parameter("facet", 0.0)
	_shell.set_shader_parameter("clarity", 0.26)
	_shell.set_shader_parameter("sheen", 0.35)
	_shell.set_shader_parameter("center", Vector3(0, 0.012, 0))
	_shell.set_shader_parameter("core_size", 0.045)
	_shell.set_shader_parameter("dust_scale", 110.0)
	for i in PETALS:
		var arm := Node3D.new()
		arm.rotation.y = TAU * i / PETALS
		_face.add_child(arm)
		var hinge := Node3D.new()
		hinge.position = Vector3(0, 0.030, 0.070)
		arm.add_child(hinge)
		_hinges.append(hinge)
		_petals.append(AltarLib.place(hinge, "Petal", "ult_petal_shrine"))
	_ripple = AltarLib.disc(_face, "Ripple", AltarLib.RIPPLE, 0.46, Vector3(0, 0.050, 0))
	_circle = AltarLib.disc(_face, "Circle", AltarLib.CIRCLE, 0.30, Vector3(0, 0.060, 0))
	_circle_node = _face.get_node("Circle")
	_circle.set_shader_parameter("hole", 0.50)
	_circle.set_shader_parameter("fine", 0.018)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.12, 0)
	_light.omni_range = 0.7
	_light.shadow_enabled = false
	_face.add_child(_light)
	_name = AltarLib.nameplate(self, "V  必殺技")


func set_look(look: Dictionary, skin: Dictionary) -> void:
	var s: StringName = look.series
	AltarLib.swap(base, "ult_base_%s" % s)
	_rune = AltarLib.own(base, "rune")
	_gems.clear()
	for p in _petals:
		AltarLib.swap(p, "ult_petal_%s" % s)
		_gems.append(AltarLib.own(p, "gem"))
	_circle.set_shader_parameter("kind", skin.kind)
	set_hero(_color, &"")


## 主人公の色と、必殺技の種類（印の形）。
func set_hero(color: Color, style: StringName) -> void:
	_color = color
	for k: StringName in _marks:
		if style != &"":
			(_marks[k] as Node3D).visible = k == style
	_shell.set_shader_parameter("tint", AltarLib.vec(color.lerp(Color.WHITE, 0.12)))
	for m: ShaderMaterial in [_circle, _ripple, _rune]:
		m.set_shader_parameter("color", AltarLib.vec(color.lerp(Color.WHITE, 0.30)))
	_light.light_color = color.lerp(Color.WHITE, 0.2)


## 押し込んだ（予約した）。
func press() -> void:
	_t = 0.0


## まだ押せない。閉じた蓋ががたつく。
func refuse() -> void:
	_no = 0.0


func settle() -> void:
	_t = 99.0
	_no = 99.0
	_opened = ready_on or reserved
	_open = 1.0 if _opened else 0.0
	_speed = 0.0


## 結晶の少し上（ワールド座標）。力の出どころ。
func cap_point() -> Vector3:
	return _face.to_global(Vector3(0, 0.05, 0))


func hit_point() -> Vector3:
	return _face.global_position


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _rune == null:
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_time += real
	_t += real
	_no += real
	var want_open := ready_on or reserved
	if want_open != _opened:
		_opened = want_open
		if want_open:
			_wake = 1.0
		AudioManager.play(&"seal_open" if want_open else &"seal_close", -6.0)
	_wake = move_toward(_wake, 0.0, real * 1.4)
	var goal := 1.0 if _opened else 0.0
	var steps := mini(maxi(ceili(real / 0.008), 1), 12)
	for i in steps:
		var dt := real / steps
		_speed += ((goal - _open) * 190.0 - _speed * 17.0) * dt
		_open = maxf(_open + _speed * dt, 0.0)
	var on := 1.0 - 0.7 * dim
	var hit := exp(-_t * 5.0) if _t < 3.0 else 0.0
	_down = move_toward(_down, 1.0 if reserved or _t < 0.10 else 0.0, real * 16.0)
	_hold = move_toward(_hold, 1.0 if reserved else 0.0, real * 4.0)
	var beat := 0.5 + 0.5 * sin(_time * 5.0) if usable else 0.0
	_pivot.position.y = lerpf(-0.030, 0.012 + 0.003 * beat, clampf(_open, 0.0, 1.1)) - 0.024 * _down
	var no := 5.0 * absf(sin(_no * 34.0)) * exp(-_no * 8.0)
	for i in PETALS:
		_hinges[i].rotation.x = deg_to_rad(config.seal_open_deg * _open + no + 12.0 * hit)
	var want := (1.0 if reserved else (0.70 + 0.30 * beat if ready_on else 0.10)) * on
	_lit = lerpf(_lit, want, 1.0 - exp(-real * 10.0))
	_shell.set_shader_parameter("energy", _lit + 0.6 * hit)
	_shell.set_shader_parameter("core", 0.10 + 0.25 * _lit + 0.9 * hit + 0.35 * _hold)
	_shell.set_shader_parameter("swirl", _hold)
	_shell.set_shader_parameter("dust", 0.2 + 0.8 * _lit)
	_shell.set_shader_parameter("flash", FxSettings.flash_amount(0.8 * hit + 0.4 * _wake * _wake))
	for m in _emblem:
		m.set_shader_parameter("glow", 0.35 + 0.9 * _lit + 0.8 * hit)
	# 閉じている間は、魔力のたまった分だけ蓋の石が灯る
	for i in PETALS:
		var k := clampf(fill * PETALS - i, 0.0, 1.0)
		_gems[i].set_shader_parameter("glow", (0.08 + 0.95 * k + 0.6 * _hold) * on)
	_rune.set_shader_parameter("amount", 0.25 + 0.7 * _lit + 0.9 * hit)
	_spin += real * (0.4 + 1.2 * _hold + 7.0 * hit)
	var ring := maxf(_wake, 0.55 * _hold * on)
	_circle_node.visible = ring + hit > 0.01
	_circle.set_shader_parameter("spin", _spin)
	_circle.set_shader_parameter("amount", ring + 0.9 * hit)
	_circle_node.scale = Vector3.ONE * (1.0 + 0.25 * _wake + 0.6 * hit)
	_ripple.set_shader_parameter("t", clampf(_t / 0.5, 0.0, 1.0))
	_light.light_energy = 0.05 * _lit + 0.35 * hit + 0.06 * _hold
	_name.modulate = Color(0.62, 0.58, 0.48).lerp(Color(1.0, 0.93, 0.70), clampf(_lit, 0.0, 1.0))
