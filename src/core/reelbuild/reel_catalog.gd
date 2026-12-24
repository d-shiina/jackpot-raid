class_name ReelCatalog
extends RefCounted
## 絵柄とエンチャントの定義の一覧（定義データ）。リール構築・効果の解決・表示が共通で使う。

const SPECIAL_DIR := "res://data/symbols/special/"
const ENCHANT_DIR := "res://data/enchants/"

var symbols: Dictionary = {}
var enchants: Dictionary = {}


## 標準の一覧（data/symbol_set.tres ＋ 特殊絵柄 ＋ エンチャント）。
static func load_default() -> ReelCatalog:
	var c := ReelCatalog.new()
	var sset: SymbolSet = load("res://data/symbol_set.tres")
	for s in sset.symbols:
		c.symbols[s.id] = s
	for f in _list(SPECIAL_DIR):
		var s: SymbolData = load(SPECIAL_DIR + f)
		c.symbols[s.id] = s
	for f in _list(ENCHANT_DIR):
		var e: EnchantData = load(ENCHANT_DIR + f)
		c.enchants[e.id] = e
	return c


static func _list(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in ResourceLoader.list_directory(dir):
		if f.ends_with(".tres"):
			out.append(f)
	out.sort()
	return out


func has_symbol(id: StringName) -> bool:
	return symbols.has(id)


func get_symbol(id: StringName) -> SymbolData:
	return symbols.get(id)


## 絵柄 id から進化できる先（枝分かれの順は id の順）。
func evolutions_of(id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for k: StringName in symbols:
		if (symbols[k] as SymbolData).evolves_from == id and id != &"":
			out.append(k)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## 役の判定で使う絵柄（特殊絵柄なら元の絵柄）。
func role_of(id: StringName) -> StringName:
	var s: SymbolData = symbols.get(id)
	return s.role_symbol() if s != null else id
