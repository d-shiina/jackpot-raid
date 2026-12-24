class_name FateLogic
extends RefCounted
## 時間干渉のための盤面の調べもの（リーチ・逆転先）。状態を持たない関数だけ。


## 止まっているリール（stopped: { リール: 停止位置 }）が、残りのリールを待つボーナス絵柄のリーチを作っているライン。
## 戻り値: [{ symbol, line }]。ワイルドはボーナスの代わりにならない（LineJudge と同じ）。
static func reaches(config: SlotConfig, rules: GameRules, stopped: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if stopped.size() != config.strips.size() - 1:
		return out
	for li in config.paylines.size():
		var line: Payline = config.paylines[li]
		var sym: StringName = &""
		var ok := true
		for r: int in stopped:
			var s := LineJudge.symbol_on_line(config, line, r, stopped[r])
			if not rules.is_bonus(s) or (sym != &"" and s != sym):
				ok = false
				break
			sym = s
		if ok and sym != &"":
			out.append({"symbol": sym, "line": li})
	return out


## リーチになっているボーナス絵柄（重複なし、見つかった順）。
static func reach_symbols(config: SlotConfig, rules: GameRules, stopped: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for r in reaches(config, rules, stopped):
		if not out.has(r.symbol):
			out.append(r.symbol)
	return out


## 運命逆転の行き先。reel を逆回転（位置を減らす向き）で何コマ戻せば flag が有効ラインに揃うか。
## ほかのボーナス（未成立）が揃う位置は選ばない。max_koma の範囲に無ければ -1。戻り値は新しい停止位置。
static func reversal_index(config: SlotConfig, rules: GameRules, indices: PackedInt32Array, reel: int,
		flag: StringName, max_koma: int) -> int:
	if flag == &"":
		return -1
	var n := config.strips[reel].length()
	for k in range(1, mini(max_koma, n) + 1):
		var test := indices.duplicate()
		test[reel] = posmod(indices[reel] - k, n)
		var good := false
		var bad := false
		for w in LineJudge.evaluate(config, rules, test):
			if w.symbol == flag:
				good = true
			elif rules.is_bonus(w.symbol):
				bad = true
		if good and not bad:
			return test[reel]
	return -1
