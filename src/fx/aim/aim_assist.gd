class_name AimAssist
extends Node3D
## 目押しの補助: 刻印した絵柄に連動する予兆音と、目で追う光（docs/AIM_TUNING.md 9 章）。Cabinet3D の子に置く。
##
## ・リールの位置（ReelModel）から毎フレーム計算し直すので、減速・加速・時間停止にもそのまま付いていく。
## ・知らせるのは「もうすぐ来る」まで。判定ラインの中心に来た瞬間の音や光は出さない。
## ・鳴らすのは、いま止められるリールのうち左の 1 本だけ。停止したら、鳴る前の音も取り消す。
## ・読むのは、画面に見えている刻印だけ。内部成立は読まないし、結果にも関わらない。
## ・予兆音の音源は頭に PAD 秒の無音がある。早めに再生を始め、無音の途中から鳴らして時刻を合わせる
##   （フレームの粒と、音が出るまでの遅れを打ち消す）。PAD は音の装置が一度に混ぜる長さ（多いもので約 0.1 秒）より長くする。

## 音を鳴らす予約をした。target_usec: 音が聞こえる予定の時刻（筐体の時計）。from: 音源の再生位置（秒）。
signal cue_played(beat: int, reel: int, target_usec: int, from: float)

const PAD := 0.20
const CUES := {1: [&"cue_pulse"], 2: [&"cue_near_1", &"cue_near_2"], 3: [&"cue_single"]}
const GATE := preload("res://shaders/aim_gate.gdshader")

static var config: AimAssistConfig = preload("res://data/aim_assist.tres")

var cabinet: Cabinet3D
## 光らせている絵柄を返す関数。func(reel: int) -> Array[StringName]
var symbols_of: Callable
## テンパイ中か（鼓動の音と重なるので小さくする）。
var reach := false
## いま案内しているリール（-1 は無し）。
var active := -1

var _players: Array[AudioStreamPlayer] = []
var _next_ok := PackedInt64Array([0, 0])
var _speed := 0
var _movie := OS.has_feature("movie")
var _gate: MeshInstance3D
var _gate_mat: ShaderMaterial
var _latency := 0.0
var _latency_wait := 0.0


func setup(p_cabinet: Cabinet3D, p_symbols_of: Callable) -> void:
	cabinet = p_cabinet
	symbols_of = p_symbols_of
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = &"Mechanical"
		add_child(p)
		_players.append(p)
	for list: Array in CUES.values():
		for id: StringName in list:
			AudioManager.get_stream(id)
	var quad := QuadMesh.new()
	quad.size = Vector2(Cabinet3D.LCD_WINDOW.x * 2.0, 0.045)
	_gate_mat = ShaderMaterial.new()
	_gate_mat.shader = GATE
	_gate_mat.set_shader_parameter("aspect", quad.size.x / quad.size.y)
	_gate = MeshInstance3D.new()
	_gate.name = "AimGate"
	_gate.mesh = quad
	_gate.material_override = _gate_mat
	_gate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gate.visible = false
	add_child(_gate)
	cabinet.machine.reel_stop_accepted.connect(func(_r: int, _i: Dictionary) -> void: _cancel())
	FxSettings.changed.connect(apply)
	apply()


## 設定と調整値をリールの見た目へ渡す。
func apply() -> void:
	for v in cabinet.reel_views:
		v.set_aim_assist(config if FxSettings.aim_visual else null)
	if not FxSettings.aim_visual:
		_gate.visible = false


func _process(delta: float) -> void:
	if cabinet == null:
		return
	_latency_wait -= delta
	if _latency_wait <= 0.0:   # 重い呼び出しなので、ときどきだけ
		_latency_wait = 5.0
		_latency = AudioServer.get_output_latency()
	var t := cabinet.seen_usec()
	var m := cabinet.machine
	var reel := -1
	for i in SlotMachine.REEL_COUNT:
		if m.can_stop(i, t):
			reel = i
			break
	if reel != active:
		active = reel
		_cancel()
	var index := -1
	if reel >= 0 and symbols_of.is_valid():
		index = AimPath.guide_index(m.config.strips[reel], symbols_of.call(reel))
	if index < 0:
		_gate.visible = false
		return
	var strip: ReelStrip = m.config.strips[reel]
	var remain := AimPath.remain_mk(strip, index, m.reels[reel].pos_mk_at(t))
	_show_gate(reel, remain / 1000.0)
	_run_cues(reel, strip.length(), remain, m.reels[reel].cruise_speed(), t)


## 中心の何マイクロ秒前に鳴らすか（音の順）。
static func leads_usec(mode: int, speed_mk: int) -> PackedInt64Array:
	var out := PackedInt64Array()
	match mode:
		FxSettings.AimCue.PULSE:
			out.append(int(config.pulse_koma * 1e9 / speed_mk))
		FxSettings.AimCue.APPROACH:
			for k in config.approach_koma:
				out.append(int(k * 1e9 / speed_mk))
		FxSettings.AimCue.SINGLE:
			out.append(FxSettings.aim_cue_lead_ms * 1000)
			return out
	# 速いリールでは、最後の音に反応して押すだけで中心に合ってしまう。音の並びは保ったまま、全体を手前へ広げる
	if not out.is_empty() and out[-1] < config.min_lead_ms * 1000:
		var last := out[-1]
		for i in out.size():
			out[i] = out[i] * config.min_lead_ms * 1000 / last
	return out


func _run_cues(reel: int, strip_len: int, remain: int, speed: int, t: int) -> void:
	var mode := FxSettings.aim_cue
	if speed != _speed:   # 減速・加速: 前の速さで予約した音は時刻が合わない
		_speed = speed
		_cancel()
	if mode == FxSettings.AimCue.OFF or FxSettings.aim_cue_volume <= 0.0:
		return
	var leads := leads_usec(mode, speed)
	var lap := strip_len * ReelModel.MK * 1000000 / speed
	for i in leads.size():
		if t < _next_ok[i]:
			continue
		var wait := AimPath.wait_usec(remain, leads[i], speed, strip_len)
		var ahead := wait / 1000000.0
		if not _movie:   # 動画の書き出しでは、音はこのコマの始めから混ぜられる
			ahead -= _latency + AudioServer.get_time_to_next_mix()
		if ahead > PAD or ahead < 0.0:
			continue
		var p := _players[i]
		p.stream = AudioManager.get_stream(CUES[mode][i])
		p.volume_db = linear_to_db(FxSettings.aim_cue_volume) + [0.0, config.pulse_db, config.approach_db, config.single_db][mode] + (config.reach_duck_db if reach else 0.0)
		p.play(PAD - ahead)
		_next_ok[i] = t + lap / 2
		cue_played.emit(i, reel, t + wait, PAD - ahead)


## 鳴っている音と、鳴る予約を取り消す。
func _cancel() -> void:
	for p in _players:
		p.stop()
	_next_ok.fill(0)


## 窓に入る前: リールの窓の上の端で、左右の光が真ん中へ寄る。絵柄が窓に入るところで消え、あとは絵柄そのものを目で追う。
func _show_gate(reel: int, remain_koma: float) -> void:
	var k := (config.gate_from_koma - remain_koma) / (config.gate_from_koma - config.gate_to_koma)
	_gate.visible = FxSettings.aim_visual and k > 0.0 and k < 1.0
	if not _gate.visible:
		return
	_gate.position = Vector3((reel - 1) * Cabinet3D.LCD_PITCH, Cabinet3D.LCD_Y + Cabinet3D.LCD_WINDOW.y + 0.004, Cabinet3D.LCD_Z + 0.012)
	_gate_mat.set_shader_parameter("near", k)
	_gate_mat.set_shader_parameter("color", Vector3(config.gate_color.r, config.gate_color.g, config.gate_color.b))
