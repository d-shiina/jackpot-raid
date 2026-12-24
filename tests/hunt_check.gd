extends Node
## 変異・レア敵・オーバーキル・逃走の表示の確認。
## 使い方: godot --headless --path . res://tests/hunt_check.tscn            … つなぎ目だけ（約 1 分）
##         godot --path . --fixed-fps 20 --resolution 1920x1080 res://tests/hunt_check.tscn -- <出力先>   … 静止画も撮る

const Pack := preload("res://tests/enemy_pack.gd")

var main: Node
var out := ""
var fails := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 5
	add_child(main)
	await frames(3)
	await _auras()
	if args.has("aura"):   # 変異の並びだけ撮る
		get_tree().quit(fails)
		return
	await _intrusion()
	await _barrier()
	await _overkill()
	await _flee()
	print("失敗 %d" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _start(ids: Array) -> void:
	var pack := Pack.make(ids)
	main.game.start_battle(pack.list[0], pack)
	main.presenter.reset()
	main.hud.sync(main.game.battle)
	main._update_turn_ui()
	await frames(4)


func _auras() -> void:
	var n := 0
	for ids: Array in [["mosslim+frenzy", "gear_rat+iron", "lamp_wisp+regen"], ["mosslim+resonance", "gear_rat+golden", "lamp_wisp+rampage"], ["mosslim+charged", "scrap_golem+giant"], ["scrap_golem+iron+giant"]]:
		await _start(ids)
		var field: BattleField3D = main.stage.field
		for i in ids.size():
			_check(field.auras[i].get_child_count() >= 2, "%s に変異の印が付く" % main.game.battle.units[i].data.display_name)
			_check(field.auras[i].shell_visible() == str(ids[i]).contains("iron"), "殻が見えるのは鉄壁だけ（%s）" % ids[i])
		main.presenter.director.jump_to_field(&"WIDE")
		await frames(14)
		await shot("aura_%d" % n)
		n += 1
	await _start(["mosslim"])
	_check(main.stage.field.auras[0].get_child_count() == 0, "変異していない敵には何も付かない")


func _intrusion() -> void:
	await _start(["golden_rat"])
	var done := [false]
	main.presenter.play_intro(func() -> void: done[0] = true, true)
	_check(main.presenter._hush, "乱入の前ぶれで BGM が止まる")
	var n := 0
	while not done[0] and n < 400:
		await frames(2)
		if n % 3 == 0:
			await shot("rare_%03d" % n)
		n += 1
	_check(done[0], "乱入の演出が終わって筐体へ戻る")
	_check(not main.presenter._hush and main.stage.lcd.disturb == 0.0 and main.stage.cabinet.engine.surge == 0.0, "BGM・液晶・祭壇が元に戻る")
	_check(main.stage.field.enemies[0].visible, "敵が見えている")
	# 途中で飛ばしても残らない
	main.presenter.play_intro(func() -> void: pass, true)
	await frames(12)
	main.presenter.reset()
	await frames(3)
	_check(not main.presenter._hush and main.stage.lcd.disturb == 0.0 and main.stage.field.enemies[0].visible, "途中で飛ばしても、乱れと無音が残らない")


func _barrier() -> void:
	await _start(["scrap_golem+iron"])
	var u: EnemyUnit = main.game.battle.units[0]
	var before := u.barrier
	_check(before > 0 and int(main.hud._views[0].barrier) == before, "バリアの量が HUD に出る（%d）" % before)
	await _turn(["sword", "sword", "sword"], "wall")
	_check(u.barrier < before, "攻撃でバリアが減る（%d → %d）" % [before, u.barrier])
	_check(int(main.presenter._walls[0]) == u.barrier and int(main.hud._views[0].barrier) == u.barrier, "バリアの表示が計算と一致")


func _overkill() -> void:
	await _start(["mosslim", "gear_rat"])
	for u: EnemyUnit in main.game.battle.units:
		u.hp = 3
		u.max_hp = 12
	main.presenter.sync()
	await _turn(["seven", "bar", "seven"], "over")
	var b: Battle = main.game.battle
	_check(b.outcome == Battle.Outcome.WIN, "2 体とも倒した")
	_check(b.units.any(func(u: EnemyUnit) -> bool: return b.overkill_rank(u) == 3), "JACKPOT KILL の格付けになる")


func _flee() -> void:
	await _start(["golden_rat"])
	var u: EnemyUnit = main.game.battle.units[0]
	u.flee_left = 1
	u.hp = 9999
	u.max_hp = 9999
	main.presenter.sync()
	_check(int(main.hud._views[0].flee) == 1, "逃げるまでのターン数が HUD に出る")
	await _turn(["sword"], "flee")
	_check(u.fled and main.game.battle.outcome == Battle.Outcome.WIN, "逃げた敵で戦闘が終わる")
	_check(not main.stage.field.enemies[0].visible, "逃げた敵は見えない")


## 役を貯めた 1 ターンを、見せ終わるまで進める。
func _turn(roles: Array, tag: String) -> void:
	for r: String in roles:
		var s := SpinAction.new()
		s.grade_percent = 150
		s.line_bonus = 1
		s.grades = [2, 2, 2]
		s.line_multipliers = PackedInt32Array([1])
		s.wins.assign([{"symbol": StringName(r), "line": 1, "multiplier": 1}])
		main.game.stock.add(s)
	main.game.pass_turn()
	await frames(2)
	var n := 0
	while (main.presenter.active or main.game.phase != SlotGame.Phase.PLAYER_READY and main.game.battle.outcome == Battle.Outcome.ONGOING) and n < 3000:
		if n % 5 == 0 and main.presenter.director.in_field():
			await shot("%s_%03d" % [tag, n])
		await frames(1)
		n += 1
	await get_tree().create_timer(0.8, true, false, true).timeout   # 消えていく動きを待つ
	_check(n < 3000, "ターンが最後まで進む（%s）" % tag)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func shot(name: String) -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [out, name], 0.9)


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print(("ok   " if ok else "FAIL ") + what)
