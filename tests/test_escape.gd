extends SceneTree
## 隠しコマンドと、脱出ゲームの謎の自動テスト（描画なし、数秒）。
## 使い方: godot --headless --path . -s tests/test_escape.gd
## 仕様: docs/ESCAPE_ROOM.md

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_command()
	_test_solve()
	_test_wrong()
	_test_hints()
	_test_symbols()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _test_command() -> void:
	var c := SecretCommand.new()
	var got: Array[int] = []
	for s in SecretCommand.STEPS:
		got.append(c.feed(s))
	_check(got == ([0, 0, 0, 0, 0, 0, 0, 0, 1, 2] as Array[int]), "コマンドは最後の A でそろい、B と A だけを飲み込む: %s" % [got])
	_check(c.feed(&"a") == SecretCommand.PASS, "そろったあとの A はふだんの操作")
	# 上を余分に押してから入れても通る
	c = SecretCommand.new()
	c.feed(&"up")
	var last := 0
	for s in SecretCommand.STEPS:
		last = c.feed(s)
	_check(last == SecretCommand.DONE, "余分な上のあとでも通る")
	c = SecretCommand.new()
	for s in SecretCommand.STEPS:
		if s == &"b":
			_check(c.feed(&"other") == SecretCommand.PASS, "違うキーはふだんの操作")
		last = c.feed(s)
	_check(last == SecretCommand.PASS, "途中に違うキーが入ると通らない")
	_check(SecretCommand.new().feed(&"b") == SecretCommand.PASS, "ふだんの B は図鑑へ通す")


func _test_solve() -> void:
	var l := EscapeLogic.new()
	_check(l.medals() == 0 and not l.insert_medals(), "はじめはメダル 0 枚で、扉は動かない")
	_check(not l.try_name(EscapeLogic.NAME_ANSWER), "メダルを入れる前に名前は刻めない")
	_check(l.try_dials(EscapeLogic.DIAL_ANSWER) and l.medals() == 1, "絵柄がそろうとメダル")
	_check(EscapeLogic.code() == ([3, 5, 2, 4] as Array[int]) and l.try_code(EscapeLogic.code()) and l.medals() == 2, "番号が合うとメダル")
	_check(not l.light_mural() and not l.light_lantern(), "ランタンなしでは壁画も火も使えない")
	_check(l.take_lantern() and not l.take_lantern() and not l.light_mural(), "火のないランタンでは見えない")
	_check(l.light_lantern() and l.light_mural(), "火をつけると壁画が見える")
	var got: Array[int] = []
	for i in EscapeLogic.CRYSTAL_ANSWER:
		got.append(l.touch_crystal(i))
	_check(got == ([1, 1, 1, 2] as Array[int]) and l.medals() == 3, "水晶がそろうとメダル")
	_check(l.touch_crystal(0) == -1, "解けたあとの水晶は変わらない")
	_check(l.insert_medals() and l.try_name(EscapeLogic.NAME_ANSWER) and l.is_solved(EscapeLogic.DOOR), "メダル 3 枚と名前で扉が開く")
	_check(l.hint() == "", "全部解けたらヒントはない")


func _test_wrong() -> void:
	var l := EscapeLogic.new()
	_check(not l.try_dials(EscapeLogic.DIAL_START) and not l.try_name(EscapeLogic.NAME_START), "はじめの並びは答えではない")
	_check(not l.try_dials([0, 1, 2] as Array[int]), "詩の順のままでは開かない")
	_check(l.touch_crystal(3) == 1 and l.touch_crystal(2) == 0 and l.crystal_step == 0, "順番を間違えると最初から")
	_check(l.touch_crystal(3) == 1, "間違えたあと、やり直せる")


func _test_hints() -> void:
	var l := EscapeLogic.new()
	var first := l.hint()
	var third := ""
	for i in 2:
		third = l.hint()
	_check(first != third and l.hint() == third and l.hints_used == 3, "ヒントは 3 段で、最後の出し直しは数えない")
	l.try_dials(EscapeLogic.DIAL_ANSWER)
	_check(l.hint() == EscapeLogic.HINTS[EscapeLogic.CHEST][0], "解けたら次の謎のヒントへ移る")
	_check(l.hints_used == 4, "ヒントの数")


func _test_symbols() -> void:
	var symbols: SymbolSet = load("res://data/symbol_set.tres")
	for s in EscapeLogic.DIAL_SYMBOLS:
		_check(symbols.index_of(s) >= 0, "絵柄がある: %s" % s)
