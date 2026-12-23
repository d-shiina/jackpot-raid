class_name ResonanceFx
extends Node3D
## 縦役（共鳴）と複合役の演出（docs/RESONANCE.md 8 章）。SlotGame の合図と確定済みの結果を見せるだけで、
## 抽選・停止・入力・結果には触れない。光はリールの上に重ねず、液晶の映像の中（リールの後ろ）に出す。
## リールの上で変わるのは絵柄の点火だけで、ほかのリールの目押しを邪魔しない。
##
## ・on_ready_cue(): リールが止まった瞬間（SlotGame.resonance_ready）。上下の光が中央へ集まり、柱が立つ。
## ・on_result(): 全リール停止のあと。複合役の形の魔法陣・名前・倍率の数え上げ。
## ・play_full(): FULL BOARD。暗転から爆発までを見せてから after を呼ぶ（結果の表示はそのあと）。
## 時計は実時間（Engine.time_scale に左右されない）。

const PILLAR := preload("res://shaders/resonance_pillar.gdshader")
const RING := preload("res://shaders/resonance_ring.gdshader")
const SIGIL := preload("res://shaders/resonance_sigil.gdshader")
const MAX_SEGS := 8
const MARGIN := 0.75      # 魔法陣の板を、腕の先より外へ広げる長さ（m）
const PILLAR_TALL := 2.4 # 光の柱の高さ（窓の 3 コマに対する倍率。窓の上へはみ出したぶんが見える）

var config: ResonanceFxConfig = preload("res://data/resonance_fx.tres")
var colors: WinLineConfig = preload("res://data/win_line.tres")
## 他のリールがまだ回っているか。
var spinning := false
## FULL BOARD の演出中か。
var full: ResonanceFullStage

var _stage: SlotStage3D
var _pillars: Array[Dictionary] = []      # リールごと { mat, node, ring, ring_node, rise, rise_node, t, on, gold, level }
var _sigils: Array[Dictionary] = []       # { node, mat, t, power, hold }
var _layer: CanvasLayer
var _labels: Array[Label] = []
var _title: Label
var _count: Label
var _title_tween: Tween
var _delayed: Tween
var _time := 0.0
var _lead := 0.0
var _full_seen := 0


func setup(stage: SlotStage3D) -> void:
	_stage = stage
	_layer = CanvasLayer.new()
	_layer.layer = 9
	add_child(_layer)
	var cab := stage.cabinet
	var scale_x := cab.global_basis.get_scale().x
	for r in SlotMachine.REEL_COUNT:
		var top := cab.cell_position(r, -1)
		var mid := cab.cell_position(r, 0)
		var bottom := cab.cell_position(r, 1)
		var pitch := top.y - mid.y
		var w := cab.REEL_W * scale_x * 1.04
		var h := (top.y - bottom.y + pitch) * PILLAR_TALL
		var p := {"t": 99.0, "on": false, "gold": 0.0, "level": 1.0, "fade": 0.0}
		p.mat = _material(PILLAR, 4)
		p.mat.set_shader_parameter("aspect", h / w)
		p.node = _card(Vector2(w, h), Vector3(mid.x, (top.y + bottom.y) * 0.5, mid.z + 0.06), p.mat)
		stage.lcd.show_inside(p.node)
		var at := cab.button_world_position(r)
		p.ring = _material(RING, 5)
		p.ring_node = _card(Vector2.ONE * 0.40 * scale_x, at + Vector3(0, 0, 0.05), p.ring)
		(p.ring_node as Node3D).look_at_from_position(at + Vector3(0, 0, 0.05), stage.camera_position, Vector3.UP, true)
		p.rise = _material(RING, 5)
		p.rise.set_shader_parameter("mode", 1)
		# 停止結晶からリールの枠の下端へ
		var foot := Vector3(bottom.x, bottom.y - pitch * 1.15, bottom.z + 0.08)
		p.rise_node = _card(Vector2(0.24 * scale_x, at.distance_to(foot)), (at + foot) * 0.5, p.rise)
		var up := (foot - at).normalized()
		var side := Vector3.RIGHT
		(p.rise_node as Node3D).basis = Basis(side, up, side.cross(up))
		_pillars.append(p)
		var l := _label(46)
		# PERFECT 共鳴のときだけ、上に小さく添える（リールの幅からはみ出さない大きさ）
		var sub := _label(26)
		sub.text = "PERFECT"
		sub.reparent(l)
		sub.add_theme_color_override("font_color", config.gold.lerp(Color.WHITE, 0.45))
		sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		sub.position.y = -16
		_labels.append(l)
	_title = _label(92)
	_count = _label(76)
	for id: StringName in [&"resonance_base", &"resonance_perfect", &"formation_double", &"formation_cross", &"resonance_tick"]:
		AudioManager.get_stream(id)


## リールが止まり、縦役が成立した。info: { reel, symbol, perfect }。
func on_ready_cue(info: Dictionary) -> void:
	var r: int = info.reel
	var cab := _stage.cabinet
	var color := colors.color_of(info.symbol)
	var still_spinning := false
	for m in cab.machine.reels:
		if m.state == ReelModel.State.RUNNING:
			still_spinning = true
	spinning = still_spinning
	var gold := 1.0 if info.perfect else 0.0
	var p := _pillars[r]
	p.t = 0.0
	p.on = true
	p.fade = 0.0
	p.gold = gold
	p.level = config.spinning_level if still_spinning else 1.0
	for m: ShaderMaterial in [p.mat, p.ring, p.rise]:
		m.set_shader_parameter("color", Vector3(color.r, color.g, color.b))
		m.set_shader_parameter("gold", gold)
	# 3 つの絵柄が同時に点火する（次のレバーで消える）
	for row in [-1, 0, 1]:
		var index := cab.strip_index_at(r, row)
		cab.line_overlay.track_tween().tween_method(func(v: float) -> void: cab.reel_views[r].set_symbol_glow(index, v), 0.0, 1.0, config.converge_time)
	_show_label(r, color.lerp(Color.WHITE, 0.35) if gold == 0.0 else config.gold.lerp(Color.WHITE, 0.25), info.perfect)
	var db := config.spinning_db if still_spinning else 0.0
	_sound(&"resonance_base", db)
	_sound(StringName("resonance_%s" % info.symbol), db - 1.0)
	if info.perfect:
		_sound(&"resonance_perfect", db)


## 全リールが止まり、結果が確定した（main_3d の _present_result から。play_win のあと）。
func on_result(result: Dictionary) -> void:
	spinning = false
	_lead = 0.0
	var res: Dictionary = result.get("resonance", {})
	if res.is_empty():
		return
	if not res.verticals.is_empty():
		_lead = 0.45
		_keep_bright(res.verticals)
	if res.formations.is_empty():
		return
	# いちばん上の複合役だけを大きく見せる。ほかの絵柄の複合役は魔法陣だけ
	var best := best_of(res.formations)
	var delay := config.sigil_delay if not result.wins.is_empty() and res.full == &"" else 0.0
	_delayed = create_tween().set_ignore_time_scale(true)
	_delayed.tween_interval(delay + 0.001)
	_delayed.tween_callback(func() -> void:
		for f: Dictionary in res.formations:
			_open_sigil(f, f == best)
		_show_title(best))
	_lead = maxf(_lead, delay + float(config.lead.get(best.id, 0.6)))


## 複合役の名前を大きく出すか（出すときは、ほかの当たりの見出しを重ねない）。
static func has_title(result: Dictionary) -> bool:
	return not (result.get("resonance", {}).get("formations", []) as Array).is_empty()


static func best_of(formations: Array) -> Dictionary:
	var best: Dictionary = formations[0]
	for f: Dictionary in formations:
		if int(f.percent) > int(best.percent) or f.id == &"full_board":
			best = f
	return best


## 次のレバーまで待たせたい長さ（秒）。
func lead() -> float:
	return _lead * (0.5 if FxSettings.skip_long_fx else 1.0)


static func is_full(result: Dictionary) -> bool:
	return result.get("resonance", {}).get("full", &"") != &""


## FULL BOARD の全画面の演出を始める。爆発の瞬間に after を呼ぶ。
func play_full(result: Dictionary, portrait: Texture2D, after: Callable) -> void:
	var symbol: StringName = result.resonance.full
	_full_seen += 1
	_end_full()
	full = ResonanceFullStage.new()
	full.setup(_stage, config, colors.color_of(symbol), symbol, portrait, FxSettings.skip_long_fx or _full_seen > 1)
	full.exploded.connect(after, CONNECT_ONE_SHOT)
	add_child(full)


## 新しい戦闘。FULL BOARD の全編を、もう一度最初から見せる。
func begin_battle() -> void:
	_full_seen = 0


## レバーを引いた: 残っている光をすぐ片付ける。
func on_lever() -> void:
	spinning = true
	_lead = 0.0
	for p in _pillars:
		p.on = false
	for s in _sigils:
		(s.node as Node3D).queue_free()
	_sigils.clear()
	for l in _labels:
		l.visible = false
	if _delayed:
		_delayed.kill()
	if _title_tween:
		_title_tween.kill()
	_title.visible = false
	_count.visible = false


## 途中でやめる（やり直し・次の戦闘）。
func clear() -> void:
	on_lever()
	spinning = false
	_end_full()


func _end_full() -> void:
	if is_instance_valid(full):
		full.stop()
	full = null


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	_time += real
	for p in _pillars:
		p.t += real
		p.fade = move_toward(p.fade, 0.0 if p.on else 1.0, real / 0.14)
		var t: float = p.t
		var shown: bool = p.fade < 1.0 and t < 90.0
		(p.node as Node3D).visible = shown
		if shown:
			var level: float = p.level * (1.0 - p.fade)
			var met := clampf((t - config.converge_time) / maxf(config.pillar_time - config.converge_time, 0.05), 0.0, 1.0)
			p.mat.set_shader_parameter("converge", clampf(t / config.converge_time, 0.0, 1.0))
			p.mat.set_shader_parameter("column", (1.0 - met) * (1.0 - met) * level * FxSettings.flash_amount(1.0) if t >= config.converge_time else 0.0)
			p.mat.set_shader_parameter("rest", config.rest_level * level * smoothstep(0.0, 0.3, met) * (1.0 + 0.5 * p.gold))
			p.mat.set_shader_parameter("time_sec", _time)
		var k := t / config.ring_time
		var ringing: bool = shown and k < 1.0
		(p.ring_node as Node3D).visible = ringing
		(p.rise_node as Node3D).visible = ringing
		if ringing:
			for m: ShaderMaterial in [p.ring, p.rise]:
				m.set_shader_parameter("t", k)
				m.set_shader_parameter("amount", (1.9 + 0.9 * p.gold) * float(p.level))
	for s in _sigils:
		s.t += real
		var t: float = s.t
		var open := ease(clampf(t / config.sigil_draw_time, 0.0, 1.0), 0.4)
		var out := smoothstep(float(s.hold), float(s.hold) + 0.45, t)
		var m: ShaderMaterial = s.mat
		m.set_shader_parameter("open", open)
		m.set_shader_parameter("level", float(s.power) * (1.0 + 0.8 * FxSettings.flash_amount(exp(-maxf(t - config.sigil_draw_time, 0.0) * 7.0))) * (1.0 - out))
		m.set_shader_parameter("time_sec", _time)
		var wave := (t - config.sigil_draw_time) / 0.45
		m.set_shader_parameter("wave", wave if s.wave and wave > 0.0 and wave < 1.0 else -1.0)
		(s.node as Node3D).visible = out < 1.0


# ---------------------------------------------------------------- 部品

## 縦役の 3 コマは、有効ラインに含まれなくても暗くしない（play_win のあとに上書きする）。
func _keep_bright(verticals: Array) -> void:
	var cab := _stage.cabinet
	for v: Dictionary in verticals:
		var view := cab.reel_views[v.reel]
		var cells: Array[int] = []
		for row in [-1, 0, 1]:
			cells.append(cab.strip_index_at(v.reel, row))
		cab.line_overlay.track_tween().tween_method(func(_v: float) -> void:
			for i in cells:
				view.set_symbol_dim(i, 0.0)
				view.set_symbol_glow(i, 1.0), 0.0, 1.0, cab.line_overlay.config.sweep_time + 0.05)


func _open_sigil(f: Dictionary, main: bool) -> void:
	var cab := _stage.cabinet
	var mid := cab.cell_position(1, 0)
	var pitch_x := cab.cell_position(2, 0).x - mid.x
	var pitch_y := cab.cell_position(1, -1).y - mid.y
	var over := 0.95          # 絵柄の中心の外まで腕を伸ばす割合。リールの後ろから外へ出たぶんが見える
	var segs: Array[Vector4] = []
	var mask: int = f.mask
	var rows := {ResonanceRules.TOP: [-1, -1], ResonanceRules.CENTER: [0, 0], ResonanceRules.BOTTOM: [1, 1],
		ResonanceRules.DIAG_DOWN: [-1, 1], ResonanceRules.DIAG_UP: [1, -1]}
	for bit: int in rows:
		if mask & bit:
			var a := Vector2(-pitch_x, -float(rows[bit][0]) * pitch_y) * (1.0 + over)
			var b := Vector2(pitch_x, -float(rows[bit][1]) * pitch_y) * (1.0 + over)
			if rows[bit][0] == rows[bit][1]:
				a.y /= 1.0 + over
				b.y /= 1.0 + over
			segs.append(Vector4(a.x, a.y, b.x, b.y))
	for r in 3:
		if mask & (ResonanceRules.VERTICAL << r):
			segs.append(Vector4((r - 1) * pitch_x, pitch_y * (1.0 + over), (r - 1) * pitch_x, -pitch_y * (1.0 + over)))
	segs.resize(mini(segs.size(), MAX_SEGS))
	var count := segs.size()
	while segs.size() < MAX_SEGS:
		segs.append(Vector4.ZERO)
	# 腕の中心: 横役と縦役が交わる所。無ければ窓の中央
	var center := Vector2.ZERO
	if f.id == &"t":
		for r in 3:
			if mask & (ResonanceRules.VERTICAL << r):
				center.x = (r - 1) * pitch_x
		center.y = pitch_y if mask & ResonanceRules.TOP else -pitch_y
	var power := float(config.power.get(f.id, 0.7)) * (1.0 if main else 0.6)
	var size := Vector2(pitch_x * 2.0 * (1.0 + over) + MARGIN * 2.0, pitch_y * 2.0 * (1.0 + over) + MARGIN * 2.0)
	var color := colors.color_of(f.symbol)
	var m := _material(SIGIL, 6)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("segs", segs)
	m.set_shader_parameter("seg_count", count)
	m.set_shader_parameter("center", center)
	m.set_shader_parameter("radius", pitch_y * 3.1)
	m.set_shader_parameter("ring_level", 0.0 if f.id == &"double" else (0.55 if f.id == &"triple" else 1.0))
	m.set_shader_parameter("color", Vector3(color.r, color.g, color.b))
	var node := _card(size, mid + Vector3(0, 0, 0.10), m)
	node.reparent(_stage.lcd.inside_fx())
	_sigils.append({"node": node, "mat": m, "t": 0.0, "power": power, "wave": main and f.id != &"double",
		"hold": float(config.lead.get(f.id, 0.6)) + 0.25})
	if not main:
		return
	var spot := mid + Vector3(center.x, center.y, 0.2)
	if f.id != &"double":
		SparkBurst3D.spawn(_stage.lcd.inside_fx(), Vector3(spot.x, cab.window_top(1).y, spot.z), 0.7 * power, 0.7, color)
	if f.id == &"x" or f.id == &"cross" or f.id == &"full_board":
		for r in 3:
			SparkBurst3D.spawn(_stage.lcd.inside_fx(), cab.window_top(r), 0.6 * power, 0.8, color)
		_stage.camera.shake(FxSettings.shake_amount(0.35 * power), 0.3)
		cab.flash_gems(1.6 * power)


func _show_title(f: Dictionary) -> void:
	for l in _labels:   # 「共鳴」の小さな文字は、複合役の名前と倍率に場所をゆずる
		l.visible = false
	var color := colors.color_of(f.symbol)
	var view := get_viewport().get_visible_rect().size
	var small: bool = f.id == &"double"
	_title.text = "%s  %s" % [SpinAction.NAMES.get(f.symbol, String(f.symbol)), f.label]
	_title.add_theme_font_size_override("font_size", 60 if small else 84)
	_title.add_theme_color_override("font_color", color.lerp(Color(1.0, 0.95, 0.80), 0.55))
	_place(_title, Vector2(view.x * 0.5, view.y * 0.215))
	if _title_tween:
		_title_tween.kill()
	_title.visible = true
	_title.modulate.a = 0.0
	_title.scale = Vector2.ONE * 1.7
	var hold := float(config.lead.get(f.id, 0.6)) + 0.25
	_title_tween = create_tween().set_ignore_time_scale(true)
	_title_tween.tween_property(_title, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_title_tween.parallel().tween_property(_title, "modulate:a", 1.0, 0.08)
	if f.id != &"full_board":   # FULL BOARD の音は爆発が受け持つ
		_sound(StringName("formation_%s" % f.id), 0.0)
	# 倍率: ×1.00 から数え上げる。FULL BOARD は専用の報酬なので倍率は出さない
	if int(f.percent) > 100 and f.id != &"full_board":
		_count.add_theme_color_override("font_color", config.gold)
		_count.modulate.a = 1.0
		_title_tween.tween_callback(func() -> void: _count.visible = true)
		var last := [-1]
		_title_tween.tween_method(func(v: float) -> void:
			_count.text = "×%.2f" % (v / 100.0)
			_place(_count, Vector2(view.x * 0.5, view.y * 0.300))
			var step := int((v - 100.0) / maxf((float(f.percent) - 100.0) / 7.0, 1.0))
			if step != last[0]:
				last[0] = step
				_sound(&"resonance_tick", -8.0, 1.0 + 0.09 * step), 100.0, float(f.percent), config.count_time)
		_title_tween.tween_property(_count, "scale", Vector2.ONE * 1.28, 0.06)
		_title_tween.tween_property(_count, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_title_tween.tween_interval(maxf(hold - config.count_time - 0.4, 0.15))
	_title_tween.tween_property(_title, "modulate:a", 0.0, 0.25)
	_title_tween.parallel().tween_property(_count, "modulate:a", 0.0, 0.25)
	_title_tween.tween_callback(func() -> void:
		_title.visible = false
		_count.visible = false)


func _show_label(r: int, color: Color, perfect: bool) -> void:
	var l := _labels[r]
	l.text = "共鳴"
	l.add_theme_font_size_override("font_size", 60 if perfect else 46)
	(l.get_child(0) as Label).visible = perfect
	l.add_theme_color_override("font_color", color)
	var cab := _stage.cabinet
	# 目押しの評価の文字（窓のすぐ上）の、さらに上
	_place(l, _stage.camera.unproject_position(cab.window_top(r)) + Vector2(0, -92))
	l.visible = true
	l.modulate.a = 0.0
	l.scale = Vector2(1.6, 0.6)
	var tw := l.create_tween().set_ignore_time_scale(true)
	tw.tween_interval(config.converge_time)
	tw.tween_property(l, "modulate:a", 1.0, 0.05)
	tw.parallel().tween_property(l, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(config.label_time * (1.4 if perfect else 1.0))
	tw.tween_property(l, "modulate:a", 0.0, 0.18)
	tw.tween_callback(func() -> void: l.visible = false)


func _sound(id: StringName, db: float, pitch: float = 1.0) -> void:
	AudioManager.play(id, db, pitch)


func _place(l: Label, at: Vector2) -> void:
	l.reset_size()
	l.pivot_offset = l.size * 0.5
	l.position = at - l.size * 0.5


func _label(px: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", GameTheme.serif())
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.06, 0.95))
	l.add_theme_constant_override("outline_size", 14)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	_layer.add_child(l)
	return l


func _material(shader: Shader, priority: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = priority
	return m


func _card(size: Vector2, at: Vector3, m: ShaderMaterial) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = at
	mi.visible = false
	return mi
