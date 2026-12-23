extends Node
## 攻撃シーンとマップの重さとカクつきを測る。同じ攻撃を 2 回流し、1 回目だけ遅い（描画の準備が間に合わない）のか、いつも遅いのかを分ける。
## 使い方: godot --path . --resolution 1920x1080 res://tests/hitch_perf.tscn -- [sword,bolt,skull,seven,map,cost]
## cost は、戦場を映したまま画質の設定を 1 つずつ外し、何が重いかを GPU の時間で比べる
## 出る値: 1 コマの時間（中央・遅い 1%・最大）、25ms を超えたコマ数、GPU の時間（中央・最大）、描画命令と三角形の数、その間に作られた描画の準備（パイプライン）の数。
## ドライバーのキャッシュが残っていると 1 回目の遅さは小さく出る。クラウドのソフトウェア描画では、数と 1 回目・2 回目の差だけを見る。

const PIPES := {"canvas": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, "mesh": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	"surface": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, "draw": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	"special": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION}

var main: Node
var _times: Array[float] = []
var _gpu: Array[float] = []
var _calls := 0
var _prims := 0
var _on := false
var _last := 0
var _pipes := {}
var _views: Array[Viewport] = []
## cost で 1 つの設定を測るコマ数（クラウドのソフトウェア描画では少なくする）。
var _still_frames := 90


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var args := OS.get_cmdline_user_args()
	var clips := args[0].split(",") if args.size() > 0 else PackedStringArray(["sword", "bolt", "skull", "seven", "map"])
	if RenderingServer.get_video_adapter_name().contains("llvmpipe"):
		_still_frames = 8
	var began := Time.get_ticks_msec()
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = clips.has("map")
	main.play_intro = false
	main.show_title = false
	main.save_path = ""
	main.seed_value = 5
	add_child(main)
	for i in 10:
		await get_tree().process_frame
	var ready_at := Time.get_ticks_msec()
	var waited := 0
	while Time.get_ticks_msec() - ready_at < 4000 or waited < 60:   # 起動直後の準備が終わるのを待つ
		waited += 1
		await get_tree().process_frame
	print("perf %s / %s / 起動 %d ms" % [get_window().size, RenderingServer.get_video_adapter_name(), Time.get_ticks_msec() - began])
	_find_views(get_tree().root)
	RenderingServer.frame_post_draw.connect(_sample)
	if clips.has("map"):
		_begin()
		for i in 60:
			await get_tree().process_frame
		_report("map")
		_report_views()
		main.run_overlay._map.visible = false
		main.run_overlay.visible = false
	if clips.has("cost"):
		await _cost()
	for pass_no in 2:
		for c in clips:
			if c != "map" and c != "cost":
				await _attack(c, pass_no + 1)
	get_tree().quit()


func _find_views(n: Node) -> void:
	if n is Viewport:
		_views.append(n)
		RenderingServer.viewport_set_measure_render_time(n.get_viewport_rid(), true)
	for c in n.get_children():
		_find_views(c)


## 設定を 1 つずつ外して、同じ構図の GPU の時間を比べる。
func _cost() -> void:
	var p: BattlePresenter = main.presenter
	p.reset()
	var vp := get_tree().root
	for i in 10:
		await get_tree().process_frame
	await _still("筐体の画面")
	p.active = true
	p.director.jump_to_field(&"WIDE")
	var env: Environment = main.stage.field.environment
	var lamps: Array[Node] = main.stage.field.find_children("*", "OmniLight3D", true, false)
	await _still("戦場")
	var scale_was := vp.scaling_3d_scale
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	await _still("SMAA なし")
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	vp.msaa_3d = Viewport.MSAA_2X
	await _still("MSAA 2 倍")
	vp.msaa_3d = Viewport.MSAA_DISABLED
	await _still("MSAA なし")
	vp.msaa_3d = Viewport.MSAA_4X
	main.stage.key_light.shadow_enabled = false
	await _still("影なし")
	main.stage.key_light.shadow_enabled = true
	env.glow_enabled = false
	await _still("グローなし")
	env.glow_enabled = true
	for l: OmniLight3D in lamps:
		l.visible = false
	await _still("点光源なし")
	for l: OmniLight3D in lamps:
		l.visible = true
	vp.scaling_3d_scale = scale_was * 0.707
	await _still("画素数 半分")
	vp.scaling_3d_scale = scale_was
	main.hud.visible = false
	await _still("HUD なし")
	main.hud.visible = true


func _still(name: String) -> void:
	for i in 12:
		await get_tree().process_frame
	_begin()
	for i in _still_frames:
		await get_tree().process_frame
	_report(name)


func _attack(symbol: String, pass_no: int) -> void:
	var p: BattlePresenter = main.presenter
	p.reset()
	p._token += 1
	p.active = true
	p._set_fast(false)
	main.game.battle.enemy_hp = 180
	p.sync()
	p.director.jump_to_field(&"WIDE")
	for i in 6:
		await get_tree().process_frame
	_begin()
	var events: Array[Dictionary] = [{"step": &"attack", "type": &"damage_enemy", "spin": 1, "amount": 77 if symbol == "seven" else 18, "symbol": StringName(symbol)}]
	await p._play_attacks({"events": events, "basic": false}, p._token)
	_report("%s %d 回目" % [symbol, pass_no])


## 1 コマの中で、どの画面（ビューポート）がどれだけ描いているか。
func _report_views() -> void:
	for v in _views:
		var rid := v.get_viewport_rid()
		var calls := 0
		var prims := 0
		for t: int in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
			calls += RenderingServer.viewport_get_render_info(rid, t, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			prims += RenderingServer.viewport_get_render_info(rid, t, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		print("perf   画面 %-60s %-12s GPU %6.2f ms 描画命令 %5d 三角形 %8d" % [str(v.get_path()).right(60), v.get_visible_rect().size, RenderingServer.viewport_get_measured_render_time_gpu(rid), calls, prims])


func _begin() -> void:
	_times.clear()
	_gpu.clear()
	_calls = 0
	_prims = 0
	_last = 0
	for k: String in PIPES:
		_pipes[k] = RenderingServer.get_rendering_info(PIPES[k])
	_on = true


func _sample() -> void:
	if not _on:
		return
	var now := Time.get_ticks_usec()
	if _last > 0:
		_times.append((now - _last) / 1000.0)
	_last = now
	var g := 0.0
	for v in _views:
		if v is Window or (v as SubViewport).render_target_update_mode != SubViewport.UPDATE_DISABLED:
			g += RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid())
	_gpu.append(g)
	_calls = maxi(_calls, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	_prims = maxi(_prims, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


func _report(name: String) -> void:
	_on = false
	var made := ""
	for k: String in PIPES:
		made += " %s=%d" % [k, RenderingServer.get_rendering_info(PIPES[k]) - _pipes[k]]
	var slow := _times.filter(func(t: float) -> bool: return t > 25.0).size()
	_times.sort()
	_gpu.sort()
	if _times.is_empty():
		return
	print("perf %-10s コマ %4d  中央 %6.2f  1%% %6.2f  最大 %7.2f ms  25ms超 %3d | GPU 中央 %6.2f 最大 %6.2f | 描画命令 %5d 三角形 %8d | 準備%s" % [name, _times.size(), _times[_times.size() / 2],
		_times[_times.size() * 99 / 100], _times[-1], slow, _gpu[_gpu.size() / 2], _gpu[-1], _calls, _prims, made])
