class_name ReelCell
extends RefCounted
## リールの 1 コマ（ラン中の個体データ）。同じ剣でも強化値やエンチャントが違う個体として扱う。
## 絵柄の種類・テクスチャ・レア度などは定義（SymbolData）から引く。

var instance_id: int = 0
var symbol_id: StringName = &""
var upgrade_level: int = 0
## 付けた属性（&"none" なら絵柄の定義の属性）。
var element: StringName = &"none"
var enchantment_id: StringName = &""
var is_locked: bool = false
## 共鳴刻印の番号（0 = なし）。縦に見えている 3 コマが同じ番号なら、その共鳴が強まる。
var seal: int = 0
## 黄金化したか。役か共鳴に含まれるとゴールドが増え、効果も上がる。
var golden: bool = false


static func make(p_id: int, p_symbol: StringName) -> ReelCell:
	var c := ReelCell.new()
	c.instance_id = p_id
	c.symbol_id = p_symbol
	return c


func copy() -> ReelCell:
	var c := ReelCell.new()
	c.instance_id = instance_id
	c.symbol_id = symbol_id
	c.upgrade_level = upgrade_level
	c.element = element
	c.enchantment_id = enchantment_id
	c.is_locked = is_locked
	c.seal = seal
	c.golden = golden
	return c


func to_dict() -> Dictionary:
	return {"id": instance_id, "symbol": String(symbol_id), "upgrade": upgrade_level, "element": String(element),
		"enchant": String(enchantment_id), "locked": is_locked, "seal": seal, "golden": golden}


static func from_dict(d: Dictionary) -> ReelCell:
	var c := ReelCell.new()
	c.instance_id = int(d.get("id", 0))
	c.symbol_id = StringName(d.get("symbol", ""))
	c.upgrade_level = int(d.get("upgrade", 0))
	c.element = StringName(d.get("element", "none"))
	c.enchantment_id = StringName(d.get("enchant", ""))
	c.is_locked = bool(d.get("locked", false))
	c.seal = int(d.get("seal", 0))
	c.golden = bool(d.get("golden", false))
	return c
