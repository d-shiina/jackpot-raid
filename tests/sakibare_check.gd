extends Node
## 先バレの確認: 回し始めの確定告知でだけ専用の音が鳴り、BGM が消えて、鳴り終わると戻るか。
## 実行: godot --headless --path . res://tests/sakibare_check.tscn（約 10 秒。耳で聴く確認ではない）

var _fail := 0


func _ready() -> void:
	get_tree().create_timer(60.0, true, false, true).timeout.connect(func() -> void:
		print("sakibare_check: TIMEOUT")
		get_tree().quit(1))
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


## 先バレの音が鳴っているプレイヤーの数。
func _count() -> int:
	var stream := AudioManager.get_stream(&"sakibare")
	return AudioManager._pool.filter(func(p: AudioStreamPlayer) -> bool: return p.playing and p.stream == stream).size()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _run() -> void:
	_check(AudioManager.get_stream(&"sakibare") is AudioStreamWAV and ResourceLoader.exists("res://audio/sfx/sakibare.wav"), "先バレの音源がある")
	_check(AudioManager.bus_of(&"sakibare") == &"Announcement", "告知のバスで鳴る")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	main.run_enabled = false
	add_child(main)
	await _wait(1.0)
	AudioManager.play_bgm(&"bgm_battle", 0.01)
	await _wait(0.1)
	var level: float = AudioManager._bgm.volume_db
	for timing: StringName in [&"lever", &"reel_start"]:
		main._on_announce_cue({"timing": timing, "cue": &"confirm_sound", "kind": &"confirm"})
		_check(_count() == 0, "%s: 起動の音に重ねない" % timing)
		await _wait(0.5)
		_check(_count() == 1, "%s: 先バレが 1 回鳴る" % timing)
		_check(AudioManager._bgm.volume_db < level - 40.0, "%s: BGM が消えている（%.0f dB）" % [timing, AudioManager._bgm.volume_db])
		await _wait(2.5)
		_check(absf(AudioManager._bgm.volume_db - level) < 1.0, "%s: BGM が戻る" % timing)
	for other: Dictionary in [
			{"timing": &"second_stop", "cue": &"confirm_sound", "kind": &"confirm"},
			{"timing": &"all_stop", "cue": &"announce_lamp", "kind": &"confirm"},
			{"timing": &"lever", "tier": &"strong", "cue": &"desaturate", "kind": &"omen"},
			{"timing": &"lever", "tier": &"hot", "cue": &"heartbeat", "kind": &"omen"}]:
		main._on_announce_cue(other)
		await _wait(0.4)
		_check(_count() == 0, "%s %s では鳴らない" % [other.timing, other.get("tier", "確定")])
	print("sakibare_check: %d failed" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)
