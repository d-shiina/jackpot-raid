class_name ReelControl
extends RefCounted
## リール制御（滑りコマ数の決定）。配列から毎回計算し、テーブルは持たない。
##
## 優先順位:
##   1. 内部成立していないボーナス絵柄が有効ラインに揃う位置は選ばない（蹴飛ばし）。
##      成立中のボーナスと違うボーナスも同じ。どの位置でも揃ってしまうときは、揃うライン数が最も少ない位置
##      （それでも揃ったものは SlotGame が無効にする。代替処理）。
##   2. 内部成立中のボーナスがあれば、その絵柄が有効ラインに残る位置を優先（引き込み）。中段が最優先。
##   3. 役の見込みがあるラインが多い位置を優先（最後のリールでは成立ライン数）。
##      ただし通常の絵柄の引き込みは GameRules.assist_slip コマまで。
##   4. 同じなら滑りが少ない位置（押した位置＝狙った位置への影響を最小にする）。


## stopped: { リール番号: 停止位置 }（すでに止まった、または停止が確定したリール）
## flag: 内部成立中のボーナス絵柄（&"" なら無し）。互換のため bool も受け付ける（true = 赤 7）。
## reel を base_index + 滑り で止めるときの滑りコマ数（0〜max_slip）を返す。
static func choose_slip(config: SlotConfig, rules: GameRules, stopped: Dictionary, reel: int, base_index: int, flag: Variant) -> int:
	var flag_symbol: StringName = &""
	if flag is bool:
		flag_symbol = rules.jackpot_symbol if flag else &""
	else:
		flag_symbol = flag
	var total := config.strips.size()
	var is_last := stopped.size() == total - 1
	var best_slip := -1
	var best_score := -1
	var fallback_slip := 0
	var fallback_bad := 1 << 30
	for slip in config.max_slip + 1:
		var index := base_index + slip
		var flag_lines := 0
		var live_lines := 0
		var bad_lines := 0
		for line in config.paylines:
			var syms := []
			for r: int in stopped:
				syms.append(LineJudge.symbol_on_line(config, line, r, stopped[r]))
			syms.append(LineJudge.symbol_on_line(config, line, reel, index))
			var m := LineJudge.match_symbol(syms, rules)
			if m == &"":
				continue
			if rules.is_bonus(m):
				if m == flag_symbol:
					if rules.bonus_pull_slip < 0 or slip <= rules.bonus_pull_slip:
						flag_lines += 1
				elif is_last:
					bad_lines += 1
				# 未成立のボーナスが途中まで揃うのは構わない（最後のリールで必ず外す）
			elif slip <= rules.assist_slip:
				# 通常の絵柄を引き込むのは assist_slip コマまで。それより遠くは自分で狙う
				live_lines += 1
		if bad_lines > 0:
			if bad_lines < fallback_bad:
				fallback_bad = bad_lines
				fallback_slip = slip
			continue
		var score := flag_lines * 100 + live_lines
		# 成立中のボーナス絵柄は中段へ引き込むのを最優先にする（どのリールからも次が届きやすい位置にそろえる）
		if flag_lines > 0 and config.strips[reel].symbol_at(index) == flag_symbol:
			score += 1000
		if score > best_score:
			best_score = score
			best_slip = slip
	# どの位置でも未成立のボーナスが揃ってしまう配列（リール改造で起こりうる）。揃うライン数が最も少ない位置にする。
	return best_slip if best_slip >= 0 else fallback_slip
