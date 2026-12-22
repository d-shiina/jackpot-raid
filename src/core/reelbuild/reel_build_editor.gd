class_name ReelBuildEditor
extends RefCounted
## リールの改造（追加・削除・変換・複製・強化・入れ替え・エンチャント）。下書きに対して操作し、確定（commit）で本体へ反映する。
## 戦闘中は始められない。報酬・ショップ・鍛冶屋・イベントなど出どころごとに回数の上限がある（ReelBuildRules）。
## 操作の戻り値: { "ok": bool, "error": String }。失敗した操作は下書きを変えない。

const OPS: Array[StringName] = [&"add", &"remove", &"convert", &"duplicate", &"upgrade", &"swap", &"enchant"]
const REEL_NAMES: Array[String] = ["左リール", "中央リール", "右リール"]

var rules: ReelBuildRules
var game_rules: GameRules
## ライン・最大滑りの元にする設定（配列以外）。
var template: SlotConfig
var target: ReelBuild
var draft: ReelBuild
var source: StringName = &""
var ops_left: int = -1
## 蹴飛ばし検査（重い）を、いまの下書きについて済ませてあるか。ReelEditSession が別スレッドで検査したときだけ立てる。
var kick_checked: bool = false
## 行った操作の記録。[{ "op", ... }]
var history: Array[Dictionary] = []


func _init(p_rules: ReelBuildRules, p_game_rules: GameRules, p_template: SlotConfig) -> void:
	rules = p_rules
	game_rules = p_game_rules
	template = p_template


## 改造を始める。in_battle なら拒否する（戦闘中の自由な編集は禁止）。
func begin(build: ReelBuild, p_source: StringName, in_battle: bool) -> Dictionary:
	if in_battle:
		return _err("戦闘中はリールを改造できない")
	target = build
	draft = build.copy()
	source = p_source
	ops_left = int(rules.ops_by_source.get(p_source, rules.ops_per_battle_reward))
	history.clear()
	return _ok()


func is_open() -> bool:
	return draft != null


func add(reel: int, at: int, symbol: StringName) -> Dictionary:
	var e := _pre(reel)
	if not e.ok:
		return e
	if not draft.catalog.has_symbol(symbol):
		return _err("未定義の絵柄 %s" % symbol)
	if _is_bonus(symbol) and not rules.bonus_editable:
		return _err("ボーナス絵柄は通常の改造で追加できない")
	if draft.length(reel) >= rules.max_cells:
		return _err("コマ数の上限 %d" % rules.max_cells)
	var cells: Array = draft.reels[reel]
	cells.insert(clampi(at, 0, cells.size()), draft.new_cell(symbol))
	return _after(reel, {"op": &"add", "reel": reel, "at": at, "symbol": symbol})


func remove(reel: int, index: int) -> Dictionary:
	var e := _pre(reel, index)
	if not e.ok:
		return e
	if draft.length(reel) <= rules.min_cells:
		return _err("コマ数の下限 %d" % rules.min_cells)
	(draft.reels[reel] as Array).remove_at(index)
	return _after(reel, {"op": &"remove", "reel": reel, "index": index})


func convert_cell(reel: int, index: int, symbol: StringName) -> Dictionary:
	var e := _pre(reel, index)
	if not e.ok:
		return e
	if not draft.catalog.has_symbol(symbol):
		return _err("未定義の絵柄 %s" % symbol)
	if _is_bonus(symbol) and not rules.bonus_editable:
		return _err("ボーナス絵柄には変換できない")
	var c: ReelCell = draft.reels[reel][index]
	c.symbol_id = symbol
	c.upgrade_level = 0
	return _after(reel, {"op": &"convert", "reel": reel, "index": index, "symbol": symbol})


## コマ (reel, index) を複製して to_reel の at に入れる。強化値・エンチャントも写す。
func duplicate_cell(reel: int, index: int, to_reel: int, at: int) -> Dictionary:
	var e := _pre(reel, index)
	if not e.ok:
		return e
	if to_reel < 0 or to_reel >= draft.reel_count():
		return _err("リール番号が範囲外")
	if draft.length(to_reel) >= rules.max_cells:
		return _err("コマ数の上限 %d" % rules.max_cells)
	var src: ReelCell = draft.reels[reel][index]
	var c := src.copy()
	c.instance_id = draft.new_cell(&"").instance_id
	c.is_locked = false
	var cells: Array = draft.reels[to_reel]
	cells.insert(clampi(at, 0, cells.size()), c)
	return _after(to_reel, {"op": &"duplicate", "reel": reel, "index": index, "to_reel": to_reel, "at": at})


func upgrade(reel: int, index: int) -> Dictionary:
	var e := _pre(reel, index)
	if not e.ok:
		return e
	var c: ReelCell = draft.reels[reel][index]
	if c.upgrade_level >= rules.max_upgrade:
		return _err("強化の上限 +%d" % rules.max_upgrade)
	c.upgrade_level += 1
	return _after(reel, {"op": &"upgrade", "reel": reel, "index": index, "level": c.upgrade_level})


## コマ同士の位置を入れ替える（別のリールとの交換も可）。
func swap(reel_a: int, index_a: int, reel_b: int, index_b: int) -> Dictionary:
	var e := _pre(reel_a, index_a)
	if not e.ok:
		return e
	var e2 := _check_cell(reel_b, index_b)
	if not e2.ok:
		return e2
	var a: ReelCell = draft.reels[reel_a][index_a]
	draft.reels[reel_a][index_a] = draft.reels[reel_b][index_b]
	draft.reels[reel_b][index_b] = a
	var r := _after(reel_a, {"op": &"swap", "reel": reel_a, "index": index_a, "reel_b": reel_b, "index_b": index_b})
	if r.ok and reel_b != reel_a:
		var lim := _limits(reel_b)
		if not lim.ok:
			undo_last()
			return lim
	return r


func enchant(reel: int, index: int, enchant_id: StringName) -> Dictionary:
	var e := _pre(reel, index)
	if not e.ok:
		return e
	var ench: EnchantData = draft.catalog.enchants.get(enchant_id)
	if ench == null:
		return _err("未定義のエンチャント %s" % enchant_id)
	var c: ReelCell = draft.reels[reel][index]
	c.enchantment_id = enchant_id
	if ench.element != &"none":
		c.element = ench.element
	return _after(reel, {"op": &"enchant", "reel": reel, "index": index, "enchant": enchant_id})


## 直前の操作を取り消す（回数も戻す）。
func undo_last() -> void:
	if history.is_empty():
		return
	_drop_last()
	if ops_left >= 0:
		ops_left += 1


## 直前の操作を下書きから消す（下書きを作り直して残りの操作をやり直す）。回数は変えない。
func _drop_last() -> void:
	history.pop_back()
	var keep := history.duplicate()
	draft = target.copy()
	history.clear()
	var saved_ops := ops_left
	ops_left = -1
	for h: Dictionary in keep:
		_replay(h)
	ops_left = saved_ops


## 確定前の検査（ReelBuildRules の上限と、ボーナスを揃えられるか・蹴飛ばせるか）。問題の一覧を返す。
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	for r in draft.reel_count():
		var lim := _limits(r)
		if not lim.ok:
			out.append(lim.error)
	# 絵柄の並び（役の配列）が変わっていなければ（強化・エンチャントだけ）、配列の検査は要らない
	if out.is_empty() and _roles_changed():
		out.append_array(ReelValidator.problems(config_of(draft), game_rules, rules.check_kick_on_commit and not kick_checked))
	return out


func _roles_changed() -> bool:
	var a := draft.role_strips()
	var b := target.role_strips()
	if a.size() != b.size():
		return true
	for i in a.size():
		if a[i].symbols != b[i].symbols:
			return true
	return false


## 確定。問題があれば何も変えずに { ok: false, problems } を返す。
func commit() -> Dictionary:
	if draft == null:
		return _err("改造を始めていない")
	var p := problems()
	if not p.is_empty():
		return {"ok": false, "error": p[0], "problems": p}
	target.assign(draft)
	var done := history.duplicate()
	draft = null
	return {"ok": true, "error": "", "history": done}


func cancel() -> void:
	draft = null
	history.clear()


## 配列から SlotConfig を作る（ライン・速度などは template のまま）。
func config_of(build: ReelBuild) -> SlotConfig:
	var c: SlotConfig = template.duplicate()
	c.strips = build.role_strips()
	return c


func _pre(reel: int, index: int = -1, _unused: bool = false) -> Dictionary:
	if draft == null:
		return _err("改造を始めていない")
	if ops_left == 0:
		return _err("この機会の改造回数を使い切った")
	if reel < 0 or reel >= draft.reel_count():
		return _err("リール番号が範囲外")
	if index >= 0:
		var c := _check_cell(reel, index)
		if not c.ok:
			return c
	return _ok()


func _check_cell(reel: int, index: int) -> Dictionary:
	if reel < 0 or reel >= draft.reel_count() or index < 0 or index >= draft.length(reel):
		return _err("コマの位置が範囲外")
	var cell: ReelCell = draft.reels[reel][index]
	if cell.is_locked:
		return _err("固定されたコマは改造できない")
	if _is_bonus(cell.symbol_id) and not rules.bonus_editable:
		return _err("ボーナス絵柄のコマは通常の改造の対象外")
	return _ok()


## 操作のあと: 上限の検査（違反なら取り消す）、回数を減らし、記録する。
func _after(reel: int, h: Dictionary) -> Dictionary:
	kick_checked = false
	var lim := _limits(reel)
	history.append(h)
	if not lim.ok:
		_drop_last()
		return lim
	if ops_left > 0:
		ops_left -= 1
	return _ok()


## その絵柄を足せるリールが 1 本でもあるか（どこにも置けない品を報酬や店に出さないため）。
static func can_add(build: ReelBuild, p_rules: ReelBuildRules, p_game_rules: GameRules, symbol: StringName) -> bool:
	var role := build.catalog.role_of(symbol)
	var cap := mini(p_rules.max_same_symbol, p_rules.max_wild) if role == p_game_rules.wild_symbol else p_rules.max_same_symbol
	for r in build.reel_count():
		if build.length(r) < p_rules.max_cells and int(build.role_counts(r).get(role, 0)) < cap:
			return true
	return false


## 絵柄の上限は「増やして超える」ことだけを止める。もともと超えているリール（上限を下げる前のセーブ）でも、減らす・強化するはできる。
func _limits(reel: int) -> Dictionary:
	var n := draft.length(reel)
	if n < rules.min_cells or n > rules.max_cells:
		return _err("%sのコマ数 %d が範囲外（%d〜%d）" % [REEL_NAMES[reel], n, rules.min_cells, rules.max_cells])
	var counts := draft.role_counts(reel)
	var was := target.role_counts(reel)
	for role: StringName in counts:
		if role == game_rules.blank_symbol or game_rules.is_bonus(role):
			continue
		if int(counts[role]) <= int(was.get(role, 0)):
			continue
		if role == game_rules.wild_symbol and int(counts[role]) > rules.max_wild:
			return _err("%sのワイルドが上限の %d 枚を超える" % [REEL_NAMES[reel], rules.max_wild])
		if int(counts[role]) > rules.max_same_symbol:
			var def := draft.catalog.get_symbol(role) if draft.catalog != null else null
			return _err("%sの%sが上限の %d 枚を超える" % [REEL_NAMES[reel], def.display_name if def != null else String(role), rules.max_same_symbol])
	return _ok()


func _replay(h: Dictionary) -> void:
	match h.op:
		&"add": add(h.reel, h.at, h.symbol)
		&"remove": remove(h.reel, h.index)
		&"convert": convert_cell(h.reel, h.index, h.symbol)
		&"duplicate": duplicate_cell(h.reel, h.index, h.to_reel, h.at)
		&"upgrade": upgrade(h.reel, h.index)
		&"swap": swap(h.reel, h.index, h.reel_b, h.index_b)
		&"enchant": enchant(h.reel, h.index, h.enchant)


func _is_bonus(symbol: StringName) -> bool:
	return game_rules.is_bonus(draft.catalog.role_of(symbol) if draft != null and draft.catalog != null else symbol)


func _ok() -> Dictionary:
	return {"ok": true, "error": ""}


func _err(msg: String) -> Dictionary:
	return {"ok": false, "error": msg}
