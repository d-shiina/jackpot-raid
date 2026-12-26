class_name ReelBuildEditor
extends RefCounted
## リールの改造（追加・削除・変換・複製・強化・入れ替え・エンチャント）。下書きに対して操作し、確定（commit）で本体へ反映する。
## 戦闘中は始められない。報酬・ショップ・鍛冶屋・イベントなど出どころごとに回数の上限がある（ReelBuildRules）。
## 操作の戻り値: { "ok": bool, "error": String }。失敗した操作は下書きを変えない。

const OPS: Array[StringName] = [&"add", &"remove", &"convert", &"duplicate", &"upgrade", &"swap", &"enchant", &"align", &"transplant", &"engrave", &"gild", &"evolve"]
## ボーナス絵柄も動かせる操作（枚数の上限は ReelBuildRules.rare_bonus_cap）。
const RARE_MOVES: Array[StringName] = [&"duplicate", &"align", &"transplant"]
const REEL_NAMES: Array[String] = ["左リール", "中央リール", "右リール"]

var rules: ReelBuildRules
var game_rules: GameRules
## ライン・最大滑りの元にする設定（配列以外）。
var template: SlotConfig
var target: ReelBuild
var draft: ReelBuild
var source: StringName = &""
var ops_left: int = -1
## 複製でボーナス絵柄を扱ってよいか（レア改造のときだけ真）。
var rare: bool = false
## 蹴飛ばし検査（重い）を、いまの下書きについて済ませてあるか。ReelEditSession が別スレッドで検査したときだけ立てる。
var kick_checked: bool = false
## 追加と強化を 3 本のリールへまとめて施すか（D-113）。選んだ場所と同じ置き方・同じ絵柄を、ほかの 2 本にも 1 コマずつ。
var spread: bool = false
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
	spread = rules.spread_ops and source != &"debug"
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
	at = clampi(at, 0, cells.size())
	cells.insert(at, draft.new_cell(symbol))
	if spreads(symbol):
		var near := _touches(reel, at)
		for r in draft.reel_count():
			if r != reel and has_room(r, symbol):
				(draft.reels[r] as Array).insert(_spread_at(r, symbol, near), draft.new_cell(symbol))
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
	var e := _pre(reel, index, rare)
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
	c.seal = 0   # 共鳴刻印は写さない（3 コマで 1 組のため）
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
	if spread:
		for r in draft.reel_count():
			var other := _spread_upgrade(r, draft.catalog.role_of(c.symbol_id)) if r != reel else null
			if other != null:
				other.upgrade_level += 1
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


## 整列: 同じ役の絵柄を、選んだコマのとなりへ最大 3 個まで集める。総数は変わらない。近いものから寄せる。
func align(reel: int, index: int) -> Dictionary:
	var e := _pre(reel, index, true)
	if not e.ok:
		return e
	var cells: Array = draft.reels[reel]
	var n := cells.size()
	var picked: ReelCell = cells[index]
	var role := draft.catalog.role_of(picked.symbol_id)
	if role == game_rules.blank_symbol:
		return _err("ブランクは整列できない")
	var run := 1
	while run < n and draft.catalog.role_of(draft.cell_at(reel, index + run).symbol_id) == role:
		run += 1
	var down := 1
	while down < n and draft.catalog.role_of(draft.cell_at(reel, index - down).symbol_id) == role:
		down += 1
	if run + down - 1 >= 3:
		return _err("もう 3 つ以上並んでいる")
	var others: Array = []
	for i in n:
		if i != index and draft.catalog.role_of((cells[i] as ReelCell).symbol_id) == role and not (cells[i] as ReelCell).is_locked:
			others.append({"d": mini(posmod(i - index, n), posmod(index - i, n)), "i": i, "cell": cells[i]})
	if others.is_empty():
		return _err("寄せる同じ絵柄がない")
	others.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.d < b.d or (a.d == b.d and a.i < b.i))
	var moved := others.slice(0, 2)
	for m: Dictionary in moved:
		cells.erase(m.cell)
	var at := cells.find(picked)
	for k in moved.size():
		cells.insert(at + 1 if k == 0 else at, moved[k].cell)   # 1 つ目は上、2 つ目は下へ。選んだコマが中央になる
	return _after(reel, {"op": &"align", "reel": reel, "index": index})


## 移植: コマを別のリールへ移す。強化・刻印も一緒に移る。at は移す先の挿入位置。
func transplant(from_reel: int, from_index: int, reel: int, at: int) -> Dictionary:
	var e := _pre(from_reel, from_index, true)
	if not e.ok:
		return e
	if reel < 0 or reel >= draft.reel_count() or reel == from_reel:
		return _err("別のリールを選ぶ")
	if draft.length(from_reel) <= rules.min_cells:
		return _err("コマ数の下限 %d" % rules.min_cells)
	if draft.length(reel) >= rules.max_cells:
		return _err("コマ数の上限 %d" % rules.max_cells)
	if _last_bonus(from_reel, from_index):
		return _err(LAST_BONUS)
	var c: ReelCell = draft.reels[from_reel][from_index]
	(draft.reels[from_reel] as Array).remove_at(from_index)
	var cells: Array = draft.reels[reel]
	cells.insert(clampi(at, 0, cells.size()), c)
	return _after(reel, {"op": &"transplant", "from_reel": from_reel, "from_index": from_index, "reel": reel, "at": at})


const LAST_BONUS := "このリールで最後のボーナス絵柄なので、抜くと大当たりが揃わなくなる"


## 絵柄 symbol を足すとき、ほかの 2 本にも 1 コマずつ入るか。ワイルドは選んだリールにだけ入る（D-128）。
func spreads(symbol: StringName) -> bool:
	return spread and draft.catalog.role_of(symbol) != game_rules.wild_symbol


## リール reel に、絵柄 symbol をもう 1 枚入れられるか。
func has_room(reel: int, symbol: StringName) -> bool:
	var role := draft.catalog.role_of(symbol)
	var cap := rules.max_same_symbol
	if role == game_rules.wild_symbol:
		cap = rules.wild_cap(reel)
	elif game_rules.is_bonus(role):
		cap = rules.rare_bonus_cap
	elif role == game_rules.blank_symbol:
		cap = rules.max_cells
	return draft.length(reel) < rules.max_cells and int(draft.role_counts(reel).get(role, 0)) < cap


func _last_bonus(reel: int, index: int) -> bool:
	var role := draft.catalog.role_of(draft.cell_at(reel, index).symbol_id)
	return game_rules.is_bonus(role) and int(draft.role_counts(reel).get(role, 0)) <= 1


## リール reel の番号 at のコマが、同じ役の絵柄と隣り合っているか。
func _touches(reel: int, at: int) -> bool:
	var role := draft.catalog.role_of(draft.cell_at(reel, at).symbol_id)
	return [at - 1, at + 1].any(func(i: int) -> bool: return draft.catalog.role_of(draft.cell_at(reel, i).symbol_id) == role)


## まとめて足すときの、ほかのリールでの場所。near なら同じ絵柄の隣（長く続くところ）、そうでなければ同じ絵柄からいちばん遠いところ。
func _spread_at(reel: int, symbol: StringName, near: bool) -> int:
	var role := draft.catalog.role_of(symbol)
	var n := draft.length(reel)
	var best := 0
	var best_score := -(1 << 30)
	for at in n:
		# at - 1 と at の間に入る。前後に同じ絵柄が続く数と、いちばん近い同じ絵柄までの距離
		var run := 0
		for dir: int in [-1, 1]:
			var i := at - 1 if dir < 0 else at
			while run < n and draft.catalog.role_of(draft.cell_at(reel, i).symbol_id) == role:
				run += 1
				i += dir
		var gap := n
		for d in n:
			if draft.catalog.role_of(draft.cell_at(reel, at + d).symbol_id) == role or draft.catalog.role_of(draft.cell_at(reel, at - 1 - d).symbol_id) == role:
				gap = d
				break
		# 共鳴刻印の 3 マスの間には割り込まない
		var seal := draft.cell_at(reel, at).seal
		var split := seal > 0 and seal == draft.cell_at(reel, at - 1).seal
		var score := (run if near else gap) - (1000 if split else 0)
		if score > best_score:
			best_score = score
			best = at
	return best


## まとめて強化するときの、ほかのリールのコマ。同じ役で、強化がいちばん少ないもの。無ければ null。
func _spread_upgrade(reel: int, role: StringName) -> ReelCell:
	var best: ReelCell = null
	for c: ReelCell in draft.reels[reel]:
		if draft.catalog.role_of(c.symbol_id) == role and not c.is_locked and c.upgrade_level < rules.max_upgrade and (best == null or c.upgrade_level < best.upgrade_level):
			best = c
	return best


## 移植の 1 段目（コマを抜いた姿）を調べるためだけの操作。履歴に残しても RunState は受け付けない。
func take(reel: int, index: int) -> Dictionary:
	var e := _pre(reel, index, true)
	if not e.ok:
		return e
	if draft.length(reel) <= rules.min_cells:
		return _err("コマ数の下限 %d" % rules.min_cells)
	if _last_bonus(reel, index):
		return _err(LAST_BONUS)
	var id := draft.cell_at(reel, index).symbol_id
	if not range(draft.reel_count()).any(func(r: int) -> bool: return r != reel and has_room(r, id)):
		return _err("ほかのリールには、もう入らない（枚数の上限）")
	(draft.reels[reel] as Array).remove_at(index)
	return _after(reel, {"op": &"take", "reel": reel, "index": index})


## 共鳴刻印: 選んだコマを中央とする連続 3 マスに刻む。その 3 マスの縦役（共鳴）が強まる。間にコマが入ると効かなくなる。
func engrave(reel: int, index: int) -> Dictionary:
	var e := _pre(reel, index, true)
	if not e.ok:
		return e
	var strip: ReelStrip = draft.role_strips()[reel]
	if ResonanceJudge.vertical_at(strip, index, game_rules, preload("res://data/resonance.tres")) == &"":
		return _err("共鳴が成立する 3 マスの中央を選ぶ")
	var trio: Array[ReelCell] = [draft.cell_at(reel, index - 1), draft.cell_at(reel, index), draft.cell_at(reel, index + 1)]
	if trio.any(func(c: ReelCell) -> bool: return c.seal > 0):
		return _err("もう共鳴刻印がある")
	var id := trio[1].instance_id
	for c in trio:
		c.seal = id
	return _after(reel, {"op": &"engrave", "reel": reel, "index": index})


## 黄金化: コマが役か共鳴に含まれると、効果とゴールドが増える。
func gild(reel: int, index: int) -> Dictionary:
	var e := _pre(reel, index, true)
	if not e.ok:
		return e
	var c: ReelCell = draft.reels[reel][index]
	if c.golden:
		return _err("もう黄金になっている")
	if draft.catalog.role_of(c.symbol_id) == game_rules.blank_symbol:
		return _err("ブランクを黄金にしても効果がない")
	c.golden = true
	return _after(reel, {"op": &"gild", "reel": reel, "index": index})


## 進化: 選んだコマと、同じリールの同じ絵柄のうち近いものを、進化先の絵柄に変える（ReelBuildRules.evolve_cells 個まで）。
## 役としては元の絵柄のままなので、枚数・並び・抽選・滑りは変わらない。強化・刻印・黄金化は引き継ぐ。
func evolve(reel: int, index: int, symbol: StringName) -> Dictionary:
	var e := _pre(reel, index)
	if not e.ok:
		return e
	var def := draft.catalog.get_symbol(symbol)
	if def == null or def.evolves_from == &"":
		return _err("進化先ではない絵柄 %s" % symbol)
	var cells: Array = draft.reels[reel]
	var picked: ReelCell = cells[index]
	if picked.symbol_id != def.evolves_from:
		return _err("「%s」のコマを選ぶ" % draft.catalog.get_symbol(def.evolves_from).display_name)
	for c in evolve_targets(draft, reel, index, rules.evolve_cells):
		c.symbol_id = symbol
	return _after(reel, {"op": &"evolve", "reel": reel, "index": index, "symbol": symbol})


## いっしょに進化するコマ（選んだコマを先頭に、近い順）。
static func evolve_targets(build: ReelBuild, reel: int, index: int, count: int) -> Array[ReelCell]:
	var cells: Array = build.reels[reel]
	var n := cells.size()
	var id: StringName = (cells[index] as ReelCell).symbol_id
	var order := range(n).filter(func(i: int) -> bool: return (cells[i] as ReelCell).symbol_id == id and (i == index or not (cells[i] as ReelCell).is_locked))
	var far := func(i: int) -> int: return mini(posmod(i - index, n), posmod(index - i, n))
	order.sort_custom(func(a: int, b: int) -> bool: return [far.call(a), a] < [far.call(b), b])
	var out: Array[ReelCell] = []
	for i: int in order.slice(0, count):
		out.append(cells[i])
	return out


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


func _pre(reel: int, index: int = -1, allow_bonus: bool = false) -> Dictionary:
	if draft == null:
		return _err("改造を始めていない")
	if ops_left == 0:
		return _err("この機会の改造回数を使い切った")
	if reel < 0 or reel >= draft.reel_count():
		return _err("リール番号が範囲外")
	if index >= 0:
		var c := _check_cell(reel, index, allow_bonus)
		if not c.ok:
			return c
	return _ok()


func _check_cell(reel: int, index: int, allow_bonus: bool = false) -> Dictionary:
	if reel < 0 or reel >= draft.reel_count() or index < 0 or index >= draft.length(reel):
		return _err("コマの位置が範囲外")
	var cell: ReelCell = draft.reels[reel][index]
	if cell.is_locked:
		return _err("固定されたコマは改造できない")
	if _is_bonus(cell.symbol_id) and not rules.bonus_editable and not allow_bonus:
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
	for r in build.reel_count():
		var cap := p_rules.wild_cap(r) if role == p_game_rules.wild_symbol else p_rules.max_same_symbol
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
		if role == game_rules.blank_symbol:
			continue
		if int(counts[role]) <= int(was.get(role, 0)):
			continue
		if game_rules.is_bonus(role):
			if int(counts[role]) > rules.rare_bonus_cap:
				return _err("%sのボーナス絵柄が上限の %d 枚を超える" % [REEL_NAMES[reel], rules.rare_bonus_cap])
			continue
		if role == game_rules.wild_symbol and int(counts[role]) > rules.wild_cap(reel):
			return _err("%sのワイルドが上限の %d 枚を超える" % [REEL_NAMES[reel], rules.wild_cap(reel)])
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
		&"align": align(h.reel, h.index)
		&"transplant": transplant(h.from_reel, h.from_index, h.reel, h.at)
		&"engrave": engrave(h.reel, h.index)
		&"gild": gild(h.reel, h.index)
		&"evolve": evolve(h.reel, h.index, h.symbol)


func _is_bonus(symbol: StringName) -> bool:
	return game_rules.is_bonus(draft.catalog.role_of(symbol) if draft != null and draft.catalog != null else symbol)


func _ok() -> Dictionary:
	return {"ok": true, "error": ""}


func _err(msg: String) -> Dictionary:
	return {"ok": false, "error": msg}
