class_name StopCrystal3D
extends Node3D
## 停止結晶（J / K / L）1 つ。台座・水晶・内側の文字・波紋・PERFECT の魔法陣。見た目だけで、入力の判定は持たない。

enum Mode { IDLE, READY, DONE }

var config: AltarFxConfig
var mode: Mode = Mode.IDLE
var dim := 0.0
var cap: MeshInstance3D
var base: MeshInstance3D

var _pivot: Node3D
var _label: Label3D
var _shell: ShaderMaterial
var _gem: ShaderMaterial
var _ripple: ShaderMaterial
var _circle: ShaderMaterial
var _circle_node: Node3D
var _light: OmniLight3D
var _skin: Dictionary = {}
var _tint := Color.WHITE
var _t := 99.0
var _hit := false
var _perfect_t := 99.0
var _lit := 0.0
var _time := 0.0


func build(p_config: AltarFxConfig, letter: String, index: int) -> void:
	config = p_config
	_time = index * 0.7
	base = AltarLib.place(self, "Base", "button_base_shrine")
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	_pivot.position.y = 0.020
	add_child(_pivot)
	_label = Label3D.new()
	_label.text = letter
	_label.font = GameTheme.serif()
	_label.font_size = 128
	_label.pixel_size = 0.00092
	_label.outline_size = 14
	_label.shaded = false
	_label.double_sided = false
	_label.rotation.x = -PI * 0.5
	_label.position.y = 0.030
	_label.render_priority = 1          # 殻の上に薄く重ねて、内側に刻まれたように見せる
	_label.outline_render_priority = 1
	_pivot.add_child(_label)
	cap = AltarLib.place(_pivot, "Cap", "button_cap_shrine")
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ripple = AltarLib.disc(self, "Ripple", AltarLib.RIPPLE, 0.46, Vector3(0, 0.050, 0))
	_circle = AltarLib.disc(self, "PerfectCircle", AltarLib.CIRCLE, 0.52, Vector3(0, 0.058, 0))
	_circle_node = get_node("PerfectCircle")
	_circle.set_shader_parameter("color", Vector3(1.0, 0.95, 0.78))
	_circle.set_shader_parameter("hole", 0.36)
	_circle.set_shader_parameter("fine", 0.018)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.12, 0)
	_light.omni_range = 0.5
	_light.shadow_enabled = false
	add_child(_light)


func set_look(look: Dictionary, skin: Dictionary) -> void:
	_skin = skin
	_tint = look.tint
	AltarLib.swap(base, "button_base_%s" % look.series)
	AltarLib.swap(cap, "button_cap_%s" % look.series)
	_shell = AltarLib.own(cap, "shell")
	_shell.set_shader_parameter("tint", AltarLib.vec(_tint))
	_shell.set_shader_parameter("facet", 1.0 if look.series == &"blood" else 0.0)
	_shell.set_shader_parameter("clarity", 0.62)
	_shell.set_shader_parameter("center", Vector3(0, 0.012, 0))
	_shell.set_shader_parameter("core_size", 0.060)
	_shell.set_shader_parameter("dust_scale", 95.0)
	_circle.set_shader_parameter("kind", skin.kind)
	_ripple.set_shader_parameter("color", AltarLib.vec((skin.color as Color).lerp(Color.WHITE, 0.4)))
	_light.light_color = (skin.color as Color).lerp(Color.WHITE, 0.2)


## 押した。accepted なら波紋と強い光。空押しは浅い沈み込みだけ。
func press(accepted: bool) -> void:
	_t = 0.0
	_hit = accepted


## PERFECT: 白金の魔法陣が開く。
func perfect() -> void:
	_perfect_t = 0.0


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _shell == null:
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_time += real
	_t += real
	_perfect_t += real
	# 押した瞬間に底まで沈み、すぐ戻る
	var sink := (1.0 - smoothstep(0.05, 0.19, _t)) * (1.0 if _hit else 0.45)
	_pivot.position.y = 0.020 - config.cap_depth * sink
	var want: float = [0.30 + 0.12 * sin(_time * 1.8), 0.95 + 0.10 * sin(_time * 6.0), 0.10][mode]
	want *= 1.0 - 0.7 * dim
	_lit = lerpf(_lit, want, 1.0 - exp(-real * 18.0))
	var hit := exp(-_t * 9.0) if _hit else 0.0
	var gold := exp(-_perfect_t * 3.0) if _perfect_t < 2.0 else 0.0
	_shell.set_shader_parameter("energy", _lit + 0.7 * hit + 0.5 * gold)
	_shell.set_shader_parameter("core", 0.25 + 0.45 * _lit + 0.8 * hit)
	_shell.set_shader_parameter("flash", FxSettings.flash_amount(0.75 * hit + 0.35 * gold))
	_shell.set_shader_parameter("dust", 0.25 + 0.6 * _lit)
	var ink := Color(0.88, 1.0, 0.96).lerp(Color(1.0, 0.95, 0.70), clampf(gold, 0.0, 1.0))
	_label.modulate = Color(ink * (0.62 + 0.38 * clampf(_lit + hit, 0.0, 1.0)), 0.92)
	_label.outline_modulate = Color(0.0, 0.06, 0.07, 0.65)
	var r := clampf(_t / config.ripple_time, 0.0, 1.0) if _hit else 1.0
	_ripple.set_shader_parameter("t", r)
	var p := clampf(_perfect_t / config.perfect_time, 0.0, 1.0)
	_circle_node.visible = p < 1.0
	if _circle_node.visible:
		var o := 1.0 - pow(1.0 - clampf(p * 2.6, 0.0, 1.0), 3.0)
		_circle.set_shader_parameter("open", o)
		_circle.set_shader_parameter("spin", _perfect_t * 2.4)
		_circle.set_shader_parameter("amount", 1.15 * (1.0 - smoothstep(0.55, 1.0, p)))
		_circle_node.scale = Vector3.ONE * lerpf(0.55, 1.0, o)
	_light.light_energy = 0.02 * _lit + 0.12 * hit + 0.10 * gold
