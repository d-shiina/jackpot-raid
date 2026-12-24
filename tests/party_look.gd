extends Node
## 協力（仲間はコンピューター）の画面の確認: スロットの間の仲間の様子、待つ間の観戦、同時攻撃・連携・被弾。
## 使い方: godot --path . --fixed-fps 20 --resolution 1920x1080 res://tests/party_look.tscn -- <出力先> <敵のid,…> [代表の役,…] [仲間の役（; で区切る）] [何コマおき] [slot]
## 仲間の役を渡すと、その役が成立したことにする（ult はその仲間の必殺技、pray は祈りの杖の必殺技。連携を撮るため。渡さなければ仲間が自分で回した結果）。slot は筐体の画面だけ。aid は自分の支援を仲間へ、hurt は瀕死、win はこのターンで勝つ。

const Pack := preload("res://tests/enemy_pack.gd")

var main: Node
var out := "/tmp/party"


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
	var pack := Pack.make((args[1] if args.size() > 1 else "gear_rat,lamp_wisp").split(","))
	var game: SlotGame = main.game
	game.party = Party.create(game, 4)
	game.start_battle(pack.list[0], pack)
	main.presenter.reset()
	main.hud.sync(game.battle)
	main._update_turn_ui()
	var panel: PartyPanel = main.presenter.party.panel
	await frames(4)
	await shot("a_slot0")
	if args.has("slot"):
		for ms: int in [2200, 5200]:
			panel.elapsed = ms
			await frames(2)
			await shot("b_slot%d" % ms)
	var roles := (args[2] if args.size() > 2 else "sword,bolt,skull").split(",")
	for r in roles:
		game.stock.add(_action(r))
	if args.size() > 3 and args[3] != "":
		var list := args[3].split(";")
		for i in mini(list.size(), game.party.allies.size()):
			var s := game.party.allies[i].game.stock
			s.clear()
			for r in list[i].split(","):
				var a := _action("sword" if r in ["ult", "pray"] else r)
				if r == "pray":   # 祈りの杖: 味方全員の回復とブロック
					a.wins.clear()
					a.ultimate = CharacterKit.load_id(&"mage").with_gear(CharacterGearTable.table().get_item(&"prayer_staff"), null).ultimate.pack(0)
				if r == "ult":   # その仲間の必殺技
					a.wins.clear()
					a.ultimate = game.party.allies[i].game.hero.kit.ultimate.pack(2)
				s.add(a)
	if args.has("hurt"):   # 盾守と自分を瀕死にして、倒れるところを撮る
		for a in game.party.allies:
			a.game.battle.player_hp = 3 if a.member == 2 else a.game.battle.player_hp
			a.game.battle.player_block = 0
		main.presenter.sync()
	if args.has("aid"):   # 自分の支援を盾守（2 番目の仲間）へ渡す（hurt と一緒なら救援になる）
		game.battle.aid = 2
	if args.has("win"):   # このターンで勝ち、貢献度の一覧が出る
		for u in game.battle.units:
			u.hp = 10
	game.pass_turn()
	if args.has("slot"):
		await frames(2)
		await shot("c_wait")
		panel.elapsed = maxf(panel.elapsed, 6500.0)
		panel.cycle_watch(1)
		await frames(3)
		await shot("d_watch")
		get_tree().quit()
		return
	panel.finish_now()
	await frames(2)
	var n := 0
	var every := maxi(1, int(args[4])) if args.size() > 4 else 4
	while (game.phase != SlotGame.Phase.PLAYER_READY and game.battle.outcome == Battle.Outcome.ONGOING or main.presenter.active) and n < 200:
		if main.presenter.director.in_field():
			await shot("t%03d" % n)
			n += 1
		await frames(every)
	await frames(4)
	await shot("z_end")
	get_tree().quit()


func _action(role: String) -> SpinAction:
	var s := SpinAction.new()
	s.grade_percent = 120
	s.line_bonus = 1
	s.grades = [0, 0, 1]
	s.line_multipliers = PackedInt32Array([1])
	s.bolt_count = 1
	s.wins.assign([{"symbol": StringName(role), "line": 1, "multiplier": 1}])
	return s


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(out.path_join(name + ".jpg"), 0.92)
