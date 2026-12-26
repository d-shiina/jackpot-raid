class_name LineJudge
extends RefCounted
## 有効ラインの役判定。ノードにも乱数にも依存しない。
##
## 判定は3段階（SLOT_SPEC 4.5 章）。Phase 2 のレリックは各段階へ差し込む:
##   1. 盤面の変換（いまは何もしない）
##   2. 一致の判定（match_symbol）
##   3. 倍率の計算（Battle 側）


## 1本のライン上の絵柄 syms が役になっていれば、その絵柄ID。なっていなければ &""。
## ワイルドは他の絵柄の代わりになる（ボーナス絵柄とブランクを除く）。ワイルドだけならワイルドの役。
static func match_symbol(syms: Array, rules: GameRules) -> StringName:
	var found: StringName = &""
	for s: StringName in syms:
		if s == rules.blank_symbol:
			return &""
		if s == rules.wild_symbol:
			continue
		if found == &"":
			found = s
		elif found != s:
			return &""
	if found == &"":
		return rules.wild_symbol
	if rules.is_bonus(found):
		for s: StringName in syms:
			if s == rules.wild_symbol:
				return &""
	return found


## 途中まで止まった状態で、このラインにまだ役の見込みがあるか（syms は止まったリールぶんだけ）。
static func is_live(syms: Array, rules: GameRules) -> bool:
	return syms.is_empty() or match_symbol(syms, rules) != &""


## ライン line が停止位置 index のリール reel で通る絵柄。
static func symbol_on_line(config: SlotConfig, line: Payline, reel: int, index: int) -> StringName:
	var row := line.rows[reel] if reel < line.rows.size() else 0
	return config.strips[reel].symbol_at(index - row)


## 全リール停止後の判定。indices は各リールの停止位置。
## 戻り値: [{ "line": ライン番号, "symbol": 絵柄ID }] （成立したラインだけ、ライン番号順）
static func evaluate(config: SlotConfig, rules: GameRules, indices: PackedInt32Array) -> Array[Dictionary]:
	var wins: Array[Dictionary] = []
	for li in config.paylines.size():
		var syms := []
		for r in indices.size():
			syms.append(symbol_on_line(config, config.paylines[li], r, indices[r]))
		var m := match_symbol(syms, rules)
		if m != &"":
			wins.append(_win(li, m, syms.count(rules.wild_symbol)))
	return wins


## 成立したライン 1 本。ワイルドを 2 枚以上使ったラインには "wilds"（枚数）を付ける。
static func _win(li: int, symbol: StringName, wilds: int) -> Dictionary:
	return {"line": li, "symbol": symbol, "wilds": wilds} if wilds >= 2 else {"line": li, "symbol": symbol}


## 同時成立の倍率に数えるライン数（D-112・D-128）。ワイルドだけのラインは、役としては成立するが、本数には数えない
## （GameRules.line_bonus_max_wild）。数えると、絵柄を狙わなくても大きい倍率がつく。
static func bonus_lines(wins: Array[Dictionary], rules: GameRules) -> int:
	if wins.is_empty():
		return 0
	return maxi(wins.filter(func(w: Dictionary) -> bool: return int(w.get("wilds", 0)) <= rules.line_bonus_max_wild).size(), 1)


## レリックで成立条件を変えた判定（BattleModifiers.judge_mods()）。mods が空なら evaluate と同じ。
## mods: { min_match: 2, extra_wild: [絵柄...], center_wild: true, copy_left_to_right: true }
## レリックで新たに成立したラインには "relic": true を付ける（ボーナス役には効かない）。
static func evaluate_with(config: SlotConfig, rules: GameRules, indices: PackedInt32Array, mods: Dictionary) -> Array[Dictionary]:
	if mods.is_empty():
		return evaluate(config, rules, indices)
	var wins: Array[Dictionary] = []
	var extra: Array = mods.get("extra_wild", [])
	var min_match: int = int(mods.get("min_match", 3))
	for li in config.paylines.size():
		var line: Payline = config.paylines[li]
		var syms := []
		var wilds := 0   # リールに置かれたワイルドだけ（レリックでワイルド扱いになった絵柄は含めない）
		for r in indices.size():
			var src_reel := 0 if (r == indices.size() - 1 and mods.get("copy_left_to_right", false)) else r
			var row := line.rows[r] if r < line.rows.size() else 0
			var s: StringName = config.strips[src_reel].symbol_at(indices[src_reel] - row)
			wilds += int(s == rules.wild_symbol)
			# 中央リールの中段は万能（ボーナス絵柄はそのまま）
			if mods.get("center_wild", false) and r == 1 and row == 0 and not rules.is_bonus(s):
				s = rules.wild_symbol
			syms.append(s)
		var m := match_symbol(syms, rules)
		var by_relic := false
		if m == &"" and not extra.is_empty():
			var replaced := []
			for s: StringName in syms:
				replaced.append(rules.wild_symbol if extra.has(s) else s)
			m = match_symbol(replaced, rules)
			by_relic = m != &""
		if m == &"" and min_match < 3:
			m = _match_partial(syms, rules, extra, min_match)
			by_relic = m != &""
		if m != &"":
			if by_relic and rules.is_bonus(m):
				continue
			var w := _win(li, m, wilds)
			if by_relic or syms != _raw_line(config, line, indices):
				w["relic"] = true
			wins.append(w)
	return wins


static func _raw_line(config: SlotConfig, line: Payline, indices: PackedInt32Array) -> Array:
	var out := []
	for r in indices.size():
		out.append(symbol_on_line(config, line, r, indices[r]))
	return out


## 3 つのうち need 個（ワイルドを含む）が同じ通常絵柄なら、その絵柄。ボーナス絵柄・ブランクは数えない。
static func _match_partial(syms: Array, rules: GameRules, extra: Array, need: int) -> StringName:
	var wilds := 0
	var counts := {}
	var order: Array[StringName] = []
	for s: StringName in syms:
		if s == rules.wild_symbol or extra.has(s):
			wilds += 1
		elif s != rules.blank_symbol and not rules.is_bonus(s):
			if not counts.has(s):
				order.append(s)
			counts[s] = int(counts.get(s, 0)) + 1
	var best: StringName = &""
	var best_n := 0
	for s in order:
		if int(counts[s]) > best_n:
			best = s
			best_n = int(counts[s])
	if best != &"" and best_n + wilds >= need:
		return best
	if best == &"" and wilds >= need:
		return rules.wild_symbol
	return &""
