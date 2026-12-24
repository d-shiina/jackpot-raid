class_name BonusLottery
extends RefCounted
## ボーナス役の内部抽選（ロジック層）。乱数は呼び出し側が渡す（RngService.game）。
##
## 確率の補正は「補正の一覧」で受け取る。出どころ（筐体・レバー・魔導基板・レリック・セットボーナス・
## 覚醒状態・特殊イベント・RUSH 状態）ごとに 1 件ずつ足す。
##   { "source": StringName, "role": 役 or &"all", "percent": 倍率(%)（省略 100）, "add_ppm": 加算（省略 0） }
## 計算順: 基本 → 倍率をすべて掛ける → 加算をすべて足す → 0 未満は 0 → 合計が上限を超えたら比率を保って縮める。

const SOURCES: Array[StringName] = [&"cabinet", &"lever", &"board", &"relic", &"set_bonus", &"awakening", &"event", &"rush"]

var rules: BonusLotteryRules


func _init(p_rules: BonusLotteryRules) -> void:
	rules = p_rules


## 設定・RUSH ランク・補正を反映した確率（ppm）。[役] の並び。rush_rank は -1 = 通常時。
func table(setting: int, rush_rank: int = -1, mods: Array = []) -> PackedInt32Array:
	var ppm := rules.base_ppm(setting)
	var all_mods := mods.duplicate()
	if not rules.rush_percent.is_empty():
		var rp := rules.rush_percent[clampi(rush_rank + 1, 0, rules.rush_percent.size() - 1)]
		if rp != 100:
			all_mods.append({"source": &"rush", "role": &"all", "percent": rp})
	for m: Dictionary in all_mods:
		var pct: int = m.get("percent", 100)
		if pct == 100:
			continue
		for i in ppm.size():
			if _applies(m, i):
				ppm[i] = ppm[i] * pct / 100
	for m: Dictionary in all_mods:
		var add: int = m.get("add_ppm", 0)
		if add == 0:
			continue
		for i in ppm.size():
			if _applies(m, i):
				ppm[i] += add
	var total := 0
	for i in ppm.size():
		ppm[i] = maxi(ppm[i], 0)
		total += ppm[i]
	if total > rules.total_cap_ppm and total > 0:
		for i in ppm.size():
			ppm[i] = ppm[i] * rules.total_cap_ppm / total
	return ppm


## 0〜PPM-1 の乱数 roll から当選役を決める（排他。1 回転に最大 1 種類）。外れは &""。
func pick(roll: int, ppm: PackedInt32Array) -> StringName:
	var acc := 0
	for i in ppm.size():
		acc += ppm[i]
		if roll < acc:
			return rules.roles[i]
	return &""


## 乱数を 1 回だけ引いて抽選する。
func draw(rng: RandomNumberGenerator, ppm: PackedInt32Array) -> StringName:
	return pick(rng.randi_range(0, BonusLotteryRules.PPM - 1), ppm)


func _applies(m: Dictionary, i: int) -> bool:
	var role: StringName = m.get("role", &"all")
	return role == &"all" or role == rules.roles[i]
