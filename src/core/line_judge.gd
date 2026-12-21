class_name LineJudge
extends RefCounted
## 有効ラインの役判定。ノードにも乱数にも依存しない。
##
## 判定は3段階（SLOT_SPEC 4.5 章）。Phase 2 のレリックは各段階へ差し込む:
##   1. 盤面の変換（いまは何もしない）
##   2. 一致の判定（match_symbol）
##   3. 倍率の計算（Battle 側）


## 1本のライン上の絵柄 syms が役になっていれば、その絵柄ID。なっていなければ &""。
## ワイルドは他の絵柄の代わりになる（大当たり絵柄とブランクを除く）。ワイルドだけならワイルドの役。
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
	if found == rules.jackpot_symbol:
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
			wins.append({"line": li, "symbol": m})
	return wins
