class_name ReelStrip
extends Resource
## リール1本の配列。
## index が大きい絵柄ほど「上」にあり、回転すると index の大きい絵柄が順に降りてくる。
## 停止位置 p のとき、上段 = p+1、中段 = p、下段 = p-1（いずれも配列長で剰余）。

@export var symbols: Array[StringName] = []


func length() -> int:
	return symbols.size()


func symbol_at(index: int) -> StringName:
	return symbols[posmod(index, symbols.size())]
