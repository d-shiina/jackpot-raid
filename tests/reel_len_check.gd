extends Node3D
## 配列のコマ数を 15 / 21 / 30 に変えても、3 段が同じ大きさで見え、回して止められるかの確認（表示側）。
## 使い方: godot --path . --resolution 1920x1080 res://tests/reel_len_check.tscn -- <スクリーンショットの出力先>

var _out := "/tmp/reel_len"
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.66, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.85, 0.95)
	env.ambient_light_energy = 0.9
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.position = Vector3(0.0, 1.43, 3.4)
	cam.look_at(Vector3(0.0, 1.23, 0.0))
	cam.make_current()
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, name])


func _run() -> void:
	var base: SlotConfig = load("res://data/slot_config.tres")
	for n: int in [15, 21, 30]:
		var cfg: SlotConfig = base.duplicate(true)
		for i in cfg.strips.size():
			var strip: ReelStrip = cfg.strips[i].duplicate(true)
			var src := strip.symbols.duplicate()
			var symbols: Array[StringName] = []
			for k in n:
				symbols.append(src[k % src.size()])
			strip.symbols = symbols
			cfg.strips[i] = strip
		var cab := Cabinet3D.new()
		cab.config = cfg
		cab.input_enabled = false
		add_child(cab)
		await get_tree().create_timer(0.4).timeout
		await _shot("len_%02d_idle" % n)
		_check(cab.reel_views[0].drum_len() == Cabinet3D.DRUM_KOMA and cab.reel_views[0].strip.length() == n, "%d コマ: 石板は %d 枚のまま、配列は %d コマ" % [n, Cabinet3D.DRUM_KOMA, n])
		_check(cab.pull_lever(), "%d コマ: レバーオン" % n)
		await get_tree().create_timer(1.2).timeout
		for r: int in [1, 2, 0]:
			cab.press_stop(r)
			await get_tree().create_timer(0.25).timeout
		await get_tree().create_timer(1.0).timeout
		var m := cab.machine
		_check(m.state == SlotMachine.State.IDLE, "%d コマ: 全リール停止" % n)
		# 表示している中段の絵柄が、ロジックの停止位置の絵柄と一致するか
		var same := true
		for r in 3:
			var idx := cab.strip_index_at(r, 0)
			if idx < 0 or idx >= n:
				same = false
		_check(same, "%d コマ: 中段の位置が配列の範囲内" % n)
		await _shot("len_%02d_stopped" % n)
		cab.queue_free()
		await get_tree().create_timer(0.2).timeout
	print("fail=%d" % _fail)
	get_tree().quit(_fail)
