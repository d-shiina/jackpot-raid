extends SceneTree
## Audio Bus の構成を作り直して audio/default_bus_layout.tres に保存する。
## 使い方: $GODOT --headless --path . -s tools/audio/make_bus_layout.gd
##
## Master      … 最後の砦のリミッター（-1 dB）。過大音量・クリップを防ぐ
## World       … 祝福演出「以外」のゲームの音の親。なだらかなコンプレッサーと、演出中に音を遠のかせるローパス（ふだんは無効）。
##               祝福演出（CelebrationDirector）がここの音量を下げて、BGM のダッキングと完全な無音を作る
##   BGM / Ambient … 運命干渉で使うローパス（ふだんは無効）
##   Mechanical / Reel / Battle / Announcement / Jackpot / Rush … 効果音を用途別に
## UI          … 設定画面などの音（演出中も下げない）
## Celebration … 祝福演出の親（設定の「演出音量」）。リミッター付き
##   CelImpact / CelLow / CelHigh / CelTone / CelReverb … 衝撃・低音・高音・和音・残響を個別に
##   Sigil … PERFECT 魔法陣（PerfectSigil）。静止の間も世界の音と別に鳴らすため World の外に置く
## 送り先のバスは、自分より前（番号が小さい）になければならない。

const LAYOUT := [
	# [名前, 音量 dB, 送り先]
	["World", 0.0, "Master"],
	["BGM", -6.0, "World"],
	["Ambient", -6.0, "World"],
	["Mechanical", -2.0, "World"],
	["Reel", -2.0, "World"],
	["Battle", 0.0, "World"],
	["Announcement", 0.0, "World"],
	["Jackpot", 0.0, "World"],
	["Rush", 0.0, "World"],
	["UI", -2.0, "Master"],
	["Celebration", 0.0, "Master"],
	["CelImpact", 0.0, "Celebration"],
	["CelLow", 0.0, "Celebration"],
	["CelHigh", 0.0, "Celebration"],
	["CelTone", 0.0, "Celebration"],
	["CelReverb", 0.0, "Celebration"],
	["Sigil", 0.0, "Celebration"],
]


func _init() -> void:
	while AudioServer.bus_count > 1:
		AudioServer.remove_bus(AudioServer.bus_count - 1)
	while AudioServer.get_bus_effect_count(0) > 0:
		AudioServer.remove_bus_effect(0, 0)
	AudioServer.set_bus_name(0, "Master")
	AudioServer.set_bus_volume_db(0, 0.0)
	for entry: Array in LAYOUT:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, entry[0])
		AudioServer.set_bus_volume_db(idx, entry[1])
		AudioServer.set_bus_send(idx, entry[2])
		if entry[0] in ["World", "BGM", "Ambient"]:
			var lpf := AudioEffectLowPassFilter.new()
			lpf.resource_name = "SlowLowPass"
			lpf.cutoff_hz = 20000.0
			lpf.resonance = 0.6
			AudioServer.add_bus_effect(idx, lpf)
			AudioServer.set_bus_effect_enabled(idx, 0, false)
	# World: なだらかに抑えるコンプレッサー。祝福演出は通さない（静寂と衝撃の落差をつぶさないため）
	var comp := AudioEffectCompressor.new()
	comp.resource_name = "Glue"
	comp.threshold = -10.0
	comp.ratio = 2.0
	comp.attack_us = 3000.0
	comp.release_ms = 180.0
	comp.gain = 0.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("World"), comp)
	for bus: String in ["Celebration", "Master"]:
		var lim := AudioEffectHardLimiter.new()
		lim.resource_name = "Limiter"
		lim.ceiling_db = -1.0
		lim.pre_gain_db = 0.0
		lim.release = 0.1
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), lim)
	var layout := AudioServer.generate_bus_layout()
	var err := ResourceSaver.save(layout, "res://audio/default_bus_layout.tres")
	print("bus layout saved: ", err == OK, " buses=", AudioServer.bus_count)
	quit(0 if err == OK else 1)
