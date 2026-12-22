class_name Collection
extends RefCounted
## ランをまたいで残る所持品（EQUIPMENT_SYSTEM.md 7B）: 制作した装備、ボス素材、図鑑。ID と整数だけ。
## 保存先は表示側が決める（to_dict / from_dict）。
## 制作には「設計図（消えない）＋ボス素材（消費）」が要る（U-125 推奨案）。設計図はボスを倒すと得る。

## 制作して持っている装備 { id: 個数 }。
var owned: Dictionary = {}
## ボス素材 { 素材 ID: 個数 }。
var materials: Dictionary = {}
## 持っている設計図（装備 ID）。
var blueprints: Array[StringName] = []
## 見たことのある装備（図鑑）。
var codex: Array[StringName] = []
## ランの記録。
var runs: int = 0
var clears: int = 0


func add_material(id: StringName, n: int) -> void:
	if id == &"" or n == 0:
		return
	materials[id] = maxi(int(materials.get(id, 0)) + n, 0)


func see(id: StringName) -> void:
	if not codex.has(id):
		codex.append(id)


func can_craft(e: EquipmentData) -> bool:
	if e == null or e.recipe.is_empty() or not blueprints.has(e.id):
		return false
	for m in e.recipe:
		if int(materials.get(m, 0)) < int(e.recipe[m]):
			return false
	return true


func craft(e: EquipmentData) -> Dictionary:
	if not can_craft(e):
		if e != null and not blueprints.has(e.id):
			return {"ok": false, "error": "設計図が無い"}
		return {"ok": false, "error": "素材が足りない"}
	for m in e.recipe:
		materials[m] = int(materials[m]) - int(e.recipe[m])
	owned[e.id] = int(owned.get(e.id, 0)) + 1
	see(e.id)
	return {"ok": true}


func to_dict() -> Dictionary:
	var o := {}
	for k in owned:
		o[String(k)] = owned[k]
	var m := {}
	for k in materials:
		m[String(k)] = materials[k]
	return {"version": 1, "owned": o, "materials": m, "codex": codex.map(func(x: StringName) -> String: return String(x)),
		"blueprints": blueprints.map(func(x: StringName) -> String: return String(x)), "runs": runs, "clears": clears}


## まだ持っていない設計図のうち、素材 material を使う最初の装備（ID 順）。無ければ &""。
func next_blueprint(catalog: EquipmentCatalog, material: StringName) -> StringName:
	for id in catalog.ids:
		var e := catalog.get_item(id)
		if e.recipe.has(material) and not blueprints.has(id):
			return id
	return &""


static func from_dict(d: Dictionary) -> Collection:
	var c := Collection.new()
	for k in d.get("owned", {}):
		c.owned[StringName(k)] = int(d.owned[k])
	for k in d.get("materials", {}):
		c.materials[StringName(k)] = int(d.materials[k])
	for k in d.get("codex", []):
		c.codex.append(StringName(k))
	for k in d.get("blueprints", []):
		c.blueprints.append(StringName(k))
	c.runs = int(d.get("runs", 0))
	c.clears = int(d.get("clears", 0))
	return c
