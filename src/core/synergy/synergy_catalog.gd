class_name SynergyCatalog
extends RefCounted
## シナジーの定義の一覧。data/synergies/ の tres を読むだけ（種類を増やしてもコードは変わらない）。

const DIR := "res://data/synergies/"

var list: Array[SynergyData] = []
var rules: SynergyRules

static var _default: SynergyCatalog


static func load_default() -> SynergyCatalog:
	if _default == null:
		var c := SynergyCatalog.new()
		c.rules = load("res://data/synergy_rules.tres")
		for f in ResourceLoader.list_directory(DIR):
			if f.ends_with(".tres"):
				c.list.append(load(DIR + f))
		c.list.sort_custom(func(a: SynergyData, b: SynergyData) -> bool:
			return a.order < b.order or (a.order == b.order and String(a.id) < String(b.id)))
		_default = c
	return _default


func get_synergy(id: StringName) -> SynergyData:
	for s in list:
		if s.id == id:
			return s
	return null
