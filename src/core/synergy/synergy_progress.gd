class_name SynergyProgress
extends RefCounted
## 図鑑と「関連シナジー」の一覧に出す、シナジーごとの進み具合（いまの配列の数え上げだけ）。


## [{ data: SynergyData, stacks（効いている数）, count（成立しているリールの数）, missing: [足りない絵柄], reel（いちばん近いリール。-1 = もう増やせない） }]
## 並び: 「あと 1 枚」→ 発動中 → 残り（足りない枚数の少ない順）。
static func list(strips: Array[ReelStrip], catalog: SynergyCatalog, state: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in catalog.list:
		var stacks := int(state.stacks.get(s.id, 0))
		var row := {"data": s, "stacks": stacks, "count": int(state.counts.get(s.id, 0)), "missing": [], "reel": -1}
		if stacks < s.max_stacks:
			for r in strips.size():
				var near := SynergyDetector.nearest(strips[r].symbols, s)
				var n: int = near.missing.size()
				if n > 0 and (row.reel < 0 or n < (row.missing as Array).size()):
					row.missing = near.missing
					row.reel = r
		out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ka := _rank(a)
		var kb := _rank(b)
		return ka < kb or (ka == kb and a.data.order < b.data.order))
	return out


## 目標のシナジーに向けて、絵柄を足す場所。[{ reel, at, symbol, completes: bool }]
## あと 1 枚のリールがあれば、その 1 枚で成立する場所をすべて。無ければ、いちばん近い組み合わせの場所。
static func goal_places(strips: Array[ReelStrip], s: SynergyData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in strips.size():
		if not SynergyDetector.find(strips[r].symbols, s).is_empty():
			continue
		for p in SynergyDetector.one_away(strips[r].symbols, s):
			out.append({"reel": r, "at": p.at, "symbol": p.symbol, "completes": true})
	if not out.is_empty():
		return out
	for r in strips.size():
		var near := SynergyDetector.nearest(strips[r].symbols, s)
		for i: Dictionary in near.inserts:
			out.append({"reel": r, "at": i.at, "symbol": i.symbol, "completes": false})
	return out


static func _rank(r: Dictionary) -> int:
	var n: int = (r.missing as Array).size()
	if n == 1:
		return 0
	if r.stacks > 0:
		return 1
	return 1 + n
