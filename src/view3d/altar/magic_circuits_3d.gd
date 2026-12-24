class_name MagicCircuits3D
extends Node3D
## 祭壇に彫られた魔力の回路。区間ごとに別の部品で、合図で光の波を走らせる。見た目だけ。
## 色（と、circuit_flow を上げたときの流れ方）は、魔導基板（なければ筐体のシリーズ）で変わる。

## 区間 → その区間の長さ（m）。波が走り終わるまでの目安。
const GROUPS := {&"shard": 0.30, &"main": 1.35, &"reel_0": 0.12, &"reel_1": 0.12, &"reel_2": 0.12, &"wings": 1.8}

var config: AltarFxConfig
var level := 1.0          # 0 で減光
var boost := 0.0          # 覚醒・RUSH などで常時明るくする量

var _mats: Dictionary = {}
var _wave: Dictionary = {}     # 区間 → { t, power }
var _skin: Dictionary = {}
var _time := 0.0
var _shown := 1.0


func build(p_config: AltarFxConfig) -> void:
	config = p_config
	for g: StringName in GROUPS:
		var mi := AltarLib.place(self, String(g).capitalize().replace(" ", ""), "circuit_%s" % g)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mats[g] = AltarLib.own(mi, "circuit")


func set_look(skin: Dictionary, board: Dictionary) -> void:
	_skin = skin
	var c: Color = board.get("color", skin.color)
	for g: StringName in _mats:
		var m: ShaderMaterial = _mats[g]
		m.set_shader_parameter("color", AltarLib.vec(c))
		m.set_shader_parameter("color2", AltarLib.vec(c.lerp(Color.WHITE, 0.7)))
		m.set_shader_parameter("flow", config.circuit_flow)
		m.set_shader_parameter("speed", board.get("speed", 0.22))
		m.set_shader_parameter("beads", board.get("beads", 9.0))
		m.set_shader_parameter("jitter", skin.jitter)


## 光の波を走らせる。delay 秒あとから。
func pulse(group: StringName, power: float = 1.0, delay: float = 0.0) -> void:
	_wave[group] = {"t": -delay, "power": power}


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _skin.is_empty():
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_time += real
	_shown = move_toward(_shown, level, real * 4.0)
	var beat := 0.0
	if float(_skin.beat) > 0.0:
		beat = exp(-fposmod(_time * float(_skin.beat), 1.0) * 6.0)
	for g: StringName in _mats:
		var m: ShaderMaterial = _mats[g]
		m.set_shader_parameter("level", lerpf(config.circuit_dim, config.circuit_idle, _shown) + 0.55 * boost)
		m.set_shader_parameter("beat", beat)
		if not _wave.has(g):
			continue
		var w: Dictionary = _wave[g]
		w.t += real
		var head: float = w.t * config.wave_speed
		m.set_shader_parameter("wave", head if w.t >= 0.0 else -1.0)
		m.set_shader_parameter("wave_power", w.power * config.wave_gain)
		if head > float(GROUPS[g]) + 1.0:
			m.set_shader_parameter("wave", -1.0)
			_wave.erase(g)
