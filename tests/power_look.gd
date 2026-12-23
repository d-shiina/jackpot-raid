extends Node
## 3 回の抽選のあと、筐体の力が主人公へ渡って戦闘に入るところの連続写真（ロジックは通らない）。
## 使い方: godot --path . --fixed-fps 12 --resolution 960x540 res://tests/power_look.tscn -- <出力先> [full,brief,grand,miss] [mage]
##   full = 組み合わせの成立したターン（長い版）、brief = ふつうのターン（短い版）、grand = 大当たりのターン、miss = 3 回ともハズレ

const ROLES := {"full": [&"gem", &"bolt", &"sword"], "brief": [&"sword", &"", &"shield"], "grand": [&"seven", &"gem", &"sword"], "miss": [&"", &"", &""]}

var main: Node
var out := "/tmp/power"
var _clip := ""
var _n := 0
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	PlayerCharacter3D.selected = 1 if args.has("mage") else 0
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 5
	add_child(main)
	RenderingServer.frame_post_draw.connect(_capture)
	for c in args[1].split(",") if args.size() > 1 else PackedStringArray(ROLES.keys()):
		await _play(c)
	get_tree().quit(1 if _fail > 0 else 0)


func _play(clip: String) -> void:
	var p: BattlePresenter = main.presenter
	p.reset()
	p._token += 1
	var token := p._token
	p.active = true
	p._set_fast(false)
	main.game.battle.turn = 2
	p.stage.stock_panel.clear(0)
	p.stage.cabinet.controls_dim = 1.0
	for symbol: StringName in ROLES[clip]:
		var action := SpinAction.new()
		if symbol != &"":
			action.wins = [{"symbol": symbol, "line": 0, "count": 3}]
		p.stage.stock_panel.push(action, [])
	for i in 6:
		await get_tree().process_frame
	_clip = clip
	_n = 0
	print("%s 始まり %d" % [clip, Engine.get_process_frames()])
	var plan := {"combos": [{"label": "雷光強化", "role": &""}] if clip == "full" else [], "events": [], "basic": false}
	if clip == "grand":
		await p._gather_jackpot(&"seven", token)
	else:
		await p.power.pour(plan, token)
	p.power.brighten()
	p.director.dive(Callable(), p.stage.BATTLE_CONFIG.jackpot_dive_stretch if clip == "grand" else 1.0)
	while not p.director.in_field():
		await get_tree().process_frame
	if clip == "grand":
		p._end_grand()
		p.power.full = false
	await p.power.receive(token, "雷光強化" if clip == "full" else "")
	_check(p.stage.field.weapon.find_children("*", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.material_overlay != null), clip + ": 武器に力が宿っている")
	p.power.calm()
	p.director.shot(&"WIDE", 0.25)
	for i in 10:
		await get_tree().process_frame
	_clip = ""
	for i in 12:
		await get_tree().process_frame
	_check(p.power._kindled.is_empty() and p.power._stream.head == 0.0 and p.stage.cabinet.engine.core.release == 0.0, clip + ": 使い切ると、光も核ももとへ戻る")
	print("%s %d コマ" % [clip, _n])


func _check(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond:
		_fail += 1


func _capture() -> void:
	if _clip == "" or DisplayServer.get_name() == "headless":
		return
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s_%03d.jpg" % [out, _clip, _n], 0.90)
	_n += 1
