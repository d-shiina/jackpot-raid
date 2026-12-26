extends Node
## 祭壇の自動確認: 運命の欠片が残り回転数といつも同じこと、押せないときの入力で欠片が減らないこと、
## 装備どおりの部品に変わること、「押せ！」の状態が通常の回転と混ざらないこと。
## 実行: godot --headless --path . res://tests/altar_check.tscn  （約 30 秒。見た目と音の良し悪しの確認ではない）

const EQUIP := {
	&"cabinet": &"thunder_eye_cabinet", &"lever": &"blood_lever", &"button_left": &"thunder_button",
}

var _fail := 0
var _count := 0
var main: Node
var game: SlotGame
var cab: Cabinet3D
var rack: FateShardRack3D


func _ready() -> void:
	get_tree().create_timer(150.0, true, false, true).timeout.connect(func() -> void:
		print("altar_check: TIMEOUT")
		get_tree().quit(1))
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	_count += 1
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _same() -> bool:
	return rack.shown == game.spins_left + game.free_spins


func _spin() -> bool:
	while not game.can_play() or not cab.machine.can_lever(cab.now_usec()):
		await get_tree().process_frame
	return cab.pull_lever()


func _stop_all() -> void:
	for r in 3:
		while not cab.machine.can_stop(r, cab.now_usec()):
			await get_tree().process_frame
		cab.press_stop(r)
	while cab.machine.state != SlotMachine.State.IDLE:
		await get_tree().process_frame


func _run() -> void:
	game = main.game
	cab = main.stage.cabinet
	rack = cab.engine.rack
	await _frames(5)
	_check(rack.shown == 3 and _same(), "ターンの始めは 3 個（表示 %d、残り %d）" % [rack.shown, game.spins_left])

	_check(await _spin(), "起動核で回り始める")
	await _frames(1)
	_check(rack.shown == 2 and _same(), "1 回転で 1 個減る（表示 %d）" % rack.shown)
	for i in 5:
		_check(not cab.pull_lever(), "回転中の %d 回目の押下は通らない" % (i + 1))
	await _frames(1)
	_check(rack.shown == 2 and _same(), "通らなかった押下では欠片が減らない")
	await _stop_all()
	_check(_same(), "停止のあとも同じ数")

	# 追加の回転（装備や役で増えた分）。数えるのは SlotGame だけ
	game.free_spins += 4
	main._update_turn_ui()
	await _frames(2)
	_check(rack.shown == 6 and _same(), "追加の回転で 4 個増え、4 回転以上でも合う（表示 %d）" % rack.shown)
	game.free_spins -= 4
	main._update_turn_ui()
	await _frames(2)
	_check(_same(), "減らしても合う（表示 %d）" % rack.shown)

	while game.spins_left + game.free_spins > 0 and game.battle.outcome == Battle.Outcome.ONGOING:
		var before := rack.shown
		if not await _spin():
			break
		await _frames(1)
		_check(rack.shown == before - 1 and _same(), "続けて回しても 1 個ずつ（表示 %d）" % rack.shown)
		await _stop_all()
	_check(rack.shown == 0 and _same(), "使い切ると全部消える")
	_check(not cab.pull_lever(), "残り 0 では押せない")

	# 「押せ！」は通常の回転と別の状態
	var core := cab.engine.core
	var pushed := [0]
	core.pushed.connect(func() -> void: pushed[0] += 1)
	_check(not core.try_push() and pushed[0] == 0, "合図が出ていないときは「押せ！」にならない")
	core.set_push_prompt(true)
	_check(core.try_push() and pushed[0] == 1, "合図のあとに押すと 1 回だけ伝わる")
	_check(not core.try_push() and pushed[0] == 1, "続けて押しても 2 回目は伝わらない")
	_check(_same(), "「押せ！」は欠片を減らさない")

	# 装備と見た目
	var run := RunState.new()
	run.start(7)
	cab.apply_equipment(run.loadout)   # はじめから持っている 5 部位
	var fresh := cab.engine.looks.duplicate(true)
	for slot: StringName in EQUIP:
		var got: Dictionary = run.loadout.equip(run.loadout.add_item(EQUIP[slot]), slot)
		_check(got.ok, "装備できる: %s" % EQUIP[slot])
	cab.apply_equipment(run.loadout)
	await _frames(2)
	var looks := cab.engine.looks
	_check(looks[&"cabinet"].series == &"thunder" and looks[&"lever"].series == &"blood" and looks[&"button_left"].series == &"thunder", "部位ごとに別のシリーズの見た目になる")
	_check(looks[&"button_right"] == fresh[&"button_right"], "替えていない部位はそのまま")
	_check(run.loadout.catalog.get_item(&"thunder_lever").display_name == "雷鳴の起動核" and run.loadout.catalog.get_item(&"thunder_lever").slot_kind == &"lever", "表示名は起動核、内部の部位は lever のまま")
	await _check_ascension()
	print("altar_check: %d checks, %d failed" % [_count, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## 上位 RUSH の変形: ランクに合わせて開き、祝福演出の間は変わらず、終われば元の祭壇へ戻る。
func _check_ascension() -> void:
	var world: RushWorldFx = main.rush_world
	var form := cab.engine.ascension
	var parts := form.get_node("Parts") as Node3D
	world.set_stage(3, 0.0)
	await _settle()
	_check(form.progress == 0.0 and not parts.visible, "ふつうの RUSH では、段階が上がっても変形しない")
	world.hold_form = true
	world.domain = 1
	await _frames(3)
	_check(form.progress == 0.0, "祝福演出の間は、解放まで変形しない")
	world.hold_form = false
	await _settle()
	_check(form.progress == 1.0 and form.form == 1 and parts.visible, "天の門で変形が開ききる")
	world.domain = 2
	await _settle()
	await _settle()
	_check(form.progress == 1.0 and form.form == 2, "神域へ昇格すると、たたんでから別の姿で開く")
	_check(cab.reel_views.all(func(r: Node3D) -> bool: return r.is_visible_in_tree()), "変形してもリールは見えている")
	world.set_stage(0, 0.0)
	await _settle()
	_check(form.progress == 0.0 and not parts.visible and form._bases.all(func(m: Material) -> bool: return m.next_pass == null), "RUSH が終わると、形も石の面も元へ戻る")
	world.domain = 2
	world.set_stage(4, 0.0)
	await _frames(6)
	main.rush_fx.reset()
	_check(form.progress == 0.0 and not parts.visible, "やり直しでは、すぐ元へ戻る")


## 変形が動ききるまで進める（描画の速さに左右されないよう、時間を直接送る）。
func _settle() -> void:
	await _frames(2)
	for i in 80:
		cab.engine.ascension.step(0.05)
	await _frames(1)
