extends Node
## キャラクターの吹き出しの確認。動きの決まり（優先・間隔・片付け・設定）と、リールの窓に重ならないことを数え、画面つきなら静止画も撮る。
## 使い方: godot --path . --fixed-fps 12 --resolution 1280x720 res://tests/reaction_look.tscn -- <出力先> [rules,slot,crowd,rush,field,party] [mage]
## --headless なら確認だけ（数秒）。

const Pack := preload("res://tests/enemy_pack.gd")

var main: Node
var p: BattlePresenter
var r: ReactionBubbles
var out := "/tmp/reaction"
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1280, 720)   # 画面なしの既定は正方形で、構図が本番と違う
	PlayerCharacter3D.selected = 1 if args.has("mage") else 0
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 5
	add_child(main)
	await _frames(3)
	p = main.presenter
	r = p.reactions
	FxSettings.reactions = true
	main.game.set_character(CharacterKit.load_id(&"mage" if args.has("mage") else &"explorer"))
	main.game.start_run()
	main._on_character_changed(main.game.character_snapshot())
	for c in args[1].split(",") if args.size() > 1 else PackedStringArray(["rules", "slot", "crowd", "rush", "field", "party"]):
		await call("_" + c)
	print("reaction_look: %s" % ("すべて通過" if _fail == 0 else "%d 件失敗" % _fail))
	get_tree().quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond:
		_fail += 1


func _enemies(ids: String) -> void:
	var pack := Pack.make(ids.split(","))
	main.game.start_battle(pack.list[0], pack)
	p.reset()
	main.hud.sync(main.game.battle)
	main._update_turn_ui()
	await _frames(6)


func _cue(b: ReactionBubble) -> StringName:
	return b.cue.id if b != null else &""


func _rules() -> void:
	await _enemies("mosslim")
	for c in ReactionBubbles.TABLE.cues:
		_check(ReactionFace.FACES.has(c.face) and (c.then == &"" or ReactionFace.FACES.has(c.then)), "%s の仮面がある（%s %s）" % [c.id, c.face, c.then])
	r.say(&"jackpot")
	r.say(&"big")
	_check(_cue(r.of(0)) == &"jackpot" and r.bubbles.size() == 1, "弱い反応は、出ている強い反応を消さない")
	r.clear()
	r.say(&"big")
	r.say(&"reach")
	_check(_cue(r.of(0)) == &"reach", "強い反応は入れ替わる")
	await _frames(1)
	r.on_lever()
	r.say(&"aim")
	await _frames(1)
	_check(_cue(r.of(0)) == &"aim", "レバーで前の反応を片付け、同じ瞬間の「狙え！」は残る")
	await _frames(40)
	_check(r.bubbles.is_empty(), "時間がたつと消える")
	r.say(&"guard")
	r.clear()
	r.say(&"guard")
	_check(r.of(0) != null, "やり直すと間隔も戻る")
	r._remove(r.of(0))
	r.say(&"guard")
	_check(r.of(0) == null, "同じ場面は、間隔をあけるまで出ない")
	FxSettings.reactions = false
	r.say(&"jackpot")
	_check(r.of(0) == null, "設定で切ると出ない")
	FxSettings.reactions = true
	p._set_fast(true)
	r.say(&"jackpot")
	_check(r.of(0) == null, "早送りの間は出ない")
	p._set_fast(false)
	r.clear()
	var miss := {"wins": [], "action": SpinAction.new()}
	for i in ReactionBubbles.TABLE.miss_streak:
		_check(r.of(0) == null, "ハズレ %d 回では反応しない" % i)
		r.on_outcome(miss, WinFx.Tier.NONE)
	_check(_cue(r.of(0)) == &"miss", "ハズレが続くと目をそらす")
	r.clear()
	r.on_reach()
	r.on_outcome(miss, WinFx.Tier.NONE)
	_check(_cue(r.of(0)) == &"near_miss", "リーチが外れると、リーチの反応に代わって残念がる")
	var bad := SpinAction.new()
	bad.grades = [0, 0, 3]
	r.clear()
	r.on_outcome({"wins": [], "action": bad}, WinFx.Tier.NONE)
	_check(r.of(0) == null, "ふつうの回転で 1 本外しただけでは、やらかし扱いしない")
	r.on_reach()
	r.on_outcome({"wins": [], "action": bad}, WinFx.Tier.NONE)
	_check(_cue(r.of(0)) == &"blunder", "リーチで目押しを外すと、じっと見る")
	r.clear()
	r.on_aim()
	r.on_lever()
	r.on_outcome({"wins": [], "action": bad}, WinFx.Tier.NONE)
	_check(_cue(r.of(0)) == &"blunder", "「狙え！」で外しても、じっと見る")
	r.clear()
	bad.grades = [3, 1, 3]
	r.on_outcome({"wins": [], "action": bad}, WinFx.Tier.NONE)
	_check(_cue(r.of(0)) == &"blunder", "2 本外して何も揃わなくても、じっと見る")
	r.clear()
	r.on_reach()
	r.on_outcome({"wins": [], "action": bad}, WinFx.Tier.JACKPOT)
	_check(_cue(r.of(0)) == &"jackpot", "大当たりなら、やらかし扱いしない")
	r.clear()
	r.say(&"rare", 0, 5.0)
	p.reset()
	await _frames(80)
	_check(r.bubbles.is_empty(), "やり直すと、あとから出るはずだった反応も消える")


## 吹き出しがリールの窓と画面の端に掛からないか。
func _fits(what: String) -> void:
	var cab: Cabinet3D = main.stage.cabinet
	var half := Cabinet3D.LCD_WINDOW
	var cam: Camera3D = main.stage.camera
	var a := cam.unproject_position(cab.to_global(Vector3(-Cabinet3D.LCD_PITCH - half.x, Cabinet3D.LCD_Y + half.y, Cabinet3D.LCD_Z)))
	var b := cam.unproject_position(cab.to_global(Vector3(Cabinet3D.LCD_PITCH + half.x, Cabinet3D.LCD_Y - half.y, Cabinet3D.LCD_Z)))
	var reels := Rect2(a, b - a)
	var screen := get_viewport().get_visible_rect()
	for x in r.bubbles:
		var e := x.extent() * x.scale
		var box := Rect2(x.position - e, e * 2.0)
		_check(x.visible and screen.encloses(box) and (not p.director.view == BattleCameraDirector.View.SLOT or not box.intersects(reels)), "%s「%s」が画面に収まり、リールに重ならない" % [what, x.cue.id])


func _slot_cues(tag: String, cues: Array) -> void:
	for c: StringName in cues:
		r.clear()
		r.say(c)
		if c == &"jackpot":
			r.say(&"foe_shock", -1)
		await _frames(4)
		_fits(tag)
		await _shot("%s_%s" % [tag, c])
		if r.of(0).cue.then != &"":   # 途中で顔が変わる
			await _frames(12)
			_check(r.of(0) != null and r.of(0).age >= ReactionBubble.THEN_AT, "%s は顔が変わるまで残る" % c)
			await _shot("%s_%s_then" % [tag, c])
	r.clear()


func _slot() -> void:
	await _enemies("mosslim")
	await _slot_cues("slot", [&"reach", &"jackpot", &"blunder", &"near_miss", &"perfect", &"miss", &"danger", &"big", &"aim", &"omen_weak"])


func _crowd() -> void:
	await _enemies("gear_rat,gear_rat,lamp_wisp")
	await _slot_cues("crowd", [&"reach", &"blunder"])


func _rush() -> void:
	await _enemies("mosslim")
	main.game.rush_phase.begin([0])
	main.game.rush.enter(0, &"debug")
	main.game.rush_changed.emit(main.game.rush.hud_snapshot())
	await _frames(6)
	await _slot_cues("rush", [&"jackpot", &"near_miss"])
	main._restart()


## 戦場の場面を、本番と同じ構図で。
func _field_cue(shot: StringName, cue: StringName, act: Callable = Callable()) -> void:
	r.clear()
	p.director.jump_to_field(shot)
	if act.is_valid():
		act.call()
	r.say(cue)
	await _frames(4)
	_check(r.of(0) != null and r.of(0).visible, "%s で「%s」が見える" % [shot, r.of(0).cue.id if r.of(0) else ""])
	_fits("戦場 ")
	await _shot("field_%s" % cue)


func _field() -> void:
	await _enemies("mosslim")
	p._token += 1
	p.active = true
	p._set_fast(false)
	var hero: PlayerCharacter3D = main.stage.field.ally
	await _field_cue(&"BESTOW", &"power", hero.play_battle.bind(&"chant"))
	await _field_cue(&"HIT", &"hurt", hero.play_battle.bind(&"blown"))
	await _field_cue(&"HIT", &"guard", hero.play_battle.bind(&"guard"))
	await _field_cue(&"WIDE", &"boss", hero.play_stance)
	await _field_cue(&"VICTORY", &"victory", hero.play_victory)
	p.reset()


## 協力: 仲間も反応する。倒れた人はしゃべらず、立っている人が驚く。
func _party() -> void:
	main.game.party = Party.create(main.game, 4)
	await _enemies("mosslim")
	p._token += 1
	p.active = true
	p._set_fast(false)
	main.stage.field.show_all_mates = true
	p.director.jump_to_field(&"PARTY_HIT")
	r.on_hit(1, 12, 0, 20, 60, true)
	r.on_hit(2, 0, 8, 60, 60, false)
	_check(_cue(r.of(1)) == &"hurt" and _cue(r.of(2)) == &"guard" and r.of(0) == null, "仲間は、それぞれの受け方で反応する")
	await _frames(4)
	await _shot("party_hit")
	r.clear()
	p.party.panel.hp[0] = 0
	r.on_down(1)
	r.on_down(0)
	await _frames(4)
	_check(_cue(r.of(0)) == &"ally_down" and r.of(1) == null and _cue(r.of(2)) == &"ally_down", "倒れた人はしゃべらず、立っている人が驚く")
	r.clear()
	p.party.panel.sync()
	p.director.jump_to_field(&"PARTY_WIN")
	p.party.victory()
	main.stage.field.ally.play_victory()
	r.on_victory()
	await _frames(13)
	_check(r.bubbles.size() == 4, "勝つと 4 人とも喜ぶ（%d 人）" % r.bubbles.size())
	await _shot("party_victory")
	main.game.party = null
	p.reset()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [out, name], 0.9)
