class_name CelebrationFx
extends Node3D
## 祝福演出の映像。apply(t) に時刻を渡すと、その瞬間の画面になる（前の状態に頼らない）。
## だから、完全に止める・巻き戻す・スローで見る・途中から見る、がどれも同じ仕組みで効く。
## 結果には一切関与しない。全リールが止まったあとだけ使う（目押しの邪魔をしない、決まり 9）。

const SEVEN := preload("res://data/rainbow_seven.tres")
const PARTICLES := preload("res://shaders/celebration/cel_particles.gdshader")
const SCREEN := preload("res://shaders/celebration/cel_screen.gdshader")
const SHATTER := preload("res://shaders/celebration/cel_shatter.gdshader")
const SKY := preload("res://shaders/celebration/cel_sky.gdshader")
const RING := preload("res://shaders/rush_ring.gdshader")
const GLYPHS := preload("res://assets/art/textures/glyph_sheet.png")
static var config: CelebrationConfig = preload("res://data/celebration_config.tres")
const WORD_LAYERS := 8
const MAX_RINGS := 5
## 題字が着地の何秒前に現れるか（出方ごと）。
const WORD_LEAD := {&"slam": 0.10, &"drop": 0.14, &"sides": 0.16, &"far": 0.42, &"descend": 0.30}

var stage: SlotStage3D
var world: RushWorldFx

var _score: CelebrationScore
var _look: Dictionary
var _busy := false

var _gather: ShaderMaterial
var _shards: ShaderMaterial
var _ribbons: ShaderMaterial
var _rain: ShaderMaterial
var _coins: ShaderMaterial
var _nodes: Array[MultiMeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var _glyphs: Array[MeshInstance3D] = []
var _glyph_order: PackedFloat32Array = []       # 0（最初に光る）〜 1（最後 = 中央の頂点）
var _words: Array[Node3D] = []
var _burst := false
var _word_fit: PackedFloat32Array = [1.0, 1.0]
var _light: OmniLight3D
var _sky: MeshInstance3D
var _sky_mat: ShaderMaterial
## 上位 RUSH の間に出し続ける空の濃さと光の強さ（なし / 天の門 / 神域）。後ろの敵が見え、白くならないように薄く重ねる。
const HELD_SKY := [0.0, 0.20, 0.40]
const HELD_POWER := [0.72, 0.34, 0.62]
var _held_sky := 0                              # 演出の外で出し続けている空（上位 RUSH の間）
var _sky_time := 0.0
var _seven := false                     # 虹 7 が揃ったときの演出を足すか
var _omen := 0
var _rect: ColorRect
var _screen: ShaderMaterial
var _shatter: MeshInstance2D
var _shatter_mat: ShaderMaterial
var _has_shot := false
var _boss_faded := false


func setup(p_stage: SlotStage3D, p_world: RushWorldFx) -> void:
	stage = p_stage
	world = p_world
	_gather = _particles(0, config.gather_count, 101)
	_shards = _particles(1, config.shard_count, 102)
	_ribbons = _particles(2, config.ribbon_count, 103)
	_rain = _particles(3, config.rain_count, 104)
	_coins = _particles(4, config.coin_count, 105)
	_build_rings()
	_build_glyphs()
	_build_words()
	_build_sky()
	_build_screen()
	_light = OmniLight3D.new()
	_light.position = config.focus + Vector3(0.0, 0.1, 0.9)
	_light.omni_range = 8.0
	_light.shadow_enabled = false
	_light.light_energy = 0.0
	add_child(_light)
	# 粒・輪・古代文字・題字も、リールの後ろの映像の中に映す
	for n: Node3D in _nodes + _rings + _glyphs:
		stage.lcd.show_inside(n)
	for w in _words:
		stage.lcd.show_front(w)
	FxSettings.changed.connect(_apply_quality)
	_apply_quality()
	clear()


func _process(delta: float) -> void:
	# 上位 RUSH の間は、専用の空を出し続ける（演出中は apply() が決める）
	if _busy:
		return
	_held_sky = world.domain
	var level := world.domain_level() * float(HELD_SKY[_held_sky])
	_sky.visible = level > 0.004
	_sky_mat.set_shader_parameter("rainbow", 0.0)
	_sky_mat.set_shader_parameter("cold", 0.0)
	_sky_mat.set_shader_parameter("abyss", 0.0)
	if _sky.visible:
		_sky_time += delta * maxf(world.time_scale, 0.0)
		_set_sky(_held_sky, level, 1.0, HELD_POWER[_held_sky], _sky_time)


## 演出の準備。score に合わせて題字と色を整える。
func prepare(score: CelebrationScore) -> void:
	_score = score
	_look = config.look(score.tier)
	_busy = true
	_has_shot = false
	var c: Color = _look.color
	var c2: Color = _look.color2
	for m: ShaderMaterial in [_gather, _shards, _ribbons, _rain, _coins]:
		m.set_shader_parameter("color", _vec(c))
		m.set_shader_parameter("color2", _vec(c2))
		m.set_shader_parameter("rainbow", _look.grain_rainbow)
		m.set_shader_parameter("focus", config.focus)
	_rain.set_shader_parameter("rise", 1.0 if float(_look.rain_speed) < 0.0 else 0.0)
	for r in _rings:
		(r.material_override as ShaderMaterial).set_shader_parameter("color", _vec(_look.wave))
	_screen.set_shader_parameter("color", _vec(c))
	_screen.set_shader_parameter("color2", _vec(c2))
	_screen.set_shader_parameter("wave_color", _vec(_look.wave))
	_screen.set_shader_parameter("rainbow", _look.rainbow)
	_screen.set_shader_parameter("tint", _vec(_look.tint))
	# 虹 7 が揃ったとき（そのまま RUSH へ続くときも）は、虹 7 だけの演出を足す。上位 RUSH では魔法陣の中央に扉が開く
	_seven = score.lead_tier == &"rainbow"
	_omen = (4 if int(_look.omen) == 1 else 3) if _seven else int(_look.omen)
	_screen.set_shader_parameter("omen", _omen)
	_sky_mat.set_shader_parameter("rainbow", _look.sky_rainbow)
	_sky_mat.set_shader_parameter("color", _vec(c))
	_sky_mat.set_shader_parameter("color2", _vec(c2))
	_screen.set_shader_parameter("linear_canvas", false)      # 液晶の合成の画面は、いつも sRGB
	_shatter_mat.set_shader_parameter("linear_canvas", false)
	_light.light_color = c
	world.set_circuit_color(c)
	for i in _words.size():
		var words: Array = _look.words
		_words[i].visible = false
		if i < words.size():
			_set_word(i, words[i][0])


## いまの画面を写し取る（空間破壊で割れて飛ぶ「元の世界」）。暗くなる前に 1 回だけ呼ぶ。
func capture_world() -> void:
	if not needs_capture() or DisplayServer.get_name() == "headless":
		return
	var img := stage.lcd.picture()
	if img == null or img.is_empty():
		return
	_shatter_mat.set_shader_parameter("shot", ImageTexture.create_from_image(img))
	_has_shot = true


func needs_capture() -> bool:
	return _score != null and _look.shatter


## 全部片付けて、演出の前の画面へ戻す。
func clear() -> void:
	_busy = false
	for n in _nodes:
		n.visible = false
	for r in _rings:
		r.visible = false
	for g in _glyphs:
		g.visible = false
	for w in _words:
		w.visible = false
	_rect.visible = false
	_shatter.visible = false
	_light.light_energy = 0.0
	_fade_boss(0.0)
	if stage and stage.cabinet:
		stage.cabinet.set_lamps(1.0, 1.0, 1.0)
	if world:
		world.set_circuit(0.0, 9.0)
	if stage and stage.camera:
		stage.camera.release_drive()


## 時刻 t の画面を作る。
func apply(t: float) -> void:
	if _score == null:
		return
	if _score.tier == &"normal":
		_apply_normal(t)
		return
	var s := _score
	var vt := s.visual_time(t)
	var r := t - s.release                                  # 解放からの秒数（負なら前）
	var p1 := clampf(t / maxf(s.charge_at, 0.01), 0.0, 1.0)
	var p2 := clampf((t - s.charge_at) / maxf(s.still_at - s.charge_at, 0.01), 0.0, 1.0)
	var still := t >= s.still_at and r < 0.0
	var after := clampf((t - s.after_at) / maxf(s.end - s.after_at, 0.01), 0.0, 1.0)
	var quiet := 1.0 - smoothstep(0.0, 1.0, after)          # 余韻で 1 → 0
	var beat := _beat(t)                                    # 直近の着地からの脈（1 → 0）
	_set_burst(r >= 0.0 and bool(_look.burst))
	_particles_at(vt, r, p1, p2, still, after)
	_rings_at(t)
	_glyphs_at(t, r, p1, p2, still, quiet, beat)
	_words_at(t, after)
	_sky_at(vt, r, after, beat)
	_screen_at(t, r, p1, p2, still, beat, quiet)
	_camera_at(t, r, p1, p2, after)
	_lamps_at(t, r)
	if _look.rainbow > 0.5:
		_light.light_color = (_look.color as Color).lerp(Color.from_hsv(fmod(maxf(r, 0.0) * 0.6, 1.0), 0.65, 1.0), 0.6 * _look.rainbow)
	_light.light_energy = 0.0 if still else (0.5 * p1 + 1.2 * p2 if r < 0.0 else (3.2 * exp(-r * 3.0) + 1.1 + 1.0 * beat) * quiet)
	var hide := 0.0
	if _look.hide_enemy and r >= 0.0:
		hide = 1.0 - smoothstep(s.after_at + 0.5, s.end - 0.1, t)
	_fade_boss(hide)


## 着地（解放と文字）からの脈。着地の瞬間が 1 で、すぐ減衰する。
func _beat(t: float) -> float:
	return exp(-_since_hit(t) * 5.0)


## 直近の着地からの秒数（まだなければ、とても大きい値）。
func _since_hit(t: float) -> float:
	var last := -1.0
	if t >= _score.release:
		last = _score.release
	for h in _score.hits:
		if t >= h:
			last = h
	return t - last if last >= 0.0 else 1000.0


## 通常当たり: 短い黄金の発光だけ（リールも画面も隠さない）。
func _apply_normal(t: float) -> void:
	var g := exp(-t * 4.5) * smoothstep(0.0, 0.03, t)
	world.set_circuit(1.7 * g, 1.6 + 9.0 * t)
	_light.light_energy = 2.6 * g
	for i in _glyphs.size():
		_glow_glyph(i, 2.4 * g * exp(-pow((_glyph_order[i] - t * 3.0) * 2.0, 2.0)))


func _particles_at(vt: float, r: float, p1: float, p2: float, still: bool, after: float) -> void:
	var s := _score
	# 吸い込み: 予感で現れ、蓄積で速く濃くなり、静止で空中に止まる
	var gather: float = _look.gather
	_nodes[0].visible = r < 0.0 and gather > 0.0
	if _nodes[0].visible:
		var k := vt - s.charge_at
		# 速さは蓄積で上がる（時刻の積分なので、どこから見ても同じ位置になる）
		var flow := vt * 0.8 + (k * k * 0.9 if k > 0.0 else 0.0)
		_gather.set_shader_parameter("t", flow)
		_gather.set_shader_parameter("rush", p2)
		_gather.set_shader_parameter("amount", gather * (0.9 * p1 + 1.3 * p2) * (0.30 if still else 1.0))
	var shards: float = _look.shards
	_nodes[1].visible = r >= 0.0 and r < 2.6 and shards > 0.0
	_shards.set_shader_parameter("t", maxf(r, 0.0))
	_shards.set_shader_parameter("amount", 2.4 * shards)
	var ribbons: float = _look.ribbons
	_nodes[2].visible = r >= 0.0 and r < 1.1 and ribbons > 0.0
	_ribbons.set_shader_parameter("t", maxf(r, 0.0))
	_ribbons.set_shader_parameter("amount", 2.2 * ribbons)
	# 噴き上がるコイン: 解放から祝福の終わりまで出続け、出たものは落ち切るまで残る
	var fountain: float = _look.fountain
	_nodes[4].visible = r >= 0.0 and fountain > 0.0 and after < 1.0
	_coins.set_shader_parameter("t", maxf(r, 0.0))
	_coins.set_shader_parameter("glint_time", maxf(r, 0.0))
	_coins.set_shader_parameter("until", s.after_at - s.release)
	_coins.set_shader_parameter("amount", 1.5 * fountain * (1.0 - smoothstep(0.6, 1.0, after)))
	# 黄金の滝: 祝福で最大になり、余韻では舞い落ちる速さへ緩む
	var rain: float = _look.rain
	var fall := maxf(r, 0.0)
	_nodes[3].visible = r > 0.15 and rain > 0.0
	if _nodes[3].visible:
		var speed := absf(float(_look.rain_speed))
		var a := maxf(vt - (s.after_at - (s.release - s.still_at)), 0.0)
		var span := maxf(s.end - s.after_at, 0.1)
		_rain.set_shader_parameter("t", 4.6 * speed * (fall - a) + 4.6 * speed * (a - 0.42 * a * a / span))
		_rain.set_shader_parameter("glint_time", fall)
		_rain.set_shader_parameter("amount", 1.7 * rain * smoothstep(0.15, 0.7, r) * (1.0 - smoothstep(0.35, 1.0, after)))


## リールの灯り: 消える直前に一度またたいて、左から順に落ちる。解放で一斉に戻る。
func _lamps_at(t: float, r: float) -> void:
	var on := PackedFloat32Array([1.0, 1.0, 1.0])
	if r < 0.0:
		for i in mini(_score.lamps_off.size(), 3):
			var age := t - _score.lamps_off[i]
			on[i] = 1.0 if age < 0.0 else (0.45 if age > 0.025 and age < 0.05 else 0.0)
	stage.cabinet.set_lamps(on[0], on[1], on[2])


## 衝撃波の輪: 解放で大きく、着地ごとに小さく広がる。
func _rings_at(t: float) -> void:
	var events := PackedFloat32Array([_score.release])
	events.append_array(_score.hits)
	for i in _rings.size():
		var on := false
		# 輪は使い回す（着地の数が輪より多いときは、いちばん新しいものを優先）
		for k in range(events.size() - 1, -1, -1):
			if k % _rings.size() != i:
				continue
			var age := t - events[k]
			var life := 0.95 if k == 0 else 0.6
			if age >= 0.0 and age < life:
				on = true
				var size: float = _look.wave_size * (9.0 if k == 0 else 4.2 + 0.5 * k)
				var x := age / life
				_rings[i].scale = Vector3.ONE * maxf(size * (1.0 - pow(1.0 - x, 3.0)), 0.05)
				(_rings[i].material_override as ShaderMaterial).set_shader_parameter("amount", (2.2 if k == 0 else 1.1) * (1.0 - x) * (1.0 - x))
				if _look.rainbow > 0.5:
					var c := Color.from_hsv(fmod(0.17 * k + 0.5 * x, 1.0), 0.75, 1.0)
					(_rings[i].material_override as ShaderMaterial).set_shader_parameter("color", _vec((_look.wave as Color).lerp(c, _look.rainbow)))
				break
		_rings[i].visible = on


## 古代文字と筐体の回路: 予感で下から順に光り、蓄積で中央へ集まり、解放で一斉に点く。
func _glyphs_at(t: float, r: float, p1: float, p2: float, still: bool, quiet: float, beat: float) -> void:
	for i in _glyphs.size():
		var o := _glyph_order[i]
		var e := 0.0
		if still:
			e = 0.0
		elif r < 0.0:
			e = smoothstep(o - 0.02, o + 0.10, p1 * 1.12)
			e *= 0.85 + 0.9 * exp(-pow((p1 * 1.12 - o) * 9.0, 2.0))      # いま点いたばかりの文字は強く
			e = lerpf(e, 2.4 * smoothstep(p2 * 1.05 - 0.12, p2 * 1.05 + 0.05, o), p2)   # 外側から消えて、頂点へ集まる
		else:
			e = (1.0 + 2.2 * exp(-r * 2.6) + 1.4 * beat) * quiet
		_glow_glyph(i, e)
	if still:
		world.set_circuit(0.0, 0.4)
	elif r < 0.0:
		# 光の届く範囲: 予感で広がり、蓄積で中心へ縮む
		world.set_circuit(0.35 * p1 + 0.75 * p2 * p2, lerpf(0.4 + 3.4 * p1, 0.7, smoothstep(0.0, 1.0, p2)))
	else:
		world.set_circuit((0.85 + 0.9 * exp(-r * 2.2) + 0.45 * beat) * quiet, 9.0 if r > 0.18 else 0.7 + 50.0 * r)


func _glow_glyph(i: int, e: float) -> void:
	_glyphs[i].visible = e > 0.01
	if _glyphs[i].visible:
		var c: Color = (_look.color as Color).lerp(_look.color2, clampf(e * 0.3, 0.0, 0.7))
		if _look.rainbow > 0.5:
			c = c.lerp(Color.from_hsv(fmod(_glyph_order[i] + e * 0.1, 1.0), 0.6, 1.0), 0.6)
		(_glyphs[i].material_override as StandardMaterial3D).albedo_color = Color(c.r * e, c.g * e, c.b * e)


## 立体の題字: 着地の拍で手前から叩きつけられ、そのあとの拍で脈打つ。余韻で光になって昇る。
## 液晶を飛び出しているか。全リールが止まったあとの、解放の瞬間からだけ（目押し中のリールには何も重ならない）。
func _set_burst(on: bool) -> void:
	if on == _burst:
		return
	_burst = on
	for n: VisualInstance3D in _nodes + _rings:
		n.layers = 1 if on else BattleLcd3D.INSIDE_LAYER
	for w in _words:
		for l: VisualInstance3D in w.get_children():
			l.layers = 1 if on else BattleLcd3D.FRONT_LAYER


func _words_at(t: float, after: float) -> void:
	var words: Array = _look.words
	for i in _words.size():
		var node := _words[i]
		if i >= words.size() or _score.hits.is_empty():
			node.visible = false
			continue
		var at := _score.hits[mini(int(words[i][1]), _score.hits.size() - 1)]
		if words.size() > 1 and i == 1 and at <= _score.hits[mini(int(words[0][1]), _score.hits.size() - 1)]:
			at += 0.18
		var motion: StringName = _look.word_motion
		var lead: float = WORD_LEAD[motion]             # 着地の何秒前に現れるか（着地の瞬間は音の拍と同じ）
		var age := t - maxf(at - lead, _score.release)
		node.visible = age >= 0.0 and after < 0.62
		if not node.visible:
			continue
		lead = minf(lead, at - _score.release)
		var fly := clampf(age / maxf(lead, 0.01), 0.0, 1.0)
		var fit := _word_fit[i] * float(_look.word_size) * (float(words[i][2]) if (words[i] as Array).size() > 2 else 1.0)
		var settle := maxf(age - lead, 0.0)
		var size := 1.0
		var from := Vector3.ZERO                        # 着地する場所からのずれ
		var tilt := 0.0
		match motion:
			&"drop":
				from.y = 1.9 * (1.0 - fly * fly) + 0.10 * absf(sin(settle * 16.0)) * exp(-settle * 8.0)
			&"sides":
				from.x = (-4.2 if i == 0 else 4.2) * (1.0 - fly)
				tilt = 0.8 * (1.0 if i == 0 else -1.0) * (1.0 - fly)
			&"far":
				size = lerpf(0.04, 1.0, fly * fly) * (1.0 + 0.035 * minf(settle, 3.0))      # 着いたあとも、ゆっくり迫り続ける
			&"descend":
				size = lerpf(3.4, 1.0, 1.0 - pow(1.0 - fly, 2.0))
				from.y = 0.8 * (1.0 - fly)
			_:
				size = lerpf(2.3, 1.0, fly * fly)
				from.z = 0.9 * (1.0 - fly)
		if motion != &"far":
			size *= 1.0 + 0.16 * exp(-settle * 9.0) * cos(settle * 30.0) * float(fly >= 1.0)
		var pulse := 0.0
		for h in _score.hits:
			if t >= h and h > at + 0.01:
				pulse = exp(-(t - h) * 7.0)
		size *= 1.0 + 0.10 * pulse
		var gone := smoothstep(0.12, 0.6, after)
		node.scale = Vector3.ONE * size * fit
		node.position = Vector3(0.0, config.word_y[i] - float(_look.word_drop) + (float(_look.word_gap) if i == 0 else 0.0) + 0.35 * gone, config.word_z) + from
		node.rotation = Vector3(-0.9 * (1.0 - fly) if motion == &"slam" else 0.0, tilt + 0.10 * sin(settle * 1.6 + i) * smoothstep(0.0, 0.5, settle), 0.0)
		var alpha := smoothstep(0.0, 0.5, fly) * (1.0 - gone)
		var layers := node.get_children()
		for k in layers.size():
			var l := layers[k] as Label3D
			var d := float(k) / float(WORD_LAYERS - 1)
			var c: Color = (_look.color as Color).darkened(0.62).lerp((_look.color as Color).lerp(_look.color2, 0.45), d * d)
			if _look.rainbow > 0.7 and k == layers.size() - 1:
				c = c.lerp(Color.from_hsv(fmod(settle * 0.55 + 0.4 * i, 1.0), 0.80, 1.0), 0.75 * _look.rainbow)     # 表の面も虹色に移ろう
			if _look.rainbow > 0.5 and d < 1.0:
				c = Color.from_hsv(fmod(0.12 * k + settle * 0.35, 1.0), 0.62, 0.45 + 0.5 * d)
			var hot := (0.9 * exp(-settle * 6.0) + (0.55 if _look.rainbow <= 0.7 else 0.22) * pulse) * d
			l.modulate = Color(c.r + hot, c.g + hot, c.b + hot * 0.8, alpha)
			var rim := (_look.color as Color).darkened(0.78 if k == layers.size() - 1 else 0.86)
			l.outline_modulate = Color(rim.r, rim.g, rim.b, alpha)


func _sky_at(vt: float, r: float, after: float, beat: float) -> void:
	var mode := _held_sky
	var amount := world.domain_level() * float(HELD_SKY[_held_sky])
	var opened := 1.0
	if r >= 0.0 and int(_look.sky) >= 3 and _held_sky == 0:
		# 光芒と炎は祝福の間だけ。余韻で元の空へ溶ける
		mode = int(_look.sky)
		amount = smoothstep(0.0, 0.10, r) * (1.0 - smoothstep(0.15, 0.85, after)) * 0.95
	elif r >= 0.0 and int(_look.sky) in [1, 2]:
		mode = int(_look.sky)
		# 祝福の間は空だけになり、終わりに近づくと後ろの戦場が透けて戻る
		amount = lerpf(1.0, HELD_SKY[mode], after)
		# 門は祝福の間に押し開かれ、神は着地のたびに翼を広げていく
		opened = smoothstep(0.0, 1.0, clampf((r - 0.10) / maxf(_score.after_at - _score.release - 0.5, 0.2), 0.0, 1.0))
	_sky.visible = amount > 0.004 and mode > 0
	_sky_mat.set_shader_parameter("cold", float(_look.sky_cold) * (1.0 - after) if r >= 0.0 else 0.0)
	_sky_mat.set_shader_parameter("abyss", float(_look.sky_void) * (1.0 - after) if r >= 0.0 else 0.0)
	if _sky.visible:
		_set_sky(mode, amount, opened, lerpf(0.72, HELD_POWER[_held_sky if mode >= 3 else mode], after) + FxSettings.flash_amount(0.75) * beat * (1.0 - after), _sky_time + vt)


func _set_sky(mode: int, amount: float, opened: float, power: float, time: float) -> void:
	_sky_mat.set_shader_parameter("mode", mode)
	# 神は、筐体の屋根のすぐ上に顔が収まる高さに現れる
	_sky_mat.set_shader_parameter("origin_y", 5.0 if mode == 1 else (-0.5 if mode == 2 else (-14.0 if mode == 4 else -3.0)))
	_sky_mat.set_shader_parameter("amount", amount)
	_sky_mat.set_shader_parameter("open", opened)
	_sky_mat.set_shader_parameter("power", power)
	_sky_mat.set_shader_parameter("time", time)


func _screen_at(t: float, r: float, p1: float, p2: float, still: bool, beat: float, quiet: float) -> void:
	_rect.visible = true
	stage.lcd.keep_live(0.2)
	var view := stage.lcd.overlay_size()
	var sm := _screen
	sm.set_shader_parameter("aspect", view.x / maxf(view.y, 1.0))
	var dark := 0.0
	var hole := 1.2
	var core := 0.0
	var core_size := 0.03
	# プツンと消える進み。消え切ったあとは黒だけで、解放の直前にだけ小さな光が灯る
	var off := 0.0 if r >= 0.0 else clampf((t - _score.cut_at) / maxf(_score.still_at - _score.cut_at, 0.01), 0.0, 1.0)
	if not _score.blackout:
		off = 0.0
	var omen := 0.0
	if still and _score.blackout:
		# 完全な停止: 真っ黒。最後の 200ms は、中央の小さな光（上位は扉の隙間、最上位は神の眼）だけを残して何も動かさない
		off = 1.0
		core = 1.0 if r >= -CelebrationTuning.MIN_STILL and _omen == 0 else 0.0
		core_size = 0.012
		var wait := SEVEN.circle_wait if _seven else 0.35
		var room := _score.release - _score.still_at - CelebrationTuning.MIN_STILL - wait
		omen = 1.0 if room <= 0.05 else smoothstep(0.0, 1.0, (t - _score.still_at - wait) / room)
	elif still:
		# 画面が消えない段階: 暗くなって、そのまま止まる
		dark = _look.dim
		hole = 0.16
		core = 0.9
		core_size = 0.02
	elif r < 0.0:
		# 消える落差が見えるように、溜めの間は暗くしすぎない
		dark = (0.35 * p1 + 0.30 * p2) * minf(float(_look.dim), 1.0)
		hole = lerpf(lerpf(1.1, 0.62, p1), 0.36, p2 * p2)
		core = 0.10 * p1 + 0.85 * p2 * p2
		core_size = lerpf(0.05, 0.10, p2) * (1.0 - 0.75 * smoothstep(0.75, 1.0, p2))
	else:
		core = 0.9 * exp(-r * (12.0 if _seven else 7.0))        # 虹 7 は、白い光を早く引いて光柱の色を見せる
		# 光が映えるよう、祝福の間は周りを落とす
		dark = float(_look.veil) * quiet
		hole = 0.62
		core_size = 0.10 + 1.6 * r
	sm.set_shader_parameter("cut", off)
	sm.set_shader_parameter("omen_open", omen)
	_seven_at(t, r, beat, quiet)
	sm.set_shader_parameter("tint_amount", float(_look.tint_amount) * smoothstep(0.0, 0.10, r) * quiet)
	sm.set_shader_parameter("off_glow", FxSettings.flash_amount(1.0))
	# 虹: 蓄積でうっすら滲み、解放であふれ、着地のたびに太い輪が広がる
	var prism: float = _look.prism
	var wash := 0.25 * p2 * p2 if r < 0.0 else (0.62 + 0.30 * beat) * smoothstep(0.0, 0.08, r) * quiet
	sm.set_shader_parameter("prism", FxSettings.flash_amount(prism * wash))
	sm.set_shader_parameter("prism_time", maxf(t, 0.0) if not still else 0.0)
	var since := _since_hit(t)
	sm.set_shader_parameter("prism_ring", 0.10 + 2.3 * since if r >= 0.0 and since < 0.6 else -1.0)
	sm.set_shader_parameter("prism_ring_power", FxSettings.flash_amount(prism * (1.0 - smoothstep(0.15, 0.6, since))) * quiet)
	sm.set_shader_parameter("dark", dark)
	sm.set_shader_parameter("hole", hole)
	sm.set_shader_parameter("core", core)
	sm.set_shader_parameter("core_size", core_size)
	sm.set_shader_parameter("pinch", 0.0 if r >= 0.0 else p2 * p2)
	# 衝撃波のゆがみ
	var wave_on := r >= 0.0 and r < 0.8
	sm.set_shader_parameter("wave", r * 2.2 if wave_on else -1.0)
	sm.set_shader_parameter("wave_power", float(_look.wave_size) * exp(-r * 3.2) if wave_on else 0.0)
	# ひび: 解放の瞬間に中心から走り、少しして閉じる
	var crack: float = _look.crack
	var c := crack * exp(-maxf(r, 0.0) * 3.4) if r >= 0.0 and r < 1.4 else 0.0
	sm.set_shader_parameter("crack", c)
	sm.set_shader_parameter("crack_reach", 0.15 + maxf(r, 0.0) * 9.0)
	sm.set_shader_parameter("crack_shift", c)
	var rays: float = _look.rays
	sm.set_shader_parameter("rays", 0.0 if r < 0.0 else FxSettings.flash_amount(rays * (1.15 * exp(-r * 2.4) + 0.42 * beat + 0.14) * quiet))
	sm.set_shader_parameter("ray_time", maxf(r, 0.0))
	# 閃光は解放の 1 回だけ強く。着地では弱く（1 秒に 3 回を超える点滅を作らない）
	var f := 0.0
	if r >= 0.0:
		f = float(_look.flash) * exp(-r * 8.5)
	sm.set_shader_parameter("flash", FxSettings.flash_amount(f))
	sm.set_shader_parameter("chroma", crack * (exp(-r * 4.0) if r >= 0.0 else 0.5 * p2 * p2))
	# 元の世界が割れて飛び散る
	_shatter.visible = _has_shot and r >= 0.0 and r < 1.2
	if _shatter.visible:
		_shatter_mat.set_shader_parameter("t", r)
		_shatter_mat.set_shader_parameter("view", view)
		_shatter_mat.set_shader_parameter("aspect", view.x / maxf(view.y, 1.0))


## 虹 7 だけの演出: 揃った瞬間の虹の衝撃波と、解放で魔法陣から立ち上がる虹色の光柱。
func _seven_at(t: float, r: float, beat: float, quiet: float) -> void:
	var length := minf(SEVEN.wave_time, _score.cut_at)
	var x := t / maxf(length, 0.01)
	var wave := _seven and x < 1.0
	_screen.set_shader_parameter("seven_wave", 0.05 + 1.45 * (1.0 - pow(1.0 - x, 1.6)) if wave else -1.0)
	_screen.set_shader_parameter("seven_wave_power", FxSettings.flash_amount(SEVEN.wave_power * (1.0 - smoothstep(0.7, 1.0, x))) if wave else 0.0)
	var up := _seven and r >= 0.0
	_screen.set_shader_parameter("circle", FxSettings.flash_amount(1.2 * exp(-r * 4.0)) if up and r < 1.2 else 0.0)
	_screen.set_shader_parameter("circle_scale", SEVEN.circle_scale + 3.2 * (1.0 - exp(-maxf(r, 0.0) * 3.0)))
	# 上位 RUSH などへ続くときは、次の世界（天の門）に場所をゆずって消える
	var stay := SEVEN.pillar_stay * (0.75 + 0.5 * beat) if _score.tier == &"rainbow" else 0.0
	var level := maxf(exp(-maxf(r - 0.60, 0.0) * 2.4), stay) * smoothstep(0.0, 0.06, r) * quiet if up else 0.0
	_screen.set_shader_parameter("pillar", FxSettings.flash_amount(SEVEN.pillar_power * level))
	_screen.set_shader_parameter("pillar_width", SEVEN.pillar_width * (0.12 + 0.88 * (1.0 - exp(-maxf(r, 0.0) * 9.0))))
	_screen.set_shader_parameter("pillar_time", maxf(r, 0.0))


## カメラ: 予感でわずかに近づき、蓄積で寄り、解放で一気に引いて、余韻で戻る。
func _camera_at(_t: float, r: float, p1: float, p2: float, after: float) -> void:
	var dolly: float = _look.dolly
	var pull: float = _look.pull
	var k := 0.0
	var zoom := 0.0
	if r < 0.0:
		k = dolly * (0.28 * smoothstep(0.0, 1.0, p1) + 0.72 * p2 * p2)
		zoom = -5.0 * p2 * p2 * (dolly / 0.2)
	else:
		var snap := 1.0 - pow(1.0 - clampf(r / 0.12, 0.0, 1.0), 3.0)
		k = lerpf(dolly, -pull, snap) * (1.0 - smoothstep(0.0, 1.0, after))
		zoom = (lerpf(-5.0 * (dolly / 0.2), 6.0 * pull / 0.16, snap) * exp(-maxf(r - 0.12, 0.0) * 1.1)) * (1.0 - after)
	if after >= 1.0:
		stage.camera.release_drive()
	else:
		stage.camera.drive(k, zoom)


## 敵を光に溶かす（0 で普通、1 で見えない）。
func _fade_boss(amount: float) -> void:
	if amount <= 0.0 and not _boss_faded:
		return
	_boss_faded = amount > 0.0
	for e in stage.field.enemies:
		for n in e.find_children("*", "GeometryInstance3D", true, false):
			(n as GeometryInstance3D).transparency = clampf(amount, 0.0, 1.0)


# ---------------------------------------------------------------- 組み立て

func _vec(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


func _particles(mode: int, count: int, rng_seed: int) -> ShaderMaterial:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()      # 並びは毎回同じ（演出の見え方が安定する）
	rng.seed = rng_seed
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-20, -10, -20), Vector3(40, 30, 40))
	var m := ShaderMaterial.new()
	m.shader = PARTICLES
	m.set_shader_parameter("mode", mode)
	mi.material_override = m
	add_child(mi)
	_nodes.append(mi)
	return m


func _apply_quality() -> void:
	var k: float = [0.3, 0.65, 1.0][FxSettings.vfx_quality]
	for n in _nodes:
		n.multimesh.visible_instance_count = int(n.multimesh.instance_count * k)


func _build_rings() -> void:
	for i in MAX_RINGS:
		var mi := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		mi.mesh = quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = RING
		m.set_shader_parameter("radius", 0.84)
		m.set_shader_parameter("width", 0.13)
		m.set_shader_parameter("glyphs", 1.0 if i == 0 else 0.0)
		m.set_shader_parameter("glyph_count", 52.0)
		mi.material_override = m
		# 1 本目は床を、2 本目は正面を、残りは少しずつ傾けて広がる
		mi.position = config.focus + (Vector3(0.0, -1.48, 0.0) if i == 0 else Vector3(0.0, 0.0, -0.2))
		mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0) if i == 0 else Vector3(0.35 * (i - 2), 0.30 * (2 - i), 0.0)
		add_child(mi)
		_rings.append(mi)


func _build_glyphs() -> void:
	# 左右の柱を下から上へ、梁を外から中央へ。左右対称に光が進む
	var side := 6
	var top := 5
	var x := config.glyph_side_x
	for lr: float in [-1.0, 1.0]:
		for i in side + top:
			var at: Vector3
			if i < side:
				at = Vector3(lr * (x - 0.03 * i), lerpf(config.glyph_low, config.glyph_high, float(i) / (side - 1)), config.glyph_z)
			else:
				at = Vector3(lr * x * (1.0 - (i - side + 0.5) / top) * 1.02, config.glyph_top, config.glyph_z)
			var mi := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2.ONE * config.glyph_size
			mi.mesh = quad
			mi.position = at
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_texture = GLYPHS
			m.uv1_scale = Vector3(0.125, 0.5, 1.0)
			var g := (i * 5 + (3 if lr > 0.0 else 0)) % 16
			m.uv1_offset = Vector3(0.125 * (g % 8), 0.5 * (g / 8), 0.0)
			m.no_depth_test = true
			mi.material_override = m
			add_child(mi)
			_glyphs.append(mi)
			_glyph_order.append(float(i) / float(side + top - 1))


func _build_words() -> void:
	for w in 2:
		var node := Node3D.new()
		add_child(node)
		for k in WORD_LAYERS:
			var l := Label3D.new()
			var front := k == WORD_LAYERS - 1
			l.font_size = 170
			l.pixel_size = 0.0025
			l.outline_size = 26 if front else 12
			l.position.z = -0.030 * (WORD_LAYERS - 1 - k)
			l.outline_modulate = Color(0.30, 0.12, 0.02) if front else Color(0.22, 0.09, 0.02)
			l.shaded = false
			l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS   # 奥行きを書いて、背景のぼけに巻き込まれないようにする
			l.render_priority = 10 + 2 * k + 20 * w
			l.outline_render_priority = 9 + 2 * k + 20 * w
			node.add_child(l)
		_words.append(node)


func _set_word(i: int, text: String) -> void:
	for l: Label3D in _words[i].get_children():
		l.text = text
	var l0 := _words[i].get_child(0) as Label3D
	var font := l0.font if l0.font else ThemeDB.get_project_theme().default_font if ThemeDB.get_project_theme() else ThemeDB.fallback_font
	if font == null:
		font = ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, l0.font_size).x * l0.pixel_size
	_word_fit[i] = clampf(2.55 / maxf(width, 0.1), 0.5, 1.35)


func _build_sky() -> void:
	_sky = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(144.0, 81.0)
	_sky.mesh = quad
	_sky.position = Vector3(0.0, 9.0, -43.1)
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY
	_sky_mat.set_shader_parameter("extent", quad.size)
	_sky_mat.set_shader_parameter("amount", 0.0)
	# 中景の柱や敵（どれも半透明の描画）より先に描く
	_sky_mat.render_priority = -10
	_sky.material_override = _sky_mat
	_sky.visible = false
	add_child(_sky)
	stage.lcd.show_inside(_sky, func() -> float: return _sky_mat.get_shader_parameter("amount"))


func _build_screen() -> void:
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen = ShaderMaterial.new()
	_screen.shader = SCREEN
	_rect.material = _screen
	_shatter = MeshInstance2D.new()
	_shatter.mesh = _shatter_mesh()
	_shatter_mat = ShaderMaterial.new()
	_shatter_mat.shader = SHATTER
	_shatter.material = _shatter_mat
	stage.lcd.add_overlay(_shatter)                 # 液晶の映像の中だけ。リールと祭壇には重ねない（人間の指示、2026-12-23）
	stage.lcd.add_overlay(_rect)                         # 閃光と衝撃波のゆがみは、割れた破片の上にも掛ける


## 割れたガラスの形（中心から放射状と輪状に入ったひび）。かけら 1 枚 = 中心から扇状の三角形。
func _shatter_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var spokes := 22
	var radii := PackedFloat32Array([0.0, 0.05, 0.12, 0.21, 0.33, 0.48, 0.68, 1.3])
	var grid: Array[PackedVector2Array] = []
	var angles := PackedFloat32Array()
	for a in spokes:
		angles.append((a + rng.randf_range(-0.32, 0.32)) / spokes * TAU)
	for i in radii.size():
		var row := PackedVector2Array()
		for a in spokes:
			var rad := radii[i] * (1.0 if i == 0 or i == radii.size() - 1 else rng.randf_range(0.82, 1.18))
			var ang := angles[a] + (rng.randf_range(-0.05, 0.05) if i > 0 else 0.0)
			row.append(Vector2(0.5, 0.5) + Vector2(cos(ang) * 0.72, sin(ang)) * rad)
		grid.append(row)
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var centers := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in radii.size() - 1:
		for a in spokes:
			var b := (a + 1) % spokes
			var poly := PackedVector2Array([grid[i][a], grid[i][b], grid[i + 1][b], grid[i + 1][a]])
			if i == 0:
				poly = PackedVector2Array([grid[0][a], grid[1][b], grid[1][a]])
			var c := Vector2.ZERO
			for q in poly:
				c += q / poly.size()
			var s := Color(rng.randf(), rng.randf(), rng.randf(), 0.0)
			for k in poly.size():
				for q: Vector2 in [c, poly[k], poly[(k + 1) % poly.size()]]:
					verts.append(q)
					uvs.append(q)
					centers.append_array([c.x, c.y])
					cols.append(Color(s.r, s.g, s.b, 1.0 if q == c else 0.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_CUSTOM0] = centers
	arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh
