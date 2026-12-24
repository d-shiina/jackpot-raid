class_name CelebrationTuning
extends RefCounted
## プレビュー画面で決めた調整（層の音量・時刻のずれ、段階ごとのフェーズの長さ、映像と音のずれ）。
## user://celebration_tuning.cfg に保存し、ゲーム本編でも同じ値を使う。見た目と音だけで、結果には関与しない。

const PATH := "user://celebration_tuning.cfg"
## 静止（完全な無音）はこれより短くできない。
const MIN_STILL := 0.2

static var layer_db: Dictionary = {}       # 層 → dB
static var layer_ms: Dictionary = {}       # 層 → ミリ秒（正で遅らせる）
static var phases: Dictionary = {}         # 段階 → PackedFloat32Array(6)
static var video_ms: float = 0.0           # 映像を音より遅らせる量（音の遅い機器・テレビ用。負で早める）
static var _loaded := false


static func load_once() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k: String in cfg.get_section_keys("layer_db") if cfg.has_section("layer_db") else PackedStringArray():
		layer_db[StringName(k)] = float(cfg.get_value("layer_db", k))
	for k: String in cfg.get_section_keys("layer_ms") if cfg.has_section("layer_ms") else PackedStringArray():
		layer_ms[StringName(k)] = float(cfg.get_value("layer_ms", k))
	for k: String in cfg.get_section_keys("phases") if cfg.has_section("phases") else PackedStringArray():
		var v: Variant = cfg.get_value("phases", k)
		if v is PackedFloat32Array and v.size() == 6:
			phases[StringName(k)] = v
	video_ms = float(cfg.get_value("sync", "video_ms", 0.0))


static func save() -> void:
	var cfg := ConfigFile.new()
	for k: StringName in layer_db:
		cfg.set_value("layer_db", String(k), layer_db[k])
	for k: StringName in layer_ms:
		cfg.set_value("layer_ms", String(k), layer_ms[k])
	for k: StringName in phases:
		cfg.set_value("phases", String(k), phases[k])
	cfg.set_value("sync", "video_ms", video_ms)
	cfg.save(PATH)


static func reset() -> void:
	layer_db.clear()
	layer_ms.clear()
	phases.clear()
	video_ms = 0.0
