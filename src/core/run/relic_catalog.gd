class_name RelicCatalog
extends RefCounted
## ランで手に入るレリックの一覧（戦闘 data/relics/battle・RUSH data/relics/rush・時間干渉 data/relics/time）。
## 希少度は RunRules.relic_rarity。抽選はランの乱数で行う。

const DIRS := {&"battle": "res://data/relics/battle/", &"rush": "res://data/relics/rush/", &"time": "res://data/relics/time/"}

## { id: { id, kind, res, rarity, label, description } }
var entries: Dictionary = {}
## 決まった順（抽選の再現性のため id の昇順）。
var ids: Array[StringName] = []


static func load_default(rules: RunRules) -> RelicCatalog:
	var c := RelicCatalog.new()
	for kind: StringName in DIRS:
		var dir: String = DIRS[kind]
		var files := PackedStringArray()
		for f in DirAccess.get_files_at(dir):
			# 書き出したゲームでは .tres が .tres.remap になる
			files.append(f.trim_suffix(".remap"))
		files.sort()
		for f in files:
			if not f.ends_with(".tres"):
				continue
			var res: Resource = load(dir + f)
			var id: StringName = res.get("id")
			if rules.relic_excluded.has(id):
				continue
			c.entries[id] = {"id": id, "kind": kind, "res": res, "rarity": StringName(rules.relic_rarity.get(id, &"common")),
				"label": String(res.get("display_name")), "description": String(res.get("description"))}
	c.ids.assign(c.entries.keys())
	c.ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return c


func has(id: StringName) -> bool:
	return entries.has(id)


func get_entry(id: StringName) -> Dictionary:
	return entries.get(id, {})


## 持っていないレリックから 1 つ。rarity_weights { 希少度: 重み }。無ければ &""。
func pick(rng: RandomNumberGenerator, rarity_weights: Dictionary, owned: Array, exclude: Array = []) -> StringName:
	var pool: Array[StringName] = []
	var weights: Array[int] = []
	var total := 0
	for id in ids:
		if owned.has(id) or exclude.has(id):
			continue
		var w := int(rarity_weights.get(entries[id].rarity, 0))
		if w <= 0:
			continue
		pool.append(id)
		weights.append(w)
		total += w
	if total <= 0:
		return &""
	var roll := rng.randi_range(0, total - 1)
	for i in pool.size():
		roll -= weights[i]
		if roll < 0:
			return pool[i]
	return pool.back()
