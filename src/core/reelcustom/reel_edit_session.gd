class_name ReelEditSession
extends RefCounted
## リール編集 1 回ぶんの下書き（配置・元に戻す・やり直す・確定）。確定するまで本物のリールは変わらない。
## 中身は ReelBuildEditor。offer は RunState の改造待ち { op, arg, label, ... }。op が &"free" なら追加・削除・交換を自由に行える（デバッグ用）。

signal changed

var game: SlotGame
var run: RunState
var offer: Dictionary = {}
var editor: ReelBuildEditor
## 編集前の構成（比較用。書き換えない）。
var before: ReelBuild
var _redo: Array[Dictionary] = []
var _checked_key: int = 0
var _checked: PackedStringArray = PackedStringArray()
var _check_task: int = -1
var _check_job: CheckJob


class CheckJob extends RefCounted:
	var config: SlotConfig
	var rules: GameRules
	var key: int
	var result := PackedStringArray()

	func work() -> void:
		result = ReelValidator.problems(config, rules, true)


## 始める。始められなければ null。
static func open(p_game: SlotGame, p_offer: Dictionary, p_run: RunState = null) -> ReelEditSession:
	var s := ReelEditSession.new()
	s.game = p_game
	s.run = p_run
	s.offer = p_offer
	if p_run != null:
		p_game.outside_battle = true
	s.editor = p_game.begin_reel_edit(StringName(p_offer.get("source", &"debug")))
	if s.editor == null:
		return null
	if not s.is_free():
		s.editor.rare = bool(p_offer.get("rare", false))
		if s.op() != &"arrange":
			s.editor.ops_left = 1   # 改造の品 1 つにつき 1 か所
	s.before = p_game.build.copy()
	return s


func is_free() -> bool:
	return op() == &"free"


## 整備所の並べ替えか（コマの入れ替えだけを、決まった回数まで）。
func is_arranging() -> bool:
	return op() == &"arrange"


## 並べ替えの代金（つながりが増えたぶんだけ）。
func arrange_cost() -> int:
	return RunState.arrange_cost(game, before, editor.draft)


## 自動の並べ替え。払えるゴールドの中で、よくなる手だけを順に打つ。打った手の数を返す（1 手ずつ元に戻せる）。
func auto_arrange(mode: StringName) -> int:
	var n := 0
	while editor.ops_left != 0 and n < 64:
		var m := AutoPlacer.next_swap(game, editor.draft, mode, _bond_room())
		if m.is_empty() or not editor.swap(m.reel, m.index, m.reel, m.index_b).ok:
			break
		n += 1
	if n > 0:
		_redo.clear()
		changed.emit()
	return n


## 手持ちのゴールドで、つながりをあといくつ増やせるか。
func _bond_room() -> int:
	if run == null:
		return 1 << 30
	return run.gold / maxi(game.build_rules.workshop_bond_price, 1) - (AutoPlacer.bonds_of(game, editor.draft) - AutoPlacer.bonds_of(game, before))


func op() -> StringName:
	return StringName(offer.get("op", &""))


func symbol() -> StringName:
	return arg() if op() in [&"add", &"convert", &"evolve"] else &""


func arg() -> StringName:
	return StringName(offer.get("arg", &""))


func draft() -> ReelBuild:
	return editor.draft


func remaining() -> int:
	return editor.ops_left


func can_place() -> bool:
	return editor.ops_left != 0


func is_changed() -> bool:
	return not editor.history.is_empty()


## 操作 1 つを下書きに施す。target: 追加は { reel, at }、ほかは { reel, index }（交換は reel_b, index_b も）。
func place(target: Dictionary, p_op: StringName = &"", p_arg: StringName = &"") -> Dictionary:
	var o := p_op if p_op != &"" else op()
	var a := p_arg if p_arg != &"" else arg()
	var r := apply_op(editor, o, a, target)
	if r.ok:
		_redo.clear()
		changed.emit()
	return r


func undo() -> bool:
	if editor.history.is_empty():
		return false
	_redo.append(editor.history.back())
	editor.undo_last()
	changed.emit()
	return true


func redo() -> bool:
	if _redo.is_empty() or editor.ops_left == 0:
		return false
	var h: Dictionary = _redo.pop_back()
	var n := editor.history.size()
	editor._replay(h)
	changed.emit()
	return editor.history.size() > n


func can_undo() -> bool:
	return not editor.history.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty() and editor.ops_left != 0


## 仮に施した下書きを返す（この下書きは変えない）。{ ok, error, build }
func preview(target: Dictionary, p_op: StringName = &"", p_arg: StringName = &"") -> Dictionary:
	var ed := ReelBuildEditor.new(editor.rules, editor.game_rules, editor.template)
	ed.begin(editor.draft, &"debug", false)
	ed.ops_left = -1
	ed.rare = editor.rare
	ed.spread = editor.spread
	var r := apply_op(ed, p_op if p_op != &"" else op(), p_arg if p_arg != &"" else arg(), target)
	return {"ok": r.ok, "error": r.error, "build": ed.draft}


static func apply_op(ed: ReelBuildEditor, o: StringName, arg: StringName, target: Dictionary) -> Dictionary:
	var reel := int(target.get("reel", 0))
	var index := int(target.get("index", 0))
	match o:
		&"add":
			return ed.add(reel, int(target.get("at", index)), arg)
		&"remove":
			return ed.remove(reel, index)
		&"upgrade":
			return ed.upgrade(reel, index)
		&"enchant":
			return ed.enchant(reel, index, arg)
		&"convert":
			return ed.convert_cell(reel, index, arg)
		&"duplicate":
			return ed.duplicate_cell(reel, index, reel, index + 1)
		&"swap":
			return ed.swap(reel, index, int(target.get("reel_b", reel)), int(target.get("index_b", index)))
		&"align":
			return ed.align(reel, index)
		&"transplant":
			return ed.transplant(int(target.get("from_reel", -1)), int(target.get("from_index", -1)), reel, int(target.get("at", 0)))
		&"take":
			return ed.take(reel, index)
		&"engrave":
			return ed.engrave(reel, index)
		&"gild":
			return ed.gild(reel, index)
		&"evolve":
			return ed.evolve(reel, index, arg)
	return {"ok": false, "error": "知らない操作"}


# ---------------------------------------------------------------- 配列の検査（ReelValidator。数秒かかるので別スレッド）

## いまの下書きの検査の状態。&"ok" / &"checking" / &"bad"（problems() に理由）。毎フレーム呼んでよい。
func check_state() -> StringName:
	if not editor._roles_changed():
		return &"ok"
	var key := _roles_key()
	if _check_task >= 0 and WorkerThreadPool.is_task_completed(_check_task):
		WorkerThreadPool.wait_for_task_completion(_check_task)
		_check_task = -1
		_checked_key = _check_job.key
		_checked = _check_job.result
	if _checked_key == key:
		return &"ok" if _checked.is_empty() else &"bad"
	if _check_task < 0:
		_check_job = CheckJob.new()
		_check_job.config = editor.config_of(editor.draft)
		_check_job.rules = editor.game_rules
		_check_job.key = key
		_check_task = WorkerThreadPool.add_task(_check_job.work)
	return &"checking"


func problems() -> PackedStringArray:
	return _checked


func _roles_key() -> int:
	return hash(editor.draft.role_strips().map(func(s: ReelStrip) -> Array: return s.symbols))


## 確定。ラン中は RunState を通す（改造待ちと合う操作だけを受け付ける）。検査がまだなら、ここで待たずに断る。
func commit() -> Dictionary:
	if not is_changed():
		return {"ok": false, "error": "まだ何も変えていない"}
	match check_state():
		&"checking":
			return {"ok": false, "error": "配列を検査しています"}
		&"bad":
			return {"ok": false, "error": _checked[0], "problems": _checked}
	# 同じ配列をいま検査したばかりなので、確定時の重い検査（蹴飛ばし）だけ省く。上限と「揃えられるか」は確定時にも見る
	editor.kick_checked = true
	return run.commit_reel_editor(game, editor) if run != null and not is_free() else game.commit_reel_edit(editor)


## 閉じる（計算中の検査を待つ）。
func close() -> void:
	if _check_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_check_task)
		_check_task = -1
	if editor != null and editor.draft != null:
		editor.cancel()
