extends Node
## サウンド管理。autoload 名: AudioManager
##
## ・音はすべて「音ID」で鳴らす。ID ごとのバスは SOUND_BUS で決める。
## ・audio/sfx/<ID>.(ogg|wav|mp3)、audio/bgm/<ID>.(ogg|wav|mp3) があればそれを使い、
##   なければ PlaceholderSynth の仮音源を使う。ファイルを置くだけで差し替えられる。
## ・BGM は音量低下（ダッキング）・停止・復帰をここで制御する。

const BUSES: Array[StringName] = [&"Master", &"BGM", &"SFX", &"Reel", &"UI", &"Jackpot", &"Ambient"]

## 音ID → 再生するバス。ここにない ID は SFX で鳴る。
const SOUND_BUS := {
	&"lever": &"Reel",
	&"reel_start": &"Reel",
	&"reel_loop": &"Reel",
	&"reel_stop": &"Reel",
	&"reverse": &"Reel",
	&"button": &"UI",
	&"button_empty": &"UI",
	&"all_stop": &"SFX",
	&"impact": &"SFX",
	&"spark": &"SFX",
	&"glow": &"SFX",
	&"hit": &"SFX",
	&"freeze": &"Jackpot",
	&"jackpot": &"Jackpot",
	&"reach": &"Jackpot",
}
const EXTENSIONS := ["ogg", "wav", "mp3"]
const POOL_SIZE := 16

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_next := 0
var _loops: Dictionary = {}       # 音ID → AudioStreamPlayer
var _bgm: AudioStreamPlayer
var _bgm_tween: Tween
var _bgm_level_db := 0.0          # ダッキング前の BGM プレイヤー音量


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_bgm = AudioStreamPlayer.new()
	_bgm.bus = &"BGM"
	add_child(_bgm)
	# よく使う音は先に用意して、最初の操作で引っかからないようにする。
	for id: StringName in [&"lever", &"reel_start", &"reel_loop", &"reel_stop", &"button", &"button_empty", &"all_stop"]:
		get_stream(id)


## 音IDに対応する音源を返す（差し替えファイル優先、なければ仮音源）。
func get_stream(id: StringName) -> AudioStream:
	if _streams.has(id):
		return _streams[id]
	var stream: AudioStream = null
	for dir: String in ["res://audio/sfx/", "res://audio/bgm/"]:
		for ext: String in EXTENSIONS:
			var path := "%s%s.%s" % [dir, id, ext]
			if ResourceLoader.exists(path):
				stream = load(path)
				break
		if stream:
			break
	if stream == null:
		stream = PlaceholderSynth.make(id)
	if stream == null:
		push_warning("AudioManager: 音ID '%s' の音源がありません" % id)
	_streams[id] = stream
	return stream


## 効果音を1回鳴らす。
func play(id: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream := get_stream(id)
	if stream == null:
		return
	var p := _pool[_pool_next]
	_pool_next = (_pool_next + 1) % POOL_SIZE
	p.stream = stream
	p.bus = SOUND_BUS.get(id, &"SFX")
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


## ループ音を開始する（すでに鳴っていれば何もしない）。
func start_loop(id: StringName, volume_db: float = 0.0, fade_in: float = 0.15) -> void:
	if _loops.has(id):
		return
	var stream := get_stream(id)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = SOUND_BUS.get(id, &"SFX")
	p.volume_db = -50.0
	add_child(p)
	p.play()
	_loops[id] = p
	create_tween().tween_property(p, "volume_db", volume_db, fade_in)


func set_loop_pitch(id: StringName, pitch: float) -> void:
	if _loops.has(id):
		(_loops[id] as AudioStreamPlayer).pitch_scale = maxf(pitch, 0.01)


func stop_loop(id: StringName, fade_out: float = 0.08) -> void:
	if not _loops.has(id):
		return
	var p: AudioStreamPlayer = _loops[id]
	_loops.erase(id)
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -50.0, fade_out)
	tw.tween_callback(p.queue_free)


func play_bgm(id: StringName, fade_in: float = 0.8) -> void:
	var stream := get_stream(id)
	if stream == null:
		return
	_kill_bgm_tween()
	_bgm.stream = stream
	_bgm.volume_db = -50.0
	_bgm.stream_paused = false
	_bgm.play()
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm, "volume_db", _bgm_level_db, fade_in)


func stop_bgm(fade_out: float = 0.5) -> void:
	_kill_bgm_tween()
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm, "volume_db", -50.0, fade_out)
	_bgm_tween.tween_callback(_bgm.stop)


func is_bgm_playing() -> bool:
	return _bgm.playing


## BGM の音量を一時的に下げる（確定音や特殊演出の前に呼ぶ）。
func duck_bgm(amount_db: float = -14.0, fade: float = 0.15) -> void:
	_kill_bgm_tween()
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm, "volume_db", _bgm_level_db + amount_db, fade)


## BGM を一時停止する（無音演出）。位置は保持され、restore_bgm で続きから鳴る。
func pause_bgm(fade: float = 0.05) -> void:
	_kill_bgm_tween()
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm, "volume_db", -50.0, fade)
	_bgm_tween.tween_callback(func() -> void: _bgm.stream_paused = true)


## 下げた・止めた BGM を元の音量へ戻す。
func restore_bgm(fade: float = 0.6) -> void:
	_kill_bgm_tween()
	_bgm.stream_paused = false
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm, "volume_db", _bgm_level_db, fade)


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


func _kill_bgm_tween() -> void:
	if _bgm_tween:
		_bgm_tween.kill()
		_bgm_tween = null
