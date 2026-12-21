class_name ReelValidator
extends RefCounted
## リール配列の検査。リール改造（Phase 2）で配列を変えるときは、確定前に必ず通す。
## ボーナス役が物理的に揃えられない配列や、未成立のボーナスを蹴飛ばせない配列を見つける。


## ボーナス絵柄 symbol を、どこかの有効ラインに揃えられるか（全リールに 1 つ以上あれば、押し方しだいで揃う）。
static func formable(config: SlotConfig, symbol: StringName) -> bool:
	for strip in config.strips:
		if not strip.symbols.has(symbol):
			return false
	return not config.paylines.is_empty()


## 問題の一覧（空なら問題なし）。
## - 揃えられないボーナス絵柄
## - フラグなしで押したとき、どの滑りでもボーナスが揃ってしまう押し位置（蹴飛ばし不能）。全押し位置・全押し順を調べる。
static func problems(config: SlotConfig, rules: GameRules, check_kick: bool = true) -> PackedStringArray:
	var out := PackedStringArray()
	for b in rules.bonus_symbols:
		if not formable(config, b):
			out.append("ボーナス %s がどれかのリールに無く、揃えられない" % b)
	if check_kick and config.strips.size() == 3:
		var leaks := count_leaks(config, rules, &"")
		if leaks > 0:
			out.append("内部成立なしでボーナスが揃ってしまう押し位置が %d 通りある" % leaks)
	return out


## flag の状態で全押し位置 × 全押し順を止め、flag 以外のボーナスが揃った回数を数える（3 リール用）。
static func count_leaks(config: SlotConfig, rules: GameRules, flag: StringName) -> int:
	var leaks := 0
	var lens := [config.strips[0].length(), config.strips[1].length(), config.strips[2].length()]
	var orders := [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
	# 枝刈り: 押し位置から滑りの範囲内で窓（上・中・下段）に見えうるボーナス絵柄の集合。
	# 3 本の集合に共通の絵柄が無い押し位置の組は、どう滑ってもボーナスが揃わないので調べない（結果は全数と同じ）。
	var masks := []
	for r in 3:
		masks.append(_reachable_bonus_masks(config, rules, r, flag))
	for a in lens[0]:
		if masks[0][a] == 0:
			continue
		for b in lens[1]:
			if masks[0][a] & masks[1][b] == 0:
				continue
			for c in lens[2]:
				if masks[0][a] & masks[1][b] & masks[2][c] == 0:
					continue
				var bases := [a, b, c]
				for order: Array in orders:
					var stopped := {}
					for reel: int in order:
						var slip := ReelControl.choose_slip(config, rules, stopped, reel, bases[reel], flag)
						stopped[reel] = posmod(bases[reel] + slip, lens[reel])
					var idx := PackedInt32Array([stopped[0], stopped[1], stopped[2]])
					for w in LineJudge.evaluate(config, rules, idx):
						if rules.is_bonus(w.symbol) and w.symbol != flag:
							leaks += 1
	return leaks


## リール reel の押し位置ごとに、滑り 0〜max_slip のどこかで窓に見えうるボーナス絵柄（flag 以外）のビット集合。
static func _reachable_bonus_masks(config: SlotConfig, rules: GameRules, reel: int, flag: StringName) -> PackedInt32Array:
	var strip: ReelStrip = config.strips[reel]
	var n := strip.length()
	var out := PackedInt32Array()
	out.resize(n)
	for base in n:
		var m := 0
		for slip in config.max_slip + 1:
			for row in [-1, 0, 1]:
				var s := strip.symbol_at(base + slip - row)
				var bi := rules.bonus_symbols.find(s)
				if bi >= 0 and s != flag:
					m |= 1 << bi
		out[base] = m
	return out
