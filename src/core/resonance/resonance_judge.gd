class_name ResonanceJudge
extends RefCounted
## 縦役（共鳴）と複合役の判定。乱数・ノード・時刻に依存しない。
## 有効ライン（LineJudge）・内部抽選・滑り制御とは独立していて、止まったあとの盤面を読むだけ。
## レリックによる横役の成立条件の変更（ワイルド扱いなど）は、縦役には効かない。


## 縦 3 マスの絵柄（上から順）が共鳴になっていれば、その絵柄。なっていなければ &""。
static func match_vertical(syms: Array, rules: GameRules, res: ResonanceRules) -> StringName:
	var wilds := syms.count(rules.wild_symbol)
	if syms.has(rules.blank_symbol):
		return &""
	if wilds > res.vertical_max_wild:
		return rules.wild_symbol
	var found: StringName = &""
	for s: StringName in syms:
		if s == rules.wild_symbol:
			continue
		if found != &"" and found != s:
			return &""
		found = s
	return &"" if wilds > 0 and rules.is_bonus(found) else found


## リール reel が index で止まったときの縦役。
static func vertical_at(strip: ReelStrip, index: int, rules: GameRules, res: ResonanceRules) -> StringName:
	return match_vertical([strip.symbol_at(index + 1), strip.symbol_at(index), strip.symbol_at(index - 1)], rules, res)


## 縦役になる停止位置の一覧 [{ index, symbol }]。末尾と先頭をまたぐ並びも含む。
static func spots(strip: ReelStrip, rules: GameRules, res: ResonanceRules) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in strip.length():
		var s := vertical_at(strip, i, rules, res)
		if s != &"":
			out.append({"index": i, "symbol": s})
	return out


## 全リール停止後の判定。wins は LineJudge の結果（無効になったボーナスは除いたもの）。
## 戻り値: { verticals: [{ reel, symbol }], formations: [{ id, label, symbol, percent, lines, mask }], full: 9 マスそろった絵柄（&"" なら無し） }
static func evaluate(config: SlotConfig, rules: GameRules, res: ResonanceRules, indices: PackedInt32Array, wins: Array[Dictionary]) -> Dictionary:
	var verticals: Array[Dictionary] = []
	if not res.enabled:
		return {"verticals": verticals, "formations": [] as Array[Dictionary], "full": &""}
	var masks := {}
	var counts := {}
	for w in wins:
		masks[w.symbol] = int(masks.get(w.symbol, 0)) | ResonanceRules.line_bit(config.paylines[w.line])
		counts[w.symbol] = int(counts.get(w.symbol, 0)) + 1
	for r in indices.size():
		var s := vertical_at(config.strips[r], indices[r], rules, res)
		if s == &"":
			continue
		verticals.append({"reel": r, "symbol": s})
		masks[s] = int(masks.get(s, 0)) | (ResonanceRules.VERTICAL << r)
		counts[s] = int(counts.get(s, 0)) + 1
	var full := _full_symbol(config, rules, res, indices)
	if full != &"" and not masks.has(full):
		full = &""   # 内部成立していないボーナスの 9 マス
	var formations: Array[Dictionary] = []
	for s: StringName in masks:
		if full != &"" and s != full:
			continue   # FULL BOARD のときは専用の報酬だけ。ワイルドだけのライン・縦役は数えない
		var f := res.formation_for(masks[s], counts[s], s == full)
		if f != null:
			formations.append({"id": f.id, "label": f.label, "symbol": s, "percent": f.percent, "lines": counts[s], "mask": masks[s]})
	return {"verticals": verticals, "formations": formations, "full": full}


static func _full_symbol(config: SlotConfig, rules: GameRules, res: ResonanceRules, indices: PackedInt32Array) -> StringName:
	var found: StringName = &""
	var wilds := 0
	for r in indices.size():
		for row in [-1, 0, 1]:
			var s := config.strips[r].symbol_at(indices[r] - row)
			if s == rules.blank_symbol:
				return &""
			if s == rules.wild_symbol:
				wilds += 1
			elif found == &"":
				found = s
			elif found != s:
				return &""
	return &"" if wilds > res.full_max_wild or (wilds > 0 and rules.is_bonus(found)) else found


## 共鳴の攻撃・ブロックの量。威力 × 割合 × 強さ（PERFECT・レリック）× 複合役 を 1 回だけ切り上げる。
static func amount(power: int, percent: int, strength: int, formation: int) -> int:
	return (power * percent * strength * formation / 100 + 9999) / 10000
