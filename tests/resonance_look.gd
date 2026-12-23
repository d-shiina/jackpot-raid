extends Node
## 共鳴（縦役）・複合役・FULL BOARD の演出の静止画。決まった盤面を演出へ渡すだけで、抽選は通さない。
## 使い方: godot --path . --fixed-fps 20 --resolution 1280x720 res://tests/resonance_look.tscn -- <出力先> [vertical,perfect,cross,t,x,full…]

## 名前 → 盤面（左のリールから、上・中・下）。
const BOARDS := {
	"vertical": ["SSS", "DHB", "HGD"], "perfect": ["BBB", "SDH", "HGD"], "double": ["SHS", "SDS", "SGS"],
	"triple": ["SSS", "DSH", "SSS"], "cross": ["HSB", "SSS", "GSD"], "t": ["SHB", "SSS", "SDG"], "x": ["GDG", "HGB", "GSG"],
	"full": ["SSS", "SSS", "SSS"], "full_bolt": ["BBB", "BBB", "BBB"],
}
const KEYS := {"S": &"sword", "B": &"bolt", "D": &"shield", "H": &"heart", "G": &"gem", "K": &"skull", "W": &"wild"}
## 静止画を撮る時刻（秒）。止まった直後からと、結果を見せてから。
const CUE_TIMES := [0.10, 0.25, 0.50]
const RESULT_TIMES := [0.40, 0.75]
const FULL_TIMES := [0.6, 1.2, 1.65, 2.3, 3.0, 3.5]

var _out := "/tmp/resonance"
var _main: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	_main.run_enabled = false
	_main.play_intro = false
	add_child(_main)
	get_tree().create_timer(240.0, true, false, true).timeout.connect(get_tree().quit.bind(1))
	_run.call_deferred(args[1].split(",") if args.size() > 1 else PackedStringArray(BOARDS.keys()))


func _shots(tag: String, times: Array) -> void:
	var t := 0.0
	var n := 0
	while n < times.size():
		await get_tree().process_frame
		t += get_process_delta_time()
		if t < times[n]:
			continue
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.convert(Image.FORMAT_RGBAH)
			img.linear_to_srgb()
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg("%s/%s_%d.jpg" % [_out, tag, n], 0.92)
		n += 1


func _run(names: PackedStringArray) -> void:
	var cab: Cabinet3D = _main.stage.cabinet
	var fx: ResonanceFx = _main.resonance_fx
	var game: SlotGame = _main.game
	for i in 6:
		await get_tree().process_frame
	for name in names:
		fx.clear()
		cab.line_overlay.clear()
		var stops := PackedInt32Array()
		for r in 3:
			for row in 3:
				cab.reel_views[r].strip.symbols[cab.strip_index_at(r, row - 1)] = KEYS[BOARDS[name][r][row]]
			cab.reel_views[r].clear_highlights()
			cab.reel_views[r].rebuild_strip()
			stops.append(cab.machine.reels[r].stopped_index())
		var wins: Array[Dictionary] = []
		for i in cab.config.paylines.size():
			var line: Payline = cab.config.paylines[i]
			var s: StringName = KEYS[BOARDS[name][0][line.rows[0] + 1]]
			if range(3).all(func(r: int) -> bool: return KEYS[BOARDS[name][r][line.rows[r] + 1]] == s):
				wins.append({"line": i, "symbol": s})
		var res := ResonanceJudge.evaluate(cab.config, game.rules, game.resonance_rules, stops, wins)
		var result := {"wins": wins, "resonance": res}
		for v: Dictionary in res.verticals:
			fx.on_ready_cue({"reel": v.reel, "symbol": v.symbol, "perfect": name != "vertical" and name != "triple"})
		if name == "vertical" or name == "perfect":
			await _shots(name, CUE_TIMES)
			continue
		if res.full != &"":
			fx.play_full(result, _main._portrait(), func() -> void:
				_main.stage.director.play_win(wins)
				fx.on_result(result))
			await _shots(name, FULL_TIMES)
			continue
		_main.stage.director.play_win(wins)
		fx.on_result(result)
		await _shots(name, RESULT_TIMES)
	get_tree().quit()
