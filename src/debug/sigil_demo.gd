class_name SigilDemo
extends Node
## PERFECT 魔法陣の確認用の自動打ち。演出だけを流すのではなく、本物の回転を引き、狙った判定になる時刻に
## 本物の停止操作をする。滑り制御・目押し判定・報酬は本編のまま（赤7・虹7 だけ、デバッグ指定で成立させる）。

signal case_finished(index: int)

## [表示, 1〜3 本目の狙い（P = PERFECT, G = GREAT, M = 外す, 空 = 回したまま）, そろえる絵柄, 成立させるボーナス]
const CASES: Array[Array] = [
	["第1停止PERFECT", "P", &"", &""],
	["第2停止PERFECT", "PP", &"", &""],
	["ALL PERFECT", "PPP", &"sword", &""],
	["第2停止で失敗", "PGG", &"", &""],
	["第3停止で失敗", "PPG", &"", &""],
	["ALL PERFECT＋赤7", "PPP", &"seven", &"seven"],
	["ALL PERFECT＋虹7", "PPP", &"rainbow_seven", &"rainbow_seven"],
]
const STEP := 1000                 # 押す時刻を探す刻み（マイクロ秒）
const GREAT_MK := Vector2i(560, 940)
const PERFECT_MK := 420

## 停止の間隔（秒）。
var gap: float = 0.9
## 真なら、回したままの回（1・2）も hold 秒待ってから外して止める（動画用）。
var finish_open := false
var hold: float = 2.2
## いま再生している番号（0 = 止まっている）。
var current: int = 0

var _main: Node
var _cab: Cabinet3D
var _game: SlotGame
var _plan: String = ""
var _next := 0
var _wait := 0.0
var _press_at: int = -1
var _last: int = 0


func setup(main: Node) -> void:
	_main = main
	_cab = main.stage.cabinet
	_game = main.game
	process_priority = 1            # 筐体が時刻を進めたあとに見る


## index は 1〜7。レバーを引けない状態なら何もしない。
func play(index: int) -> bool:
	if index < 1 or index > CASES.size() or not _game.can_play() or _cab.machine.state != SlotMachine.State.IDLE:
		return false
	var c: Array = CASES[index - 1]
	if c[3] != &"":
		_game.force_bonus = c[3]
	if not _cab.pull_lever():
		_game.force_bonus = &""
		return false
	current = index
	_plan = c[1]
	if finish_open:
		_plan = _plan.rpad(SlotMachine.REEL_COUNT, "M")
	_next = 0
	_wait = gap
	_press_at = -1
	_last = _cab.now_usec()
	return true


func stop() -> void:
	current = 0


func _process(_delta: float) -> void:
	if current == 0:
		return
	var now := _cab.now_usec()
	var step := (now - _last) / 1000000.0
	_last = now
	if _next >= _plan.length():
		if _plan.length() < SlotMachine.REEL_COUNT or _cab.machine.state == SlotMachine.State.IDLE:
			var done := current
			current = 0
			case_finished.emit(done)
		return
	if not _cab.machine.can_stop(_next, now):
		return
	_wait -= step
	if _wait > 0.0:
		return
	if _press_at < 0:
		_press_at = _find(_next, _plan[_next], now)
	if now >= _press_at:
		_cab.press_stop(_next, _press_at)
		_next += 1
		_press_at = -1
		_wait = gap
		if _next < _plan.length() and _plan[_next] == "M" and (CASES[current - 1][1] as String).length() == _next:
			_wait = hold


## 狙いの判定になる、いちばん早い押し時刻。絵柄の指定があれば、中段にその絵柄が止まる時刻を優先する。
func _find(reel: int, want: String, from: int) -> int:
	var model := _cab.machine.reels[reel]
	var symbol: StringName = CASES[current - 1][2]
	var span := model.strip_len * ReelModel.MK
	var spare := -1
	for i in 1600:
		var t := from + i * STEP
		var pos := model.pos_mk_at(t)
		var base := posmod((pos + ReelModel.MK - 1) / ReelModel.MK, model.strip_len)
		var target := posmod(base + _game.provide_slip(reel, pos, base), model.strip_len)
		var d := posmod(target * ReelModel.MK - pos, span)
		d = mini(d, span - d)
		var ok := d <= PERFECT_MK
		if want == "G":
			ok = d >= GREAT_MK.x and d <= GREAT_MK.y
		elif want == "M":
			ok = d > ReelModel.MK
		if not ok:
			continue
		if want != "P" or symbol == &"" or _cab.machine.config.strips[reel].symbol_at(target) == symbol:
			return t
		if spare < 0:
			spare = t
	return spare if spare >= 0 else from
