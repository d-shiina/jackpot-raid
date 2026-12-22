class_name SynergyDetector
extends RefCounted
## 隣接シナジーの判定。役の配列だけを見る純粋な計算（乱数・停止位置・ノードに依存しない）。
## リールは円環として扱う（末尾と先頭は隣同士）。1 リールにつき同じシナジーは 1 回まで。違うシナジーは同じコマを共有してよい。


## 1 本のリールの判定。{ シナジー ID: { "id", "cells": [コマの番号...], "reversed": bool } }
static func detect_reel(roles: Array[StringName], catalog: SynergyCatalog, wild: StringName = &"wild") -> Dictionary:
	var out := {}
	if not catalog.rules.enabled:
		return out
	for s in catalog.list:
		var m := find(roles, s, catalog.rules.wild_counts_as_any, wild)
		if not m.is_empty():
			out[s.id] = m
	return out


## 並びが最初に見つかった位置。無ければ {}。
static func find(roles: Array[StringName], s: SynergyData, wild_any: bool = false, wild: StringName = &"wild") -> Dictionary:
	var n := roles.size()
	var m := s.pattern.size()
	if m == 0 or m > n:
		return {}
	var patterns := [s.pattern]
	if s.allow_reverse:
		var rev := s.pattern.duplicate()
		rev.reverse()
		if rev != s.pattern:
			patterns.append(rev)
	for pi in patterns.size():
		var p: Array = patterns[pi]
		for start in n:
			var ok := true
			for k in m:
				var r := roles[(start + k) % n]
				if r != p[k] and not (wild_any and r == wild):
					ok = false
					break
			if ok:
				var cells := PackedInt32Array()
				for k in m:
					cells.append((start + k) % n)
				return {"id": s.id, "cells": cells, "reversed": pi == 1}
	return {}


## 3 本ぶん。{ "reels": [リールごとの detect_reel], "counts": { ID: 成立したリールの数 }, "stacks": { ID: 上限を掛けた数 } }
static func detect(strips: Array[ReelStrip], catalog: SynergyCatalog, wild: StringName = &"wild") -> Dictionary:
	var reels := []
	var counts := {}
	for strip in strips:
		var d := detect_reel(strip.symbols, catalog, wild)
		reels.append(d)
		for id: StringName in d:
			counts[id] = int(counts.get(id, 0)) + 1
	var stacks := {}
	for id: StringName in counts:
		stacks[id] = mini(int(counts[id]), catalog.get_synergy(id).max_stacks)
	return {"reels": reels, "counts": counts, "stacks": stacks}


## 絵柄を足すだけで成立させるのに、いちばん少ない枚数で済む場所。すでに成立していれば missing は空。
## { "missing": [足りない絵柄...], "cells": [使うコマの番号...], "inserts": [{ "at": 挿入位置, "symbol": 絵柄 }] }
## at は「コマ at の手前（= at-1 と at の間）」。inserts は今の配列での位置で、複数あるときは同じ位置が並ぶこともある。
static func nearest(roles: Array[StringName], s: SynergyData) -> Dictionary:
	var n := roles.size()
	var m := s.pattern.size()
	var done := find(roles, s)
	if not done.is_empty():
		return {"missing": [], "cells": done.cells, "inserts": []}
	var patterns := [s.pattern]
	if s.allow_reverse:
		var rev := s.pattern.duplicate()
		rev.reverse()
		if rev != s.pattern:
			patterns.append(rev)
	# 隣り合う k コマが、並びの一部（順番を保った部分列）になっている所を、長い方から探す
	for k in range(mini(m - 1, n), 0, -1):
		for p: Array in patterns:
			for start in n:
				var pick := _subsequence(roles, start, k, p)
				if pick.is_empty():
					continue
				var cells := PackedInt32Array()
				for i in k:
					cells.append((start + i) % n)
				var missing: Array[StringName] = []
				var inserts: Array[Dictionary] = []
				var used := 0
				for pi in m:
					if used < k and pick[used] == pi:
						used += 1
						continue
					missing.append(p[pi])
					inserts.append({"at": (start + used) % n, "symbol": p[pi]})
				return {"missing": missing, "cells": cells, "inserts": inserts}
	return {"missing": s.pattern.duplicate(), "cells": PackedInt32Array(), "inserts": []}


## 足すだけであと 1 枚になる場所を全部。[{ "at", "symbol", "cells" }]（図鑑の目標の強調表示用）
static func one_away(roles: Array[StringName], s: SynergyData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n := roles.size()
	var seen := {}
	for at in n:
		for sym in s.pattern:
			var key := "%d:%s" % [at, sym]
			if seen.has(key):
				continue
			seen[key] = true
			var trial := roles.duplicate()
			trial.insert(at, sym)
			var f := find(trial, s)
			if not f.is_empty() and (f.cells as PackedInt32Array).has(at):
				out.append({"at": at, "symbol": sym})
	return out


static func _subsequence(roles: Array[StringName], start: int, k: int, p: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var pi := 0
	for i in k:
		var r := roles[(start + i) % roles.size()]
		while pi < p.size() and p[pi] != r:
			pi += 1
		if pi >= p.size():
			return PackedInt32Array()
		out.append(pi)
		pi += 1
	return out
