class_name Cabinet3D
extends Node3D
## 3D のスロット筐体（運命機関の祭壇）。ロジック（SlotMachine）と 3D の部品をつなぐ。
##
## ・祭壇の部品（起動核・停止結晶・運命の欠片・回路）は FateEngine3D が組み立てる（docs/FATE_ENGINE.md）。
## ・リールの円筒（Reel3D）はここで生成する（コマ数が実行時に変わりうるため）。
## ・操作には「押した瞬間のロジック時刻」を添えてロジックへ渡す。押し込みなどの
##   アニメーションは見た目だけで、入力の受付はアニメーションの完了を待たない。
## ・音・カメラ・始動演出は持たない。FxDirector がシグナルを聞いて再生する。
## ・「レバー」は内部の名前（lever_on など）。画面の上では起動核。
##
## 原点は祭壇の足元の中心。+Z が手前（プレイヤー側）。

signal lever_feedback(accepted: bool)
signal stop_feedback(reel: int, accepted: bool)
signal start_fx_requested(fx_name: StringName, duration: float)
## 装備で部品が差し替わった（部品に重ねた光を付け直す合図）。
signal model_changed

const LINE_STEPS := 12
## 役のラインの光を、リールの外の液晶へ伸ばす長さ（m）。
const LINE_REACH := 0.62
const WIN_LINE: WinLineConfig = preload("res://data/win_line.tres")

## リールの一式（窓・枠・リール）の大きさ。祭壇のモデル（tools/blender/build_altar.py）の寸法に掛ける（D-106）。
## REEL_SCALE・LCD_Y・REEL_FRONT のどれかを変えたら、KOMA_H・REEL_Y・REEL_TILT も計算し直す
## （python3 tools/view/solve_reel_window.py）。結果は tests/reel_window_check.tscn で確かめる。
const REEL_SCALE := 0.80
## モデルの中での、液晶の面・窓の中心の高さ・窓の間隔・窓の半分の大きさ（build_altar.py の LCD_Z・MARK_Y・WIN_*）。
const MODEL_LCD_Y := 1.252
const MODEL_LCD_PITCH := 0.572
const MODEL_WINDOW := Vector2(0.232, 0.420)
## 液晶の面と、リールの前に開いた窓（中心の高さ、間隔、半分の大きさ）。
## リールは液晶に浮かぶ独立した部品で、石の台には触れない（D-080）。窓の下の端の高さは 0.952。
const LCD_Z := 0.432
const LCD_Y := 1.288
const LCD_PITCH := MODEL_LCD_PITCH * REEL_SCALE
const LCD_WINDOW := MODEL_WINDOW * REEL_SCALE
## モデルの部品（枠・紋・覚醒の飾り）を、窓の位置と大きさへ合わせる変換。
const REEL_UNIT := Transform3D(Vector3(REEL_SCALE, 0, 0), Vector3(0, REEL_SCALE, 0), Vector3(0, 0, REEL_SCALE),
	Vector3(0.0, LCD_Y - MODEL_LCD_Y * REEL_SCALE, LCD_Z * (1.0 - REEL_SCALE)))
## リールの円筒 1 周ぶんのコマ数（最初の配列と同じ 21）。コマの高さは変わらない。
const DRUM_KOMA := 21
## 1 コマの高さ（円筒の面に沿った長さ）。
const KOMA_H := 0.18990
const REEL_R := KOMA_H * DRUM_KOMA / TAU
## リールの手前の面の位置。液晶の面から 0.08 奥へ下げ、窓の中に側壁が見える（D-106）。
const REEL_FRONT := 0.350
const REEL_Z := REEL_FRONT - REEL_R
## 奥へ下げたぶん、カメラから見て窓の間隔と重なるように、間隔と幅を約 2.8% 広げてある。
const REEL_W := 0.415
const REEL_PITCH := 0.4703
## リールの軸の高さと傾き（正面が上を向く角度）。操作の画面のカメラ（PLAYER_SPIN）から見て、中段の中心が窓の中央に、
## 上下 0.5 コマの端（中心から 2 コマ）が窓の上下の端に、同じ量だけ見える値。
const REEL_Y := 1.26333
const REEL_TILT := 0.031758
const WIN_W := REEL_PITCH * 2.0 + REEL_W
## 円筒を描く範囲（リールの軸からの、下と上の端の高さ。リールの傾きに沿う）。中心から 2 コマより少し広い。
const REEL_CLIP := Vector2(-0.385, 0.385)
const RECESS := preload("res://shaders/reel_recess.gdshader")
## 押せる範囲の半径（m、祭壇の座標）。
const CORE_HIT := 0.19
const BUTTON_HIT := 0.115

@export var config: SlotConfig = preload("res://data/slot_config.tres")
@export var fx_config: ReelFxConfig = preload("res://data/reel_fx_config.tres")
@export var symbol_set: SymbolSet = preload("res://data/symbol_set.tres")
@export var marking_config: SymbolMarkingConfig = preload("res://data/symbol_marking.tres")
@export var input_enabled: bool = true

var machine: SlotMachine
var reel_views: Array[Reel3D] = []
var line_overlay: LineGlow3D
## 液晶の映像の中（リールの後ろ）に出す演出を足す節。SlotStage3D が渡す。無ければ出さない。
var inside_fx: Node3D
var _folded := 0.0
## 目押しガイド（判定ラインの照準）。見た目だけ。
var aim_guide: AimGuide3D
## 絵柄のアトラス（リールと、マーキングの一覧のアイコンが使う）。
var symbol_atlas: SymbolAtlas
## _ready の組み立てが終わったら true。それまでは入力を受け付けない。
var _built: bool = false
var forced_slip: int = -1
## ゲーム進行側のリール制御。func(reel, press_pos_mk, base_index) -> int。未設定なら滑りなし。
var game_slip: Callable
## 起動核を押してよいかを返す関数（勝敗が付いたあとは引けない、など）。未設定なら常に可。
var lever_gate: Callable
## 操作できない間（敵のターンなど）に、祭壇の光を弱める量（0〜1）。見た目だけ。
var controls_dim: float = 0.0
var last_stop_info: Array[Dictionary] = [{}, {}, {}]
var _snap_wait: Array[bool] = [false, false, false]
## リール窓の内側を照らす灯り。起動で強まる。
var interior_light: OmniLight3D
## 筐体の部品。名前 → Node3D（変形演出などで個別に動かす）
var parts: Dictionary = {}
## 祭壇（起動核・停止結晶・欠片・回路）。
var engine: FateEngine3D
## たたむ部品 → もとの高さと縦の大きさ（set_fold）。
var _fold := {}

var _logic_time: int = 0
var _last_real: int = 0
var _button_press: Array[float] = [0.0, 0.0, 0.0]
var _dim := 0.0
var _light_boost := 0.0
var _movie := OS.has_feature("movie")


func _ready() -> void:
	machine = SlotMachine.new(config)
	FxSettings.changed.connect(_sync_speed)
	FxSettings.changed.connect(func() -> void:
		for v in reel_views:
			v.set_mark_style(FxSettings.mark_style))
	_sync_speed()
	machine.slip_provider = _provide_slip
	machine.reel_started.connect(func(reel: int) -> void: reel_views[reel].play_start_kick())
	machine.reel_stop_accepted.connect(func(reel: int, info: Dictionary) -> void: last_stop_info[reel] = info)
	machine.reel_stopped.connect(func(reel: int, _index: int) -> void:
		reel_views[reel].play_stop_bounce()
		if _snap_wait[reel]:
			_snap(reel))
	machine.lever_pulled.connect(func(_t: int, _lock: int) -> void: _snap_wait = [false, false, false])
	engine = FateEngine3D.new()
	add_child(engine)
	engine.build()
	parts = engine.parts
	engine.parts_changed.connect(func() -> void:
		parts = engine.parts
		model_changed.emit())
	_build_reels()
	_build_recess()
	_build_lines()
	aim_guide = AimGuide3D.new()
	aim_guide.name = "AimGuide"
	add_child(aim_guide)
	interior_light = OmniLight3D.new()
	interior_light.position = Vector3(0.0, REEL_Y, REEL_FRONT + 0.16)
	interior_light.light_color = Color(1.0, 0.95, 0.82)
	interior_light.omni_range = 1.1
	interior_light.light_energy = 0.5
	interior_light.shadow_enabled = false
	interior_light.light_cull_mask = 1   # リールだけを照らす（操作台は別の層。白く飛ばさない）
	add_child(interior_light)
	_last_real = Time.get_ticks_usec()
	_built = true


## リールの窓のふちの、細い接触影。
func _build_recess() -> void:
	var quad := QuadMesh.new()
	quad.size = LCD_WINDOW * 2.0
	for i in SlotMachine.REEL_COUNT:
		var mat := ShaderMaterial.new()
		mat.shader = RECESS
		mat.set_shader_parameter("half_size", LCD_WINDOW)
		mat.render_priority = -1   # 役のラインや照準より先に描く
		var mi := MeshInstance3D.new()
		mi.name = "Recess%d" % i
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3((i - 1) * LCD_PITCH, LCD_Y, LCD_Z - 0.006)
		add_child(mi)


## まだ回っているリールがあるか。
func spinning() -> bool:
	return machine.reels.any(func(r: ReelModel) -> bool: return r.state != ReelModel.State.STOPPED)


## リールを液晶の中へたたんでいる途中か、たたみ終わっているか。
func folding() -> bool:
	return _folded > 0.0


## リールと窓を液晶の中へたたむ（0 ふだん 〜 1 たたみきって見えない）。戦闘へ入るとき、映像がリールの場所まで埋める。
func set_fold(v: float) -> void:
	_folded = v
	var k := maxf(1.0 - v, 0.001)
	if _fold.is_empty():
		if v <= 0.0:
			return
		var nodes: Array[Node3D] = [engine.reel_assembly(), engine.ascension, line_overlay, aim_guide]
		nodes.append_array(reel_views)
		for n in get_children():
			if n.name.begins_with("Recess") or n.name == &"LcdWindow":
				nodes.append(n)
		for n in nodes:
			_fold[n] = Vector2(n.position.y, n.scale.y)
	for n: Node3D in _fold:
		var base: Vector2 = _fold[n]
		n.scale.y = base.y * k
		n.position.y = LCD_Y + (base.x - LCD_Y) * k
		n.visible = v < 0.995


func now_usec() -> int:
	return _logic_time if _movie else _logic_time + (Time.get_ticks_usec() - _last_real)


## 起動核を押す（レバーオン）。start_fx を指定すると、fx_duration 秒の始動演出のあとに回り出す。
func pull_lever(start_fx: StringName = &"", fx_duration: float = 0.0) -> bool:
	var lock := int(fx_duration * 1000000.0) if start_fx != &"" else 0
	var allowed: bool = not lever_gate.is_valid() or lever_gate.call()
	var ok := allowed and machine.lever_on(now_usec(), lock)
	engine.press_core(ok)
	lever_feedback.emit(ok)
	if ok:
		_light_boost = 1.0
		flash_gems(0.35)
		if line_overlay != null:
			line_overlay.clear()
		for v in reel_views:
			v.clear_highlights()
		if start_fx != &"":
			start_fx_requested.emit(start_fx, fx_duration)
	return ok


## 選んだ基準の速さをロジックへ渡す。使われるのは次のレバーオンから。
func _sync_speed() -> void:
	machine.base_koma_per_sec = SlotConfig.SPEED_MODES[FxSettings.reel_speed_mode]


## プレイヤーが見て押したリールの時刻 = 最後に描いたコマの時刻。
## 入力はコマの始めにまとめて届くので、「いま」を使うと、まだ一度も描いていない 1 コマ先の位置で判定してしまう
## （60fps で 16.7ms。docs/AIM_TUNING.md 3 章）。
func seen_usec() -> int:
	return _logic_time


## at は押した時刻（自動再生用。省略すると、最後に描いた時刻）。
func press_stop(reel: int, at: int = -1) -> bool:
	var ok := machine.stop_reel(reel, seen_usec() if at < 0 else at)
	_button_press[reel] = 1.0
	engine.press_stop(reel, ok)
	stop_feedback.emit(reel, ok)
	return ok


## リール reel・段 row（-1 上段, 0 中段, 1 下段）の絵柄中心のワールド座標。
func cell_position(reel: int, row: int) -> Vector3:
	var v := reel_views[reel]
	return v.global_transform * v.row_position(row)


## リールの窓の上の端の中央（判定の札を出す場所）。
func window_top(reel: int) -> Vector3:
	return to_global(Vector3((reel - 1) * LCD_PITCH, LCD_Y + LCD_WINDOW.y, LCD_Z))


func strip_index_at(reel: int, row: int) -> int:
	return posmod(machine.reels[reel].stopped_index() - row, machine.reels[reel].strip_len)


## PERFECT で止めたリールを、止まった絵柄・ボタン・小さなルーンで見せる。見た目だけで、停止は待たせない。
## 光るのは、窓に止まった刻印の絵柄（中段を優先。刻印がなければ中段）。滑っている間は待ち、止まった瞬間に始める。
func perfect(reel: int) -> void:
	engine.perfect(reel)
	if machine.reels[reel].state == ReelModel.State.STOPPED:
		_snap(reel)
	else:
		_snap_wait[reel] = true


func _snap(reel: int) -> void:
	_snap_wait[reel] = false
	var view := reel_views[reel]
	var row := 0
	for r: int in [0, -1, 1]:
		if view.is_marked(strip_index_at(reel, r)):
			row = r
			break
	view.play_snap(strip_index_at(reel, row))
	if inside_fx != null:
		RuneSpark3D.spawn(inside_fx, window_top(reel) + Vector3(0, 0.055, 0), reel_views[reel].width * 0.40)


func apply_fx_config() -> void:
	for v in reel_views:
		v.apply_fx_config()


## マーキングの指定をリールの見た目に反映する（見た目だけ。リール制御には渡さない）。
func apply_marking(marking: SymbolMarking) -> void:
	for i in reel_views.size():
		reel_views[i].set_marks(marking.symbols_for(i))


## 筐体の灯り（リール 3 本と宝石）を設定する。祝福演出の暗転用。見た目だけ。
func set_lamps(left: float, middle: float, right: float) -> void:
	var on := [left, middle, right]
	for i in reel_views.size():
		reel_views[i].lamp = on[i]
	engine.lamp = (left + middle + right) / 3.0


## 宝石をまとめて光らせる（演出用）。
func flash_gems(amount: float = 1.0) -> void:
	engine.gem_flash = maxf(engine.gem_flash, amount)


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


## 画面上の点から 3D 空間の起動核・停止結晶を直接押す。当たったら true。
func _click(screen_pos: Vector2) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var from := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var best := -1
	var best_t := INF
	var k := global_basis.get_scale().x
	for i in SlotMachine.REEL_COUNT:
		var t := _ray_sphere(from, dir, button_world_position(i), BUTTON_HIT * k)
		if t >= 0.0 and t < best_t:
			best_t = t
			best = i
	var t_core := _ray_sphere(from, dir, lever_world_position(), CORE_HIT * k)
	if t_core >= 0.0 and t_core < best_t:
		pull_lever()
		return true
	if best >= 0:
		press_stop(best)
		return true
	return false


## 起動核のワールド座標（クリックの判定・テスト・演出用）。
func lever_world_position() -> Vector3:
	return engine.core.to_global(Vector3(0.0, 0.04, 0.0))


## 停止結晶のワールド座標。
func button_world_position(reel: int) -> Vector3:
	return engine.buttons[reel].to_global(Vector3(0.0, 0.04, 0.0))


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
	for i in reel_views.size():
		var m := machine.reels[i]
		reel_views[i].display(m.pos_mk_at(_logic_time) / 1000.0, m.velocity_at(_logic_time) / 1000.0)
		var mode := StopCrystal3D.Mode.IDLE
		if machine.state != SlotMachine.State.IDLE:
			if machine.can_stop(i, _logic_time):
				mode = StopCrystal3D.Mode.READY
			elif m.state != ReelModel.State.RUNNING:
				mode = StopCrystal3D.Mode.DONE
		engine.buttons[i].mode = mode
		_button_press[i] = move_toward(_button_press[i], 0.0, delta * 7.0)
	_dim = move_toward(_dim, controls_dim, delta * 5.0)
	engine.dim = _dim
	engine.core.ready_glow = machine.can_lever(_logic_time) and (not lever_gate.is_valid() or lever_gate.call())
	# 内部の灯り
	_light_boost = move_toward(_light_boost, 0.0, delta * 1.4)
	var spinning := 0.0 if machine.state == SlotMachine.State.IDLE else 1.0
	var avg_back := 0.0
	for v in reel_views:
		avg_back += v.lamp * (v.backlight.x + v.backlight.y + v.backlight.z) / 9.0
	interior_light.light_energy = (0.45 + 0.35 * spinning + 1.6 * _light_boost) * clampf(avg_back, 0.0, 1.5)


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
		reel.position = Vector3((i - 1) * REEL_PITCH, REEL_Y, REEL_Z)
		reel.rotation.x = -REEL_TILT
		add_child(reel)
		reel.drum_koma = DRUM_KOMA
		reel.clip_range = REEL_CLIP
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
		# リールの外の液晶まで、まっすぐ伸ばす（リールの上では絵柄を隠さないよう薄い。win_line.over_symbol）
		for s: float in [-1.0, 1.0]:
			var end := pts[0] if s < 0.0 else pts[pts.size() - 1]
			for k in LINE_STEPS:
				var at := end + Vector3(s * LINE_REACH * float(k + 1) / LINE_STEPS, 0.0, 0.0)
				if s < 0.0:
					pts.insert(0, at)
				else:
					pts.append(at)
		all.append(pts)
	line_overlay.build(all, node_x, REEL_R * reel_views[0].koma_angle() * fx_config.symbol_scale * 0.5)


## リールの面の少し手前の点。p.y はリールの軸からの高さ（リールの傾きに沿う）。
func _on_drum(p: Vector2) -> Vector3:
	var on := Vector3(0.0, p.y, sqrt(maxf(REEL_R * REEL_R - p.y * p.y, 0.0)) + 0.012).rotated(Vector3.RIGHT, -REEL_TILT)
	return Vector3(p.x, REEL_Y + on.y, REEL_Z + on.z)


## 役が揃ったライン（SlotGame の結果の wins）を見せる。光がラインを走り、通った絵柄から順に点火する。
## 見た目だけで、何も待たせない。起動すると line_overlay.clear() と clear_highlights() で片付く。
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


## 装備ごとに祭壇の部位の見た目を変える。セットと覚醒の判定は Loadout のものを使う。
func apply_equipment(loadout: Loadout) -> void:
	if loadout != null:
		engine.apply_loadout(loadout)


## 残りの回転数（SlotGame の値）を運命の欠片で見せる。数はここでは持たない。
func show_spins(count: int, why: FateShardRack3D.Why) -> void:
	engine.rack.sync(count, why)
