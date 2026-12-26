class_name ActivationCore3D
extends Node3D
## 起動核（Activation Core）。レバーに代わる、押し込み式の大きな魔力結晶。
## 台座・外と内の魔導リング・水晶の殻・中の紋章・外周装甲を別々の部品で持ち、押した瞬間からの経過時間で動かす。
## 見た目だけで、押せるかどうかは持たない（Cabinet3D が machine と lever_gate で決める）。
##
## 状態は 2 つ: SPIN（ふだん）と PUSH（「押せ！」: 核がせり上がり、リングが速く回って魔力が集まる）。
## PUSH の間に押すと pushed を出すだけで、回転も抽選も起こさない（いまは演出側から呼べる口だけを用意してある）。

enum Mode { SPIN, PUSH }

signal pushed

const PETALS := 6

var config: AltarFxConfig
var mode: Mode = Mode.SPIN
## 押せるか・暗くする量（Cabinet3D が毎コマ渡す）。
var ready_glow := false
var dim := 0.0
## 真覚醒で外周装甲が開いている量（0〜1）。
var open := 0.0
## 貯めた力を放っている量（0〜1）。花弁が外へ開き、結晶とリングが浮く（release_to で動かす）。
var release := 0.0
var crystal: MeshInstance3D
var base: MeshInstance3D

var _pivot: Node3D
var _outer: MeshInstance3D
var _inner: MeshInstance3D
var _emblem: MeshInstance3D
var _petals: Array[Node3D] = []
var _petal_meshes: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _shell: ShaderMaterial
var _emblem_mat: ShaderMaterial
var _rune: ShaderMaterial
var _circle: ShaderMaterial
var _circle_node: Node3D
var _t := 99.0            # 押してからの秒
var _accepted := false
var _charge := 0.0        # 流れ込んだ魔力の光
var _push := 0.0          # PUSH の出具合
var _spin_a := 0.0
var _spin_b := 0.0
var _boost := 0.0
var _lit := 0.0
var _time := 0.0
var _beat := 0.0
var _skin: Dictionary = {}
var _release_to := 0.0
var _release_speed := 0.0


func build(p_config: AltarFxConfig) -> void:
	config = p_config
	base = AltarLib.place(self, "CoreBase", "core_base_shrine")
	_outer = AltarLib.place(self, "OuterRing", "core_outer_shrine", Vector3(0, 0.026, 0))
	_inner = AltarLib.place(self, "InnerRing", "core_inner_shrine", Vector3(0, 0.020, 0))
	_pivot = Node3D.new()
	_pivot.name = "CoreCrystal"
	add_child(_pivot)
	_emblem = AltarLib.place(_pivot, "Emblem", "core_emblem_shrine", Vector3(0, 0.014, 0))
	crystal = AltarLib.place(_pivot, "Shell", "core_crystal_shrine", Vector3(0, 0.014, 0))
	crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in PETALS:
		var arm := Node3D.new()
		arm.rotation.y = TAU * (i + 0.5) / PETALS
		add_child(arm)
		var hinge := Node3D.new()
		hinge.position = Vector3(0, 0.030, 0.176)
		arm.add_child(hinge)
		_petals.append(hinge)
		_petal_meshes.append(AltarLib.place(hinge, "Petal", "core_petal_shrine"))
	_circle = AltarLib.disc(self, "Circle", AltarLib.CIRCLE, 0.62, Vector3(0, 0.050, 0))
	_circle_node = get_node("Circle")
	_circle.set_shader_parameter("hole", 0.60)
	_light = OmniLight3D.new()
	_light.name = "CoreEmission"
	_light.position = Vector3(0, 0.20, 0)
	_light.omni_range = 1.1
	_light.shadow_enabled = false
	add_child(_light)


## look: { series, tint }、skin: AltarSkinTable.series の 1 つ。
func set_look(look: Dictionary, skin: Dictionary) -> void:
	var s: StringName = look.series
	_skin = skin
	AltarLib.swap(base, "core_base_%s" % s)
	AltarLib.swap(_outer, "core_outer_%s" % s)
	AltarLib.swap(_inner, "core_inner_%s" % s)
	AltarLib.swap(_emblem, "core_emblem_%s" % s)
	AltarLib.swap(crystal, "core_crystal_%s" % s)
	for p in _petal_meshes:
		AltarLib.swap(p, "core_petal_%s" % s)
	_shell = AltarLib.own(crystal, "shell")
	_shell.set_shader_parameter("tint", AltarLib.vec(look.tint))
	_shell.set_shader_parameter("clarity", 0.30 * float(_skin.get("heart", 1.0)))
	_shell.set_shader_parameter("center", Vector3(0, 0.030, 0))
	_shell.set_shader_parameter("core_size", 0.055)
	_emblem_mat = AltarLib.own(_emblem, "emblem")
	_rune = AltarLib.own(_outer, "rune")
	_rune.set_shader_parameter("color", AltarLib.vec(skin.rune))
	_circle.set_shader_parameter("color", AltarLib.vec(_color()))
	_circle.set_shader_parameter("kind", skin.kind)


func _color() -> Color:
	return _skin.get("color", Color(0.26, 0.95, 0.80))


## 押された。accepted が偽なら、浅く沈むだけ（空押し）。
func press(accepted: bool) -> void:
	_t = 0.0
	_accepted = accepted
	if accepted:
		_boost = 0.0


## 欠片の魔力が届いた。
func absorb(amount: float = 1.0) -> void:
	_charge = maxf(_charge, amount)


## 力を放つ量を amount へ、seconds かけて動かす。0 秒ならすぐ。
func release_to(amount: float, seconds: float) -> void:
	_release_to = amount
	_release_speed = absf(amount - release) / seconds if seconds > 0.0 else 0.0
	if seconds <= 0.0:
		release = amount


## 光の出口（結晶のすぐ上、ワールド座標）。
func release_point() -> Vector3:
	return _pivot.global_transform * Vector3(0, 0.09, 0)


## 「押せ！」の状態にする / 戻す。
func set_push_prompt(on: bool) -> void:
	mode = Mode.PUSH if on else Mode.SPIN


## PUSH の間に押した。受け付けたら true（ふだんの回転には渡さない）。
func try_push() -> bool:
	if mode != Mode.PUSH:
		return false
	press(true)
	absorb(1.5)
	set_push_prompt(false)
	pushed.emit()
	return true


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _shell == null:
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_time += real
	_t += real
	release = move_toward(release, _release_to, real * _release_speed)
	var c := config
	_push = move_toward(_push, 1.0 if mode == Mode.PUSH else 0.0, real * 3.5)
	var on := (1.0 - 0.8 * dim) * (1.0 if ready_glow or mode == Mode.PUSH else 0.25)
	on = maxf(on, release)   # 操作を暗くしている間も、力を放つ核だけは光る
	_lit = move_toward(_lit, on, real * 6.0)
	# 沈み込み: すぐ沈んで、少し保って戻る
	var depth := smoothstep(0.0, c.sink_time, _t) * (1.0 - smoothstep(c.rise_at, c.press_end, _t))
	if not _accepted:
		depth *= 0.35
	var breathe := 0.003 * sin(_time * 2.2) * _lit
	_pivot.position.y = -c.press_depth * depth + breathe + 0.060 * _push + 0.018 * open + 0.075 * release
	# 中の光: 中心へ集まってから、リングと回路へ抜ける
	var gather := 0.0
	var burst := 0.0
	if _accepted:
		gather = smoothstep(c.converge_at, c.converge_at + 0.05, _t) * (1.0 - smoothstep(c.circuit_at, c.press_end + 0.15, _t))
		burst = smoothstep(c.absorb_at, c.absorb_at + 0.03, _t) * exp(-maxf(_t - c.absorb_at, 0.0) * 5.0)
		if _t >= c.ring_at and _t < c.ring_at + 0.1:
			_boost = c.ring_boost
	_boost = move_toward(_boost, 0.0, real * c.ring_boost * 1.1)
	_charge = move_toward(_charge, 0.0, real * 2.2)
	var rate := c.ring_speed * _lit + _boost + 9.0 * _push + 12.0 * release
	_spin_a += rate * real
	_spin_b -= rate * 1.45 * real
	_outer.rotation.y = _spin_a
	_inner.rotation.y = _spin_b
	_emblem.rotation.y = _spin_a * 0.35
	_inner.position.y = 0.020 + 0.018 * _push - 0.010 * depth + 0.050 * release
	_outer.position.y = 0.026 + 0.022 * release
	# 脈動（血の祭壇）
	_beat = 0.0
	if float(_skin.beat) > 0.0:
		var b := fposmod(_time * float(_skin.beat), 1.0)
		_beat = exp(-b * 9.0) + 0.7 * exp(-absf(b - 0.22) * 14.0) * AltarLib.since(0.22, b)
	var flick := 0.0
	if float(_skin.jitter) > 0.0:
		flick = 0.5 * AltarLib.since(0.93, FxSettings.rng.randf()) if not FxSettings.reduce_flashing else 0.0
	var pulse := (0.5 + 0.5 * sin(_time * 3.0)) * _lit
	var energy := 0.16 + 0.60 * _lit + 0.18 * pulse + 0.35 * _beat * _lit + 0.8 * _charge + 0.4 * _push + 0.15 * release
	_shell.set_shader_parameter("energy", energy * lerpf(float(_skin.get("heart", 1.0)), 1.0, 0.4))
	_shell.set_shader_parameter("core", (0.35 + 0.35 * _lit) * float(_skin.get("heart", 1.0)) + 1.1 * gather + 0.5 * _push + 0.25 * _beat)
	_shell.set_shader_parameter("core_size", lerpf(0.055, 0.030, gather) * (1.0 + 0.8 * burst))
	_shell.set_shader_parameter("swirl", clampf(gather + _push, 0.0, 1.0))
	_shell.set_shader_parameter("flash", FxSettings.flash_amount(0.55 * burst + 0.35 * _charge + 0.3 * flick * _lit))
	_shell.set_shader_parameter("dust", 0.35 + 0.8 * _lit)
	_emblem_mat.set_shader_parameter("glow", 0.12 + 0.55 * _lit + 0.9 * gather + 0.5 * _charge + 0.3 * _beat)
	_rune.set_shader_parameter("amount", 0.30 + 0.65 * _lit + 1.0 * clampf(_boost / c.ring_boost, 0.0, 1.0) + 0.6 * _push)
	_circle.set_shader_parameter("spin", _spin_b * 0.5)
	_circle.set_shader_parameter("amount", (0.34 + 0.10 * pulse) * _lit * (1.0 - 0.5 * dim) + 0.9 * burst + 0.8 * _push + 0.45 * open + 0.5 * release)
	_circle_node.scale = Vector3.ONE * (1.0 + 0.22 * burst + 0.25 * _push + 0.35 * open + 0.40 * release)
	_light.light_color = _color().lerp(Color.WHITE, 0.25)
	_light.light_energy = 0.02 + 0.06 * _lit + 0.22 * burst + 0.14 * _push + 0.08 * open + 0.08 * release
	for i in PETALS:
		# 真覚醒では外へ開き、押すと少し締まる
		_petals[i].rotation.x = deg_to_rad(c.petal_open_deg) * maxf(open, release) + deg_to_rad(-6.0) * depth
		_petals[i].position.y = 0.030 + 0.012 * maxf(open, release)
