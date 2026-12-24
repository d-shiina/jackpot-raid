class_name Loadout
extends RefCounted
## プレイヤー 1 人ぶんの装備（ラン内）。手持ちの装備、スロットに付けた装備、スロットの強化値（強化値はスロットが持つ）。
## 効果の一覧は active_effects()。並びは EQUIPMENT_SYSTEM.md 8.3 の固定順（筐体 → 基板 → レバー → 左 → 中 → 右 → セット）。

signal changed

var rules: EquipmentRules
var catalog: EquipmentCatalog
## 手持ち。{ id, origin: &"starter"（初期の筐体）/ &"brought"（持ち込み。分解できない）/ &"run"（ラン内限定）, set?: 鍛冶屋で変えたシリーズ }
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


## 手持ちの index 番のシリーズ（鍛冶屋で変えていればそちら）。
func set_of(index: int) -> StringName:
	if index < 0 or index >= items.size():
		return &""
	if items[index].has("set"):
		return StringName(items[index].set)
	var e := catalog.get_item(items[index].id)
	return e.set_id if e != null else &""


## 鍛冶屋のシリーズ変更（U-121 推奨: ラン内だけ。永続の装備は書き換えない）。魔導基板は対象外。
func change_series(index: int, set_id: StringName) -> Dictionary:
	if index < 0 or index >= items.size():
		return {"ok": false, "error": "その装備は無い"}
	if not catalog.sets.has(set_id):
		return {"ok": false, "error": "そのシリーズは無い"}
	var e := catalog.get_item(items[index].id)
	if e.slot_kind == &"core_board":
		return {"ok": false, "error": "魔導基板はシリーズに入らない"}
	if set_of(index) == set_id:
		return {"ok": false, "error": "すでにそのシリーズ"}
	items[index]["set"] = set_id
	changed.emit()
	return {"ok": true}


## シリーズ → 付けている部位数（魔導基板は数えない）。
func set_counts() -> Dictionary:
	var out := {}
	for s in rules.slots:
		var i := int(slots[s])
		if i < 0 or s == &"core_board":
			continue
		var sid := set_of(i)
		if sid != &"":
			out[sid] = int(out.get(sid, 0)) + 1
	return out


## 覚醒の型（7 章）。状態は持たず、装備構成と強化値から毎回計算する。
## { type: none / enchant / true / fusion / unique, main_set, sub_set, unique_slot, label, texts: [...] }
func awakening() -> Dictionary:
	var none := {"type": &"none", "label": "", "texts": []}
	var singles: Array[StringName] = []
	for s in rules.upgradable_slots:
		if equipped(s) == null or int(upgrades.get(s, 0)) < rules.awaken_level:
			return none
		if set_of(int(slots[s])) == &"":
			singles.append(s)
	var out := {"type": &"enchant", "label": "エンチャント覚醒", "texts": [rules.enchant_awaken_text], "main_set": &"", "sub_set": &"", "unique_slot": &""}
	var counts := set_counts()
	var shape: Array = counts.values()
	shape.sort()
	var by_count := {}
	for sid in counts:
		by_count[int(counts[sid])] = by_count.get(int(counts[sid]), []) + [sid]
	if shape == [5]:
		var sd: EquipmentSetData = catalog.sets[by_count[5][0]]
		out.merge({"type": &"true", "label": "真覚醒・%s" % sd.display_name, "main_set": sd.id}, true)
		out.texts.append(sd.true_awaken_text)
	elif shape == [2, 3]:
		var a: EquipmentSetData = catalog.sets[by_count[3][0]]
		var b: EquipmentSetData = catalog.sets[by_count[2][0]]
		out.merge({"type": &"fusion", "label": "融合覚醒・%s×%s" % [a.display_name, b.display_name], "main_set": a.id, "sub_set": b.id}, true)
		out.texts.append_array([a.fusion_main_text, b.fusion_sub_text])
	elif shape == [2, 2] and singles.size() == 1:
		var u := equipped(singles[0])
		out.merge({"type": &"unique", "label": "ユニーク覚醒・%s" % u.display_name, "unique_slot": singles[0]}, true)
		out.texts.append(u.unique_awaken_text)
	return out


func _awaken_effects(aw: Dictionary) -> Array[Resource]:
	var out: Array[Resource] = []
	if aw.type == &"none":
		return out
	out.append_array(rules.enchant_awaken_effects)
	match aw.type:
		&"true":
			out.append_array((catalog.sets[aw.main_set] as EquipmentSetData).true_awaken_effects)
		&"fusion":
			out.append_array((catalog.sets[aw.main_set] as EquipmentSetData).fusion_main_effects)
			out.append_array((catalog.sets[aw.sub_set] as EquipmentSetData).fusion_sub_effects)
		&"unique":
			out.append_array(equipped(aw.unique_slot).unique_awaken_effects)
	return out


## 真覚醒・融合覚醒の戦い方。{ main, sub }（AwakenStyleData。sub は融合だけ）。無ければ {}。
func awaken_styles() -> Dictionary:
	var aw := awakening()
	if aw.type != &"true" and aw.type != &"fusion":
		return {}
	return {"main": (catalog.sets[aw.main_set] as EquipmentSetData).style,
		"sub": (catalog.sets[aw.sub_set] as EquipmentSetData).style if aw.type == &"fusion" else null}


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
	out.append_array(_awaken_effects(awakening()))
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
		d["set_id"] = set_of(i)
		if d.set_id != &"" and catalog.sets.has(d.set_id):
			d["set_label"] = (catalog.sets[d.set_id] as EquipmentSetData).display_name
		d["series_changed"] = items[i].has("set")
		inv.append(d)
	var sets := []
	var counts := set_counts()
	for sid in counts:
		var sd: EquipmentSetData = catalog.sets.get(sid)
		if sd != null:
			sets.append({"id": sid, "label": sd.display_name, "count": counts[sid], "counts": sd.bonus_counts, "texts": sd.bonus_texts})
	var aw := awakening()
	return {"slots": sl, "items": inv, "sets": sets, "awakening": {"type": aw.type, "label": aw.label, "texts": aw.texts}}


func to_dict() -> Dictionary:
	var it := []
	for x in items:
		var d := {"id": String(x.id), "origin": String(x.origin)}
		if x.has("set"):
			d["set"] = String(x.set)
		it.append(d)
	var sl := {}
	var up := {}
	for s in slots:
		sl[String(s)] = slots[s]
		up[String(s)] = upgrades[s]
	return {"items": it, "slots": sl, "upgrades": up}


func load_dict(d: Dictionary) -> void:
	clear()
	for x: Dictionary in d.get("items", []):
		var it := {"id": StringName(x.id), "origin": StringName(x.origin)}
		if x.has("set"):
			it["set"] = StringName(x.set)
		items.append(it)
	for s in d.get("slots", {}):
		slots[StringName(s)] = int(d.slots[s])
	for s in d.get("upgrades", {}):
		upgrades[StringName(s)] = int(d.upgrades[s])
	changed.emit()
