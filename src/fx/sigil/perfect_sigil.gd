class_name PerfectSigil
extends Node3D
## PERFECT 魔法陣演出（docs/PERFECT_SIGIL.md）。3 リールを続けて PERFECT で止めると魔法陣が完成し、魔力が解放される。
##
## ・使い方: setup() のあと、レバーで begin_spin()、停止の判定が出るたびに on_stop()。あとは自分で進む。
## ・見せるだけで、判定・報酬・抽選・リール・入力には一切触れない。停止の入力も待たせない。
## ・層（SigilLayer）・歯車・水晶・粒・音はすべて子ノードで、それぞれの回転・光・音量をインスペクターで変えられる。
## ・時計は実時間（Engine.time_scale に左右されない）。処理落ちで遅れたら、音は遅れたぶんだけ途中から鳴らして絵にそろえる。
## ・自分の台だけの演出。他人の台（観戦）に置くときは local = false にすると、時間・画面全体・ゲームの音量には触れない。

## 段階が進んだ（1 = 外周、2 = 内周、3 = 完成）。
signal advanced(step: int)
## 途中で途切れた。
signal broken(step: int)
## 解放の瞬間（完成から release_at 秒）。center は魔法陣の中心（ワールド座標）。
signal released(center: Vector3)
## 魔力が敵へ届いた。ここでダメージと攻撃を見せる。
signal struck
## 祝福演出（大当たり）へ引き継いでよい。魔法陣の音はもう鳴っていない。
signal handed_off
signal finished

enum State { IDLE, OUTER, INNER, FINALE, BREAK, CLEAR }

const MIN_STILL := 0.2
const SCREEN_SPIN := 4        # 回転中の画面効果は HUD より下
const SCREEN_FINALE := 14     # 完成の画面効果は HUD より上、設定メニュー（20）より下
const SILENT := -60.0

@export var config: PerfectSigilConfig
## 自分の台か。偽なら、世界の時間を止めない・画面全体を暗くしない・ゲームの音を下げない・カメラを揺らさない。
@export var local: bool = true
## 筐体の後ろの面と、手前の面の奥行き（ワールド）。
@export var back_z: float = -1.30
@export var front_z: float = 1.16

@onready var back: Node3D = $Back
@onready var front: Node3D = $Front
@onready var veil: MeshInstance3D = $Back/Veil
@onready var gears: Node3D = $Back/Gears
@onready var crystals: SigilCrystals = $Back/Crystals
@onready var wave_gold: MeshInstance3D = $Waves/Gold
@onready var wave_teal: MeshInstance3D = $Waves/Teal
@onready var screen_layer: CanvasLayer = $ScreenLayer
@onready var screen: ColorRect = $ScreenLayer/Screen
@onready var title: SigilTitle = $TitleLayer/Title
@onready var outer_anim: AnimationPlayer = $OuterAnim
@onready var inner_anim: AnimationPlayer = $InnerAnim
@onready var light: OmniLight3D = $Light

var state: State = State.IDLE
## いまの段階に入ってからの秒数。
var time: float = 0.0
## 確認用の再生の速さ（1 = 等速）。音も同じ割合で遅くなる。
var rate: float = 1.0
## ほかの演出（運命干渉など）が出ているかを返す関数。真の間は魔法陣を控えめにし、充填の低音を止める。
var is_busy: Callable
## 祝福演出が続くか。真なら、余韻を短くして handed_off で終わる。
var expect_celebration := false

var _stage: SlotStage3D
var _director: TimeDirector
var _layers: Array[SigilLayer] = []
var _particles: Dictionary = {}          # 名前 → GPUParticles3D
var _amounts: Dictionary = {}
var _sounds: Dictionary = {}             # 名前 → AudioStreamPlayer
var _levels: Dictionary = {}             # 名前 → シーンで決めた音量
var _fades: Dictionary = {}              # 名前 → [残り秒, 全体の秒]
var _screen_mat: ShaderMaterial
var _back_pos: Vector3
var _front_pos: Vector3
var _front_ratio := 1.0
var _stops := 0
var _alive := true                       # この回転で、まだ連続 PERFECT が続いているか
var _clock := 0.0
var _boost := 1.0
var _charge := 0.0
var _quiet := 0.0                        # ほかの演出に譲っている度合い
var _dim := 0.0
var _step := 0
var _cue := 0
var _gain_from := 1.0
var _reels_still := true
var _froze := false
var _ducked := false
var _duck := 0.0
var _last_usec := 0
var _movie := false


func _ready() -> void:
	_movie = OS.has_feature("movie")
	for n in find_children("*", "SigilLayer", true, false):
		_layers.append(n as SigilLayer)
	for n in $Particles.get_children():
		_particles[n.name] = n
		_amounts[n.name] = (n as GPUParticles3D).amount
	for n in $Audio.get_children():
		_sounds[n.name] = n
		_levels[n.name] = (n as AudioStreamPlayer).volume_db
	_screen_mat = screen.material
	for a: AnimationPlayer in [outer_anim, inner_anim]:
		a.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_apply_colors()
	FxSettings.changed.connect(_apply_quality)
	_apply_quality()
	_last_usec = Time.get_ticks_usec()
	_hide_all()


## 舞台に合わせて位置を決め、リール窓と停止ボタンの抜きを測る。director は演出用の時間制御（無くてもよい）。
func setup(stage: SlotStage3D, director: TimeDirector = null) -> void:
	_stage = stage
	_director = director
	var cab := stage.cabinet
	var eye := stage.camera_position
	var center := (cab.cell_position(1, -1) + cab.cell_position(1, 1)) * 0.5
	_back_pos = _on_plane(eye, center, back_z)
	_front_pos = _on_plane(eye, center, front_z)
	_front_ratio = (eye.z - front_z) / (eye.z - back_z)
	back.position = _back_pos
	front.position = _front_pos
	$Waves.position = _front_pos
	light.position = _front_pos + Vector3(0.0, 0.0, 0.5)
	# 窓: 左右のリールの端と、上下段の絵柄の端を、手前の面へ写す
	var half_w := cab.REEL_W * 0.5 * cab.global_basis.get_scale().x
	var row := (cab.cell_position(1, -1) - cab.cell_position(1, 0)) * 0.72
	var a := _on_plane(eye, cab.cell_position(0, -1) + row - Vector3(half_w, 0.0, 0.0), front_z) - _front_pos
	var b := _on_plane(eye, cab.cell_position(2, 1) - row + Vector3(half_w, 0.0, 0.0), front_z) - _front_pos
	var window := Vector4((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, absf(b.x - a.x) * 0.5 + 0.025, absf(b.y - a.y) * 0.5 + 0.015)
	for l in _layers:
		if not l.keep_reels_clear:
			continue
		l.set_param("origin", _front_pos)
		l.set_param("window", window)
		for i in SlotMachine.REEL_COUNT:
			var at := cab.button_world_position(i)
			var p := _on_plane(eye, at, front_z) - _front_pos
			var r := 0.20 * cab.global_basis.get_scale().x * (eye.z - front_z) / (eye.z - at.z)
			l.set_param("button_%d" % i, Vector3(p.x, p.y, r))
	for n: String in ["Inflow", "Motes", "HeadSparks", "BreakDust"]:
		(_particles[n] as Node3D).position = _back_pos
	for n: String in ["Shards", "Dust", "Streaks"]:
		(_particles[n] as Node3D).position = _front_pos
	var stream: ShaderMaterial = (_particles.Stream as GPUParticles3D).process_material
	stream.set_shader_parameter("from", _front_pos)
	stream.set_shader_parameter("to", stage.lcd.screen_center())   # 上部液晶（中に戦場が映っている）へ流れ込む
	cab.machine.all_reels_stopped.connect(func(_i: PackedInt32Array) -> void: _reels_still = true)
	cab.machine.lever_pulled.connect(func(_t: int, _l: int) -> void: _reels_still = false)
	# 円環・歯車・粒は、リールの上に重ねず、液晶の映像の中に映す
	for n: Node3D in [back, front, $Waves, $Particles]:
		stage.lcd.show_inside(n)
	_warm_up()


## レバーを引いた: 連続の数え直し。残っている余韻はすぐ片付ける。
func begin_spin() -> void:
	_stops = 0
	_alive = true
	if state != State.IDLE:
		_enter(State.CLEAR)


## 1 本止まって判定が出た。止める順番は問わない。
func on_stop(perfect: bool) -> void:
	_stops += 1
	if not _alive:
		return
	if not perfect:
		_alive = false
		if state == State.OUTER or state == State.INNER:
			_break()
		return
	match _stops:
		1: _open_outer()
		2: _open_inner()
		3: _complete()


## 完成の演出が、結果を見せる前の段階にあるか（呼び出し側が結果の表示を待つかどうかに使う）。
func holds_result() -> bool:
	return state == State.FINALE and time < _strike_at()


func is_active() -> bool:
	return state != State.IDLE


## 層の一覧（調整画面用）。
func layers() -> Array[SigilLayer]:
	return _layers


func sound_level(sound: String) -> float:
	return _levels[sound]


## 音ごとの音量（dB）。鳴っている音は、次に鳴るときから変わる。
func set_sound_level(sound: String, db: float) -> void:
	_levels[sound] = db


## すぐに全部片付ける（やり直し・次の戦闘・画面の切り替え）。
func clear() -> void:
	for n: String in _sounds:
		(_sounds[n] as AudioStreamPlayer).stop()
	_fades.clear()
	_release_world()
	_hide_all()
	_stops = 0
	_alive = true
	state = State.IDLE


# ---------------------------------------------------------------- 段階

func _open_outer() -> void:
	_hide_all()
	_step = 1
	_enter(State.OUTER)
	outer_anim.play(&"open")
	outer_anim.speed_scale = 1.0
	outer_anim.advance(0.0)
	_play("Outer")
	_emit("Motes", true)
	_emit("HeadSparks", true)
	advanced.emit(1)


func _open_inner() -> void:
	_step = 2
	_enter(State.INNER)
	inner_anim.play(&"open")
	inner_anim.speed_scale = 1.0
	inner_anim.advance(0.0)
	_fade("Outer", 0.22)
	_play("Inner")
	_play("Charge")
	_emit("Inflow", true)
	advanced.emit(2)


func _complete() -> void:
	_step = 3
	_enter(State.FINALE)
	_cue = 0
	# 止める間隔が短くて描き終わっていない線は、噛み合うまでの間に描き切る
	for a: AnimationPlayer in [outer_anim, inner_anim]:
		if a.is_playing():
			a.speed_scale = maxf((a.current_animation_length - a.current_animation_position) / (config.still_at * 0.8), 1.0)
	for l in _layers:
		l.begin_lock()
	# 鳴り残りが静止に食い込まないよう、噛み合う音と同時に止める
	for n: String in ["Outer", "Inner", "Charge"]:
		(_sounds[n] as AudioStreamPlayer).stop()
		_fades.erase(n)
	_play("Lock")
	_emit("Inflow", false)
	_emit("HeadSparks", false)
	advanced.emit(3)


func _break() -> void:
	var at := _step
	_gain_from = 1.0 - 0.4 * _quiet
	_enter(State.BREAK)
	for n: String in ["Outer", "Inner", "Charge"]:
		_fade(n, 0.12)
	_play("Break")
	for n: String in ["Motes", "HeadSparks", "Inflow"]:
		_emit(n, false)
	_burst("BreakDust")
	broken.emit(at)


func _enter(s: State) -> void:
	if s == State.CLEAR:
		_gain_from = 1.0
		for n: String in _sounds:
			_fade(n, config.clear_time)
		for n: String in _particles:
			_emit(n, false)
		_release_world()
	_show_groups(true)
	state = s
	time = 0.0


# ---------------------------------------------------------------- 毎フレーム

func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var step := delta / maxf(Engine.time_scale, 0.01) if _movie else (now - _last_usec) / 1000000.0
	_last_usec = now
	step *= rate
	_run_fades(step)
	_restore_duck(step)
	if state == State.IDLE:
		return
	time += step
	var busy: bool = is_busy.is_valid() and is_busy.call()
	_quiet = move_toward(_quiet, 1.0 if busy else 0.0, step * 5.0)
	match state:
		State.OUTER, State.INNER:
			_run_build(step)
		State.FINALE:
			_run_finale(step)
		State.BREAK:
			_run_break(step)
		State.CLEAR:
			var k := clampf(time / config.clear_time, 0.0, 1.0)
			_spin(step)
			_push(1.0 - k, 0.35 * k, 0.3, 1.0)
			_screen_dim(_dim * (1.0 - k))
			title.visible = false
			if k >= 1.0:
				_hide_all()
				state = State.IDLE


func _run_build(step: float) -> void:
	outer_anim.advance(step)
	inner_anim.advance(step)
	var want := 1.0
	if state == State.INNER:
		_charge = clampf(time / config.charge_time, 0.0, 1.0)
		want = 1.5 + 1.3 * _charge
		# 充填の音: 待つほど大きく高くなり、満ちたらそのまま保つ。運命干渉の鼓動が鳴っている間は譲る
		if not _fades.has("Charge"):
			var c: AudioStreamPlayer = _sounds.Charge
			c.volume_db = _levels.Charge + lerpf(-9.0, 0.0, sqrt(_charge)) - 16.0 * _quiet
			c.pitch_scale = rate * pow(2.0, 5.0 * _charge / 12.0)
	_boost = lerpf(_boost, want, 1.0 - exp(-step * 4.0))
	_dim = move_toward(_dim, config.dim * (1.0 - _quiet) if state == State.INNER else 0.0, step * 1.6)
	_spin(step)
	var beat := 1.0 + 0.10 * _charge * sin(_clock * 9.0)
	_push(lerpf(1.0, config.yield_level, _quiet) * beat, 0.0, 0.0, 1.0)
	_screen_dim(_dim)
	light.light_energy = (0.25 + 0.9 * _charge) * (1.0 - 0.5 * _quiet) if state == State.INNER else 0.0
	# 筆先の火花は、描いている間だけ円周を走る
	var head := ($Back/OuterRing as SigilLayer)
	var sparks: GPUParticles3D = _particles.HeadSparks
	if head.draw >= 1.0:
		sparks.emitting = false
	else:
		var a := head.draw * TAU + head.angle
		sparks.position = _back_pos + Vector3(sin(a), cos(a), 0.0) * 2.5


func _run_break(step: float) -> void:
	var k := clampf(time / config.break_time, 0.0, 1.0)
	_boost = lerpf(_boost, 0.15, 1.0 - exp(-step * 9.0))
	_dim = move_toward(_dim, 0.0, step * 2.5)
	_charge = move_toward(_charge, 0.0, step * 4.0)
	_spin(step)
	_push(_gain_from * (1.0 - smoothstep(0.25, 1.0, k)), k, 0.18, 1.0)
	_screen_dim(_dim)
	light.light_energy = move_toward(light.light_energy, 0.0, step * 4.0)
	if k >= 1.0:
		_hide_all()
		state = State.IDLE
		finished.emit()


func _run_finale(step: float) -> void:
	var t := time + 0.0005      # 端数の誤差で 1 コマ遅れないように
	var still := config.still_at
	var release := _release_at()
	_run_cues(t)
	if state != State.FINALE:
		return
	var r := t - release
	var gain := 1.0
	var grow := 1.0
	var crack := 0.0
	var mask := 1.0
	var open := _reels_still
	if t < still:
		# 噛み合って縮む（わずかに行き過ぎて戻る）
		var k := t / still
		outer_anim.advance(step)
		inner_anim.advance(step)
		var e := 1.0 - pow(1.0 - k, 3.0)
		for l in _layers:
			l.set_lock(e + 0.10 * sin(k * PI) * (1.0 - k))
		grow = 1.0 - 0.13 * k * k
		gain = 1.0 + 0.9 * k
		mask = 1.0 - smoothstep(0.4, 1.0, k) if open else 1.0
		_charge = 1.0
	elif r < 0.0:
		if _froze:
			# 静止の途中でほかの演出が片付いて時間を戻しても、解放までは止めておく
			_director.set_scale(TimeDirector.WORLD, 0.0)
			_director.set_scale(TimeDirector.VFX, 0.0)
		# 静止: 何も動かさない。暗くなって、中央の小さな光だけが残る
		for l in _layers:
			l.set_lock(1.0)
		grow = 0.87
		gain = 0.9
		mask = 0.0 if open else 1.0
		_charge = 0.0
	else:
		_charge = 0.0
		_boost = 1.2 + 9.0 * exp(-r * 5.0)
		_spin(step)
		var pop := 1.0 - pow(1.0 - clampf(r / 0.06, 0.0, 1.0), 3.0)
		var out := clampf((r - 0.08) / 1.0, 0.0, 1.0)
		grow = lerpf(0.87, 1.10, pop) + (config.burst_scale - 1.10) * (1.0 - pow(1.0 - out, 2.4))
		crack = smoothstep(0.16, 0.92, r)
		gain = (0.75 + 1.5 * exp(-r * 6.0)) * (1.0 - smoothstep(0.70, 1.05, r))
		mask = 0.0
	# 静止の暗がりの間に、筐体の後ろの円環を手前へ移す（見かけの大きさは同じ）
	var fore := t >= still + 0.08 and open
	back.position = _front_pos + Vector3(0.0, 0.0, -0.05) if fore else _back_pos
	back.scale = Vector3.ONE * grow * (_front_ratio if fore else 1.0)
	front.scale = Vector3.ONE * grow
	_push(gain, crack, 0.9, mask)
	crystals.push(gain, clampf(r / 0.9, 0.0, 1.0), 1.0 if r < 0.0 else 0.0)
	_set_veil((0.0 if r < 0.0 else 0.74 * (1.0 - smoothstep(0.55, 1.10, r))) if fore else 0.35)
	_waves(r)
	_finale_screen(t, r, still, open)
	var land := 0.15
	title.apply(t - (config.title_at - land), land, smoothstep(0.0, 1.0, (t - (_end_at() - 0.26)) / 0.26))
	light.light_energy = 0.0 if t >= still and r < 0.0 else (1.4 if r < 0.0 else 5.0 * exp(-r * 4.0) + 0.5 * (1.0 - smoothstep(0.6, 1.0, r)))
	if local:
		var level := 0.0
		if t >= still and r < 0.0:
			level = -80.0
		elif r >= 0.0:
			level = lerpf(-20.0, -5.0, smoothstep(0.25, 0.9, r))
		_set_duck(level)
	if t >= _end_at():
		var handing := expect_celebration
		_release_world()
		_hide_all()
		state = State.IDLE
		if handing:
			handed_off.emit()
		finished.emit()


## 一度だけ起こすこと。処理落ちで何コマ飛んでも、順番どおりに全部通る。
func _run_cues(t: float) -> void:
	var list: Array = [
		[config.still_at, _freeze],
		[_release_at(), func() -> void:
			_thaw()
			_play("Release", maxf(t - _release_at(), 0.0))
			for n: String in ["Shards", "Dust", "Streaks"]:
				_burst(n)
			if local and _stage:
				_stage.camera.shake(config.shake, config.shake_time)
				_stage.cabinet.flash_gems(2.4)
			released.emit(_front_pos)],
		[_release_at() + 0.06, func() -> void: _burst("Stream")],
		[_strike_at(), func() -> void: struck.emit()],
		[_end_at() - 0.30, func() -> void:
			if expect_celebration:
				_fade("Release", 0.28)],
	]
	while _cue < list.size() and t >= float(list[_cue][0]):
		_cue += 1
		(list[_cue - 1][1] as Callable).call()
		if state != State.FINALE:
			return


## 静止: 粒を空中で止め、自分の画面の敵と背景の時間を止める。リール・入力・戦闘の進行・他人の画面には触れない。
func _freeze() -> void:
	for n: String in _particles:
		(_particles[n] as GPUParticles3D).speed_scale = 0.0
	if local and _director:
		_director.set_scale(TimeDirector.WORLD, 0.0)
		_director.set_scale(TimeDirector.VFX, 0.0)
		_froze = true


func _thaw() -> void:
	for n: String in _particles:
		(_particles[n] as GPUParticles3D).speed_scale = rate
	if _froze:
		_froze = false
		_director.set_scale(TimeDirector.WORLD, 1.0)
		_director.set_scale(TimeDirector.VFX, 1.0)


# ---------------------------------------------------------------- 時刻

func _release_at() -> float:
	return maxf(config.release_at, config.still_at + MIN_STILL)


func _after(t: float) -> float:
	var r := _release_at()
	return r + (t - r) * (config.short_scale if FxSettings.skip_long_fx else 1.0)


func _strike_at() -> float:
	return _after(config.strike_at)


func _end_at() -> float:
	return maxf(_after(config.handoff_at if expect_celebration else config.end_at), config.title_at + 0.34)


# ---------------------------------------------------------------- 絵

func _spin(step: float) -> void:
	_clock += step * (0.7 + 0.3 * _boost)
	for l in _layers:
		l.tick(step, _boost, _clock)
	for g: SigilGear in gears.get_children():
		g.tick(step, _boost, _clock)
	crystals.tick(step, _boost)


func _push(gain: float, crack: float, scatter: float, mask: float) -> void:
	for l in _layers:
		if l.step == 2 and l.name != "Frame":
			l.charge = _charge * 0.8
		l.push(gain if l.step <= _step else 0.0, crack, scatter, mask)
	($Front/Frame as SigilLayer).charge = _charge
	for g: SigilGear in gears.get_children():
		g.push(gain, crack)
	crystals.push(gain, crack if state != State.FINALE else 0.0)
	if state != State.FINALE:
		_set_veil(0.35 * minf(gain, 1.0) * ($Back/OuterRing as SigilLayer).draw * (1.0 - crack))


func _set_veil(amount: float) -> void:
	veil.visible = amount > 0.004
	(veil.material_override as ShaderMaterial).set_shader_parameter("amount", amount)


func _waves(r: float) -> void:
	for w: Array in [[wave_gold, 0.0, 0.60, 7.6, 2.6], [wave_teal, 0.07, 0.75, 6.6, 2.2]]:
		var mi: MeshInstance3D = w[0]
		var x := (r - float(w[1])) / float(w[2])
		mi.visible = x >= 0.0 and x < 1.0
		if mi.visible:
			mi.scale = Vector3.ONE * maxf(float(w[3]) * (1.0 - pow(1.0 - x, 2.6)), 0.05)
			(mi.material_override as ShaderMaterial).set_shader_parameter("amount", float(w[4]) * (1.0 - x) * (1.0 - x))


func _screen_dim(amount: float) -> void:
	screen.visible = local and amount > 0.004
	if not screen.visible:
		return
	screen_layer.layer = SCREEN_SPIN
	_screen_base()
	_screen_mat.set_shader_parameter("dark", amount)
	_screen_mat.set_shader_parameter("hole", 0.50)


func _finale_screen(t: float, r: float, still: float, open: bool) -> void:
	screen.visible = local
	if not local:
		return
	screen_layer.layer = SCREEN_FINALE if open and t >= still else SCREEN_SPIN
	_screen_base()
	var dark := config.dim
	var hole := 0.50
	if t < still:
		dark = lerpf(_dim, 0.6, t / still)
		_screen_mat.set_shader_parameter("pinch", 0.8 * pow(t / still, 2.0))
	elif r < 0.0:
		var k := smoothstep(0.0, 0.07, t - still) if open else 0.0
		dark = lerpf(0.6, config.still_dark, k)
		hole = lerpf(0.50, 0.0, k)
		_screen_mat.set_shader_parameter("core", k)
		_screen_mat.set_shader_parameter("core_size", 0.013)
	else:
		dark = 0.0
		var soft := 0.5 if FxSettings.reduce_flashing else 1.0
		_screen_mat.set_shader_parameter("core", FxSettings.flash_amount(0.9 * exp(-r * 9.0)))
		_screen_mat.set_shader_parameter("core_size", 0.08 + 1.5 * r)
		if r < 0.75:
			_screen_mat.set_shader_parameter("wave", r * 2.0)
			_screen_mat.set_shader_parameter("wave_power", config.refraction * soft * exp(-r * 3.6))
		_screen_mat.set_shader_parameter("rays", FxSettings.flash_amount(0.75 * exp(-r * 3.4)))
		_screen_mat.set_shader_parameter("ray_time", r)
		_screen_mat.set_shader_parameter("flash", FxSettings.flash_amount(config.flash * exp(-r * 13.0)))
		_screen_mat.set_shader_parameter("chroma", 0.7 * soft * exp(-r * 5.0))
	_screen_mat.set_shader_parameter("dark", dark)
	_screen_mat.set_shader_parameter("hole", hole)


func _screen_base() -> void:
	var view := get_viewport().get_visible_rect().size
	_screen_mat.set_shader_parameter("aspect", view.x / maxf(view.y, 1.0))
	_screen_mat.set_shader_parameter("linear_canvas", RenderInfo.linear_canvas(get_viewport()))
	if _stage:
		_screen_mat.set_shader_parameter("center", _stage.camera.unproject_position(_front_pos) / view)
	for p: String in ["pinch", "core", "wave_power", "rays", "flash", "chroma"]:
		_screen_mat.set_shader_parameter(p, 0.0)
	_screen_mat.set_shader_parameter("wave", -1.0)


## 出ている間だけ見えるようにする（液晶は、見えている物があるときだけ映像を撮る）。
func _show_groups(on: bool) -> void:
	for n: Node3D in [back, front, $Waves, $Particles]:
		n.visible = on


func _hide_all() -> void:
	_show_groups(false)
	_step = 0
	_boost = 1.0
	_charge = 0.0
	_dim = 0.0
	for a: AnimationPlayer in [outer_anim, inner_anim]:
		a.play(&"open")
		a.seek(0.0, true)
		a.stop(true)
	for l in _layers:
		l.visible = false
	gears.visible = true
	for g in gears.get_children():
		(g as Node3D).visible = false
	crystals.visible = false
	veil.visible = false
	wave_gold.visible = false
	wave_teal.visible = false
	screen.visible = false
	title.visible = false
	light.light_energy = 0.0
	back.position = _back_pos
	back.scale = Vector3.ONE
	front.scale = Vector3.ONE
	for n: String in ["Motes", "HeadSparks", "Inflow"]:
		_emit(n, false)


## 最初の PERFECT で引っかからないよう、全部を見えないほど小さく 1 コマだけ描いておく。
func _warm_up() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_step = 3
	_show_groups(true)
	back.scale = Vector3.ONE * 0.001
	front.scale = Vector3.ONE * 0.001
	for l in _layers:
		l.draw = 1.0
		l.charge = 0.01
		l.push(0.01, 0.0, 0.0, 1.0)
	for g: SigilGear in gears.get_children():
		g.grow = 1.0
		g.push(0.05, 0.0)
	crystals.grow = 1.0
	crystals.push(0.05, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	if state == State.IDLE:
		_hide_all()


func _emit(particles: String, on: bool) -> void:
	var p: GPUParticles3D = _particles[particles]
	p.speed_scale = rate
	if on:
		p.restart()
	p.emitting = on


func _burst(particles: String) -> void:
	var p: GPUParticles3D = _particles[particles]
	p.speed_scale = rate
	p.restart()
	p.emitting = true


func _apply_quality() -> void:
	var k: float = [0.3, 0.65, 1.0][FxSettings.vfx_quality]
	for n: String in _particles:
		(_particles[n] as GPUParticles3D).amount_ratio = k


func _apply_colors() -> void:
	var g := Vector3(config.gold.r, config.gold.g, config.gold.b)
	var c := Vector3(config.teal.r, config.teal.g, config.teal.b)
	for l in _layers:
		l.set_param("gold", g)
		l.set_param("teal", c)
	(wave_gold.material_override as ShaderMaterial).set_shader_parameter("color", g)
	(wave_teal.material_override as ShaderMaterial).set_shader_parameter("color", c)
	_screen_mat.set_shader_parameter("color", g)
	_screen_mat.set_shader_parameter("color2", Vector3(0.86, 1.0, 0.96))
	_screen_mat.set_shader_parameter("wave_color", g.lerp(c, 0.45))


## 目 eye から at を見る線が、奥行き z の面を横切る点。
func _on_plane(eye: Vector3, at: Vector3, z: float) -> Vector3:
	return eye + (at - eye) * ((z - eye.z) / (at.z - eye.z))


# ---------------------------------------------------------------- 音

func _play(sound: String, from: float = 0.0) -> void:
	var p: AudioStreamPlayer = _sounds[sound]
	_fades.erase(sound)
	p.volume_db = _levels[sound] - (4.0 * _quiet if sound != "Release" and sound != "Lock" else 0.0)
	p.pitch_scale = rate
	p.play(from)


## 音をなめらかに消す。
func _fade(sound: String, seconds: float) -> void:
	var p: AudioStreamPlayer = _sounds[sound]
	if p.playing and not _fades.has(sound):
		_fades[sound] = [seconds, seconds, p.volume_db]


func _run_fades(step: float) -> void:
	for n: String in _fades.keys():
		var f: Array = _fades[n]
		f[0] -= step
		var p: AudioStreamPlayer = _sounds[n]
		if f[0] <= 0.0:
			p.stop()
			_fades.erase(n)
		else:
			p.volume_db = float(f[2]) + linear_to_db(clampf(f[0] / f[1], 0.001, 1.0))


## ゲームの音（BGM・効果音のバス）を下げる。完成の演出の間だけ使い、終われば必ず戻す。
func _set_duck(db: float) -> void:
	_duck = db
	_ducked = true
	AudioManager.set_world_level(db)


func _restore_duck(step: float) -> void:
	if not _ducked or state == State.FINALE:
		return
	_duck = move_toward(maxf(_duck, -24.0), 0.0, step * 60.0)
	AudioManager.set_world_level(_duck)
	if is_zero_approx(_duck):
		_ducked = false


## 時間と音量を元へ戻す。祝福演出へ引き継ぐときは、音量は祝福演出が続けて動かす。
func _release_world() -> void:
	_thaw()
	if _ducked and expect_celebration:
		_ducked = false
		AudioManager.set_world_level(0.0)


func _exit_tree() -> void:
	if _ducked:
		AudioManager.set_world_level(0.0)
