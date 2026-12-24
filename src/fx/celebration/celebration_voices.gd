class_name CelebrationVoices
extends Node
## 祝福演出の音。時刻表（CelebrationScore）のとおりに、層ごとの PCM を 1 本の長い音へ継ぎ合わせてから、全層を同じ瞬間に鳴らす。
## 再生中に「次の音を鳴らす」ことをしないので、描画が重くなっても音どうしはずれず、静止の無音もサンプル単位で守られる。
## 映像の時計は position() を基準にする。

const RATE := 48000
const FADE_FRAMES := 480          # 頭や尻を切ったときのクリック防止（10ms）

var _score: CelebrationScore
var _key := ""
var _players: Array[AudioStreamPlayer] = []
var _solo: Dictionary = {}        # 層 → true（1 つでもあれば、その層だけ鳴らす）
var _mute: Dictionary = {}
var _fade: Tween
var _rate := 1.0

static var _wavs: Dictionary = {} # ファイル名 → AudioStreamWAV（最初の大当たりで読み込みに待たされないよう、持ち続ける）


## 全段階の音源を裏で読み始めておく。
func preload_all() -> void:
	for tier: String in CelebrationScore.data().tiers:
		var files: Dictionary = CelebrationScore.data().tiers[tier].files
		for part: String in files:
			for layer: String in files[part]:
				if not _wavs.has(files[part][layer]):
					ResourceLoader.load_threaded_request(CelebrationScore.DIR + files[part][layer] + ".wav")


## 時刻表の音を用意する（同じ内容なら作り直さない）。
func prepare(score: CelebrationScore) -> void:
	var key := "%s|%s|%s|%s" % [score.tier, score.lead_tier, score.phases, CelebrationTuning.layer_ms]
	_score = score
	if key == _key:
		return
	_key = key
	_clear()
	# 祝福の音源は、解放の音の余韻と重なるので別の声部にする
	var tracks: Dictionary = {}
	for seg: Dictionary in score.segments:
		var id := "%s/%s" % [seg.layer, "b" if String(seg.file).contains("_fest_") else "a"]
		if not tracks.has(id):
			tracks[id] = []
		(tracks[id] as Array).append(seg)
	for id: String in tracks:
		var layer: StringName = tracks[id][0].layer
		var p := AudioStreamPlayer.new()
		p.stream = _compose(tracks[id], float(CelebrationTuning.layer_ms.get(layer, 0.0)) / 1000.0, score.end)
		p.bus = CelebrationScore.layer_bus(layer)
		p.set_meta("layer", layer)
		add_child(p)
		_players.append(p)


## from 秒の位置から鳴らす。rate はスロー再生の倍率（音程も一緒に下がる）。
func play(from: float = 0.0, rate: float = 1.0) -> void:
	if _fade:
		_fade.kill()
		_fade = null
	_rate = rate
	refresh_gains()
	# 混ぜ合わせの処理を止めている間に全層を始めて、先頭のサンプルをそろえる
	AudioServer.lock()
	for p in _players:
		p.pitch_scale = maxf(rate, 0.01)
		if from < p.stream.get_length():
			p.play(maxf(from, 0.0))
		else:
			p.stop()
	AudioServer.unlock()


func stop(fade: float = 0.0) -> void:
	if _fade:
		_fade.kill()
		_fade = null
	if fade <= 0.0:
		for p in _players:
			p.stop()
		return
	_fade = create_tween().set_parallel(true).set_ignore_time_scale(true)
	for p in _players:
		if p.playing:
			_fade.tween_property(p, "volume_db", -60.0, fade)
	_fade.chain().tween_callback(func() -> void:
		for p in _players:
			p.stop())


func is_playing() -> bool:
	return _players.any(func(p: AudioStreamPlayer) -> bool: return p.playing)


## いま耳に届いている音の位置（秒）。鳴っていなければ -1。
func position() -> float:
	var best: AudioStreamPlayer = null
	for p in _players:
		if p.playing and (best == null or p.stream.get_length() > best.stream.get_length()):
			best = p
	if best == null:
		return -1.0
	return best.get_playback_position() + (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * _rate


## 単独再生（on の層だけを残す。複数指定できる）と消音。
func set_solo(layer: StringName, on: bool) -> void:
	if on:
		_solo[layer] = true
	else:
		_solo.erase(layer)
	refresh_gains()


func set_mute(layer: StringName, on: bool) -> void:
	if on:
		_mute[layer] = true
	else:
		_mute.erase(layer)
	refresh_gains()


func clear_solo() -> void:
	_solo.clear()
	_mute.clear()
	refresh_gains()


func is_solo(layer: StringName) -> bool:
	return _solo.has(layer)


func is_muted(layer: StringName) -> bool:
	return _mute.has(layer)


func is_audible(layer: StringName) -> bool:
	return not _mute.has(layer) and (_solo.is_empty() or _solo.has(layer))


## 調整（CelebrationTuning.layer_db）を、鳴っている音へ反映する。
func refresh_gains() -> void:
	for p in _players:
		var layer: StringName = p.get_meta("layer")
		p.volume_db = float(CelebrationTuning.layer_db.get(layer, 0.0)) if is_audible(layer) else -80.0


func _clear() -> void:
	for p in _players:
		p.stop()
		p.queue_free()
	_players.clear()


## 音源の PCM をそのまま取り出す（16bit、48kHz）。
static func _pcm(file: String) -> Dictionary:
	var out := {"data": PackedByteArray(), "frame": 4, "frames": 0}
	if not _wavs.has(file):
		var path := CelebrationScore.DIR + file + ".wav"
		var asked := ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
		_wavs[file] = ResourceLoader.load_threaded_get(path) if asked else load(path)
	var wav := _wavs[file] as AudioStreamWAV
	if wav == null or wav.format != AudioStreamWAV.FORMAT_16_BITS or wav.mix_rate != RATE:
		push_error("CelebrationVoices: %s は無圧縮 16bit/48kHz で取り込んでください（tools/audio/set_import_flags.py）" % file)
	else:
		out.data = wav.data
		out.frame = 4 if wav.stereo else 2
		out.frames = out.data.size() / int(out.frame)
	return out


## 声部 1 本ぶんの区間を、時刻どおりに無音を挟んで継ぎ合わせる。
static func _compose(segs: Array, shift: float, end: float) -> AudioStreamWAV:
	var out := PackedByteArray()
	var frame := 4
	var cursor := 0                                       # 書き終えた位置（フレーム）
	for i in segs.size():
		var seg: Dictionary = segs[i]
		var src := _pcm(seg.file)
		frame = src.frame
		# 解放の音を早める向きのずれは受け付けない（静止の無音に食い込むため）
		var move := maxf(shift, 0.0) if String(seg.file).contains("_burst_") or String(seg.file).contains("_lock_") else shift
		var at := roundi((float(seg.at) + move) * RATE)
		var head := maxi(0, cursor - at)                  # 頭を切る量（蓄積が短いとき・ずらしたとき）
		var stop := int(src.frames)
		var cut_tail := false
		if float(seg.limit) != INF:
			# 無音の区間へはみ出させない
			var room := roundi(float(seg.limit) * RATE) - at
			if String(seg.file).contains("_build_"):
				room -= roundi(0.04 * RATE)
			if room < stop:
				# 音源の最後の無音に掛かるだけなら、つなぎ目の処理は要らない
				cut_tail = shift > 0.0005 or not String(seg.file).contains("_build_")
				stop = room
		if i + 1 < segs.size():
			stop = mini(stop, roundi((float(segs[i + 1].at) + maxf(shift, 0.0)) * RATE) - at)
		if stop <= head:
			continue
		var gap := at + head - cursor
		if gap > 0:
			var z := PackedByteArray()
			z.resize(gap * frame)
			out.append_array(z)
		var piece: PackedByteArray = (src.data as PackedByteArray).slice(head * frame, stop * frame)
		if head > 0:
			_ramp(piece, frame, true)
		if cut_tail:
			_ramp(piece, frame, false)
		out.append_array(piece)
		cursor = at + stop
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = frame == 4
	# 余韻のあとの尾は BGM の下に残す（短縮時は演出側が消していく）
	var limit := roundi((end + 0.6) * RATE) * frame
	if out.size() > limit:
		out.resize(limit)
		_ramp(out, frame, false)
	wav.data = out
	return wav


## 切り口をなだらかにする。
static func _ramp(piece: PackedByteArray, frame: int, head: bool) -> void:
	var frames := mini(FADE_FRAMES, piece.size() / frame)
	var base := 0 if head else piece.size() - frames * frame
	for f in frames:
		var g := float(f) / frames if head else 1.0 - float(f + 1) / frames
		for b in range(0, frame, 2):
			var o := base + f * frame + b
			piece.encode_s16(o, int(piece.decode_s16(o) * g))
