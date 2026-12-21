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
	for a in lens[0]:
		for b in lens[1]:
			for c in lens[2]:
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
