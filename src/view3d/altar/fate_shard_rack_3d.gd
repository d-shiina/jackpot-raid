class_name FateShardRack3D
extends Node3D
## 運命の欠片の装填部。残りの回転数（SlotGame.spins_left + free_spins）を、受けに刺さった結晶の数で見せる。
## 数は sync() で渡された値がすべてで、ここでは数えない・減らさない。渡された数の変わり方に合わせて動かすだけ。
## 受けは 3 つ。4 回転め以降は左の石碑（ExtraCounter）に「+n」と小さな欠片で出す。

enum Why { SYNC, TURN, SPEND, GAIN }

## 砕けた光が起動核へ届いた。
signal absorbed
## 追加の回転を得て、欠片が組み上がり始めた。
signal gained(amount: int)

const SOCKETS := 3

var config: AltarFxConfig
## 粒子の行き先（起動核の中心、このノードの座標）。
var core_point := Vector3(0.0, -0.10, 0.22)
## いま見せている数。
var shown := 0
var dim := 0.0

var _holders: Array[Node3D] = []     # 受け 3 つ + 石碑の小さな欠片
var _shards: Array[MeshInstance3D] = []
var _glyphs: Array[MeshInstance3D] = []
var _sockets: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _glyph_mats: Array[ShaderMaterial] = []
var _gem_mats: Array[ShaderMaterial] = []
var _counter: MeshInstance3D
var _counter_label: Label3D
var _gain_label: Label3D
var _chips: MultiMeshInstance3D
var _chip_mat: ShaderMaterial
var _bursts: Array[Dictionary] = []
## 受けごとの動き: { state: none / load / still / spend / gain / fade, t }
var _anim: Array[Dictionary] = []
var _pending := -1                    # 見えていない間に始まったターン（見えてから装填する）
var _color := Color(0.3, 0.95, 0.8)
var _tint := Color.WHITE
var _light: OmniLight3D
var _time := 0.0
var _label_t := 9.0


func build(p_config: AltarFxConfig) -> void:
	config = p_config
	for i in SOCKETS:
		var at := Vector3((i - 1) * AltarLib.SOCKET_DX, 0.0, 0.0)
		_sockets.append(AltarLib.place(self, "Socket%02d" % (i + 1), "socket_shrine", at))
		_add_shard(at + Vector3(0, 0.020, 0), 1.0)
	_counter = AltarLib.place(self, "ExtraCounter", "counter_shrine", Vector3(-0.300, -0.024, 0.01))
	_add_shard(Vector3(-0.300, 0.128, 0.01), 0.42)
	_counter_label = _label(76, Color(0.86, 1.0, 0.95))
	_counter_label.position = Vector3(-0.300, 0.055, 0.036)
	_gain_label = _label(110, Color(1.0, 0.93, 0.62))
	_gain_label.text = "+1 SPIN"
	_gain_label.position = Vector3(0.0, 0.30, 0.05)
	_gain_label.no_depth_test = true
	_gain_label.render_priority = 5
	_gain_label.outline_render_priority = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = AltarLib.mesh_of("shard_chip")
	mm.instance_count = 48
	mm.visible_instance_count = 0
	_chips = MultiMeshInstance3D.new()
	_chips.name = "Chips"
	_chips.multimesh = mm
	_chips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chip_mat = AltarLib.material("shell").duplicate()
	_chip_mat.set_shader_parameter("energy", 1.3)
	_chip_mat.set_shader_parameter("flash", 0.35)
	_chip_mat.set_shader_parameter("clarity", 0.8)
	_chips.material_override = _chip_mat
	_chips.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	add_child(_chips)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.14, 0.14)
	_light.omni_range = 0.7
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	add_child(_light)


func _label(font_size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.font = GameTheme.sans(true)
	l.font_size = font_size
	l.pixel_size = 0.0008
	l.modulate = color
	l.outline_size = 22
	l.outline_modulate = Color(0.02, 0.07, 0.08)
	l.shaded = false
	l.visible = false
	add_child(l)
	return l


func _add_shard(at: Vector3, size: float) -> void:
	var h := Node3D.new()
	h.position = at
	h.scale = Vector3.ONE * size
	add_child(h)
	_glyphs.append(AltarLib.place(h, "Glyph", "shard_glyph_shrine"))
	var s := AltarLib.place(h, "Shard", "shard_shrine")
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.visible = false
	_holders.append(h)
	_shards.append(s)
	_mats.append(null)
	_glyph_mats.append(null)
	_anim.append({"state": &"none", "t": 0.0})


func set_look(look: Dictionary, skin: Dictionary) -> void:
	var s: StringName = look.series
	_color = skin.color
	_tint = look.tint
	_gem_mats.clear()
	for m in _sockets:
		AltarLib.swap(m, "socket_%s" % s)
	AltarLib.swap(_counter, "counter_%s" % s)
	for i in _shards.size():
		AltarLib.swap(_shards[i], "shard_%s" % s)
		AltarLib.swap(_glyphs[i], "shard_glyph_%s" % s)
		_mats[i] = AltarLib.own(_shards[i], "shell")
		_mats[i].set_shader_parameter("center", Vector3(0, 0.10, 0))
		_mats[i].set_shader_parameter("core_size", 0.045)
		_mats[i].set_shader_parameter("clarity", 0.62)
		_mats[i].set_shader_parameter("dust_scale", 80.0)
		_glyph_mats[i] = AltarLib.own(_glyphs[i], "rune")
		_glyph_mats[i].set_shader_parameter("color", AltarLib.vec((skin.color as Color).lerp(Color.WHITE, 0.65)))
	_chip_mat.set_shader_parameter("tint", AltarLib.vec(skin.color))
	_light.light_color = skin.color


## 残りの回転数を反映する。why は変わった理由（動きの選び方だけに使う）。
func sync(count: int, why: Why) -> void:
	count = maxi(count, 0)
	if why == Why.TURN:
		_pending = count
		return
	if _pending >= 0:
		if why == Why.SYNC and count == _pending:
			return              # 装填の途中。数は合っている
		_settle(_pending)
		_pending = -1
	if count == shown:
		return
	if why == Why.SPEND and count < shown:
		while shown > count:
			_spend()
	elif why == Why.GAIN and count > shown:
		var n := count - shown
		for i in n:
			shown += 1
			_start(mini(shown, SOCKETS + 1) - 1, &"gain")
			_burst(_top(mini(shown, SOCKETS + 1) - 1), true)
		_gain_label.text = "+%d SPIN" % n
		_label_t = 0.0
		gained.emit(n)
	else:
		_settle(count)


## 動きを付けずに、その数にする。
func _settle(count: int) -> void:
	shown = count
	for i in _anim.size():
		var on := count > i
		if not on and _anim[i].state in [&"still", &"load", &"gain"]:
			_start(i, &"fade")
		elif on:
			_start(i, &"still")


## ターンの始まり: 左から順に装填する。
func _load(count: int) -> void:
	shown = count
	for i in _anim.size():
		_start(i, &"load" if count > i else &"none", -config.load_gather - config.load_step * i)


## 最後に見えている欠片を砕いて、起動核へ送る。4 個以上あるときは石碑の数から減る。
func _spend() -> void:
	var i := mini(shown, SOCKETS + 1) - 1
	shown -= 1
	_burst(_top(i), false)
	if shown > SOCKETS:
		_start(i, &"gain", 0.12)   # 石碑の欠片はまだ残る。砕けて、すぐ次が出る
	else:
		_start(i, &"spend")
	AudioManager.play(&"shard_spend", -3.0)


func _start(i: int, state: StringName, t: float = 0.0) -> void:
	_anim[i] = {"state": state, "t": t}


func _top(i: int) -> Vector3:
	return _holders[i].position + Vector3(0, 0.10 * _holders[i].scale.x, 0)


## 砕けた破片。reverse は逆再生（追加の欠片が集まる）。
func _burst(from: Vector3, reverse: bool) -> void:
	var rng := FxSettings.rng
	var list: Array[Dictionary] = []
	for k in config.chips:
		var a := rng.randf() * TAU
		list.append({"start": from + Vector3(cos(a) * 0.020, rng.randf_range(-0.075, 0.085), sin(a) * 0.020),
			"out": Vector3(cos(a) * rng.randf_range(0.03, 0.10), rng.randf_range(-0.02, 0.10), sin(a) * 0.05 + 0.03),
			"spin": Vector3(rng.randf(), rng.randf(), rng.randf()) * 9.0, "size": rng.randf_range(0.45, 1.0), "lag": rng.randf() * 0.10})
	_bursts.append({"t": 0.0 if reverse else -config.spend_flash, "chips": list, "reverse": reverse, "done": false})


func is_loading() -> bool:
	return _anim.any(func(a: Dictionary) -> bool: return a.state == &"load")


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _mats[0] == null:
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_time += real
	if _pending >= 0:
		_load(_pending)
		_pending = -1
	var glow := 0.0
	for i in _anim.size():
		glow += _step(i, real)
	_light.light_energy = 0.05 * glow * (1.0 - 0.7 * dim)
	_step_bursts(real)
	var extra := shown - SOCKETS
	_counter.visible = extra > 0 or _holders[SOCKETS].visible
	_counter_label.visible = extra > 0
	_counter_label.text = "+%d" % extra
	_label_t += real
	_gain_label.visible = _label_t < config.gain_label_time
	if _gain_label.visible:
		var k := _label_t / config.gain_label_time
		_gain_label.position.y = 0.27 + 0.05 * (1.0 - pow(1.0 - k, 3.0))
		_gain_label.modulate.a = smoothstep(0.0, 0.08, k) * (1.0 - smoothstep(0.75, 1.0, k))
		_gain_label.outline_modulate.a = _gain_label.modulate.a


## 1 個ぶんの動き。返り値は明るさ（灯りの強さに使う）。
func _step(i: int, real: float) -> float:
	var a := _anim[i]
	var before: float = a.t
	a.t += real
	var h := _holders[i]
	var s := _shards[i]
	var m := _mats[i]
	var c := config
	var t: float = a.t
	var energy := 1.0 + 0.14 * sin(_time * 2.4 + i * 1.3)
	var flash := 0.0
	var crack := 0.0
	var fade := 1.0
	var lift := 0.0
	var size := 1.0
	match a.state:
		&"none":
			h.visible = false
			return 0.0
		&"load":
			if t < 0.0:
				h.visible = false
				return 0.0
			if before < 0.0:
				AudioManager.play(StringName("shard_load_%d" % (mini(i, 2) + 1)), -5.0)
			var k := clampf(t / c.load_drop, 0.0, 1.0)
			lift = 0.10 * pow(1.0 - k, 2.0)
			size = lerpf(0.4, 1.0, smoothstep(0.0, 0.5, k))
			fade = smoothstep(0.0, 0.35, k)
			flash = 0.8 * smoothstep(0.75, 1.0, k)
			if k >= 1.0:
				_start(i, &"still")
				_anim[i]["pop"] = 1.0
		&"gain":
			if t < 0.0:
				return 0.0
			var k := clampf(t / c.gain_time, 0.0, 1.0)
			crack = 1.0 - smoothstep(0.4, 0.95, k)
			fade = smoothstep(0.15, 0.8, k)
			flash = 0.9 * smoothstep(0.6, 0.9, k)
			if k >= 1.0:
				_start(i, &"still")
				_anim[i]["pop"] = 1.0
		&"still":
			var pop: float = a.get("pop", 0.0)
			flash = 0.7 * pop * pop
			a["pop"] = move_toward(pop, 0.0, real * 3.5)
		&"spend":
			flash = smoothstep(0.0, c.spend_flash, t)
			crack = smoothstep(c.spend_flash * 0.4, c.spend_crack, t)
			fade = 1.0 - smoothstep(c.spend_crack * 0.7, c.spend_crack * 1.25, t)
			energy = 1.4
			if fade <= 0.0:
				_start(i, &"none")
		&"fade":
			fade = 1.0 - clampf(t / 0.3, 0.0, 1.0)
			energy *= fade
			if fade <= 0.0:
				_start(i, &"none")
	h.visible = fade > 0.0
	s.position.y = lift
	s.scale = Vector3.ONE * size
	_glyphs[i].position.y = lift
	var on := 1.0 - 0.65 * dim
	m.set_shader_parameter("energy", energy * on)
	m.set_shader_parameter("core", 0.60 * on)
	m.set_shader_parameter("flash", FxSettings.flash_amount(flash))
	m.set_shader_parameter("crack", crack)
	m.set_shader_parameter("fade", fade)
	_glyph_mats[i].set_shader_parameter("amount", (0.95 + 0.5 * flash) * fade * on)
	return fade * (0.5 + flash) if i < SOCKETS else 0.0


func _step_bursts(real: float) -> void:
	var n := 0
	var mm := _chips.multimesh
	for b in _bursts:
		b.t += real
		var t: float = b.t
		if t < 0.0:
			continue
		var total := config.gain_time if b.reverse else config.spend_fly
		if not b.reverse and not b.done and t >= total * 0.8:
			b.done = true
			absorbed.emit()
		for ch: Dictionary in b.chips:
			if n >= mm.instance_count:
				break
			var k := clampf((t - float(ch.lag) * total) / (total * 0.9), 0.0, 1.0)
			var p: Vector3
			var size: float = ch.size
			if b.reverse:
				var u := 1.0 - k
				p = (ch.start as Vector3) + (ch.out as Vector3) * 2.6 * u * (1.0 + u)
				size *= smoothstep(0.0, 0.2, k) * (1.0 - smoothstep(0.85, 1.0, k))
			else:
				# いったん弾けて、回路をたどるように下へ吸い込まれる
				var out: Vector3 = (ch.start as Vector3) + (ch.out as Vector3) * (1.0 - pow(1.0 - minf(k * 2.2, 1.0), 2.0))
				var pull := smoothstep(0.30, 1.0, k)
				p = out.lerp(core_point, pull * pull)
				size *= 1.0 - 0.75 * pull
				if k >= 1.0:
					size = 0.0
			var basis := Basis.from_euler((ch.spin as Vector3) * k).scaled(Vector3.ONE * maxf(size, 0.001))
			mm.set_instance_transform(n, Transform3D(basis, p))
			n += 1
	_bursts = _bursts.filter(func(b: Dictionary) -> bool: return b.t < (config.gain_time if b.reverse else config.spend_fly))
	mm.visible_instance_count = n
