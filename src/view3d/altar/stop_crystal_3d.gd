class_name StopCrystal3D
extends Node3D
## 停止結晶（J / K / L）1 つ。台座・底の文様・立体の文字・水晶・波紋・PERFECT の魔法陣。見た目だけで、入力の判定は持たない。

const LETTER := preload("res://shaders/altar_letter.gdshader")
const WELL := preload("res://shaders/altar_well.gdshader")

enum Mode { IDLE, READY, DONE }

var config: AltarFxConfig
var mode: Mode = Mode.IDLE
var dim := 0.0
var cap: MeshInstance3D
var base: MeshInstance3D

var _pivot: Node3D
var _letters: Array[ShaderMaterial] = []
var _well: ShaderMaterial
var _rune: ShaderMaterial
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
var _spin := 0.0


func build(p_config: AltarFxConfig, letter: String, index: int) -> void:
	config = p_config
	_time = index * 0.7
	base = AltarLib.place(self, "Base", "button_base_shrine")
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	_pivot.position.y = 0.020
	add_child(_pivot)
	# 底の文様の盤 → 立体の文字 → 水晶の殻、の順に重ねる。斜めから見ると、文字が水晶の中に浮いて見える
	_well = _plate(_pivot, 0.182, 0.004)
	# 金の縁（太らせた同じ文字）の上に、明るい文字
	_add_letter(letter, 0.9, 0.0225, Vector3(0.80, 0.55, 0.20))
	_add_letter(letter, 0.0, 0.0275, Vector3(1.0, 0.98, 0.90))
	cap = AltarLib.place(_pivot, "Cap", "button_cap_shrine")
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ripple = AltarLib.disc(self, "Ripple", AltarLib.RIPPLE, 0.52, Vector3(0, 0.050, 0))
	_circle = AltarLib.disc(self, "PerfectCircle", AltarLib.CIRCLE, 0.46, Vector3(0, 0.058, 0))
	_circle_node = get_node("PerfectCircle")
	_circle.set_shader_parameter("color", Vector3(1.0, 0.95, 0.78))
	_circle.set_shader_parameter("hole", 0.36)
	_circle.set_shader_parameter("fine", 0.018)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.12, 0)
	_light.omni_range = 0.5
	_light.shadow_enabled = false
	add_child(_light)


## 立体の文字を 1 枚。embolden で太らせると、上に重ねた文字の縁になる。
func _add_letter(letter: String, embolden: float, height: float, face: Vector3) -> void:
	var font := FontVariation.new()
	font.base_font = GameTheme.serif()
	font.variation_embolden = embolden
	var m := ShaderMaterial.new()
	m.shader = LETTER
	m.set_shader_parameter("face", face)
	var text := TextMesh.new()
	text.text = letter
	text.font = font
	text.font_size = 64
	text.pixel_size = 0.00172
	text.depth = 0.009
	text.curve_step = 1.0
	text.material = m
	var mi := MeshInstance3D.new()
	mi.name = "Letter"
	mi.mesh = text
	mi.rotation.x = -PI * 0.5
	mi.position.y = height
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(mi)
	_letters.append(m)


## 上を向いた丸い盤。
func _plate(parent: Node3D, size: float, height: float) -> ShaderMaterial:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.orientation = PlaneMesh.FACE_Y
	var m := ShaderMaterial.new()
	m.shader = WELL
	var mi := MeshInstance3D.new()
	mi.name = "Well"
	mi.mesh = q
	mi.material_override = m
	mi.position.y = height
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return m


func set_look(look: Dictionary, skin: Dictionary) -> void:
	_skin = skin
	_tint = look.tint
	AltarLib.swap(base, "button_base_%s" % look.series)
	AltarLib.swap(cap, "button_cap_%s" % look.series)
	_shell = AltarLib.own(cap, "shell")
	_shell.set_shader_parameter("tint", AltarLib.vec(_tint))
	_shell.set_shader_parameter("facet", 1.0 if look.series in [&"blood", &"maw"] else 0.0)
	_shell.set_shader_parameter("clarity", 0.20)
	_shell.set_shader_parameter("sheen", 0.32)
	_shell.set_shader_parameter("glint", 1.0)
	_shell.set_shader_parameter("center", Vector3(0, 0.012, 0))
	_shell.set_shader_parameter("core_size", 0.060)
	_shell.set_shader_parameter("dust_scale", 95.0)
	_circle.set_shader_parameter("kind", skin.kind)
	var glow := AltarLib.vec(skin.color) * AltarLib.vec(_tint)
	_well.set_shader_parameter("color", glow)
	_well.set_shader_parameter("deep", glow * 0.09)
	_well.set_shader_parameter("rays", [24.0, 18.0, 30.0, 16.0, 14.0, 36.0][int(skin.kind) % 6])
	for m in _letters:
		m.set_shader_parameter("glow", glow)
	_rune = AltarLib.own(base, "rune")
	_rune.set_shader_parameter("color", AltarLib.vec(skin.rune))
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
	_shell.set_shader_parameter("core", 0.10 + 0.22 * _lit + 0.8 * hit)
	_shell.set_shader_parameter("flash", FxSettings.flash_amount(0.75 * hit + 0.35 * gold))
	_shell.set_shader_parameter("dust", 0.25 + 0.6 * _lit)
	for m in _letters:
		m.set_shader_parameter("lit", clampf(_lit + hit, 0.0, 1.2))
		m.set_shader_parameter("gold", gold)
	_well.set_shader_parameter("lit", clampf(_lit, 0.0, 1.0))
	_well.set_shader_parameter("hit", FxSettings.flash_amount(hit))
	_spin += real * (0.10 + 0.55 * _lit + 5.0 * hit)
	_well.set_shader_parameter("spin", _spin)
	_rune.set_shader_parameter("amount", 0.70 + 0.45 * _lit + 0.8 * hit + 0.6 * gold)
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
