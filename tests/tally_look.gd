extends Node
## 大ダメージの虹色の数字（DamageTally）の確認と静止画。合計が、見せたダメージの和と合うか。小さいダメージでは出ないか。
## 使い方: godot --path . --fixed-fps 12 --resolution 1920x1080 res://tests/tally_look.tscn -- <出力先> [small,turn,seven,rush]   （--headless なら確認だけ）

var main: Node
var _out := ""
var _clip := ""
var _n := 0
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	main.seed_value = 5
	add_child(main)
	await get_tree().process_frame
	if _out != "" and DisplayServer.get_name() != "headless":
		RenderingServer.frame_post_draw.connect(_capture)
	for c in (args[1].split(",") if args.size() > 1 else PackedStringArray(["small", "turn", "seven", "rush"])):
		await _play(c)
	print("%d failed" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)


func _check(cond: bool, text: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", text])
	_fail += int(not cond)


func _play(clip: String) -> void:
	var p: BattlePresenter = main.presenter
	p.reset()
	p._token += 1
	p.active = true
	p._set_fast(false)
	var u: EnemyUnit = main.game.battle.units[0]
	u.max_hp = 600
	u.hp = 600
	p.sync()
	if clip != "rush":
		p.director.jump_to_field(&"WIDE")
	for i in 3:
		await get_tree().process_frame
	_clip = clip
	_n = 0
	var t := p.tally
	if clip == "rush":
		var done := [false]
		p.play_rush_end(1234, 2, func() -> void: done[0] = true)
		var top := 0.0
		while not done[0]:
			top = maxf(top, t._shown)
			await get_tree().process_frame
		_check(top == 1234.0, "RUSH の合計まで数え上がる（%d）" % top)
	else:
		var rolls: Array = {"small": [[&"sword", 9], [&"bolt", 12]], "turn": [[&"sword", 180, 190], [&"bolt", 260, 240], [&"skull", 512]], "seven": [[&"seven", 777]]}[clip]
		var events: Array[Dictionary] = []
		var sum := 0
		for i in rolls.size():
			for a in range(1, (rolls[i] as Array).size()):
				events.append({"step": &"attack", "type": &"damage_enemy", "spin": i + 1, "amount": rolls[i][a], "symbol": rolls[i][0]})
				sum += int(rolls[i][a])
		t.begin(main.game.battle.units)
		await p._play_attacks({"events": events, "basic": false}, p._token)
		_check(t.total == sum, "%s　合計が、見せたダメージの和と合う（%d）" % [clip, t.total])
		_check((t.rank > 0) == (clip != "small"), "%s　段階 %d" % [clip, t.rank])
		await p._wait(t.remaining() * p.director.rate + 0.1, p._token)
		_check(clip == "small" or int(t._shown) == sum, "%s　最後まで数え上がる" % clip)
	t.close()
	var until := Time.get_ticks_msec() + 15000
	while t.rank > 0 and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	_check(t.rank == 0, "%s　そのあと消える" % clip)
	_clip = ""


func _capture() -> void:
	if _clip == "" or main.presenter.tally.rank == 0:
		return
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s_%02d.jpg" % [_out, _clip, _n], 0.9)
	_n += 1
