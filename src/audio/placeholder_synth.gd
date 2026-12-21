class_name PlaceholderSynth
extends RefCounted
## 仮音源をコードで合成する。本番の音源が audio/sfx/ や audio/bgm/ に置かれるまでの代役。
## 素材ファイルに依存しないので、外部素材なしでも操作のフィードバックが鳴る。

const RATE := 44100


static func make(id: StringName) -> AudioStreamWAV:
	match id:
		&"lever": return _lever()
		&"reel_start": return _reel_start()
		&"reel_loop": return _reel_loop()
		&"reel_stop": return _reel_stop()
		&"button": return _button()
		&"button_empty": return _button_empty()
		&"all_stop": return _all_stop()
		&"impact": return _impact()
		&"freeze": return _freeze()
		&"reverse": return _reverse()
		&"spark": return _spark()
		&"glow": return _glow()
		&"hit": return _hit()
		&"bgm_placeholder": return _bgm()
		&"win": return _chime([659.3, 784.0, 987.8], 0.07, 0.5)
		&"win_big": return _chime([523.3, 659.3, 784.0, 1046.5, 1318.5], 0.07, 0.9)
		&"perfect": return _chime([1568.0, 2093.0], 0.045, 0.35)
		&"reach": return _reach()
		&"jackpot": return _jackpot()
		&"count": return _chime([1760.0], 0.0, 0.05)
		&"heartbeat": return _heartbeat()
		&"hum": return _hum()
		&"release": return _release()
		&"bell": return _bell()
	return null


static func _noise(i: int) -> float:
	# 決定的なホワイトノイズ（-1 .. 1）
	var x := (i * 1103515245 + 12345) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	return float(x & 0xffff) / 32768.0 - 1.0


static func _build(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var peak := 0.001
	for s in samples:
		peak = maxf(peak, absf(s))
	var gain := minf(1.0, 0.89 / peak)
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


static func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


## 周波数が f0→f1 へ動く減衰サイン波を足す。
static func _add_sweep(b: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, amp: float, decay: float) -> void:
	var i0 := int(start * RATE)
	var n := mini(int(dur * RATE), b.size() - i0)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := lerpf(f0, f1, t / dur)
		phase += TAU * f / RATE
		b[i0 + i] += sin(phase) * amp * exp(-decay * t)


## ローパスをかけたノイズを足す。cutoff は 0..1（1 でほぼ素通し）。
static func _add_noise(b: PackedFloat32Array, start: float, dur: float, amp: float, decay: float, cutoff: float, seed_offset: int = 0) -> void:
	var i0 := int(start * RATE)
	var n := mini(int(dur * RATE), b.size() - i0)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_noise(i + seed_offset) - lp) * cutoff
		b[i0 + i] += lp * amp * exp(-decay * t)


static func _lever() -> AudioStreamWAV:
	var b := _buf(0.42)
	_add_noise(b, 0.0, 0.03, 0.7, 120.0, 0.55, 11)
	_add_sweep(b, 0.0, 0.20, 95.0, 42.0, 1.0, 13.0)
	_add_sweep(b, 0.0, 0.08, 420.0, 180.0, 0.25, 40.0)
	# 戻りのバネ
	_add_noise(b, 0.13, 0.02, 0.35, 160.0, 0.7, 501)
	_add_sweep(b, 0.13, 0.25, 210.0, 150.0, 0.22, 16.0)
	return _build(b)


static func _reel_start() -> AudioStreamWAV:
	var b := _buf(0.5)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var env := sin(clampf(t / 0.5, 0.0, 1.0) * PI) * (0.4 + 0.6 * t / 0.5)
		lp += (_noise(i + 77) - lp) * lerpf(0.02, 0.22, t / 0.5)
		b[i] = lp * env * 1.6 + sin(TAU * lerpf(30.0, 62.0, t / 0.5) * t) * 0.35 * env
	return _build(b)


static func _reel_loop() -> AudioStreamWAV:
	# 1秒ちょうどのループ。低い唸り＋コマ送りの細かな打音。
	# 周期成分はすべて整数Hzなので継ぎ目が出ない。ノイズだけ頭と尻を重ねてつなぐ。
	var b := _buf(1.0)
	var n := b.size()
	var fade := 2000
	var noise := PackedFloat32Array()
	noise.resize(n + fade)
	var lp := 0.0
	for i in n + fade:
		lp += (_noise(i + 9001) - lp) * 0.10
		noise[i] = lp
	for i in n:
		var t := float(i) / RATE
		var nz := noise[i]
		if i < fade:
			var k := float(i) / fade
			nz = noise[i] * k + noise[n + i] * (1.0 - k)
		var tick_phase := fposmod(t * 28.0, 1.0)
		var tick := exp(-tick_phase * 14.0) * sin(TAU * 520.0 * t) * 0.10
		b[i] = sin(TAU * 56.0 * t) * 0.30 + sin(TAU * 112.0 * t) * 0.10 + nz * 0.55 + tick
	return _build(b, true)


static func _reel_stop() -> AudioStreamWAV:
	var b := _buf(0.30)
	_add_noise(b, 0.0, 0.012, 0.9, 260.0, 0.9, 31)
	_add_sweep(b, 0.0, 0.16, 170.0, 58.0, 1.0, 22.0)
	_add_sweep(b, 0.0, 0.22, 980.0, 940.0, 0.10, 26.0)
	_add_noise(b, 0.0, 0.06, 0.35, 60.0, 0.18, 99)
	return _build(b)


static func _button() -> AudioStreamWAV:
	var b := _buf(0.09)
	_add_noise(b, 0.0, 0.008, 0.8, 380.0, 0.95, 5)
	_add_sweep(b, 0.0, 0.05, 1500.0, 900.0, 0.5, 70.0)
	_add_sweep(b, 0.0, 0.06, 240.0, 160.0, 0.5, 50.0)
	return _build(b)


static func _button_empty() -> AudioStreamWAV:
	var b := _buf(0.06)
	_add_noise(b, 0.0, 0.006, 0.4, 420.0, 0.6, 8)
	_add_sweep(b, 0.0, 0.04, 300.0, 200.0, 0.3, 80.0)
	return _build(b)


static func _all_stop() -> AudioStreamWAV:
	var b := _buf(0.55)
	_add_sweep(b, 0.0, 0.5, 660.0, 660.0, 0.5, 8.0)
	_add_sweep(b, 0.07, 0.45, 990.0, 990.0, 0.4, 9.0)
	_add_sweep(b, 0.07, 0.45, 1980.0, 1980.0, 0.08, 14.0)
	return _build(b)


static func _impact() -> AudioStreamWAV:
	var b := _buf(0.7)
	_add_noise(b, 0.0, 0.25, 0.9, 14.0, 0.12, 71)
	_add_sweep(b, 0.0, 0.6, 120.0, 30.0, 1.0, 6.0)
	return _build(b)


static func _freeze() -> AudioStreamWAV:
	# 低く沈む和音。無音演出の入り口。
	var b := _buf(1.6)
	_add_sweep(b, 0.0, 1.6, 220.0, 55.0, 0.6, 1.8)
	_add_sweep(b, 0.0, 1.6, 330.0, 82.0, 0.35, 2.2)
	_add_noise(b, 0.0, 0.5, 0.5, 6.0, 0.05, 303)
	return _build(b)


static func _reverse() -> AudioStreamWAV:
	var b := _buf(0.9)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var k := t / 0.9
		lp += (_noise(i + 4242) - lp) * lerpf(0.25, 0.03, k)
		b[i] = lp * sin(k * PI) * 1.4 + sin(TAU * lerpf(160.0, 60.0, k) * t) * 0.3 * sin(k * PI)
	return _build(b)


static func _spark() -> AudioStreamWAV:
	var b := _buf(0.35)
	_add_noise(b, 0.0, 0.3, 0.6, 14.0, 0.9, 17)
	_add_sweep(b, 0.0, 0.2, 2600.0, 3400.0, 0.2, 18.0)
	return _build(b)


static func _glow() -> AudioStreamWAV:
	var b := _buf(0.6)
	for f: float in [880.0, 1320.0, 1760.0]:
		_add_sweep(b, 0.0, 0.6, f, f * 1.01, 0.3, 6.0)
	return _build(b)


static func _hit() -> AudioStreamWAV:
	var b := _buf(0.25)
	_add_noise(b, 0.0, 0.1, 1.0, 40.0, 0.5, 23)
	_add_sweep(b, 0.0, 0.2, 240.0, 70.0, 0.8, 20.0)
	return _build(b)


static func _bgm() -> AudioStreamWAV:
	# 8秒ループの短調アルペジオ。あくまで音量制御（ダッキング等）の確認用。
	var bar := 2.0
	var b := _buf(bar * 4.0)
	var total := bar * 4.0
	var chords := [[110.0, 130.81, 164.81], [87.31, 110.0, 130.81], [98.0, 123.47, 146.83], [82.41, 103.83, 123.47]]
	for c in 4:
		var notes: Array = chords[c]
		var t0 := c * bar
		_add_sweep(b, t0, bar, notes[0] * 0.5, notes[0] * 0.5, 0.45, 0.9)
		for step in 8:
			var f: float = notes[step % 3] * (2.0 if step % 4 != 0 else 1.0)
			var start := t0 + step * bar / 8.0
			_add_sweep(b, start, minf(0.6, total - start), f, f, 0.16, 5.0)
			_add_sweep(b, start, minf(0.3, total - start), f * 2.0, f * 2.0, 0.04, 9.0)
	return _build(b, true)


## 音を順に重ねる上昇音（当たりの効果音）。step 秒ずつずらして鳴らす。
static func _chime(freqs: Array, step: float, length: float) -> AudioStreamWAV:
	var b := _buf(length + step * freqs.size())
	for i in freqs.size():
		var f: float = freqs[i]
		_add_sweep(b, step * i, length, f, f * 1.003, 0.5, 7.0)
		_add_sweep(b, step * i, length * 0.5, f * 2.0, f * 2.0, 0.18, 14.0)
	return _build(b)


## テンパイ: じわじわ上がっていく音。
static func _reach() -> AudioStreamWAV:
	var b := _buf(1.2)
	_add_sweep(b, 0.0, 1.2, 220.0, 660.0, 0.5, 0.6)
	_add_sweep(b, 0.0, 1.2, 331.0, 990.0, 0.3, 0.6)
	for i in 8:
		_add_sweep(b, 0.15 * i, 0.08, 1320.0, 1320.0, 0.25, 30.0)
	return _build(b)


## 大当たりのファンファーレ（仮）。
static func _jackpot() -> AudioStreamWAV:
	var b := _buf(2.6)
	_add_noise(b, 0.0, 0.25, 1.0, 14.0, 0.6, 77)
	_add_sweep(b, 0.0, 0.5, 110.0, 40.0, 1.0, 6.0)
	var notes := [523.3, 659.3, 784.0, 1046.5, 784.0, 1046.5, 1318.5, 1568.0]
	for i in notes.size():
		var f: float = notes[i]
		var t := 0.12 + 0.11 * i
		_add_sweep(b, t, 0.5, f, f, 0.45, 6.0)
		_add_sweep(b, t, 0.3, f * 2.0, f * 2.0, 0.2, 10.0)
	for f2: float in [1046.5, 1318.5, 1568.0, 2093.0]:
		_add_sweep(b, 1.05, 1.5, f2, f2 * 1.004, 0.35, 2.2)
	return _build(b)


## 心臓の鼓動（仮。1 拍ぶんのループ）。
static func _heartbeat() -> AudioStreamWAV:
	var b := _buf(1.0)
	_add_sweep(b, 0.0, 0.16, 62.0, 38.0, 1.0, 16.0)
	_add_sweep(b, 0.24, 0.20, 52.0, 32.0, 0.8, 13.0)
	return _build(b, true)


## 低い共鳴音（仮）。
static func _hum() -> AudioStreamWAV:
	var b := _buf(1.4)
	_add_sweep(b, 0.0, 1.4, 55.0, 58.0, 0.7, 1.6)
	_add_sweep(b, 0.0, 1.4, 110.5, 111.0, 0.3, 2.2)
	return _build(b)


## 魔力の解放（仮。重低音と高音）。
static func _release() -> AudioStreamWAV:
	var b := _buf(1.8)
	_add_sweep(b, 0.0, 0.9, 90.0, 30.0, 1.0, 4.0)
	_add_noise(b, 0.0, 0.3, 1.0, 10.0, 0.5, 31)
	for f: float in [1046.5, 1568.0, 2093.0, 3136.0]:
		_add_sweep(b, 0.02, 1.6, f, f * 1.003, 0.28, 2.4)
	return _build(b)


## 遠くの鐘（仮）。
static func _bell() -> AudioStreamWAV:
	var b := _buf(2.4)
	for f: float in [196.0, 392.5, 587.0, 831.0, 1175.0]:
		_add_sweep(b, 0.0, 2.4, f, f, 0.3, 1.5)
	return _build(b)
