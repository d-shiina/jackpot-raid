class_name ReelControl
extends RefCounted
## リール制御（滑りコマ数の決定）。配列から毎回計算し、テーブルは持たない。
##
## 優先順位:
##   1. 内部成立していないボーナス絵柄が有効ラインに揃う位置は選ばない（蹴飛ばし）。
##      成立中のボーナスと違うボーナスも同じ。どの位置でも揃ってしまうときは、揃うライン数が最も少ない位置
##      （それでも揃ったものは SlotGame が無効にする。代替処理）。
##   2. 内部成立中のボーナスがあれば、その絵柄が有効ラインに残る位置を優先（引き込み）。中段が最優先。
##      ボーナスがまだ揃うあいだは、3 と 4 は働かない。
##   3. 狙っている絵柄（刻印）が揃う見込みを、ほかの役より必ず優先する（D-111）。残りのリールから届きやすいラインを選ぶ。
##   4. 狙っている役がもう届かないときだけ、ほかの役を拾う（フォロー役）。GameRules.follow_slip コマまで。
##      狙いが無い（刻印なし）ときは、役の見込みがあるラインが多い位置を GameRules.assist_slip コマまでで選ぶ。
##   5. 同じなら滑りが少ない位置（押した位置＝狙った位置への影響を最小にする）。

## これから止めるリールで、その段（上・中・下）に狙った絵柄を止めやすい度合い。
## リールは先へしか滑らないので、中心を少しでも過ぎて押すと下段に止まる。下段はどちらからも届き、上段はほとんど届かない。
const ROW_REACH: PackedInt32Array = [1, 4, 8]
## 狙った絵柄の見込みは、ほかの役のライン数（最大でも有効ラインの本数）より必ず重い。
const AIM_WEIGHT := 1000
const FLAG_WEIGHT := 10000000


## stopped: { リール番号: 停止位置 }（すでに止まった、または停止が確定したリール）
## flag: 内部成立中のボーナス絵柄（&"" なら無し）。互換のため bool も受け付ける（true = 赤 7）。
## aim: 狙っている絵柄（刻印。&"" なら無し）。ボーナス絵柄は内部成立でしか揃わないので、引き込みはせず、フォロー役だけが働く。
## reel を base_index + 滑り で止めるときの滑りコマ数（0〜max_slip）を返す。
static func choose_slip(config: SlotConfig, rules: GameRules, stopped: Dictionary, reel: int, base_index: int, flag: Variant, aim: StringName = &"") -> int:
	var flag_symbol: StringName = &""
	if flag is bool:
		flag_symbol = rules.jackpot_symbol if flag else &""
	else:
		flag_symbol = flag
	var total := config.strips.size()
	var is_last := stopped.size() == total - 1
	var pull := aim if aim != &"" and not rules.is_bonus(aim) else &""
	var scores: Array[Vector3i] = []   # 滑りごとの (ボーナス, 狙った役, ほかの役)。選べない位置は x = -1
	var aim_alive := false
	var flag_alive := false
	var best_slip := -1
	var best_score := -1
	var fallback_slip := 0
	var fallback_bad := 1 << 30
	for slip in config.max_slip + 1:
		var index := base_index + slip
		var flag_lines := 0
		var live_lines := 0
		var aim_score := 0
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
			else:
				live_lines += 1
				if pull != &"" and slip <= rules.assist_slip and (m == pull or (m == rules.wild_symbol and not is_last)):
					aim_score += reach(line, stopped, reel, total)
		if bad_lines > 0:
			if bad_lines < fallback_bad:
				fallback_bad = bad_lines
				fallback_slip = slip
			scores.append(Vector3i(-1, 0, 0))
			continue
		# 成立中のボーナス絵柄は中段へ引き込むのを最優先にする（どのリールからも次が届きやすい位置にそろえる）
		flag_alive = flag_alive or flag_lines > 0
		var centered := flag_lines > 0 and config.strips[reel].symbol_at(index) == flag_symbol
		scores.append(Vector3i(flag_lines + (10 if centered else 0), aim_score, live_lines))
		aim_alive = aim_alive or aim_score > 0
	# 通常の役を引き込むのは assist_slip コマまで。狙った役がもう届かないときは、フォロー役を follow_slip コマまで拾う
	# 成立中のボーナスがまだ揃うあいだは、刻印は停止位置に一切関わらない（刻印の有無でボーナスの結果を変えないため）
	var follow := aim != &"" and not stopped.is_empty() and not aim_alive and not flag_alive
	var live_slip := maxi(rules.follow_slip, rules.assist_slip) if follow else rules.assist_slip
	for slip in scores.size():
		var v := scores[slip]
		if v.x < 0:
			continue
		var score := v.x * FLAG_WEIGHT + (0 if flag_alive else v.y * AIM_WEIGHT) + (v.z if slip <= live_slip else 0)
		if score > best_score:
			best_score = score
			best_slip = slip
	# どの位置でも未成立のボーナスが揃ってしまう配列（リール改造で起こりうる）。揃うライン数が最も少ない位置にする。
	return best_slip if best_slip >= 0 else fallback_slip


## ライン line を、まだ止めていないリールで狙って完成させやすい度合い（最後のリールなら 1）。
static func reach(line: Payline, stopped: Dictionary, reel: int, total: int) -> int:
	var out := 1
	for r in total:
		if r != reel and not stopped.has(r):
			out *= ROW_REACH[clampi((line.rows[r] if r < line.rows.size() else 0) + 1, 0, 2)]
	return out
