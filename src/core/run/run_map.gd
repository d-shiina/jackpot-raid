class_name RunMap
extends RefCounted
## 1 幕ぶんの分岐マップ。下（row 0）から上へ進み、最後の段の次がボス。生成はランの乱数だけを使う。
## ノード: { id, row, col, type, links: [次のノードの id] }。type = battle / elite / event / shop / rest / treasure / boss

var nodes: Array[Dictionary] = []
var boss_id: int = -1


static func generate(rules: RunRules, rng: RandomNumberGenerator) -> RunMap:
	var m := RunMap.new()
	var rows := maxi(rules.map_rows, 2)
	var cols := maxi(rules.map_columns, 1)
	# 道を引く: (row, col) → 次の段の col の集合
	var edges := {}   # Vector2i(row, col) -> { col: true }
	var used := {}    # Vector2i -> true
	var starts: Array[int] = []
	for p in maxi(rules.map_paths, 1):
		var col := rng.randi_range(0, cols - 1)
		# 最初の 2 本は別の場所から始める
		if p == 1 and starts.size() == 1 and cols > 1:
			while col == starts[0]:
				col = rng.randi_range(0, cols - 1)
		starts.append(col)
		for row in rows:
			var key := Vector2i(row, col)
			used[key] = true
			if row == rows - 1:
				break
			var nxt := clampi(col + rng.randi_range(-1, 1), 0, cols - 1)
			# 交差を避ける: 隣の道と X 字に交わるなら、まっすぐ進む
			if nxt != col and edges.has(Vector2i(row, nxt)) and (edges[Vector2i(row, nxt)] as Dictionary).has(col):
				nxt = col
			if not edges.has(key):
				edges[key] = {}
			edges[key][nxt] = true
			col = nxt
	# id を段・列の順に振る
	var keys: Array = used.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	var id_of := {}
	for k: Vector2i in keys:
		id_of[k] = m.nodes.size()
		m.nodes.append({"id": m.nodes.size(), "row": k.x, "col": k.y, "type": &"", "links": []})
	m.boss_id = m.nodes.size()
	m.nodes.append({"id": m.boss_id, "row": rows, "col": cols / 2, "type": &"boss", "links": []})
	for k: Vector2i in keys:
		var n: Dictionary = m.nodes[id_of[k]]
		if k.x == rows - 1:
			n.links = [m.boss_id]
		elif edges.has(k):
			var cs: Array = (edges[k] as Dictionary).keys()
			cs.sort()
			for c: int in cs:
				n.links.append(id_of[Vector2i(k.x + 1, c)])
	m._assign_types(rules, rng, rows)
	return m


func _assign_types(rules: RunRules, rng: RandomNumberGenerator, rows: int) -> void:
	var parents := {}
	for n in nodes:
		for l: int in n.links:
			if not parents.has(l):
				parents[l] = []
			parents[l].append(n.id)
	var streaks: Array[Dictionary] = []   # ノードごとの { 種類: その種類がここまで続いた数（いちばん長い道） }
	for n in nodes:
		if n.type == &"boss":
			continue
		var before := {}
		for pid: int in parents.get(n.id, []):
			for k: StringName in streaks[pid]:
				before[k] = maxi(int(before.get(k, 0)), int(streaks[pid][k]))
		if n.row == 0:
			n.type = &"battle"
		elif n.row == rows - 1:
			n.type = &"rest"
		elif n.row == rules.treasure_row:
			n.type = &"treasure"
		else:
			var banned: Array[StringName] = []
			for pid: int in parents.get(n.id, []):
				var pt: StringName = nodes[pid].type
				if rules.no_repeat.has(pt):
					banned.append(pt)
			if n.row < rules.elite_min_row:
				banned.append(&"elite")
			if n.row < rules.rest_min_row:
				banned.append(&"rest")
			# 最後の休憩の直前に休憩を置かない
			if n.row == rows - 2:
				banned.append(&"rest")
			for k: StringName in rules.max_streak:
				if int(before.get(k, 0)) >= int(rules.max_streak[k]):
					banned.append(k)
					if k == &"battle":
						banned.append(&"elite")
			if rules.node_weights.keys().all(func(k: StringName) -> bool: return banned.has(k)):
				banned.erase(&"event")   # 置けるものが無いときは、戦闘ではなく出来事にする
			n.type = _weighted(rules.node_weights, banned, rng)
		var kind: StringName = &"battle" if n.type == &"elite" else n.type
		streaks.append({kind: int(before.get(kind, 0)) + 1})


static func _weighted(weights: Dictionary, banned: Array, rng: RandomNumberGenerator) -> StringName:
	var keys: Array = weights.keys()
	keys.sort()
	var total := 0
	for k in keys:
		if not banned.has(k):
			total += int(weights[k])
	if total <= 0:
		return &"battle"
	var roll := rng.randi_range(0, total - 1)
	for k in keys:
		if banned.has(k):
			continue
		roll -= int(weights[k])
		if roll < 0:
			return k
	return &"battle"


func node(id: int) -> Dictionary:
	return nodes[id] if id >= 0 and id < nodes.size() else {}


## 幕の最初に選べるノード（row 0）。
func start_ids() -> Array[int]:
	var out: Array[int] = []
	for n in nodes:
		if n.row == 0:
			out.append(n.id)
	return out


func to_array() -> Array:
	return nodes.duplicate(true)


static func from_array(a: Array) -> RunMap:
	var m := RunMap.new()
	for n: Dictionary in a:
		var d := n.duplicate(true)
		d.type = StringName(d.type)
		d.id = int(d.id)
		d.row = int(d.row)
		d.col = int(d.col)
		var links := []
		for l in d.links:
			links.append(int(l))
		d.links = links
		m.nodes.append(d)
		if d.type == &"boss":
			m.boss_id = d.id
	return m
