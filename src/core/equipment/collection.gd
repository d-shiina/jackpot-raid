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
## 敵の図鑑 { 敵 ID: { seen, kills, max_hit, overkill, mutations: { id: true }, parts: { id: true } } }。
var bestiary: Dictionary = {}
## 解放した武器と心得、キャラクターごとに選んだもの { キャラクター: { weapon, creed } }。
var gear: Array[StringName] = []
var gear_choice: Dictionary = {}
## 装備の編成 { キャラクター: { use: 使う編成の番号, sets: [ { 部位: 装備 ID } ] } }。無い部位は、はじめから持っている装備が付く。
var presets: Dictionary = {}
## ランの記録。
var runs: int = 0
var clears: int = 0
## 踏破した深度 { キャラクター: いちばん深い段階 }（踏破していなければ無い）。
var depths: Dictionary = {}
## パスワード（キボウ）を入れたか（隠しキャラと脱出ゲームがタイトルに出る）。
var secret: bool = false


## 選べるいちばん深い深度（誰かが踏破した段階の 1 つ先まで）。
func open_depth(top: int) -> int:
	var best := -1
	for k in depths:
		best = maxi(best, int(depths[k]))
	return clampi(best + 1, 0, top)


## そのキャラクターが踏破したいちばん深い段階（無ければ -1）。
func best_depth(hero: StringName) -> int:
	return int(depths.get(String(hero), -1))


## 深度 d を踏破した。新しく開いた深度（無ければ 0）を返す。
func clear_depth(hero: StringName, d: int, top: int) -> int:
	var was := open_depth(top)
	depths[String(hero)] = maxi(best_depth(hero), d)
	var now := open_depth(top)
	return now if now > was else 0


func add_material(id: StringName, n: int) -> void:
	if id == &"" or n == 0:
		return
	materials[id] = maxi(int(materials.get(id, 0)) + n, 0)


func see(id: StringName) -> void:
	if not codex.has(id):
		codex.append(id)


## 敵 1 種の記録（無ければ空の記録）。
func enemy_record(id: StringName) -> Dictionary:
	return bestiary.get(id, {"seen": 0, "kills": 0, "max_hit": 0, "overkill": 0, "mutations": {}, "parts": {}})


func record_enemy(id: StringName, killed: bool, max_hit: int, mutations: Array, parts: Array, overkill: int) -> void:
	var r := enemy_record(id)
	r.seen = int(r.seen) + 1
	r.kills = int(r.kills) + (1 if killed else 0)
	r.max_hit = maxi(int(r.max_hit), max_hit)
	r.overkill = maxi(int(r.overkill), overkill)
	for m in mutations:
		r.mutations[StringName(m)] = true
	for p in parts:
		r.parts[StringName(p)] = true
	bestiary[id] = r


## このキャラクターが選んでいる装備（持っていなければ初期のもの）。
func chosen_gear(hero: StringName, slot: StringName) -> CharacterGear:
	var c: Dictionary = gear_choice.get(String(hero), {})
	return CharacterGearTable.table().pick(hero, slot, StringName(str(c.get(String(slot), ""))), gear)


func choose_gear(hero: StringName, slot: StringName, id: StringName) -> void:
	if not gear_choice.has(String(hero)):
		gear_choice[String(hero)] = {}
	gear_choice[String(hero)][String(slot)] = String(id)


## 付けられる装備か。1 つ作れば、左・中・右のどのボタンにも付けられる（同じ物を何度も作らせない）。
func has_item(rules: EquipmentRules, id: StringName) -> bool:
	return rules.starter_items.has(id) or int(owned.get(id, 0)) > 0


func preset_in_use(hero: StringName) -> int:
	return int((presets.get(String(hero), {}) as Dictionary).get("use", 0))


func use_preset(hero: StringName, n: int, rules: EquipmentRules) -> void:
	_preset_of(hero, rules).use = clampi(n, 0, rules.preset_count - 1)


func _preset_of(hero: StringName, rules: EquipmentRules) -> Dictionary:
	if not presets.has(String(hero)):
		presets[String(hero)] = {"use": 0, "sets": []}
	var p: Dictionary = presets[String(hero)]
	while (p.sets as Array).size() < rules.preset_count:
		p.sets.append({})
	return p


## このキャラクターが付けていく装備 { 部位: 装備 ID }。5 部位が必ず埋まる。n を省くと使っている編成。
func worn(hero: StringName, catalog: EquipmentCatalog, rules: EquipmentRules, n: int = -1) -> Dictionary:
	var out := starter_loadout(catalog, rules)
	var sets: Array = (presets.get(String(hero), {}) as Dictionary).get("sets", [])
	var i := preset_in_use(hero) if n < 0 else n
	var chosen: Dictionary = sets[i] if i < sets.size() else {}
	for s in rules.upgradable_slots:
		var id := StringName(str(chosen.get(String(s), "")))
		var e := catalog.get_item(id)
		if e != null and has_item(rules, id) and e.slot_kind == rules.slot_kind_of(s):
			out[s] = id
	return out


static func starter_loadout(catalog: EquipmentCatalog, rules: EquipmentRules) -> Dictionary:
	var out := {}
	var left := rules.starter_items.duplicate()
	for s in rules.upgradable_slots:
		for id in left:
			if catalog.get_item(id).slot_kind == rules.slot_kind_of(s):
				out[s] = id
				left.erase(id)
				break
	return out


## 使っている編成の部位 slot を、装備 id に替える。
func wear(hero: StringName, slot: StringName, id: StringName, catalog: EquipmentCatalog, rules: EquipmentRules) -> bool:
	var e := catalog.get_item(id)
	if e == null or not has_item(rules, id) or not rules.upgradable_slots.has(slot) or e.slot_kind != rules.slot_kind_of(slot):
		return false
	var p := _preset_of(hero, rules)
	p.sets[int(p.use)][String(slot)] = String(id)
	return true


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
	var b := {}
	for k in bestiary:
		var r: Dictionary = bestiary[k]
		b[String(k)] = {"seen": r.seen, "kills": r.kills, "max_hit": r.max_hit, "overkill": r.overkill,
			"mutations": r.mutations.keys().map(func(x: StringName) -> String: return String(x)), "parts": r.parts.keys().map(func(x: StringName) -> String: return String(x))}
	return {"version": 1, "bestiary": b, "owned": o, "materials": m, "codex": codex.map(func(x: StringName) -> String: return String(x)),
		"blueprints": blueprints.map(func(x: StringName) -> String: return String(x)), "runs": runs, "clears": clears,
		"gear": gear.map(func(x: StringName) -> String: return String(x)), "gear_choice": gear_choice.duplicate(true), "depths": depths.duplicate(), "secret": secret, "presets": presets.duplicate(true)}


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
	for k in d.get("gear", []):   # 以前のセーブには無い（初期の装備だけから始まる）
		c.gear.append(StringName(k))
	c.gear_choice = (d.get("gear_choice", {}) as Dictionary).duplicate(true)
	# 以前のセーブには敵の図鑑が無い（空から始まる）
	for k in d.get("bestiary", {}):
		var r: Dictionary = d.bestiary[k]
		var rec := c.enemy_record(StringName(k)).duplicate(true)
		for f in ["seen", "kills", "max_hit", "overkill"]:
			rec[f] = int(r.get(f, 0))
		for f in ["mutations", "parts"]:
			for x in r.get(f, []):
				rec[f][StringName(x)] = true
		c.bestiary[StringName(k)] = rec
	c.runs = int(d.get("runs", 0))
	c.clears = int(d.get("clears", 0))
	for k in d.get("depths", {}):
		c.depths[String(k)] = int(d.depths[k])
	c.secret = bool(d.get("secret", false))
	c.presets = (d.get("presets", {}) as Dictionary).duplicate(true)   # 以前のセーブには無い（はじめの編成から）
	if not d.has("depths") and c.clears > 0:   # 深度ができる前に踏破していた人は、深度 1 から選べる
		c.depths[""] = 0
	return c
