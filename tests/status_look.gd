extends Node
## 左下の自分のステータス（顔・HP・盾・攻撃力・必殺技・覚醒）の見え方の静止画。
## 使い方: godot --path . --fixed-fps 6 --resolution 1920x1080 res://tests/status_look.tscn -- <出力先> [normal,hurt,low,field] [explorer|mage]
## 値は見た目のために直接入れる（戦闘は進めない）。

var _out := "/tmp/status"
var main: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var want := (args[1] if args.size() > 1 else "normal,hurt,low,field").split(",")
	var who := args[2] if args.size() > 2 else "explorer"
	DirAccess.make_dir_recursive_absolute(_out)
	PlayerCharacter3D.selected = maxi(0, PackedStringArray(["explorer", "mage"]).find(who))
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 20261221
	add_child(main)
	main.game.set_character(CharacterKit.load_id(who))
	_run.call_deferred(want, who)


func _run(want: PackedStringArray, who: String) -> void:
	await _frames(4)
	var b: Battle = main.game.battle
	b.player_max_hp = 60 if who == "explorer" else 45
	for state in want:
		match state:
			"normal":   # 戦闘の始め
				_put(b, b.player_max_hp, 0, 0, 0, 20)
			"hurt":   # 盾・毒・回転減・必殺技・覚醒がすべて出ている、いちばん混んだとき
				b.awaken = AwakenStyleData.pack((load("res://data/equipment/sets/thunder_legacy.tres") as EquipmentSetData).style, null, StringName(who))
				b.awaken_gauge = 3
				b.volt = 4
				b.gem_stacks = 2
				b.player_status.add(&"attack_down", 1, 2)
				b.player_status.add(&"burn", 3, 3)
				_put(b, int(b.player_max_hp * 0.63), 18, 4, 1, 100)
			"low":
				b.awaken = {}
				b.player_status.active.clear()
				b.volt = 0
				_put(b, int(b.player_max_hp * 0.18), 6, 0, 0, 40)
			"field":
				_put(b, int(b.player_max_hp * 0.63), 18, 4, 0, 40)
				main.hud.set_battle_view(true, true)
		await _frames(3)
		await get_tree().create_timer(1.2, true, false, true).timeout
		await _shot("%s_%s" % [who, state])
	get_tree().quit()


func _put(b: Battle, hp: int, block: int, poison: int, penalty: int, mana: int) -> void:
	b.player_hp = hp
	b.player_block = block
	b.player_poison = poison
	b.spin_penalty = penalty
	main.game.gauge.mana = mana
	main.hud.sync(b)
	main._update_turn_ui()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, shot_name])
	print("shot ", shot_name)
