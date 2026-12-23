extends Node
## 共鳴と FULL BOARD の演出が、入力と進行を止めないことの自動確認（実際に回して、結果・合図・次のレバーを見る）。
## 実行: godot --headless --path . res://tests/resonance_check.tscn
## 見た目と音の良し悪しの確認ではない（静止画は resonance_look.tscn）。

var _fail := 0
var _main: Node
var _cues: Array[Dictionary] = []
var _result: Dictionary = {}


func _ready() -> void:
	get_tree().create_timer(100.0, true, false, true).timeout.connect(func() -> void:
		print("resonance_check: TIMEOUT")
		get_tree().quit(1))
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


## 全リールの配列を書き換える（確認用）。
func _strips(symbols: Array) -> void:
	var cab: Cabinet3D = _main.stage.cabinet
	for r in 3:
		var strip := cab.reel_views[r].strip
		for i in strip.length():
			strip.symbols[i] = symbols[r][i % (symbols[r] as Array).size()]
		cab.reel_views[r].rebuild_strip()


## 1 回転。止めた瞬間に合図が出るか、止める入力が待たされないかを見る。戻り値は、次に操作できるまでの秒数。
func _spin() -> float:
	var game: SlotGame = _main.game
	var cab: Cabinet3D = _main.stage.cabinet
	while not (game.can_play() and _main._can_pull_lever()):
		await get_tree().process_frame
	_cues.clear()
	_result = {}
	cab.pull_lever()
	for r in 3:
		while not cab.machine.can_stop(r, cab.now_usec()):
			await get_tree().process_frame
		var before := _cues.size()
		# 2 本目からは、前のリールの合図と演出が出ている最中に押す
		while r > 0 and cab.machine.reels[r - 1].state == ReelModel.State.RUNNING or _cues.size() < r:
			await get_tree().process_frame
		_check(cab.press_stop(r), "リール %d の停止をすぐ受け付ける（合図 %d 件のあと）" % [r + 1, before])
	while _result.is_empty():
		await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	while game.phase == SlotGame.Phase.PLAYER_READY or not (game.can_play() or _main.presenter.active):
		await get_tree().process_frame
		if game.can_play():
			break
	return (Time.get_ticks_msec() - t0) / 1000.0


func _run() -> void:
	_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	_main.run_enabled = false
	_main.play_intro = false
	_main.seed_value = 20261223
	add_child(_main)
	var game: SlotGame = _main.game
	var fx: ResonanceFx = _main.resonance_fx
	game.battle.enemy_hp = 999999
	game.resonance_ready.connect(func(info: Dictionary) -> void: _cues.append(info))
	game.turn_resolved.connect(func(result: Dictionary) -> void: _result = result)
	await get_tree().process_frame

	# 左だけが剣の縦 3 つ。横は揃わない
	_strips([[&"sword"], [&"shield"], [&"heart"]])
	var wait: float = await _spin()
	_check(_cues.size() == 3, "3 リールとも、止まった瞬間に合図が出る")
	_check(_result.resonance.verticals.size() == 3 and _result.wins.is_empty(), "縦役だけの回転として確定する")
	_check(_cues.all(func(c: Dictionary) -> bool:
		return _result.resonance.verticals.any(func(v: Dictionary) -> bool: return v.reel == c.reel and v.symbol == c.symbol and v.perfect == c.perfect)), "合図と結果の絵柄が一致する")
	_check(wait < 1.5, "縦役だけなら、待ち時間は短い（%.2f 秒）" % wait)

	_strips([[&"sword"], [&"sword"], [&"sword"]])
	wait = await _spin()
	_check(_result.resonance.full == &"sword", "FULL BOARD が成立する")
	_check(wait > 2.5 and wait < 6.0, "1 回目は全編を見せてから進む（%.2f 秒）" % wait)
	_check(AudioManager.is_bgm_playing() or AudioManager.current_bgm() == &"", "静寂のあと、BGM が戻る")
	wait = await _spin()
	_check(wait < 5.0, "2 回目は短い（%.2f 秒）" % wait)

	# 途中でやめても、止めた BGM と画面が残らない
	fx.play_full(_result, _main._portrait(), func() -> void: _check(false, "やめたあとに結果を出してしまう"))
	await get_tree().process_frame
	fx.clear()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not is_instance_valid(fx.full) , "途中でやめると、全画面の演出が消える")
	for id: String in ["resonance_base", "resonance_perfect", "resonance_tick", "full_charge", "full_charge_short", "full_cut_in", "full_burst"]:
		_check(ResourceLoader.exists("res://audio/sfx/%s.wav" % id), "音がある: " + id)
	for e in game.resonance_rules.effects:
		_check(ResourceLoader.exists("res://audio/sfx/resonance_%s.wav" % e.symbol), "音がある: 共鳴 " + e.symbol)
	for f in game.resonance_rules.formations:
		_check(f.full or ResourceLoader.exists("res://audio/sfx/formation_%s.wav" % f.id), "音がある: " + f.label)
	print("resonance_check: %d failed" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)
