extends Node
## 主人公の「回し方」（剣気・詠唱・弾倉）の計器と、大きい技の見え方の静止画。
## 使い方: godot --path . --fixed-fps 12 --resolution 1280x720 res://tests/art_look.tscn -- <出力先> [explorer,mage,sakai] [hud]

const HEROES: Array[StringName] = [&"explorer", &"mage", &"sakai"]
var main: Node
var out := "/tmp/art"
var _clip := ""
var _n := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var who := args[1].split(",") if args.size() > 1 else PackedStringArray(["explorer"])
	PlayerCharacter3D.selected = HEROES.find(StringName(who[0]))   # 1 回の起動で 1 人
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 5
	add_child(main)
	await _frames(3)
	main.game.set_character(CharacterKit.load_id(StringName(who[0])))
	main.game.start_run()
	var art: CharacterArt = main.game.hero.art
	if args.has("blood"):   # 血族のハートの見え方。1 回転目でハート、2 回転目の途中でハートのテンパイ
		main.game.battle.play = {"heart_strike": 200, "heart_cut": 30}
		main._update_turn_ui()
		await _frames(8)
		await _save("blood_idle")
		var a := SpinAction.new()
		a.number = 1
		a.wins = [{"line": 0, "symbol": &"heart"}] as Array[Dictionary]
		a.line_multipliers.append(1)
		a.grade_percent = 100
		a.grades = [0, 0, 0]
		a.attack_percent = 100
		main.game.stock.actions.append(a)
		main.presenter.sync()
		main.hud.show_tease(int(RoleTable.line(main.game, &"heart").bite))
		await _frames(8)
		await _save("blood_tease")
		var plan: Dictionary = main.game.stock_preview()
		print("血族: 回復 %d 牙 %d 攻撃 %d" % [plan.heal, plan.bite, plan.damage])
		get_tree().quit()
		return
	main._update_turn_ui()
	for i in 3:
		if i > 0:
			main.game.spins_left = 3 - i
			art.on_spin([&"sword", &"bolt"] if i == 1 else [&"gem"], 2, false, false)
		main._update_turn_ui()
		await _frames(8)
		await _save("%s_hud%d" % [who[0], i])
	if args.has("hud"):
		get_tree().quit()
		return
	RenderingServer.frame_post_draw.connect(_capture)
	var skill: Dictionary
	if art.kind == &"magazine":
		art.tune({"volley": 5, "volley_round": 2, "volley_echo": 5, "volley_others": 60})
		art.begin_turn()
		art.on_spin([&"shield"], 3, false, false)
		skill = art.on_spin([&"sword"], 3, true, false).back()
	else:
		for i in 6:
			var list := art.on_spin([&"sword"] if i % 2 == 0 else [&"bolt"], 3, art.kind == &"edge" and i == 5, false)
			if not list.is_empty() and list.back().big:
				skill = list.back()
				break
	var p: BattlePresenter = main.presenter
	p.reset()
	p._token += 1
	p.active = true
	main.game.battle.enemy_hp = 300
	p.sync()
	p.director.jump_to_field(&"WIDE")
	await _frames(3)
	_clip = who[0]
	print("%s: %s %s" % [who[0], skill.label, skill.fx])
	var events: Array[Dictionary] = [{"step": &"attack", "type": &"damage_enemy", "source": &"art", "unit": 0, "spin": 4, "amount": 96, "blocked": 0, "symbol": skill.role, "finisher": skill.label, "fx": skill.fx}]
	await p._play_attacks({"events": events, "actions": [], "basic": false}, p._token)
	_clip = ""
	await _frames(2)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _capture() -> void:
	if _clip != "":
		_n += 1
		_store("%s_%02d" % [_clip, _n])


func _save(name_text: String) -> void:
	await RenderingServer.frame_post_draw
	_store(name_text)


func _store(name_text: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [out, name_text], 0.9)
