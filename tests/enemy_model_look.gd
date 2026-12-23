extends Node
## 専用モデルの敵の動きの一覧（戦場の光で撮る）。動きごとに 1 枚ずつ。
## 使い方: godot --path . --fixed-fps 15 --resolution 960x540 res://tests/enemy_model_look.tscn -- <出力先> <敵の id>[:別の姿] [動き,…]
## 固有の動き（gaze 照準・steal 逆回り・heal 灯火・hold 構え・lost 盾なし・copy 口のリール）は、名前を指定したときだけ撮る。
## 動画の素材: 最後の引数を movie にして --write-movie <出力.avi> を付ける（待機 → 攻撃 → 強攻撃 → 被弾 → 崩れ → 撃破）。

const SHOTS := [["idle", 0.0], ["attack", 0.27], ["attack", 0.52], ["heavy", 0.5], ["heavy", 0.82], ["guard", 0.4], ["hit", 0.12], ["broken", 0.8], ["down", 0.35], ["down", 1.3],
	["gaze", 1.0], ["steal", 0.6], ["heal", 0.8], ["hold", 1.0], ["lost", 1.0], ["copy", 0.4], ["copy", 1.3]]
const OWN := ["gaze", "steal", "heal", "hold", "lost", "copy"]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/enemy_model"
	var id := args[1] if args.size() > 1 else "mosslim"
	DirAccess.make_dir_recursive_absolute(out)
	var form := id.get_slice(":", 1) if id.contains(":") else ""
	id = id.get_slice(":", 0)
	var data: EnemyData = load("res://data/enemies/%s.tres" % id)
	var stage := SlotStage3D.new()
	add_child(stage)
	stage.cabinet.visible = false
	stage.backdrop.visible = false
	var field := stage.field
	field.ally.visible = false
	var cam := stage.camera
	cam.environment = field.environment
	cam.set_dof(0.0, 7.0, 0.01)
	var e := field.enemy
	e.set_model(StringName(form) if form != "" else data.model)
	id = form if form != "" else id
	e.set_look(data.tint, data.scale, data.glow)
	if not e.has_own_model():
		push_error("専用のモデルが無い: " + id)
	var at := field.enemy_center()
	var front := field.enemy_markers[0].global_basis.z
	cam.set_home(at + front.rotated(Vector3.UP, 0.45) * 10.5 + Vector3(0, 1.0, 0), at + front * 0.6, 34.0, 0.0)
	if args.has("movie"):
		await _movie(e)
		get_tree().quit()
		return
	for s: Array in SHOTS:
		if args.size() > 2 and not args[2].split(",").has(s[0]):
			continue
		if args.size() <= 2 and OWN.has(s[0]):
			continue
		e.reset_pose()
		e.set_charge(1.0 if s[0] == "heavy" else 0.3)
		match s[0]:
			"attack", "heavy": e.play_attack(StringName(s[0]))
			"guard": e.play_guard()
			"hit": e.play_hit(0.8, 0.5)
			"broken": e.slumped = true
			"down": e.play_down()
			"gaze", "steal": e.cue(StringName(s[0]))
			"heal": e.cue(&"heal_ally")
			"hold": e.set_state({"hold": true})
			"lost": e.set_state({"lost": true})
			"copy": e.roll_reels([&"seven", &"seven", &"seven"])
		var left: float = s[1]
		while left > -0.01:
			await get_tree().process_frame
			left -= get_process_delta_time()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.convert(Image.FORMAT_RGBAH)
			img.linear_to_srgb()
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg("%s/%s_%s_%02d.jpg" % [out, id, s[0], int(s[1] * 30.0)], 0.92)
	get_tree().quit()


func _movie(e: Boss3D) -> void:
	e.set_charge(0.2)
	await _pass(1.0)
	e.play_attack(&"attack")
	await _pass(1.5)
	e.set_charge(1.0)
	await _pass(0.6)
	e.play_attack(&"heavy")
	await _pass(1.7)
	e.set_charge(0.1)
	e.play_hit(0.8, 0.5)
	await _pass(0.9)
	e.slumped = true
	await _pass(1.0)
	e.slumped = false
	e.play_down()
	await _pass(1.6)


func _pass(seconds: float) -> void:
	while seconds > 0.0:
		await get_tree().process_frame
		seconds -= get_process_delta_time()
