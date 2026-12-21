class_name SymbolSet
extends Resource
## ゲームで使用する絵柄の一覧。配列の並び順がアトラス上の番号になる。

@export var symbols: Array[SymbolData] = []


func index_of(id: StringName) -> int:
	for i in symbols.size():
		if symbols[i].id == id:
			return i
	return -1


func get_symbol(id: StringName) -> SymbolData:
	var i := index_of(id)
	return symbols[i] if i >= 0 else null
