class_name OmenPlanner
extends RefCounted
## 予告演出と運命干渉の抽選（ロジック層。ただし結果には影響しない）。
## 内部抽選の結果を参照して見せ方だけを決める。乱数は告知用の系列（RngService.announce）だけを使う。
##
## 期待度の作り方（docs/FATE_SYSTEM.md 3 章）:
##   段階 k の目標期待度 E、成立時の発生率 a、その回転で対象が成立する確率 p のとき、
##   非成立時の発生率 b = a × p × (1 - E) / ((1 - p) × E) にすると、P(成立 | 段階 k) = E になる。
##   p はその回転の内部抽選の確率（設定・RUSH・補正で変わる）をそのまま使うので、どの条件でも期待度がそろう。
## 運命干渉（第 2 停止のリーチ）は、リーチの起こりやすさ（成立時 R1 / 非成立時 R0）を掛けて
##   b = a × p × R1 × (1 - E) / ((1 - p) × R0 × E) とする。R1・R0 はシミュレーションで合わせる値。
##
## 予告を抽選するのは「プレイヤーが成立を知らない回転」のうち、レバーオンの時点でフラグを持っていなかった回転だけ。
## 持ち越し中の回転（告知前に外した・告知済み）では抽選しない（期待度の母集団をそろえるため）。

const PPM := BonusLotteryRules.PPM
const BP := 10000

var config: OmenConfig
## 運命干渉の発生率の倍率（%。時空シリーズのセット効果など）。成立時・非成立時の両方に掛かるので期待度は変わらない。
var fate_rate_percent: int = 100
## 直近の計算で非成立時の発生率の合計が 100% を超えて縮めたか（期待度が目標より上がる。シミュレーションで報告する）。
var last_capped: bool = false


func _init(p_config: OmenConfig) -> void:
	config = p_config


## レバーオンで予告を 1 つ選ぶ（出ないこともある）。
## flag: この回転のフラグ。fresh: レバーオンの時点でフラグを持っていなかったか。
## ppm: その回転の内部抽選の確率 { 役: ppm }。
## 戻り値: [{ timing, tier, cue, kind = &"omen" }]（0 か 1 件）。
func plan_lever(flag: StringName, fresh: bool, ppm: Dictionary, mode: StringName, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not fresh:
		return out
	var weights := lever_weights(flag, ppm, mode)
	var tier := _pick(weights, OmenConfig.LEVER_TIERS, rng)
	if tier == &"":
		return out
	var timings: Array = config.tier_timings.get(tier, [&"lever"])
	var cues: Array = config.tier_cues.get(tier, [tier])
	out.append({
		"timing": timings[rng.randi_range(0, timings.size() - 1)],
		"tier": tier,
		"cue": cues[rng.randi_range(0, cues.size() - 1)],
		"kind": &"omen",
	})
	return out


## レバーの予告の段階ごとの発生率（bp）。LEVER_TIERS の並び。
func lever_weights(flag: StringName, ppm: Dictionary, mode: StringName) -> PackedInt32Array:
	var w := PackedInt32Array()
	for tier in OmenConfig.LEVER_TIERS:
		var targets := config.targets(tier, _roles(ppm))
		var p := 0
		for r in targets:
			p += int(ppm.get(r, 0))
		var a := config.flagged_rate(tier, mode)
		w.append(a if targets.has(flag) else unflagged_rate(a, p, int(config.expect_bp.get(tier, BP)), BP, BP))
	return _cap(w)


## 第 2 停止で、残り 1 本のリールにボーナス絵柄のリーチがあるときに運命干渉を決める。
## reach_symbols: リーチになっているボーナス絵柄。戻り値: {} か { tier, symbol, cue, kind = &"fate" }。
func plan_fate(flag: StringName, fresh: bool, reach_symbols: Array, ppm: Dictionary, mode: StringName,
		rng: RandomNumberGenerator) -> Dictionary:
	if not fresh or reach_symbols.is_empty():
		return {}
	var symbol: StringName = flag if reach_symbols.has(flag) else reach_symbols[0]
	var weights := fate_weights(flag, symbol, ppm, mode)
	var tier := _pick(weights, OmenConfig.FATE_TIERS, rng)
	if tier == &"":
		return {}
	var cues: Array = config.tier_cues.get(tier, [tier])
	return {"tier": tier, "symbol": symbol, "cue": cues[rng.randi_range(0, cues.size() - 1)], "kind": &"fate"}


## 運命干渉の段階ごとの発生率（bp）。FATE_TIERS の並び。
func fate_weights(flag: StringName, symbol: StringName, ppm: Dictionary, mode: StringName) -> PackedInt32Array:
	var w := PackedInt32Array()
	var reach: PackedInt32Array = config.reach_bp.get(symbol, PackedInt32Array([BP, BP]))
	var p := int(ppm.get(symbol, 0))
	for tier in OmenConfig.FATE_TIERS:
		var a := mini(config.flagged_rate(tier, mode) * fate_rate_percent / 100, BP)
		var targets := config.targets(tier, _roles(ppm))
		if not targets.has(symbol):
			w.append(0)
		elif flag == symbol:
			w.append(a)
		else:
			w.append(unflagged_rate(a, p, int(config.expect_bp.get(tier, BP)), reach[0], reach[1]))
	return _cap(w)


## 非成立時の発生率（bp）。a: 成立時の発生率、p: 成立確率（ppm）、e: 目標の期待度（bp）、r1・r0: 条件の起こりやすさ（bp）。
static func unflagged_rate(a: int, p: int, e: int, r1: int, r0: int) -> int:
	if a <= 0 or p <= 0 or e >= BP:
		return 0
	if e <= 0 or p >= PPM or r0 <= 0:
		return BP
	# 整数で計算（最大 10^4 × 10^6 × 10^4 × 10^4 = 10^18 < 2^63）
	var num := a * p * r1 / BP * (BP - e)
	var den := (PPM - p) * r0 / BP * e
	if den <= 0:
		return BP
	return mini((num + den / 2) / den, BP)


func _cap(w: PackedInt32Array) -> PackedInt32Array:
	var total := 0
	for v in w:
		total += v
	last_capped = total > BP
	if last_capped:
		for i in w.size():
			w[i] = w[i] * BP / total
	return w


func _pick(weights: PackedInt32Array, tiers: Array[StringName], rng: RandomNumberGenerator) -> StringName:
	var r := rng.randi_range(0, BP - 1)
	for i in weights.size():
		r -= weights[i]
		if r < 0:
			return tiers[i]
	return &""


func _roles(ppm: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for k: StringName in ppm:
		out.append(k)
	return out
