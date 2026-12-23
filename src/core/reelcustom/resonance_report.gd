class_name ResonanceReport
extends RefCounted
## リール編集のための、縦役（共鳴）と複合役の調べもの。数え上げだけで、乱数も確率も使わない（確率は HitRateSim）。
## 「どこで止めれば縦役になるか」「その絵柄で、どの複合役まで届きうるか」を、本番と同じ判定で答える。


## リールごとの縦役の停止位置 [{ 役: PackedInt32Array（中段に来るコマの番号） }]
static func spots(strips: Array[ReelStrip], rules: GameRules, res: ResonanceRules) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in strips:
		var d := {}
		for v in ResonanceJudge.spots(s, rules, res):
			var at: PackedInt32Array = d.get(v.symbol, PackedInt32Array())
			at.append(v.index)
			d[v.symbol] = at
		out.append(d)
	return out


## 続いているコマの並び [{ symbol, cells }]（画面の線用）。停止位置が隣り合う縦役は 1 本にまとめる。
static func runs(strip_spots: Dictionary, length: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sym: StringName in strip_spots:
		var at: PackedInt32Array = strip_spots[sym]
		for i in at:
			if at.has(posmod(i - 1, length)) and at.size() < length:
				continue   # 前の停止位置から続いている
			var cells := [posmod(i - 1, length), i, posmod(i + 1, length)]
			while at.has(posmod(int(cells[-1]), length)) and cells.size() < length:
				cells.append(posmod(int(cells[-1]) + 1, length))
			out.append({"symbol": sym, "cells": cells})
			if at.size() == length:
				break
	return out


## 1 本のリールの、操作の前後の違い。{ gained, raised, lowered, lost }（役の配列）
static func diff(before: Dictionary, after: Dictionary) -> Dictionary:
	var out := {"gained": [], "raised": [], "lowered": [], "lost": []}
	var keys := before.keys()
	for k in after:
		if not keys.has(k):
			keys.append(k)
	for k: StringName in keys:
		var b := (before.get(k, PackedInt32Array()) as PackedInt32Array).size()
		var a := (after.get(k, PackedInt32Array()) as PackedInt32Array).size()
		if a > b:
			(out.gained if b == 0 else out.raised).append(k)
		elif a < b:
			(out.lost if a == 0 else out.lowered).append(k)
	return out


## 絵柄 symbol で届きうる複合役（ResonanceRules.formations の並び順）。止める場所を自由に選べたときの話で、確率ではない。
static func reachable(strips: Array[ReelStrip], symbol: StringName, rules: GameRules, res: ResonanceRules) -> Array[StringName]:
	var wild_ok := not rules.is_bonus(symbol)
	# リールごとの、窓の 3 マスの見え方の種類（ビット 0〜2 = 上・中・下にあるか、3〜4 = ワイルドの枚数、5 = 縦役になるか）
	var kinds: Array[PackedInt32Array] = []
	for s in strips:
		var seen := PackedInt32Array()
		for i in s.length():
			var k := 0
			var wilds := 0
			for row in 3:
				var x := s.symbol_at(i + 1 - row)
				if x == symbol or (wild_ok and x == rules.wild_symbol):
					k |= 1 << row
				wilds += 1 if x == rules.wild_symbol else 0
			k |= wilds << 3
			if ResonanceJudge.vertical_at(s, i, rules, res) == symbol:
				k |= 32
			if k & 7 != 0 and not seen.has(k):
				seen.append(k)
		kinds.append(seen)
	var found := {}
	for a in kinds[0]:
		for b in kinds[1]:
			for c in kinds[2]:
				var mask := 0
				if a & b & c & 1: mask |= ResonanceRules.TOP
				if a & b & c & 2: mask |= ResonanceRules.CENTER
				if a & b & c & 4: mask |= ResonanceRules.BOTTOM
				if a & 1 and b & 2 and c & 4: mask |= ResonanceRules.DIAG_DOWN
				if a & 4 and b & 2 and c & 1: mask |= ResonanceRules.DIAG_UP
				if a & 32: mask |= ResonanceRules.VERTICAL
				if b & 32: mask |= ResonanceRules.VERTICAL << 1
				if c & 32: mask |= ResonanceRules.VERTICAL << 2
				var n := 0
				for i in 8:
					n += (mask >> i) & 1
				var wilds := ((a >> 3) & 3) + ((b >> 3) & 3) + ((c >> 3) & 3)
				var f := res.formation_for(mask, n, a & b & c & 7 == 7 and wilds <= res.full_max_wild)
				if f != null:
					found[f.id] = true
	var out: Array[StringName] = []
	for f in res.formations:
		if found.has(f.id):
			out.append(f.id)
	return out


static func label_of(res: ResonanceRules, id: StringName) -> String:
	for f in res.formations:
		if f.id == id:
			return f.label
	return String(id)
