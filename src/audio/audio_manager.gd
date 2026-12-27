extends Node
## サウンド管理。autoload 名: AudioManager
##
## ・音はすべて「音ID」で鳴らす。合成した本番の音源は assets/audio/sfx/<ID>.wav にあり、
##   一覧（分類・バス・候補グループ・既定の候補）は assets/audio/sfx/sfx_manifest.json。
##   生成は tools/audio/build_sfx.py（docs/AUDIO.md）。
## ・候補のある音はグループ名で鳴らす（例 &"jackpot_confirm" → 採用中の jackpot_confirm_b）。
##   採用はサウンドテスト画面で切り替えられ、user://sound_choice.cfg に保存される。
## ・audio/sfx/、audio/bgm/ にファイルがあればそれも使い、どこにもなければ PlaceholderSynth の仮音源。
## ・BGM の音量低下（ダッキング）・停止・復帰、運命干渉のローパスもここで制御する。
## ・Engine.time_scale の影響を受けない（スローモーション中も入力音は即座に鳴る）。

const BUSES: Array[StringName] = [&"Master", &"World", &"BGM", &"Ambient", &"Mechanical", &"Reel", &"Battle",
	&"Announcement", &"Jackpot", &"Rush", &"UI", &"Celebration", &"CelImpact", &"CelLow", &"CelHigh", &"CelTone", &"CelReverb", &"Sigil"]
const DEFAULT_BUS := &"Battle"

## 合成音源のない（仮音源の）音ID → 再生するバス。合成音源のバスは manifest に書いてある。
const SOUND_BUS := {
	&"reverse": &"Reel",
	&"all_stop": &"Reel",
	&"impact": &"Battle",
	&"spark": &"Battle",
	&"glow": &"Battle",
	&"hit": &"Battle",
	&"freeze": &"Jackpot",
	&"bell": &"Jackpot",
	&"release": &"Jackpot",
	&"hum": &"Ambient",
	&"count": &"UI",
	&"resonance_base": &"Mechanical",   # 共鳴と複合役（tools/audio/resonance_sfx.py → audio/sfx/）
	&"resonance_perfect": &"Mechanical",
	&"resonance_sword": &"Mechanical",
	&"resonance_shield": &"Mechanical",
	&"resonance_heart": &"Mechanical",
	&"resonance_bolt": &"Mechanical",
	&"resonance_skull": &"Mechanical",
	&"resonance_gem": &"Mechanical",
	&"resonance_wild": &"Mechanical",
	&"resonance_bar": &"Mechanical",
	&"resonance_seven": &"Mechanical",
	&"resonance_rainbow_seven": &"Mechanical",
	&"rainbow_stop": &"Mechanical",   # 虹 7（tools/audio/rainbow_sfx.py → audio/sfx/）
	&"rainbow_reach": &"Announcement",
	&"rainbow_reach_loop": &"Announcement",
	&"sakibare": &"Announcement",   # 先バレ（tools/audio/sakibare.py → audio/sfx/）
	&"formation_double": &"Announcement",
	&"formation_triple": &"Announcement",
	&"formation_t": &"Announcement",
	&"formation_cross": &"Announcement",
	&"formation_x": &"Announcement",
	&"full_charge": &"Announcement",
	&"full_charge_short": &"Announcement",
	&"full_cut_in": &"Announcement",
	&"full_burst": &"Announcement",
	&"resonance_tick": &"UI",
	&"mark_select": &"UI",      # 絵柄マーキング（tools/audio/marking_sfx.py → audio/sfx/）
	&"mark_clear": &"UI",
	&"cue_pulse": &"Mechanical",   # 目押しの予兆音と連続 PERFECT の打音（tools/audio/aim_cue_sfx.py → audio/sfx/）
	&"cue_near_1": &"Mechanical",
	&"cue_near_2": &"Mechanical",
	&"cue_single": &"Mechanical",
	&"perfect_1": &"Mechanical",
	&"perfect_2": &"Mechanical",
	&"perfect_3": &"Mechanical",
	&"mana_absorb": &"Battle",   # 魔力ゲージ・運命解放（tools/audio/release_sfx.py → audio/sfx/）
	&"mana_full": &"Announcement",
	&"release_start": &"Announcement",
	&"release_end": &"Battle",
	&"reel_set": &"UI",         # リールカスタマイズ（tools/audio/synergy_sfx.py → audio/sfx/）
	&"synergy_tick_1": &"UI",
	&"synergy_tick_2": &"UI",
	&"synergy_tick_3": &"UI",
	&"synergy_on": &"UI",
	&"core_press": &"Mechanical",   # 祭壇（tools/audio/altar_sfx.py → audio/sfx/）
	&"core_ring": &"Mechanical",
	&"core_thunder": &"Mechanical",
	&"core_blood": &"Mechanical",
	&"core_bastion": &"Mechanical",
	&"stop_crystal": &"Mechanical",
	&"stop_bastion": &"Mechanical",
	&"shard_load_1": &"UI",
	&"shard_load_2": &"UI",
	&"shard_load_3": &"UI",
	&"shard_spend": &"Mechanical",
	&"shard_gain": &"Announcement",
	&"set_resonance": &"Announcement",
	&"altar_awaken": &"Announcement",
	&"battle_swing": &"Battle",   # 3D 戦闘（tools/audio/battle_sfx.py → audio/sfx/）
	&"battle_swing_heavy": &"Battle",
	&"battle_slash": &"Battle",
	&"battle_slash_heavy": &"Battle",
	&"battle_smash": &"Battle",
	&"battle_thunder": &"Battle",
	&"battle_charge": &"Battle",
	&"battle_dash": &"Battle",
	&"battle_summon": &"Battle",
	&"battle_guard_up": &"Battle",
	&"battle_buff": &"Battle",
	&"battle_block": &"Battle",
	&"battle_hurt": &"Battle",
	&"battle_finale": &"Battle",
	&"power_release": &"Battle",   # 筐体の力が主人公へ渡る
	&"power_receive": &"Battle",
	&"rare_lever": &"Battle",
	&"rare_appear": &"Battle",
	&"overkill": &"Battle",
	&"ult_leap": &"Battle",   # 必殺技と魔法使いの攻撃（docs/CHARACTERS.md）
	&"ult_slash": &"Battle",
	&"ult_dive": &"Battle",
	&"meteor_chant": &"Battle",
	&"meteor_fall": &"Battle",
	&"meteor_impact": &"Battle",
	&"magic_shot": &"Battle",
	&"magic_hit": &"Battle",
	&"gun_shot": &"Battle",   # 隠しキャラの銃
	&"gun_load": &"Battle",
	&"gun_shells": &"Battle",
	&"gun_blast": &"Battle",
}
## 以前の音ID → 新しい音ID（ゲーム側の呼び出しを書き換えなくても本番の音で鳴る）。
const ALIASES := {
	&"lever": &"core_press",
	&"reel_loop": &"reel_spin_3",
	&"reel_stop": &"reel_stop_1",
	&"button": &"stop_crystal",
	&"perfect": &"aim_perfect",
	&"jackpot": &"jackpot_confirm",
	&"win": &"win_normal",
	&"win_big": &"win_rare",
}
## 鳴らすと BGM を一時的に下げる音（グループ名または音ID → 下げる dB）。終わると滑らかに戻す。
const DUCK := {
	&"jackpot_confirm": -14.0,
	&"rush_enter": -60.0,           # RUSH 突入は無音化から始まる（BGM は演出側が 1.5 秒で新しく流す）
	&"sakibare": -60.0,             # 先バレは BGM を消して、音だけを抜けさせる
	&"announce_strong": -8.0,
	&"announce_premium": -12.0,
	&"second_wind": -16.0,
	&"heavens_gate": -14.0,
	&"gods_domain": -18.0,
	&"true_awaken": -12.0,
	&"boss_defeat": -10.0,
	&"aim_release": -6.0,
	&"release_start": -8.0,
	&"altar_awaken": -8.0,
}
## 何度も聞く音は、鳴らすたびに音程と音量をごくわずかに揺らす（慣れて聞き流されるのを防ぐ）。
## グループ名 → [音程の揺れ（セント）, 音量の揺れ（dB）]。結果には関係しない演出用の乱数を使う。
const JITTER := {
	&"reel_stop": [12.0, 0.8],
	&"stop_button": [25.0, 1.0],
	&"rush_continue": [8.0, 0.6],
	&"win_normal": [10.0, 0.6],
	&"aim_good": [10.0, 0.6],
	&"aim_perfect": [8.0, 0.5],
	&"lever_on": [15.0, 0.8],
	&"core_press": [15.0, 0.8],
	&"stop_crystal": [25.0, 1.0],
	&"shard_spend": [20.0, 0.8],
	&"ui_select": [15.0, 0.5],
	&"map_move": [30.0, 1.0],
	&"gold_gain": [25.0, 0.8],
}
const SFX_DIRS := ["res://assets/audio/sfx/", "res://audio/sfx/", "res://audio/bgm/"]
const MANIFEST := "res://assets/audio/sfx/sfx_manifest.json"
const CHOICE_FILE := "user://sound_choice.cfg"
const EXTENSIONS := ["wav", "ogg", "mp3"]
const POOL_SIZE := 24
## RUSH 継続音: 段階の境目（連チャン数）と、段階内で上げる半音の上限。
const RUSH_TIERS := [1, 4, 7, 10, 20]
const RUSH_PITCH_CAP_SEMI := 4

## manifest の内容（音ID → Dictionary）
var sounds: Dictionary = {}
## 候補グループ → 音ID の配列（manifest の順）
var groups: Dictionary = {}
## 候補グループ → 採用中の音ID
var choices: Dictionary = {}
## 複数の案から 1 つを採用するグループ（manifest で既定の案が決まっているもの）
var variant_groups: Dictionary = {}

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_next := 0
var _loops: Dictionary = {}       # 音ID → AudioStreamPlayer
var _bgm: AudioStreamPlayer
var _bgm_tween: Tween
## BGM に重ねる追加レイヤー（運命解放）。音量・一時停止・再生位置は常に BGM に合わせる。
var _bgm_layer: AudioStreamPlayer
var _bgm_layer_name: StringName = &""
var _bgm_layer_mix := 0.0
var _bgm_layer_target := 0.0
var _bgm_level_db := 0.0          # ダッキング前の BGM プレイヤー音量
var _bgm_id: StringName = &""
var _duck_until_ms := 0
var _duck_db := 0.0
var _reel_loop_id: StringName = &""
var _reel_pitch := 1.0
var _slow_tween: Tween
var _jitter_rng := RandomNumberGenerator.new()   # 演出だけに使う（ゲーム進行の乱数と混ぜない）


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_manifest()
	_load_choices()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_bgm = AudioStreamPlayer.new()
	_bgm.bus = &"BGM"
	add_child(_bgm)
	_bgm_layer = AudioStreamPlayer.new()
	_bgm_layer.bus = &"BGM"
	add_child(_bgm_layer)
	# よく使う音は先に用意して、最初の操作で引っかからないようにする。
	for id: StringName in [&"core_press", &"core_ring", &"stop_crystal", &"shard_load_1", &"shard_load_2", &"shard_load_3", &"shard_spend", &"reel_start", &"reel_spin_3", &"reel_spin_2", &"reel_spin_1",
			&"reel_stop_1", &"reel_stop_2", &"reel_stop_3", &"reel_stop_3_win", &"button_empty", &"sakibare"]:
		get_stream(id)


func _process(delta: float) -> void:
	_update_bgm_layer(delta)
	if _duck_until_ms > 0 and Time.get_ticks_msec() >= _duck_until_ms:
		_duck_until_ms = 0
		_duck_db = 0.0
		restore_bgm(0.7)


# ---------------------------------------------------------------- 一覧・候補

func _load_manifest() -> void:
	if not FileAccess.file_exists(MANIFEST):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not data is Array:
		push_warning("AudioManager: %s を読めません" % MANIFEST)
		return
	for e: Dictionary in data:
		var id := StringName(e["id"])
		sounds[id] = e
		var g := StringName(e["group"])
		if not groups.has(g):
			groups[g] = []
		(groups[g] as Array).append(id)
		if bool(e.get("default", false)):
			variant_groups[g] = true
		if bool(e.get("default", false)) or not choices.has(g):
			choices[g] = id


func _load_choices() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CHOICE_FILE) != OK:
		return
	for g: String in cfg.get_section_keys("choice") if cfg.has_section("choice") else PackedStringArray():
		var id := StringName(cfg.get_value("choice", g, ""))
		if sounds.has(id):
			choices[StringName(g)] = id


## 候補グループで採用する音を変える（サウンドテスト用。user:// に保存）。
func set_choice(group: StringName, id: StringName) -> void:
	if not sounds.has(id):
		return
	choices[group] = id
	var cfg := ConfigFile.new()
	cfg.load(CHOICE_FILE)
	cfg.set_value("choice", String(group), String(id))
	cfg.save(CHOICE_FILE)


## 音ID・グループ名・以前の音ID を、実際に鳴らす音IDへ直す。
func resolve(id: StringName) -> StringName:
	id = ALIASES.get(id, id)
	if sounds.has(id):
		return id
	# 候補グループ名（jackpot_confirm → 採用中の jackpot_confirm_b 等）
	if choices.has(id):
		return choices[id]
	return id


func bus_of(id: StringName) -> StringName:
	if sounds.has(id):
		return StringName(sounds[id]["bus"])
	return SOUND_BUS.get(id, DEFAULT_BUS)


func group_of(id: StringName) -> StringName:
	return StringName(sounds[id]["group"]) if sounds.has(id) else id


## 音源を返す（合成音源 → 差し替えファイル → 仮音源の順）。
func get_stream(id: StringName) -> AudioStream:
	id = resolve(id)
	if _streams.has(id):
		return _streams[id]
	var stream: AudioStream = null
	var is_bgm := false
	for dir: String in SFX_DIRS:
		for ext: String in EXTENSIONS:
			var path := "%s%s.%s" % [dir, id, ext]
			if ResourceLoader.exists(path):
				stream = load(path)
				is_bgm = dir.ends_with("bgm/")
				break
		if stream:
			break
	if stream == null:
		stream = PlaceholderSynth.make(id)
	if stream == null:
		push_warning("AudioManager: 音ID '%s' の音源がありません" % id)
	elif stream is AudioStreamWAV and (is_bgm or (sounds.has(id) and bool(sounds[id].get("loop", false)))):
		var wav := stream as AudioStreamWAV
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:   # .import の設定が無くてもループさせる
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(round(wav.get_length() * wav.mix_rate))
	_streams[id] = stream
	return stream


# ---------------------------------------------------------------- 再生

## 効果音を1回鳴らす。id は音ID・候補グループ名・以前の音ID のどれでもよい。
func play(id: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer:
	var rid := resolve(id)
	var stream := get_stream(rid)
	if stream == null:
		return null
	var p := _pool[_pool_next]
	_pool_next = (_pool_next + 1) % POOL_SIZE
	p.stop()
	p.stream = stream
	p.bus = bus_of(rid)
	var jit: Array = JITTER.get(group_of(rid), [0.0, 0.0])
	p.volume_db = volume_db + _jitter_rng.randf_range(-jit[1], jit[1])
	p.pitch_scale = maxf(pitch * pow(2.0, _jitter_rng.randf_range(-jit[0], jit[0]) / 1200.0), 0.01)
	p.play()
	var duck: Variant = DUCK.get(group_of(rid), DUCK.get(rid, null))
	if duck != null and _bgm.playing:
		_auto_duck(float(duck), stream.get_length() / p.pitch_scale)
	return p


## 停止音。order は 0 始まり（0 = 第一停止）。役が成立した第三停止では追加レイヤーを重ねる。
func play_reel_stop(order: int, win: bool = false) -> void:
	var n := clampi(order + 1, 1, 3)
	play(StringName("reel_stop_%d" % n))
	if n == 3 and win:
		play(&"reel_stop_3_win")


## RUSH 継続音。chain は連チャン数（1 以上）。段階ごとに音色が変わり、段階内では半音ずつ上がる（上限あり）。
func play_rush_continue(chain: int) -> void:
	var tier := 0
	for i in RUSH_TIERS.size():
		if chain >= RUSH_TIERS[i]:
			tier = i
	var step := mini(chain - RUSH_TIERS[tier], RUSH_PITCH_CAP_SEMI)
	play(StringName("rush_continue_%d" % (tier + 1)), 0.0, pow(2.0, step / 12.0))


## リール回転音を始める（3 本分）。
func start_reel_spin(speed_scale: float = 1.0) -> void:
	_reel_pitch = speed_scale
	_switch_reel_loop(&"reel_spin_3", 0.12)


## リールが止まるたびに呼ぶ。残りの本数に合わせて回転音の密度を下げ、0 で止める。
func on_reel_stopped(remaining: int) -> void:
	match remaining:
		2: _switch_reel_loop(&"reel_spin_2", 0.04)
		1: _switch_reel_loop(&"reel_spin_1", 0.04)
		_: stop_reel_spin()


## 回転速度に合わせて回転音の音程を変える（1.0 = 通常）。
func set_reel_speed(speed_scale: float) -> void:
	_reel_pitch = speed_scale
	if _reel_loop_id != &"":
		set_loop_pitch(_reel_loop_id, speed_scale)


func stop_reel_spin(fade_out: float = 0.06) -> void:
	for id: StringName in [&"reel_spin_3", &"reel_spin_2", &"reel_spin_1"]:
		stop_loop(id, fade_out)
	_reel_loop_id = &""


func _switch_reel_loop(id: StringName, fade: float) -> void:
	for other: StringName in [&"reel_spin_3", &"reel_spin_2", &"reel_spin_1"]:
		if other != id:
			stop_loop(other, fade)
	start_loop(id, 0.0, fade)
	set_loop_pitch(id, _reel_pitch)
	_reel_loop_id = id


## ループ音を開始する（すでに鳴っていれば何もしない）。
func start_loop(id: StringName, volume_db: float = 0.0, fade_in: float = 0.15) -> void:
	id = resolve(id)
	if _loops.has(id):
		return
	var stream := get_stream(id)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus_of(id)
	p.volume_db = -50.0
	add_child(p)
	p.play()
	_loops[id] = p
	_tween().tween_property(p, "volume_db", volume_db, fade_in)


func set_loop_pitch(id: StringName, pitch: float) -> void:
	id = resolve(id)
	if _loops.has(id):
		(_loops[id] as AudioStreamPlayer).pitch_scale = maxf(pitch, 0.01)


func stop_loop(id: StringName, fade_out: float = 0.08) -> void:
	id = resolve(id)
	if not _loops.has(id):
		return
	var p: AudioStreamPlayer = _loops[id]
	_loops.erase(id)
	var tw := _tween()
	tw.tween_property(p, "volume_db", -50.0, fade_out)
	tw.tween_callback(p.queue_free)


func stop_all() -> void:
	for p in _pool:
		p.stop()
	for id: StringName in _loops.keys():
		stop_loop(id, 0.03)
	_reel_loop_id = &""


# ---------------------------------------------------------------- BGM

## from は曲の途中から始める秒数（演出の拍に合わせるとき、遅れたぶんを詰める）。
func play_bgm(id: StringName, fade_in: float = 0.8, from: float = 0.0) -> void:
	var stream := get_stream(id)
	if stream == null:
		return
	_kill_bgm_tween()
	_duck_until_ms = 0   # 新しい BGM は自動ダッキングを引き継がない（RUSH 突入の無音化のあと等）
	_duck_db = 0.0
	_bgm.stream = stream
	_bgm_id = id
	_bgm.volume_db = -50.0
	_bgm.stream_paused = false
	_bgm.play(from)
	_bgm_tween = _tween()
	_bgm_tween.tween_property(_bgm, "volume_db", _bgm_level_db + _duck_db, fade_in)


## 場面の BGM にする。同じ曲が流れていれば頭から鳴らし直さず、音量だけ戻す。
func set_bgm(id: StringName, fade: float = 0.8) -> void:
	if _bgm_id == id and _bgm.playing:
		restore_bgm(fade)
	else:
		play_bgm(id, fade)


func current_bgm() -> StringName:
	return _bgm_id if _bgm.playing else &""


func stop_bgm(fade_out: float = 0.5) -> void:
	_kill_bgm_tween()
	_bgm_tween = _tween()
	_bgm_tween.tween_property(_bgm, "volume_db", -50.0, fade_out)
	_bgm_tween.tween_callback(_bgm.stop)
	_bgm_id = &""


func is_bgm_playing() -> bool:
	return _bgm.playing


## BGM に追加レイヤーを重ねる（&"" で外す）。音源は layer_<name>_<いまの BGM の ID>。
## 元の曲と同じ長さで作ってあり、曲が変わったらその曲用のレイヤーへ替わる。無い曲では鳴らさない。
func set_bgm_layer(layer_name: StringName) -> void:
	if layer_name != &"":
		_bgm_layer_name = layer_name
	_bgm_layer_target = 0.0 if layer_name == &"" else 1.0


func _update_bgm_layer(delta: float) -> void:
	_bgm_layer_mix = move_toward(_bgm_layer_mix, _bgm_layer_target, delta / 0.4)
	if _bgm_layer_mix <= 0.0 or not _bgm.playing:
		if _bgm_layer.playing:
			_bgm_layer.stop()
		return
	var id := StringName("layer_%s_%s" % [_bgm_layer_name, _bgm_id])
	if not ResourceLoader.exists("res://audio/bgm/%s.wav" % id):
		_bgm_layer.stop()
		return
	_bgm_layer.stream_paused = _bgm.stream_paused
	_bgm_layer.volume_db = _bgm.volume_db + linear_to_db(_bgm_layer_mix)
	var stream := get_stream(id)
	var pos := _bgm.get_playback_position()
	var gap := absf(_bgm_layer.get_playback_position() - pos)
	gap = minf(gap, stream.get_length() - gap)
	# 曲が変わったか、位置がずれたら合わせ直す
	if _bgm_layer.stream != stream or not _bgm_layer.playing or gap > 0.08:
		_bgm_layer.stream = stream
		_bgm_layer.play(pos)


## BGM の音量を一時的に下げる（確定音や特殊演出の前に呼ぶ）。
func duck_bgm(amount_db: float = -14.0, fade: float = 0.15) -> void:
	_kill_bgm_tween()
	_bgm_tween = _tween()
	_bgm_tween.tween_property(_bgm, "volume_db", _bgm_level_db + amount_db, fade)


## BGM を一時停止する（無音演出）。位置は保持され、restore_bgm で続きから鳴る。
func pause_bgm(fade: float = 0.05) -> void:
	_kill_bgm_tween()
	_bgm_tween = _tween()
	_bgm_tween.tween_property(_bgm, "volume_db", -50.0, fade)
	_bgm_tween.tween_callback(func() -> void: _bgm.stream_paused = true)


## 下げた・止めた BGM を元の音量へ戻す。
func restore_bgm(fade: float = 0.6) -> void:
	_kill_bgm_tween()
	_bgm.stream_paused = false
	_bgm_tween = _tween()
	_bgm_tween.tween_property(_bgm, "volume_db", _bgm_level_db, fade)


## 重要な音のあいだ BGM を下げ、鳴り終わったら戻す。重なったときは深いほう・長いほうを使う。
func _auto_duck(amount_db: float, length_sec: float) -> void:
	var until := Time.get_ticks_msec() + int(length_sec * 1000.0)
	if amount_db < _duck_db or _duck_until_ms == 0:
		_duck_db = minf(amount_db, _duck_db) if _duck_until_ms > 0 else amount_db
		duck_bgm(_duck_db, 0.08)
	_duck_until_ms = maxi(_duck_until_ms, until)


# ---------------------------------------------------------------- 運命干渉（スローモーション）

## 運命干渉・スローモーションの音響。BGM を急に下げ、BGM と環境音をこもらせる。
## 効果音（停止ボタン等）のバスには何もしないので、入力音は即座に・はっきり鳴る。
func set_slow_motion(on: bool, fade: float = 0.25) -> void:
	if _slow_tween:
		_slow_tween.kill()
	_slow_tween = _tween().set_parallel(true)
	for bus: StringName in [&"BGM", &"Ambient"]:
		var idx := AudioServer.get_bus_index(bus)
		if idx < 0 or AudioServer.get_bus_effect_count(idx) == 0:
			continue
		var lpf := AudioServer.get_bus_effect(idx, 0) as AudioEffectLowPassFilter
		if lpf == null:
			continue
		if on:
			AudioServer.set_bus_effect_enabled(idx, 0, true)
		var target := 500.0 if on else 20000.0
		_slow_tween.tween_method(func(hz: float) -> void: lpf.cutoff_hz = hz, lpf.cutoff_hz, target, fade)
	if on:
		duck_bgm(-16.0, 0.12)
	else:
		_slow_tween.chain().tween_callback(func() -> void:
			for bus: StringName in [&"BGM", &"Ambient"]:
				var idx := AudioServer.get_bus_index(bus)
				if idx >= 0 and AudioServer.get_bus_effect_count(idx) > 0:
					AudioServer.set_bus_effect_enabled(idx, 0, false))
		restore_bgm(0.6)


# ---------------------------------------------------------------- 祝福演出（ゲームの音を遠のかせる）

## 祝福演出の間、ゲームの音全体（BGM・環境音・効果音）を下げ、こもらせる。db が -70 以下なら完全に消す。
## 演出の時刻から毎フレーム呼ばれる。0 dB・20000 Hz で元どおり。
func set_world_level(db: float, cutoff_hz: float = 20000.0) -> void:
	var idx := AudioServer.get_bus_index(&"World")
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, db <= -70.0)
	AudioServer.set_bus_volume_db(idx, clampf(db, -70.0, 0.0))
	for i in AudioServer.get_bus_effect_count(idx):
		var lpf := AudioServer.get_bus_effect(idx, i) as AudioEffectLowPassFilter
		if lpf:
			lpf.cutoff_hz = clampf(cutoff_hz, 60.0, 20000.0)
			AudioServer.set_bus_effect_enabled(idx, i, cutoff_hz < 19000.0)


# ---------------------------------------------------------------- 音量

## バス音量を 0..1 で設定する（設定画面用）。
func set_bus_volume(bus: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.0001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))


func get_bus_volume(bus: StringName) -> float:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return 0.0
	return 0.0 if AudioServer.is_bus_mute(idx) else db_to_linear(AudioServer.get_bus_volume_db(idx))


func _tween() -> Tween:
	return create_tween().set_ignore_time_scale(true)


func _kill_bgm_tween() -> void:
	if _bgm_tween:
		_bgm_tween.kill()
		_bgm_tween = null
