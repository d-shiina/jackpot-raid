class_name CharacterGearTable
extends Resource
## 武器と心得の一覧（data/characters/gear.tres）。

const PATH := "res://data/characters/gear.tres"

@export var items: Array[CharacterGear] = []


static func table() -> CharacterGearTable:
	return load(PATH)


func get_item(id: StringName) -> CharacterGear:
	for g in items:
		if g.id == id:
			return g
	return null


## このキャラクターが選べる枠の一覧（並びは表の順。先頭が初期の装備）。
func list(hero: StringName, slot: StringName) -> Array[CharacterGear]:
	return items.filter(func(g: CharacterGear) -> bool: return g.slot == slot and g.fits(hero))


## 選んだ id が使えなければ、初期の装備にする。
func pick(hero: StringName, slot: StringName, id: StringName, owned: Array) -> CharacterGear:
	var options := list(hero, slot)
	for g in options:
		if g.id == id and (g.unlock.is_empty() or owned.has(g.id)):
			return g
	return options[0] if not options.is_empty() else null


## この戦いで条件を満たした、まだ持っていない装備。facts は RunState が作る { 項目: 値 }。
## 数の項目は「以上」、文字は「同じ」で比べ、すべて満たしたものだけ。
func earned(hero: StringName, facts: Dictionary, owned: Array) -> Array[CharacterGear]:
	return items.filter(func(g: CharacterGear) -> bool:
		if g.unlock.is_empty() or owned.has(g.id) or not g.fits(hero):
			return false
		return g.unlock.keys().all(func(k: String) -> bool:
			var want: Variant = g.unlock[k]
			return int(facts.get(k, 0)) >= int(want) if want is int else str(facts.get(k, "")) == str(want)))
