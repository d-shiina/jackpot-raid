class_name ReleaseFx
extends Node
## 魔力ゲージと運命解放の見せ方（docs/FATE_RELEASE.md 5 章）。結果には関わらない。
## ・ALL PERFECT で完成した魔法陣から魔力が飛び出し、ゲージに吸い込まれる
## ・ゲージ最大・発動・終了の音と光、解放中の画面の縁の光と BGM の追加レイヤー
## 入力もレバーも待たせない。リールの上には何も重ねない。

## 魔法陣の「解放の瞬間」までの秒数。魔法陣の合図（burst_from）が来ないときだけ、この時間で飛ばす。
const FALLBACK_DELAY := 0.3
const FLIGHT := 0.62
const MOTES := 26

var hud: FateGaugeHud
var stage: SlotStage3D
var _layer: Control
var _edge: ReleaseEdge
var _flight: ManaFlight
var _wait := -1.0
var _pending: Dictionary = {}
## 魔法陣の解放を待っている間は true を返す。その間は、合図なしで飛ばす時計を進めない。
var is_waiting: Callable
var _active := false


func setup(p_stage: SlotStage3D, p_hud: FateGaugeHud, layer: Control) -> void:
	stage = p_stage
	hud = p_hud
	_layer = layer
	_edge = ReleaseEdge.new()
	_layer.add_child(_edge)
	_layer.move_child(_edge, 0)
	_flight = ManaFlight.new()
	_layer.add_child(_flight)
	_flight.arrived.connect(_on_arrived)


## SlotGame.mana_changed
func on_changed(snap: Dictionary) -> void:
	# 増えたぶんは、粒が届いてから見せる
	var gaining: bool = float(snap.mana) > hud.shown_mana and not snap.active
	hud.apply(snap, gaining)
	if not snap.active and _active:
		_set_active(false)
	if int(snap.mana) == 0:
		_wait = -1.0
		_pending = {}
		_flight.stop()


## SlotGame.mana_gained
func on_gained(info: Dictionary) -> void:
	_pending = info
	_wait = FALLBACK_DELAY


## 固有能力で得た魔力（SlotGame.ability_triggered）。目押しで得たぶんがあれば、同じ粒に乗せる。
func on_ability(info: Dictionary) -> void:
	if int(info.mana) <= 0:
		return
	if _pending.is_empty():
		_wait = FALLBACK_DELAY
	_pending = {"gained": int(_pending.get("gained", 0)) + int(info.mana), "became_ready": _pending.get("became_ready", false) or info.became_ready}


## 魔法陣が解放した瞬間に、その中心（ワールド座標）から飛ばす。
func burst_from(world_position: Vector3) -> void:
	if _pending.is_empty():
		return
	_wait = -1.0
	_launch(_above_reels(world_position))


func on_started(_snap: Dictionary) -> void:
	_set_active(true)
	AudioManager.play(&"release_start")
	stage.cabinet.flash_gems(2.0)
	stage.flash.flash(Color(0.55, 1.0, 0.92), FxSettings.flash_amount(0.35), 0.45)
	stage.camera.shake(0.35, 0.25)


func on_ended() -> void:
	AudioManager.play(&"release_end")
	_set_active(false)


## やり直し・次の戦闘。
func reset() -> void:
	_wait = -1.0
	_pending = {}
	_flight.stop()
	_set_active(false)


## 「残り n」は次の回転の数なので、最後の 1 回転を回している間も続ける。
func _set_active(on: bool) -> void:
	if on == _active:
		return
	_active = on
	_edge.target = 1.0 if on else 0.0
	AudioManager.set_bgm_layer(&"release" if on else &"")


func _process(delta: float) -> void:
	if _wait >= 0.0 and not (is_waiting.is_valid() and is_waiting.call()):
		_wait -= delta / maxf(Engine.time_scale, 0.01)
		if _wait < 0.0:
			_launch(_above_reels(stage.cabinet.cell_position(1, 0)))


## 粒の出どころ。リールに重なる点なら、すぐ上の液晶から出す。
func _above_reels(world: Vector3) -> Vector2:
	var at := stage.camera.unproject_position(world)
	return Vector2(at.x, minf(at.y, stage.camera.unproject_position(stage.cabinet.window_top(1)).y - 40.0))


func _launch(from: Vector2) -> void:
	AudioManager.play(&"mana_absorb")
	_flight.launch(from, hud.ring_position(), MOTES + 8 * int(_pending.get("gained", 1)), FLIGHT)


func _on_arrived() -> void:
	var full: bool = _pending.get("became_ready", false)
	_pending = {}
	hud.absorb()
	if full:
		AudioManager.play(&"mana_full")
		stage.cabinet.flash_gems(1.4)


## 魔力の粒。画面の上を、少し膨らんだ弧を描いてゲージへ吸い込まれる。
class ManaFlight:
	extends Control
	signal arrived
	var _t := -1.0
	var _dur := 0.6
	var _from := Vector2.ZERO
	var _to := Vector2.ZERO
	var _motes: Array[Dictionary] = []

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		material = ReelCutout.material()
		visible = false

	func launch(from: Vector2, to: Vector2, count: int, dur: float) -> void:
		_from = from
		_to = to
		_dur = dur
		_t = 0.0
		visible = true
		_motes.clear()
		var rng := FxSettings.rng
		for i in count >> (2 - FxSettings.vfx_quality):
			_motes.append({"delay": rng.randf() * 0.28, "bend": Vector2(rng.randf_range(-260, 160), rng.randf_range(-260, 120)),
				"spread": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(20, 120), "size": rng.randf_range(2.5, 6.0),
				"gold": rng.randf() < 0.35})

	func stop() -> void:
		_t = -1.0
		visible = false

	func _process(delta: float) -> void:
		if _t < 0.0:
			return
		_t += delta / maxf(Engine.time_scale, 0.01)
		queue_redraw()
		if _t >= _dur + 0.28:
			stop()
			arrived.emit()

	func _at(m: Dictionary, k: float) -> Vector2:
		var a: Vector2 = _from + m.spread * minf(k * 3.0, 1.0)
		var mid: Vector2 = (_from + _to) * 0.5 + m.bend
		var e := k * k
		return a.lerp(mid, e).lerp(mid.lerp(_to, e), e)

	func _draw() -> void:
		if _t < 0.0:
			return
		for m in _motes:
			var k: float = clampf((_t - m.delay) / _dur, 0.0, 1.0)
			if k <= 0.0 or k >= 1.0:
				continue
			var col := GameTheme.HILITE if m.gold else GameTheme.MANA
			var p := _at(m, k)
			var fade := minf(k * 6.0, 1.0)
			for j in 5:
				draw_line(_at(m, maxf(k - 0.02 * j, 0.0)), _at(m, maxf(k - 0.02 * (j + 1), 0.0)), Color(col, fade * (0.6 - 0.11 * j)), m.size * (0.9 - 0.13 * j), true)
			draw_circle(p, m.size * 1.9, Color(col, 0.22 * fade), true, -1.0, true)
			draw_circle(p, m.size * 0.7, Color(0.95, 1.0, 0.98, fade), true, -1.0, true)


## 解放中に画面の縁だけが青緑に光る。中央（リール・敵）は暗くも明るくもしない。
class ReleaseEdge:
	extends ColorRect
	const CODE := "shader_type canvas_item;
uniform float amount = 0.0;
uniform float time_sec = 0.0;
void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	float edge = smoothstep(0.80, 1.06, max(p.x, p.y * 0.98));
	float wave = 0.82 + 0.18 * sin(UV.x * 9.0 + time_sec * 1.3) * sin(UV.y * 7.0 - time_sec * 0.9);
	vec3 col = mix(vec3(0.30, 0.89, 0.81), vec3(1.0, 0.86, 0.5), smoothstep(0.94, 1.08, max(p.x, p.y)));
	COLOR = vec4(col, edge * wave * amount * 0.55);
}"
	var target := 0.0
	var _amount := 0.0
	var _time := 0.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sh := Shader.new()
		sh.code = CODE
		var mat := ShaderMaterial.new()
		mat.shader = sh
		material = mat
		visible = false

	func _process(delta: float) -> void:
		if _amount == target and target == 0.0:
			visible = false
			return
		visible = true
		_time += delta
		_amount = move_toward(_amount, target, delta * 3.0)
		(material as ShaderMaterial).set_shader_parameter("amount", _amount)
		(material as ShaderMaterial).set_shader_parameter("time_sec", _time)
