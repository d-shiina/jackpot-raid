extends Node
## リールの回転・PERFECT・役成立の動画の素材。1 回の起動で 1 本。
## 使い方: godot --path . --resolution 1280x720 --write-movie <出力.avi> --fixed-fps 60 res://tests/reel_movie.tscn -- <spin|perfect|win> [A|B|C] [コマ/秒] [絵柄] [秒]
## spin は本番の描画へ、コマ番号 × 速さで決まる位置を渡す（描画の速さによらず、60fps で遊んでいるときと同じ絵になる）。
## perfect と win は、ゲームが呼ぶのと同じ Cabinet3D.perfect() / play_win() を呼ぶ。

var main: Node
var cab: Cabinet3D


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var what: String = a[0] if a.size() > 0 else "spin"
	var style := "ABC".find(a[1]) if a.size() > 1 else 0
	var speed := float(a[2]) if a.size() > 2 else 18.0
	var symbol := StringName(a[3] if a.size() > 3 else "seven")
	var seconds := float(a[4]) if a.size() > 4 else 1.5
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	main.seed_value = 5
	add_child(main)
	var cover := ColorRect.new()   # 立ち上がりの数コマを隠す
	cover.color = Color.BLACK
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	layer.add_child(cover)
	for i in 14:
		await get_tree().process_frame
	cab = main.stage.cabinet
	main.marking.clear()
	main.marking.toggle(symbol)
	FxSettings.mark_style = style
	for i in 4:
		await get_tree().process_frame
	cover.visible = false
	var label := GameTheme.label("刻印 %s　%d コマ/秒" % ["ABC"[style], int(speed)] if what == "spin" else {"perfect": "PERFECT（中央リール）", "win": "役の成立"}[what], &"heading", GameTheme.HILITE)
	label.position = Vector2(26, 1000)
	layer.add_child(label)
	var base := [0, 1, 2].map(func(r: int) -> int: return cab.machine.reels[r].stopped_index())
	if what == "spin":
		cab.set_process(false)
		main.stage.lcd.set_running(false)   # 奥の戦場は最後の 1 枚で止める（書き出しを速くするため。リールの絵は変わらない）
		for f in int(seconds * 60.0):
			for r in 3:
				cab.reel_views[r].display(base[r] + f * speed / 60.0, speed)
			await get_tree().process_frame
	else:
		for f in 12:
			await get_tree().process_frame
		if what == "perfect":
			cab.perfect(1)
		else:
			cab.play_win([{"line": 1, "symbol": symbol}, {"line": 3, "symbol": &"bolt"}])
		for f in int(seconds * 60.0):
			await get_tree().process_frame
	get_tree().quit()
