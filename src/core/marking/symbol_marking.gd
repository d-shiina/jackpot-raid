class_name SymbolMarking
extends RefCounted
## 絵柄マーキングの指定状態（プレイヤー 1 人ぶん。docs/SYMBOL_MARKING.md）。
##
## 「どの絵柄を強調して見せるか」だけを持つ。抽選・滑り制御・目押し判定・戦闘・乱数はこのクラスを参照せず、
## このクラスもそれらを書き換えない（SlotMachine のシグナルを聞いて、回転の始まりと終わりを知るだけ）。
## 指定は回転中も変えられる。「狙え！」の間だけの指定（show_target）は、全リールが止まると元の指定へ戻る。
## 将来の能力（魔眼・千里眼）のために、指定できる数とリール別の指定を値で持つ。標準は 1 種類・全リール共通。

signal changed

const ALL_REELS := -1

## 同時に指定できる絵柄の数（1 つの対象につき）。魔眼で増やす。
var capacity: int = 1
## リールごとに別の絵柄を指定できるか。千里眼で真にする。偽なら reel の指定は無視して全リール共通。
var per_reel: bool = false
## レバーオンから全停止まで。
var spinning: bool = false
## 目押しの評価の基準にする絵柄（表示側が SlotGame.aim_target へ渡す）。&"" は刻印なしの評価。
## 判定の幅は刻印の有無で決まるので、有無は回転の途中で変えない（_update_basis）。
## 自動の指定は基準にしない（設定や告知の出し方で与ダメージが変わらないように）。
var basis: StringName = &""

## 見せている指定。指定した順の一覧 [{ symbol, reel }]。
var _marks: Array[Dictionary] = []
## 自動の指定が付いている間だけ真。
var _auto: bool = false
## 自動の指定が付く前の、プレイヤー自身の指定。
var _own: Array[Dictionary] = []
## 自動の指定が付いたあと、プレイヤーが自分で変えた。
var _touched: bool = false


## 回転の始まりと終わりを追う。シグナルを聞くだけで、machine には何も書かない。
func follow_machine(machine: SlotMachine) -> void:
	machine.lever_pulled.connect(func(_t: int, _lock: int) -> void: spinning = true)
	machine.all_reels_stopped.connect(func(_i: PackedInt32Array) -> void: _end_spin())


## 「狙え！」で明示された絵柄を、この回転の間だけ指定する。全リールが止まると元の指定へ戻る。
## 呼ぶのは、対象が画面に出たあとだけ（内部成立を先に知らせないため）。
func show_target(symbol: StringName) -> void:
	if symbol == &"" or capacity < 1:
		return
	if not _auto:
		_own = _marks.duplicate()
		_touched = false
	_auto = true
	spinning = true   # レバーオンの処理の途中で呼ばれる
	if _find(symbol, ALL_REELS) < 0:
		while _marks.size() >= capacity:
			_marks.remove_at(0)
		_marks.append({"symbol": symbol, "reel": ALL_REELS})
	_commit()


func is_auto() -> bool:
	return _auto


## 指定する。すでに指定してあれば解除する。上限を超えるときは、いちばん古い指定と入れ替える。変更できたら true。
func toggle(symbol: StringName, reel: int = ALL_REELS) -> bool:
	if has_mark(symbol, reel):
		return unmark(symbol, reel)
	if symbol == &"" or capacity < 1:
		return false
	reel = _scope(reel)
	while _count(reel) >= capacity:
		_marks.remove_at(_find(&"", reel))
	_marks.append({"symbol": symbol, "reel": reel})
	_touched = true
	_commit()
	return true


func unmark(symbol: StringName, reel: int = ALL_REELS) -> bool:
	var i := _find(symbol, _scope(reel))
	if symbol == &"" or i < 0:
		return false
	_marks.remove_at(i)
	_touched = true
	_commit()
	return true


func clear() -> bool:
	if _marks.is_empty():
		return false
	_marks.clear()
	_touched = true
	_commit()
	return true


## 何も指定していない状態へ戻す（新しいラン）。自動の指定と、戻し先も捨てる。
func reset() -> void:
	load_dict({})


func has_mark(symbol: StringName, reel: int = ALL_REELS) -> bool:
	return symbol != &"" and _find(symbol, _scope(reel)) >= 0


func is_empty() -> bool:
	return _marks.is_empty()


## そのリールで強調する絵柄（全リール共通の指定を含む）。
func symbols_for(reel: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for m in _marks:
		if (m.reel == ALL_REELS or m.reel == reel) and not out.has(m.symbol):
			out.append(m.symbol)
	return out


## そのリールで光らせる絵柄。通常の役を狙っているときは、代わりになるワイルドも光らせる（狙って押せば同じ評価になる。D-128）。
func glow_for(reel: int, rules: GameRules) -> Array[StringName]:
	var out := symbols_for(reel)
	if out.any(func(s: StringName) -> bool: return s != rules.blank_symbol and not rules.is_bonus(s)) and not out.has(rules.wild_symbol):
		out.append(rules.wild_symbol)
	return out


## リール構成が変わったあとに呼ぶ。対象の絵柄がどのリールにも（リール別ならそのリールに）無くなった指定を外す。
func retain_existing(strips: Array[ReelStrip]) -> void:
	var before := _marks.size()
	var exists := func(m: Dictionary) -> bool:
		for r in strips.size():
			if (m.reel == ALL_REELS or m.reel == r) and strips[r].symbols.has(m.symbol):
				return true
		return false
	_marks = _marks.filter(exists)
	_own = _own.filter(exists)
	if _marks.size() != before:
		_commit()


## セーブ・通信用（協力プレイで相手の指定を見せるときもこの形で送る）。自動の指定は入れず、元の指定を渡す。
func to_dict() -> Dictionary:
	return {"marks": (_own if _auto else _marks).map(func(m: Dictionary) -> Dictionary: return {"symbol": String(m.symbol), "reel": int(m.reel)})}


func load_dict(d: Dictionary) -> void:
	_auto = false
	_own.clear()
	_marks.clear()
	for m: Dictionary in d.get("marks", []):
		var reel := _scope(int(m.get("reel", ALL_REELS)))
		if _count(reel) < capacity:
			_marks.append({"symbol": StringName(m.get("symbol", "")), "reel": reel})
	basis = _choice()
	changed.emit()


## 全リールが止まった。自動の指定が付いていたら、付く前の指定へ戻す（途中で自分で変えた分も含めて）。
func _end_spin() -> void:
	spinning = false
	var restored := _auto
	if _auto:
		_marks = _own.duplicate()
		_own.clear()
		_auto = false
	if restored or basis != _choice():
		_commit()


func _commit() -> void:
	_update_basis()
	changed.emit()


## 回転中は、刻印のある・なしを切り替えない。なしで回し始めたらその回転はなしのまま、
## ありで回し始めて途中で解除したら、最後の刻印を基準に残す。絵柄の替えは受け付ける（最初の停止で SlotGame が固定する）。
func _update_basis() -> void:
	var want := _choice()
	if spinning and (basis == &"" or want == &""):
		return
	basis = want


## プレイヤーが自分で選んでいる絵柄。
func _choice() -> StringName:
	for m in (_own if _auto and not _touched else _marks):
		if m.reel == ALL_REELS or m.reel == 0:
			return m.symbol
	return &""


func _scope(reel: int) -> int:
	return reel if per_reel else ALL_REELS


func _count(reel: int) -> int:
	return _marks.reduce(func(n: int, m: Dictionary) -> int: return n + (1 if m.reel == reel else 0), 0)


## symbol が &"" なら、その対象のいちばん古い指定。
func _find(symbol: StringName, reel: int) -> int:
	for i in _marks.size():
		if _marks[i].reel == reel and (symbol == &"" or _marks[i].symbol == symbol):
			return i
	return -1
