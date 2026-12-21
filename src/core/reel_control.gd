class_name ReelControl
extends RefCounted
## リール制御（滑りコマ数の決定）。配列から毎回計算し、テーブルは持たない。
##
## 優先順位:
##   1. 大当たりフラグが無いのに大当たり絵柄がラインに揃う位置は選ばない（蹴飛ばし）。
##   2. 大当たりフラグがあれば、大当たり絵柄が有効ラインに残る位置を優先（引き込み）。中段が最優先。
##   3. 役の見込みがあるラインが多い位置を優先（最後のリールでは成立ライン数）。
##      ただし通常の絵柄の引き込みは GameRules.assist_slip コマまで。
##   4. 同じなら滑りが少ない位置。


## stopped: { リール番号: 停止位置 }（すでに止まった、または停止が確定したリール）
## reel を base_index + 滑り で止めるときの滑りコマ数（0〜max_slip）を返す。
static func choose_slip(config: SlotConfig, rules: GameRules, stopped: Dictionary, reel: int, base_index: int, jackpot_flag: bool) -> int:
	var total := config.strips.size()
	var is_last := stopped.size() == total - 1
	var best_slip := -1
	var best_score := -1
	for slip in config.max_slip + 1:
		var index := base_index + slip
		var jackpot_lines := 0
		var live_lines := 0
		var forbidden := false
		for line in config.paylines:
			var syms := []
			for r: int in stopped:
				syms.append(LineJudge.symbol_on_line(config, line, r, stopped[r]))
			syms.append(LineJudge.symbol_on_line(config, line, reel, index))
			var m := LineJudge.match_symbol(syms, rules)
			if m == &"":
				continue
			if m == rules.jackpot_symbol:
				if jackpot_flag:
					jackpot_lines += 1
				elif is_last:
					forbidden = true
				# フラグなしで途中まで揃うのは構わない（最後のリールで必ず外れる）
			elif slip <= rules.assist_slip:
				# 通常の絵柄を引き込むのは assist_slip コマまで。それより遠くは自分で狙う
				live_lines += 1
		if forbidden:
			continue
		var score := jackpot_lines * 100 + live_lines
		# 大当たり絵柄は中段へ引き込むのを最優先にする（どのリールからも次が届きやすい位置にそろえる）
		if jackpot_lines > 0 and config.strips[reel].symbol_at(index) == rules.jackpot_symbol:
			score += 1000
		if score > best_score:
			best_score = score
			best_slip = slip
	# どの位置も選べない配列は不正（リール改造時に検査する）。その場合は滑りなしで止める。
	return maxi(best_slip, 0)
