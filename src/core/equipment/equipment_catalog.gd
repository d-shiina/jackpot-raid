class_name EquipmentCatalog
extends RefCounted
## 装備とシリーズの一覧（data/equipment/*.tres、data/equipment/sets/*.tres）。

const DIR := "res://data/equipment/"
const SET_DIR := "res://data/equipment/sets/"

var items: Dictionary = {}   # id -> EquipmentData
var sets: Dictionary = {}    # id -> EquipmentSetData
var ids: Array[StringName] = []


static func load_default() -> EquipmentCatalog:
	var c := EquipmentCatalog.new()
	for f in _files(DIR):
		var e: EquipmentData = load(DIR + f)
		c.items[e.id] = e
	for f in _files(SET_DIR):
		var s: EquipmentSetData = load(SET_DIR + f)
		c.sets[s.id] = s
	c.ids.assign(c.items.keys())
	c.ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return c


static func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		f = f.trim_suffix(".remap")
		if f.ends_with(".tres"):
			out.append(f)
	out.sort()
	return out


## その主人公に出してよい装備か（主人公専用のものは、ほかの主人公には出さない）。
func open_to(id: StringName, hero: StringName) -> bool:
	var e := get_item(id)
	return e != null and (e.hero == &"" or e.hero == hero)


## その主人公が選べるシリーズ。
func sets_for(hero: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for sid: StringName in sets:
		var s: EquipmentSetData = sets[sid]
		if s.hero == &"" or s.hero == hero:
			out.append(sid)
	return out


func get_item(id: StringName) -> EquipmentData:
	return items.get(id)


## 条件に合う装備から 1 つ。slot_kind が空ならどの部位でも。prefer_set と、hero（いまの主人公）専用の装備は重みを 3 倍。無ければ &""。
func pick(rng: RandomNumberGenerator, rarity_weights: Dictionary, slot_kind: StringName = &"", prefer_set: StringName = &"",
		exclude: Array = [], hero: StringName = &"") -> StringName:
	var pool: Array[StringName] = []
	var weights: Array[int] = []
	var total := 0
	for id in ids:
		var e: EquipmentData = items[id]
		if exclude.has(id) or not open_to(id, hero) or (slot_kind != &"" and e.slot_kind != slot_kind):
			continue
		var w := int(rarity_weights.get(e.rarity, 0))
		if (prefer_set != &"" and e.set_id == prefer_set) or e.hero != &"":
			w *= 3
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


## 画面用の説明。
func describe(id: StringName) -> Dictionary:
	var e := get_item(id)
	if e == null:
		return {}
	var set_name := ""
	if e.set_id != &"" and sets.has(e.set_id):
		set_name = (sets[e.set_id] as EquipmentSetData).display_name
	return {"id": id, "label": e.display_name, "description": e.description, "slot_kind": e.slot_kind, "rarity": e.rarity,
		"set_id": e.set_id, "set_label": set_name, "glow": e.glow}
