extends SceneTree
## Audio Bus の構成を作り直して audio/default_bus_layout.tres に保存する。
## 使い方: $GODOT --headless --path . -s tools/audio/make_bus_layout.gd
##
## Master   … 最後にリミッター（-1 dB）。過大音量・クリップを防ぐ
## BGM      … 運命干渉で使うローパス（ふだんは無効）。音量の上下は AudioManager が行う
## Ambient  … 環境音。運命干渉で使うローパス（ふだんは無効）
## Mechanical / Reel / Battle / Announcement / Jackpot / Rush / UI … 効果音を用途別に

const LAYOUT := [
	# [名前, 音量 dB]
	["BGM", -6.0],
	["Ambient", -6.0],
	["Mechanical", -2.0],
	["Reel", -2.0],
	["Battle", 0.0],
	["Announcement", 0.0],
	["Jackpot", 0.0],
	["Rush", 0.0],
	["UI", -2.0],
]


func _init() -> void:
	while AudioServer.bus_count > 1:
		AudioServer.remove_bus(AudioServer.bus_count - 1)
	while AudioServer.get_bus_effect_count(0) > 0:
		AudioServer.remove_bus_effect(0, 0)
	AudioServer.set_bus_name(0, "Master")
	AudioServer.set_bus_volume_db(0, 0.0)
	# 重要な音が埋もれないよう、効果音のバスは BGM を通さず Master に直接送る。
	for entry: Array in LAYOUT:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, entry[0])
		AudioServer.set_bus_volume_db(idx, entry[1])
		AudioServer.set_bus_send(idx, "Master")
		if entry[0] in ["BGM", "Ambient"]:
			var lpf := AudioEffectLowPassFilter.new()
			lpf.resource_name = "SlowLowPass"
			lpf.cutoff_hz = 20000.0
			lpf.resonance = 0.6
			AudioServer.add_bus_effect(idx, lpf)
			AudioServer.set_bus_effect_enabled(idx, 0, false)
	# Master: なだらかに抑えるコンプレッサー → 最後の砦のリミッター
	var comp := AudioEffectCompressor.new()
	comp.resource_name = "Glue"
	comp.threshold = -10.0
	comp.ratio = 2.0
	comp.attack_us = 3000.0
	comp.release_ms = 180.0
	comp.gain = 0.0
	AudioServer.add_bus_effect(0, comp)
	var lim := AudioEffectHardLimiter.new()
	lim.resource_name = "Limiter"
	lim.ceiling_db = -1.0
	lim.pre_gain_db = 0.0
	lim.release = 0.1
	AudioServer.add_bus_effect(0, lim)
	var layout := AudioServer.generate_bus_layout()
	var err := ResourceSaver.save(layout, "res://audio/default_bus_layout.tres")
	print("bus layout saved: ", err == OK, " buses=", AudioServer.bus_count)
	quit(0 if err == OK else 1)
