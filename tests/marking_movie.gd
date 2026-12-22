extends Node
## マーキングの比較動画（書き出し用）。マーキングなし・ありで、同じシード・同じ操作の 3 回転を流す。
## 実行: godot --path . --resolution 1280x720 --write-movie <出力.avi> --fixed-fps 60 res://tests/marking_movie.tscn -- [絵柄 ID] [回転数]
##   絵柄 ID を省くとマーキングなし。--fixed-fps を 120・144 にすると、その描画間隔での見え方になる。
## 筐体の時計は実時間なので止めて、書き出しのコマ数から求めた時刻でロジックとリールを動かす（位置は ReelModel のまま）。

const PRESS := [1.25, 1.75, 2.20]   # レバーからの停止操作の時刻（秒）
const CYCLE := 3.2

var _main: Node
var _cab: Cabinet3D
var _t := 0.0
var _spin := -1
var _pressed := 0
var _spins := 3
var _stops := []


func _ready() -> void:
	_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	_main.run_enabled = false
	_main.seed_value = 20261221
	_main.play_intro = false
	add_child(_main)
	_cab = _main.stage.cabinet
	_cab.set_process(false)
	_cab.machine.all_reels_stopped.connect(func(i: PackedInt32Array) -> void: _stops.append(i))
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		_spins = int(args[1])
	if args.size() > 0 and args[0] != "off":
		_main.marking.toggle(StringName(args[0]))


func _process(delta: float) -> void:
	_t += delta
	var m := _cab.machine
	var at := _t - 0.8
	var n := int(floor(at / CYCLE))
	if n >= _spins:
		print("停止位置 ", _stops)
		get_tree().quit()
		return
	if at >= 0.0 and n != _spin:
		_spin = n
		_pressed = 0
		m.lever_on(int((0.8 + n * CYCLE) * 1000000.0))
		_cab._play_lever(true)
	if _spin >= 0 and _pressed < 3 and at - n * CYCLE >= PRESS[_pressed]:
		# 押した時刻は描画の刻みではなく決めた時刻。どの描画間隔でも同じ結果になる
		m.stop_reel(_pressed, int((0.8 + n * CYCLE + PRESS[_pressed]) * 1000000.0))
		_pressed += 1
	var now := int(_t * 1000000.0)
	m.advance(now)
	for i in 3:
		_cab.reel_views[i].display(m.reels[i].pos_mk_at(now) / 1000.0, m.reels[i].velocity_at(now) / 1000.0)
	_cab._lever_arm.rotation.x = lerpf(_cab._lever_rest, _cab._lever_pulled, _cab._lever_travel)
