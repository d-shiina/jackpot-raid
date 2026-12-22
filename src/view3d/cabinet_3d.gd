class_name Cabinet3D
extends Node3D
## 3D のスロット筐体。ロジック（SlotMachine）と 3D の部品をつなぐ。
##
## ・筐体のモデルは tools/blender/build_cabinet.py が生成した GLB。部品は名前で探す。
## ・リールの円筒（Reel3D）はここで生成する（コマ数が実行時に変わりうるため）。
## ・操作には「押した瞬間のロジック時刻」を添えてロジックへ渡す。押し込みなどの
##   アニメーションは見た目だけで、入力の受付はアニメーションの完了を待たない。
## ・音・カメラ・始動演出は持たない。FxDirector がシグナルを聞いて再生する。
##
## 原点は筐体の足元の中心。+Z が手前（プレイヤー側）。

signal lever_feedback(accepted: bool)
signal stop_feedback(reel: int, accepted: bool)
signal start_fx_requested(fx_name: StringName, duration: float)

const TOON := preload("res://shaders/toon.gdshader")
const OUTLINE := preload("res://shaders/outline.gdshader")
const PAINTED := preload("res://shaders/painted.gdshader")

## 筐体の種類ごとの配置。モデルを生成するスクリプト（tools/blender/）の寸法と合わせること。
## drum_koma: リールの円筒1周ぶんのコマ数。0 なら配列のコマ数（本来の 360°/コマ数）。
const LAYOUTS := {
	&"stone": {
		"model": "res://assets/models/slot_cabinet.glb",
		"reel_r": 0.86, "reel_w": 0.34, "reel_gap": 0.05, "reel_y": 1.12, "win_margin": 0.05, "drum_koma": 0,
	},
	&"sky": {
		"model": "res://assets/models/slot_cabinet_sky.glb", "painting": "res://assets/art/cabinet/sky_cabinet.png",
		"reel_r": 0.445, "reel_w": 0.455, "reel_gap": 0.04, "reel_y": 0.9752, "win_margin": 0.0, "drum_koma": 12,
	},
	# Tripo Studio で生成した筐体（人間から受領）＋ bpy で足したボタンとレバー。数値は build_cabinet_tripo.py の出力と合わせる。
	&"tripo": {
		"model": "res://assets/models/slot_cabinet_tripo.glb",
		"reel_r": 0.4237, "reel_w": 0.442, "reel_gap": 0.03, "reel_y": 0.924, "win_margin": 0.0, "drum_koma": 11,
		"label_y": 0.040, "label_z": 0.045,
	},
	# Tripo の石の祠（D-027）。ボタンとレバーも Tripo のモデルで、色は GLB のテクスチャのまま。
	&"shrine": {
		"model": "res://assets/models/slot_cabinet_shrine.glb",
		"reel_r": 0.4108, "reel_w": 0.410, "reel_gap": 0.012, "reel_y": 1.111, "win_margin": 0.0, "drum_koma": 11,
		"label_y": 0.202, "label_z": 0.0, "label_rot": -PI * 0.5,
	},
}

## 筐体の種類（LAYOUTS のキー）。add_child の前に決める。
@export var style: StringName = &"shrine"

var REEL_R := 0.86
var REEL_W := 0.34
var REEL_GAP := 0.05
var REEL_Y := 1.12
var WIN_W := 1.17
var _drum_koma := 0

const TEAL := Color(0.35, 1.0, 0.82)
## 輪郭線（裏面押し出し）。人間の指示で一旦無効（2026-12-21）。
const OUTLINE_ENABLED := false
## GLB の光る部品の発光の上限
const MAX_GLOW := 0.75
const TEX_DIR := "res://assets/art/textures/"
const BUTTON_LETTERS: Array[String] = ["J", "K", "L"]
const GOLD := Color(1.0, 0.72, 0.25)
const LEVER_REST := 0.30
const LEVER_PULLED := 1.15

@export var config: SlotConfig = preload("res://data/slot_config.tres")
@export var fx_config: ReelFxConfig = preload("res://data/reel_fx_config.tres")
@export var symbol_set: SymbolSet = preload("res://data/symbol_set.tres")
@export var marking_config: SymbolMarkingConfig = preload("res://data/symbol_marking.tres")
@export var input_enabled: bool = true

var machine: SlotMachine
var reel_views: Array[Reel3D] = []
var line_overlay: LineGlow3D
## 目押しガイド（判定ラインの照準）。見た目だけ。
var aim_guide: AimGuide3D
## 絵柄のアトラス（リールと、マーキングの一覧のアイコンが使う）。
var symbol_atlas: SymbolAtlas
## _ready の組み立てが終わったら true。それまでは入力を受け付けない。
var _built: bool = false
var forced_slip: int = -1
## ゲーム進行側のリール制御。func(reel, press_pos_mk, base_index) -> int。未設定なら滑りなし。
var game_slip: Callable
## レバーを引いてよいかを返す関数（勝敗が付いたあとは引けない、など）。未設定なら常に可。
var lever_gate: Callable
## 操作できない間（敵のターンなど）に、レバーと停止ボタンの光を弱める量（0〜1）。見た目だけ。
var controls_dim: float = 0.0
var last_stop_info: Array[Dictionary] = [{}, {}, {}]
## リール窓の内側を照らす灯り。レバーオンで強まる。
var interior_light: OmniLight3D
## 個別に光らせられる宝石。名前 → ShaderMaterial
var gems: Dictionary = {}
## 筐体の部品。名前 → Node3D（変形演出などで個別に動かす）
var parts: Dictionary = {}

var _logic_time: int = 0
var _last_real: int = 0
var _model: Node3D
var _button_caps: Array[Node3D] = []
var _button_mats: Array[ShaderMaterial] = []
## GLB のテクスチャをそのまま使うボタン・玉は、標準マテリアルの発光で光らせる（_button_mats 側は null）。
var _button_std: Array[StandardMaterial3D] = []
var _knob_std: StandardMaterial3D
var _lever_rest: float = LEVER_REST
var _lever_pulled: float = LEVER_PULLED
var _button_rest_y: Array[float] = []
var _button_press: Array[float] = [0.0, 0.0, 0.0]
var _button_flash: Array[float] = [0.0, 0.0, 0.0]
var _button_mode: Array[int] = [0, 0, 0]   # 0 消灯, 1 押せる, 2 停止済み
var _lever_arm: Node3D
var _lever_knob: Node3D
var _lever_travel := 0.0
var _lever_tween: Tween
var _knob_mat: ShaderMaterial
var _knob_gem: ShaderMaterial           # 作り直した玉の宝石の材質（石の祠・雷神）
var _light_boost := 0.0
var _gem_flash := 0.0
var lamp_power := 1.0
var _movie := OS.has_feature("movie")
var _time := 0.0
var _materials: Dictionary = {}


func _ready() -> void:
	var layout: Dictionary = LAYOUTS[style]
	REEL_R = layout.reel_r
	REEL_W = layout.reel_w
	REEL_GAP = layout.reel_gap
	REEL_Y = layout.reel_y
	WIN_W = REEL_W * 3.0 + REEL_GAP * 2.0 + float(layout.win_margin)
	_drum_koma = layout.drum_koma
	machine = SlotMachine.new(config)
	machine.slip_provider = _provide_slip
	machine.reel_started.connect(func(reel: int) -> void: reel_views[reel].play_start_kick())
	machine.reel_stop_accepted.connect(func(reel: int, info: Dictionary) -> void: last_stop_info[reel] = info)
	machine.reel_stopped.connect(func(reel: int, _index: int) -> void: reel_views[reel].play_stop_bounce())
	_build_model()
	_build_reels()
	_build_lines()
	aim_guide = AimGuide3D.new()
	aim_guide.name = "AimGuide"
	add_child(aim_guide)
	interior_light = OmniLight3D.new()
	interior_light.position = Vector3(0.0, REEL_Y, REEL_R + 0.16)
	interior_light.light_color = Color(1.0, 0.95, 0.82)
	interior_light.omni_range = 1.1
	interior_light.light_energy = 0.5
	interior_light.shadow_enabled = false
	add_child(interior_light)
	_last_real = Time.get_ticks_usec()
	_built = true


func now_usec() -> int:
	return _logic_time if _movie else _logic_time + (Time.get_ticks_usec() - _last_real)


## レバーオン。start_fx を指定すると、fx_duration 秒の始動演出のあとに回り出す。
func pull_lever(start_fx: StringName = &"", fx_duration: float = 0.0) -> bool:
	var lock := int(fx_duration * 1000000.0) if start_fx != &"" else 0
	var allowed: bool = not lever_gate.is_valid() or lever_gate.call()
	var ok := allowed and machine.lever_on(now_usec(), lock)
	_play_lever(ok)
	lever_feedback.emit(ok)
	if ok:
		_light_boost = 1.0
		_gem_flash = 1.0
		if line_overlay != null:
			line_overlay.clear()
		for v in reel_views:
			v.clear_highlights()
		if start_fx != &"":
			start_fx_requested.emit(start_fx, fx_duration)
	return ok


## at は押した時刻（自動再生用。省略すると今）。
func press_stop(reel: int, at: int = -1) -> bool:
	var ok := machine.stop_reel(reel, now_usec() if at < 0 else at)
	_button_press[reel] = 1.0
	_button_flash[reel] = 1.0 if ok else 0.0
	stop_feedback.emit(reel, ok)
	return ok


## リール reel・段 row（-1 上段, 0 中段, 1 下段）の絵柄中心のワールド座標。
func cell_position(reel: int, row: int) -> Vector3:
	var v := reel_views[reel]
	return v.global_transform * v.row_position(row)


func strip_index_at(reel: int, row: int) -> int:
	return posmod(machine.reels[reel].stopped_index() - row, machine.reels[reel].strip_len)


func apply_fx_config() -> void:
	for v in reel_views:
		v.apply_fx_config()


## マーキングの指定をリールの見た目に反映する（見た目だけ。リール制御には渡さない）。
func apply_marking(marking: SymbolMarking) -> void:
	for i in reel_views.size():
		reel_views[i].set_marks(marking.symbols_for(i))


## 宝石をまとめて光らせる（演出用）。
## 筐体の灯り（リール 3 本と宝石）を設定する。祝福演出の暗転用。見た目だけ。
func set_lamps(left: float, middle: float, right: float) -> void:
	var on := [left, middle, right]
	for i in reel_views.size():
		reel_views[i].lamp = on[i]
	lamp_power = (left + middle + right) / 3.0


func flash_gems(amount: float = 1.0) -> void:
	_gem_flash = maxf(_gem_flash, amount)


func _unhandled_input(event: InputEvent) -> void:
	# 組み立てが終わる前に届いた入力は捨てる（起動中にキーを押すと部品がまだ無い）。
	if not _built or not input_enabled or event.is_echo():
		return
	if event.is_action_pressed(&"lever_on"):
		pull_lever()
	elif event.is_action_pressed(&"stop_left"):
		press_stop(0)
	elif event.is_action_pressed(&"stop_center"):
		press_stop(1)
	elif event.is_action_pressed(&"stop_right"):
		press_stop(2)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if not _click(event.position):
			return
	else:
		return
	get_viewport().set_input_as_handled()


## 画面上の点から 3D 空間のレバー・ボタンを直接押す。当たったら true。
func _click(screen_pos: Vector2) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var from := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var best := -1
	var best_t := INF
	for i in _button_caps.size():
		var t := _ray_sphere(from, dir, _button_center(i), 0.14 * global_basis.get_scale().x)
		if t >= 0.0 and t < best_t:
			best_t = t
			best = i
	var t_lever := _ray_sphere(from, dir, _lever_knob.global_position, 0.15 * global_basis.get_scale().x)
	if t_lever >= 0.0 and t_lever < best_t:
		pull_lever()
		return true
	if best >= 0:
		press_stop(best)
		return true
	return false


## レバーを指定の割合（0 待機 〜 1 引き切り）で止めて見せる（モデル確認用）。
func preview_lever(travel: float) -> void:
	_lever_travel = travel
	set_process(false)
	_lever_arm.rotation.x = lerpf(_lever_rest, _lever_pulled, travel)


## レバーのつまみのワールド座標（テスト・演出用）。
func lever_world_position() -> Vector3:
	return _lever_knob.global_position


## 停止ボタンのワールド座標（テスト・演出用）。
func button_world_position(reel: int) -> Vector3:
	return _button_center(reel)


func _button_center(i: int) -> Vector3:
	return _button_caps[i].to_global(Vector3.UP * 0.17) if style == &"shrine" else _button_caps[i].global_position


func _ray_sphere(from: Vector3, dir: Vector3, center: Vector3, radius: float) -> float:
	var oc := center - from
	var t := oc.dot(dir)
	if t < 0.0:
		return -1.0
	var d2 := oc.length_squared() - t * t
	return t if d2 <= radius * radius else -1.0


func _process(delta: float) -> void:
	var real := Time.get_ticks_usec()
	# 動画の書き出し中（--write-movie）は、描画にかかった実時間ではなくコマの長さで進める（映像と音をそろえるため）
	_logic_time += roundi(delta / maxf(Engine.time_scale, 0.01) * 1000000.0) if _movie else real - _last_real
	_last_real = real
	machine.advance(_logic_time)
	_time += delta
	for i in reel_views.size():
		var m := machine.reels[i]
		reel_views[i].display(m.pos_mk_at(_logic_time) / 1000.0, m.velocity_at(_logic_time) / 1000.0)
		var mode := 0
		if machine.state != SlotMachine.State.IDLE:
			if machine.can_stop(i, _logic_time):
				mode = 1
			elif m.state != ReelModel.State.RUNNING:
				mode = 2
		_button_mode[i] = mode
		_update_button(i, delta)
	# レバーの玉: 引ける時はゆっくり明滅
	var ready: bool = machine.can_lever(_logic_time) and (not lever_gate.is_valid() or lever_gate.call())
	var knob_energy := (0.55 + 0.25 * sin(_time * 4.0)) if ready else 0.12
	knob_energy *= 1.0 - 0.75 * controls_dim
	if _knob_gem != null:
		_knob_gem.set_shader_parameter("glow", knob_energy * 0.45)
	elif _knob_mat != null:
		_knob_mat.set_shader_parameter("emission_energy", knob_energy)
	else:
		_knob_std.emission_energy_multiplier = knob_energy
	_lever_arm.rotation.x = lerpf(_lever_rest, _lever_pulled, _lever_travel)
	# 内部の灯りと宝石
	_light_boost = move_toward(_light_boost, 0.0, delta * 1.4)
	_gem_flash = move_toward(_gem_flash, 0.0, delta * 1.8)
	var spinning := 0.0 if machine.state == SlotMachine.State.IDLE else 1.0
	var avg_back := 0.0
	for v in reel_views:
		avg_back += v.lamp * (v.backlight.x + v.backlight.y + v.backlight.z) / 9.0
	interior_light.light_energy = (0.45 + 0.35 * spinning + 1.6 * _light_boost) * clampf(avg_back, 0.0, 1.5)
	var line_peak := line_overlay.peak()
	for gem_name: String in gems:
		var e := 0.55 + 0.20 * sin(_time * 1.7 + float(gem_name.hash() % 7)) + 2.2 * _gem_flash
		if gem_name.begins_with("LineGem"):
			e += 2.5 * line_peak
		e *= lamp_power
		(gems[gem_name] as ShaderMaterial).set_shader_parameter("emission_energy", e)


func _update_button(i: int, delta: float) -> void:
	_button_press[i] = move_toward(_button_press[i], 0.0, delta * 7.0)
	_button_flash[i] = move_toward(_button_flash[i], 0.0, delta * 3.0)
	# 押した直後は深く沈み、すぐ戻る
	var sink := minf(_button_press[i] * 1.6, 1.0)
	_button_caps[i].position.y = _button_rest_y[i] - 0.020 * sink
	var col := TEAL
	var energy := 0.22
	match _button_mode[i]:
		1:
			energy = 0.50 + 0.18 * sin(_time * 5.0)
		2:
			col = GOLD
			energy = 0.35
	energy *= 1.0 - 0.75 * controls_dim
	var f := _button_flash[i]
	col = col.lerp(Color(1.0, 0.97, 0.85), f)
	energy += 3.0 * f
	var mat := _button_mats[i]
	if mat == null:
		_button_std[i].emission = col
		_button_std[i].emission_energy_multiplier = energy * 0.6
		return
	mat.set_shader_parameter("emission", col)
	mat.set_shader_parameter("emission_energy", energy)
	mat.set_shader_parameter("albedo", Color(0.26, 0.50, 0.47).lerp(Color(0.40, 0.72, 0.66), clampf(energy, 0.0, 1.0)))


func _play_lever(accepted: bool) -> void:
	if _lever_tween:
		_lever_tween.kill()
	_lever_tween = create_tween()
	var depth := 1.0 if accepted else 0.2
	_lever_tween.tween_property(self, "_lever_travel", depth, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_lever_tween.tween_interval(0.06 if accepted else 0.0)
	_lever_tween.tween_property(self, "_lever_travel", 0.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _provide_slip(_reel: int, _press_pos_mk: int, _base_index: int) -> int:
	# デバッグの強制指定が最優先。通常は SlotGame のリール制御（内部抽選に基づく）に任せる。
	if forced_slip >= 0:
		return forced_slip
	if game_slip.is_valid():
		return game_slip.call(_reel, _press_pos_mk, _base_index)
	return 0


func _build_reels() -> void:
	symbol_atlas = SymbolAtlas.build(symbol_set)
	for i in SlotMachine.REEL_COUNT:
		var reel := Reel3D.new()
		reel.name = "Reel_%d" % i
		reel.position = Vector3((i - 1) * (REEL_W + REEL_GAP), REEL_Y, 0.0)
		add_child(reel)
		reel.drum_koma = _drum_koma
		reel.setup(config.strips[i], symbol_set, symbol_atlas, fx_config, REEL_R, REEL_W)
		reel.apply_marking_config(marking_config, symbol_atlas)
		reel.apply_win_config(WIN_LINE)
		reel_views.append(reel)


## 有効ラインの光の帯を、SlotConfig.paylines のデータから作る。
func _build_lines() -> void:
	line_overlay = LineGlow3D.new()
	line_overlay.name = "LineGlow"
	add_child(line_overlay)
	var all: Array = []
	var node_x := PackedFloat32Array()
	for v in reel_views:
		node_x.append(v.position.x)
	for line: Payline in config.paylines:
		var pts := PackedVector3Array()
		var corners := PackedVector2Array()
		for r in reel_views.size():
			var row := line.rows[r] if r < line.rows.size() else 0
			corners.append(Vector2(node_x[r], reel_views[r].row_position(row).y))
		corners.insert(0, Vector2(-WIN_W * 0.5, corners[0].y))
		corners.append(Vector2(WIN_W * 0.5, corners[corners.size() - 1].y))
		# 円筒の面に沿わせる（まっすぐ結ぶと、斜めのラインがリールの中へ潜る）
		for i in corners.size() - 1:
			for k in LINE_STEPS:
				pts.append(_on_drum(corners[i].lerp(corners[i + 1], float(k) / LINE_STEPS)))
		pts.append(_on_drum(corners[corners.size() - 1]))
		all.append(pts)
	line_overlay.build(all, node_x, REEL_R * reel_views[0].koma_angle() * fx_config.symbol_scale * 0.5)


## リールの面の少し手前の点。p.y はリールの軸からの高さ。
func _on_drum(p: Vector2) -> Vector3:
	return Vector3(p.x, REEL_Y + p.y, sqrt(maxf(REEL_R * REEL_R - p.y * p.y, 0.0)) + 0.012)


## 役が揃ったライン（SlotGame の結果の wins）を見せる。光がラインを走り、通った絵柄から順に点火する。
## 見た目だけで、何も待たせない。レバーを引くと line_overlay.clear() と clear_highlights() で片付く。
func play_win(wins: Array, intensity: float = 1.0, speed: float = 1.0, hold_scale: float = 1.0) -> void:
	var cfg := line_overlay.config
	var lines := []
	var colors: Array[Color] = []
	var hit := {}
	for w: Dictionary in wins:
		lines.append(w.line)
		colors.append(cfg.color_of(w.symbol))
		for r in reel_views.size():
			hit[Vector2i(r, strip_index_at(r, config.paylines[w.line].rows[r]))] = true
	var lit := {}
	line_overlay.play_sequence(lines, intensity, 1.0 / speed, hold_scale, colors, func(order: int, r: int) -> void:
		var idx := strip_index_at(r, config.paylines[lines[order]].rows[r])
		var key := Vector2i(r, idx)
		if lit.has(key):
			return   # 2 本目のラインが同じ絵柄を通っても、点火は 1 回
		lit[key] = true
		line_overlay.track_tween().tween_method(func(v: float) -> void: reel_views[r].set_symbol_glow(idx, v),
				0.0, 1.0, cfg.ignite_time / speed))
	# 揃わなかったコマは少し暗くして、揃ったコマを引き立てる
	for r in reel_views.size():
		var rest: Array[int] = []
		for row in range(-2, 3):
			var idx := strip_index_at(r, row)
			if not hit.has(Vector2i(r, idx)):
				rest.append(idx)
		line_overlay.track_tween().tween_method(func(v: float) -> void:
			for idx in rest:
				reel_views[r].set_symbol_dim(idx, v), 0.0, cfg.other_dim, cfg.sweep_time / speed)


## 石の祠と雷神はリールと取り付け位置を共有する。装備ごとにルート部品を選ぶ。
signal model_changed
const LINE_STEPS := 12
const WIN_LINE: WinLineConfig = preload("res://data/win_line.tres")
const THUNDER_MODEL := "res://assets/models/slot_cabinet_thunder.glb"
const BUTTON_SLOTS := [&"button_left", &"button_center", &"button_right"]
var _thunder_slots: Array[StringName] = []


func apply_equipment(loadout: Loadout) -> void:
	if style != &"shrine" or loadout == null:
		return
	var selected: Array[StringName] = []
	for slot: StringName in [&"cabinet", &"lever", &"button_left", &"button_center", &"button_right"]:
		var item := loadout.equipped(slot)
		if item != null and item.id in [&"thunder_eye_cabinet", &"thunder_lever", &"thunder_button"]:
			selected.append(slot)
	if selected == _thunder_slots:
		return
	_thunder_slots = selected
	remove_child(_model)
	_model.queue_free()
	parts.clear()
	gems.clear()
	_button_caps.clear()
	_button_rest_y.clear()
	_button_mats.clear()
	_button_std.clear()
	_knob_std = null
	_knob_gem = null
	_build_model()
	model_changed.emit()


func _mix_thunder() -> void:
	var other := (load(THUNDER_MODEL) as PackedScene).instantiate()
	for source: Node in [_model, other]:
		for child in source.get_children():
			var key := String(child.name)
			var slot := &"cabinet"
			if key.begins_with("Button_Base_"):
				slot = BUTTON_SLOTS[int(key.get_slice("_", 2))]
			elif key.begins_with("Lever_") or key.begins_with("Pivot"):
				slot = &"lever"
			if (slot in _thunder_slots) != (source == other):
				child.free()
			elif source == other:
				child.owner = null
				for part in child.find_children("*", "", true, false):
					part.owner = null
				other.remove_child(child)
				_model.add_child(child)
	other.free()


func _build_model() -> void:
	_model = (load(LAYOUTS[style].model) as PackedScene).instantiate()
	if not _thunder_slots.is_empty():
		_mix_thunder()
	_model.name = "Model"
	add_child(_model)
	_define_materials()
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		parts[String(mi.name)] = mi
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var key := src.resource_name if src else ""
			if not _materials.has(key):
				_soften_glow(src as StandardMaterial3D)
				continue
			var mat: ShaderMaterial = _materials[key]
			var mesh_name := String(mi.name)
			# 個別に光らせる部品は専用のマテリアルを持たせる
			if mesh_name.begins_with("Gem_") and not mesh_name.ends_with("Setting") or mesh_name.begins_with("LineGem"):
				mat = mat.duplicate()
				gems[mesh_name] = mat
			elif mesh_name.begins_with("Button_Cap") or mesh_name == "Lever_Knob":
				mat = mat.duplicate()
			mi.set_surface_override_material(s, mat)
	for i in SlotMachine.REEL_COUNT:
		var cap: MeshInstance3D = parts["Button_Cap_%d" % i]
		_button_caps.append(cap)
		_button_rest_y.append(cap.position.y)
		_button_mats.append(cap.get_surface_override_material(0) as ShaderMaterial)
		_button_std.append(_glow_copy(cap) if _button_mats[i] == null else null)
	# ボタンの文字（キャップの子なので一緒に沈む）
	for i in _button_caps.size():
		var label := Label3D.new()
		label.text = BUTTON_LETTERS[i] if i < BUTTON_LETTERS.size() else ""
		label.font_size = 96
		label.pixel_size = 0.0014
		label.modulate = Color(0.16, 0.36, 0.36)
		label.outline_size = 0
		if BUTTON_SLOTS[i] in _thunder_slots:
			label.modulate = Color.WHITE
			label.outline_size = 7
			label.font_size = 80
		label.shaded = false
		label.double_sided = false
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		label.rotation.x = float(LAYOUTS[style].get("label_rot", -PI * 0.5))
		label.position = Vector3(0.0, float(LAYOUTS[style].get("label_y", 0.0562)), float(LAYOUTS[style].get("label_z", 0.0)))
		_button_caps[i].add_child(label)
	if parts.has("Moss"):
		(parts["Moss"] as Node3D).visible = false   # 不自然な苔は撤去（人間の指示）
	_lever_arm = parts["Lever_Arm"]
	_lever_knob = parts["Lever_Knob"]
	if style == &"shrine":
		_refine_knob(_lever_knob as MeshInstance3D, &"lever" in _thunder_slots)
	_knob_mat = (_lever_knob as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial if _knob_gem == null else null
	if _knob_mat == null and _knob_gem == null:
		_knob_std = _glow_copy(_lever_knob as MeshInstance3D)
	_lever_rest = float(LAYOUTS[style].get("lever_rest", LEVER_REST))
	_lever_pulled = float(LAYOUTS[style].get("lever_pulled", LEVER_PULLED))
	_lever_arm.rotation.x = _lever_rest


## レバーの玉を、面の細かい宝石と受けの金具に差し替える（元の玉は面が粗く、受けの切り口もぎざぎざだった）。
func _refine_knob(knob: MeshInstance3D, cut: bool) -> void:
	knob.mesh = PropLib.mesh_of(&"knob_cut" if cut else &"knob_round")
	knob.material_override = null
	for i in knob.mesh.get_surface_count():
		knob.set_surface_override_material(i, null)
	_knob_gem = PropLib.own_material(knob, "crystal_teal")
	_knob_gem.set_shader_parameter("tint", Vector3(0.74, 0.74, 0.78))
	_knob_gem.set_shader_parameter("inner", 0.12)


## 1 を大きく超える発光は、輪郭のギザギザが消えず白く飛ぶ。光る部品の強さを抑える。
func _soften_glow(mat: StandardMaterial3D) -> void:
	if mat != null and mat.emission_enabled:
		mat.emission_energy_multiplier = minf(mat.emission_energy_multiplier, MAX_GLOW)


## GLB のマテリアルを複製して発光できるようにし、その部品だけに割り当てる。
func _glow_copy(mi: MeshInstance3D) -> StandardMaterial3D:
	var src := mi.mesh.surface_get_material(0) as StandardMaterial3D
	var mat: StandardMaterial3D = src.duplicate() if src else StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission = TEAL
	mat.emission_energy_multiplier = 0.0
	mi.set_surface_override_material(0, mat)
	return mat


func _define_materials() -> void:
	var stone := {"albedo": Color(0.80, 0.76, 0.66), "shade_strength": 0.26, "light_rim": 0.1}
	var wood := {"albedo": Color(0.34, 0.20, 0.13), "grain": 0.8, "shade_strength": 0.28, "light_rim": 0.1}
	var brass := {"albedo": Color(0.74, 0.60, 0.30), "metal": 1.0, "shade_strength": 0.28, "gloss": 0.15, "light_rim": 0.15}
	_with_texture(stone, "stone_mossy.png", 0.55, Color(0.80, 0.83, 0.86))
	_with_texture(wood, "wood_walnut.png", 1.3, Color(0.62, 0.52, 0.50))
	_with_texture(brass, "brass_engraved.png", 1.6, Color(0.80, 0.76, 0.66))
	_materials["Stone"] = _toon(stone, 0.0042)
	_materials["Wood"] = _toon(wood, 0.0042)
	_materials["WoodDark"] = _toon(wood, 0.0042)
	_materials["Brass"] = _toon(brass, 0.0038)
	_materials["Moss"] = _toon({"albedo": Color(0.50, 0.60, 0.28), "shade_strength": 0.30, "light_rim": 0.0}, 0.0)
	_materials["Cloth"] = _toon({"albedo": Color(0.50, 0.48, 0.64), "shade_strength": 0.35, "light_rim": 0.1}, 0.0038)
	_materials["GemTeal"] = _toon({"albedo": Color(0.50, 0.86, 0.76), "emission": TEAL, "emission_energy": 0.3, "rim": 0.5, "rim_color": Color(0.9, 1.0, 0.97), "shade_strength": 0.3, "gloss": 0.9}, 0.0038)
	_materials["GemRed"] = _toon({"albedo": Color(0.80, 0.30, 0.17), "mottle": 0.5, "emission": Color(1.0, 0.35, 0.15), "emission_energy": 0.2, "shade_strength": 0.38, "gloss": 0.8, "light_rim": 0.5}, 0.0042)
	_materials["ButtonCap"] = _toon({"albedo": Color(0.56, 0.86, 0.78), "emission": TEAL, "emission_energy": 0.1, "rim": 0.35, "rim_color": Color(0.9, 1.0, 0.97), "shade_strength": 0.24, "gloss": 0.25}, 0.0038)
	if LAYOUTS[style].has("painting"):
		var painted := ShaderMaterial.new()
		painted.shader = PAINTED
		painted.set_shader_parameter("tex", load(LAYOUTS[style].painting))
		_materials["Painted"] = painted
	_materials["Inner"] = _toon({"albedo": Color(0.05, 0.05, 0.06), "shade_strength": 1.0, "light_rim": 0.0}, 0.0)


## 質感テクスチャ（assets/art/textures/）があれば使う。無ければ手続き的な模様のまま。
func _with_texture(params: Dictionary, file: String, scale: float, tint: Color) -> void:
	var path := TEX_DIR + file
	if not ResourceLoader.exists(path):
		return
	params["tex"] = load(path)
	params["tex_mix"] = 1.0
	params["tex_scale"] = scale
	params["tex_tint"] = tint
	params["grain"] = 0.0
	params["mottle"] = 0.0


func _toon(params: Dictionary, outline: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	if OUTLINE_ENABLED and outline > 0.0:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		o.set_shader_parameter("width", outline)
		m.next_pass = o
	return m
