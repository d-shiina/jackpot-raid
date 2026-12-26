extends Node
## 攻撃の種類ごとの構図と効果を、決まったコマ間隔の連続写真で撮る（ロジックは通らない）。
## 使い方: godot --path . --fixed-fps 12 --resolution 960x540 res://tests/attack_look.tscn -- <出力先> [sword,bolt,skull,combo,seven,rush0,rush2,heavy,dive7,ult] [mage|sakai] [brief]

var main: Node
var out := "/tmp/attack"
var _clip := ""
var _n := 0
var _busy := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	PlayerCharacter3D.selected = 2 if args.has("sakai") else 1 if args.has("mage") else 0
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 5
	add_child(main)
	await get_tree().process_frame
	RenderingServer.frame_post_draw.connect(_capture)
	var clips := args[1].split(",") if args.size() > 1 else PackedStringArray(["sword", "bolt", "skull", "combo", "seven", "rush0", "rush2", "heavy"])
	for c in clips:
		await _play(c)
	get_tree().quit()


func _play(clip: String) -> void:
	var p: BattlePresenter = main.presenter
	p.reset()
	p._token += 1
	p.active = true
	p._set_fast(false)
	main.game.battle.enemy_hp = 180
	p.sync()
	if not clip.begins_with("rush") and clip != "dive7":
		p.director.jump_to_field(&"WIDE")
	for i in 3:
		await get_tree().process_frame
	_clip = clip
	_n = 0
	match clip:
		"ult":
			# 選んだキャラクターの必殺技。数字は Battle.cast_ultimate と同じ形で作る
			var kit := CharacterKit.load_id([&"explorer", &"mage", &"sakai"][PlayerCharacter3D.selected])
			var act := SpinAction.new()
			act.number = 1
			act.ultimate = kit.ultimate.pack(2)
			FxSettings.special_mode = FxSettings.SpecialMode.NEVER if OS.get_cmdline_user_args().has("brief") else FxSettings.SpecialMode.ALWAYS
			var events: Array[Dictionary] = []
			for h in int(act.ultimate.hits):
				events.append({"step": &"attack", "type": &"damage_enemy", "source": &"ultimate", "hit": h, "unit": 0, "spin": 1, "amount": 14 if act.ultimate.hits > 1 else 62, "symbol": kit.ultimate.role})
			await p._play_attacks({"events": events, "actions": [act], "basic": false}, p._token)
			if int(act.ultimate.ward) > 0:   # 星の障壁
				var ward: Array[Dictionary] = [{"type": &"block", "source": &"ward", "member": 0, "amount": int(act.ultimate.ward)}]
				await p.party.prayer(ward, p._token)
		"rush0", "rush2":
			var before: int = main.game.battle.enemy_hp
			await _wait_call(func(done: Callable) -> void: p.play_rush_end(1234, 0 if clip == "rush0" else 2, done))
			print("%s RUSH の締めで敵の HP が動かない" % ("ok  " if before == main.game.battle.enemy_hp and p._hp[0] == before else "FAIL"))
		"dive7":
			# 大当たりのターンだけの突入
			for i in 3:
				main.stage.stock_panel.entries.append({"action": SpinAction.new(), "text": "赤7" if i == 0 else "はずれ", "color": Color(1.0, 0.6, 0.4)})
			await p._gather_jackpot(&"seven", p._token)
			p.director.dive(Callable(), main.stage.BATTLE_CONFIG.jackpot_dive_stretch)
			while not p.director.in_field():
				await get_tree().process_frame
			p._end_grand()
			for i in 4:
				await get_tree().process_frame
			print("%s 突入のあと、祭壇・暗転・図柄がもとへ戻る" % ("ok  " if main.stage.cabinet.engine.surge == 0.0 and p._seals == null and not p._hush else "FAIL"))
		"heavy":
			var hit: Array[Dictionary] = [{"type": &"enemy_action", "label": "石の鉄槌"}, {"type": &"damage_player", "amount": 18, "blocked": 4}]
			p._play_enemy(hit)
			for i in 26:
				await get_tree().process_frame
		_:
			var symbols: Array = {"combo": [&"sword", &"sword", &"sword"]}.get(clip, [StringName(clip)])
			var events: Array[Dictionary] = []
			for i in symbols.size():
				events.append({"step": &"attack", "type": &"damage_enemy", "spin": i + 1, "amount": 77 if clip == "seven" else 18, "symbol": symbols[i]})
			await p._play_attacks({"events": events, "basic": false}, p._token)
	_clip = ""
	print("%s %d コマ" % [clip, _n])


func _wait_call(call_it: Callable) -> void:
	var finished := [false]
	call_it.call(func() -> void: finished[0] = true)
	while not finished[0]:
		await get_tree().process_frame


func _capture() -> void:
	if _clip == "":
		return
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s_%02d.jpg" % [out, _clip, _n], 0.88)
	_n += 1
