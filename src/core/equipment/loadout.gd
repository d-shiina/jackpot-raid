class_name Loadout
extends RefCounted
## プレイヤー 1 人ぶんの装備（ラン内）。手持ちの装備、スロットに付けた装備、スロットの強化値（強化値はスロットが持つ）。
## 効果の一覧は active_effects()。並びは EQUIPMENT_SYSTEM.md 8.3 の固定順（筐体 → 基板 → レバー → 左 → 中 → 右 → セット）。

signal changed

var rules: EquipmentRules
var catalog: EquipmentCatalog
## 手持ち。{ id, origin: &"brought"（持ち込み。分解できない）/ &"run"（ラン内限定） }
var items: Array[Dictionary] = []
## スロット → 手持ちの番号（-1 で空）。
var slots: Dictionary = {}
## スロット → 強化段階。
var upgrades: Dictionary = {}


func _init(p_rules: EquipmentRules = null, p_catalog: EquipmentCatalog = null) -> void:
	rules = p_rules if p_rules != null else load("res://data/equipment_rules.tres")
	catalog = p_catalog if p_catalog != null else EquipmentCatalog.load_default()
	clear()


func clear() -> void:
	items.clear()
	for s in rules.slots:
		slots[s] = -1
		upgrades[s] = 0


func add_item(id: StringName, origin: StringName = &"run") -> int:
	if catalog.get_item(id) == null:
		return -1
	items.append({"id": id, "origin": origin})
	changed.emit()
	return items.size() - 1


## 手持ちの index 番の装備を slot に付ける。部位が合わなければ失敗。付いていた装備は手持ちに戻る（外れるだけ）。
func equip(index: int, slot: StringName) -> Dictionary:
	if index < 0 or index >= items.size():
		return {"ok": false, "error": "その装備は無い"}
	if not slots.has(slot):
		return {"ok": false, "error": "そのスロットは無い"}
	var e := catalog.get_item(items[index].id)
	if e.slot_kind != rules.slot_kind_of(slot):
		return {"ok": false, "error": "%s はそこには付けられない" % e.display_name}
	# 同じ装備を 2 か所に付けない
	for s in slots:
		if slots[s] == index:
			slots[s] = -1
	slots[slot] = index
	changed.emit()
	return {"ok": true}


func unequip(slot: StringName) -> void:
	if slots.has(slot) and slot != &"cabinet":
		slots[slot] = -1
		changed.emit()


## 不要な装備を分解する（持ち込みと、付けている装備はできない）。
func discard(index: int) -> Dictionary:
	if index < 0 or index >= items.size():
		return {"ok": false, "error": "その装備は無い"}
	if items[index].origin == &"brought":
		return {"ok": false, "error": "持ち込んだ装備は分解できない"}
	for s in slots:
		if slots[s] == index:
			return {"ok": false, "error": "付けている装備は分解できない"}
	items.remove_at(index)
	for s in slots:
		if slots[s] > index:
			slots[s] -= 1
	changed.emit()
	return {"ok": true}


func can_upgrade(slot: StringName) -> bool:
	return rules.upgradable_slots.has(slot) and int(upgrades.get(slot, 0)) < rules.max_upgrade


func upgrade(slot: StringName) -> Dictionary:
	if not can_upgrade(slot):
		return {"ok": false, "error": "これ以上強化できない"}
	upgrades[slot] = int(upgrades[slot]) + 1
	changed.emit()
	return {"ok": true, "level": upgrades[slot]}


## 次の強化の費用（ゴールド）。強化できなければ -1。
func upgrade_cost(slot: StringName) -> int:
	if not can_upgrade(slot):
		return -1
	var lv := int(upgrades.get(slot, 0))
	return rules.upgrade_gold[mini(lv, rules.upgrade_gold.size() - 1)]


func equipped(slot: StringName) -> EquipmentData:
	var i := int(slots.get(slot, -1))
	return catalog.get_item(items[i].id) if i >= 0 and i < items.size() else null


## シリーズ → 付けている部位数。
func set_counts() -> Dictionary:
	var out := {}
	for s in rules.slots:
		var e := equipped(s)
		if e != null and e.set_id != &"":
			out[e.set_id] = int(out.get(e.set_id, 0)) + 1
	return out


## 有効な効果の一覧（固定順）。
func active_effects() -> Array[Resource]:
	var out: Array[Resource] = []
	for s in rules.slots:
		var e := equipped(s)
		if e != null:
			out.append_array(e.effects_at(int(upgrades.get(s, 0))))
	var counts := set_counts()
	var set_ids: Array = counts.keys()
	set_ids.sort()
	for sid in set_ids:
		var sd: EquipmentSetData = catalog.sets.get(sid)
		if sd == null:
			continue
		for i in sd.bonus_counts.size():
			if int(counts[sid]) >= sd.bonus_counts[i] and i < sd.bonus_effects.size():
				out.append(sd.bonus_effects[i])
	return out


## 画面用: スロットごとの状態。
func view() -> Dictionary:
	var sl := []
	for s in rules.slots:
		var e := equipped(s)
		sl.append({"slot": s, "item": int(slots[s]), "id": e.id if e != null else &"", "label": e.display_name if e != null else "",
			"upgrade": int(upgrades[s]), "upgrade_cost": upgrade_cost(s)})
	var inv := []
	for i in items.size():
		var d := catalog.describe(items[i].id)
		d["index"] = i
		d["origin"] = items[i].origin
		d["equipped"] = slots.values().has(i)
		inv.append(d)
	var sets := []
	var counts := set_counts()
	for sid in counts:
		var sd: EquipmentSetData = catalog.sets.get(sid)
		if sd != null:
			sets.append({"id": sid, "label": sd.display_name, "count": counts[sid], "counts": sd.bonus_counts, "texts": sd.bonus_texts})
	return {"slots": sl, "items": inv, "sets": sets}


func to_dict() -> Dictionary:
	var it := []
	for x in items:
		it.append({"id": String(x.id), "origin": String(x.origin)})
	var sl := {}
	var up := {}
	for s in slots:
		sl[String(s)] = slots[s]
		up[String(s)] = upgrades[s]
	return {"items": it, "slots": sl, "upgrades": up}


func load_dict(d: Dictionary) -> void:
	clear()
	for x: Dictionary in d.get("items", []):
		items.append({"id": StringName(x.id), "origin": StringName(x.origin)})
	for s in d.get("slots", {}):
		slots[StringName(s)] = int(d.slots[s])
	for s in d.get("upgrades", {}):
		upgrades[StringName(s)] = int(d.upgrades[s])
	changed.emit()
