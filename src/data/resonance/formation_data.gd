class_name FormationData
extends Resource
## 複合役（同じ絵柄の複数ライン）1 種類の成立条件と倍率。
## ラインは ResonanceRules のビットで表す（横 3・斜め 2・縦 3）。

@export var id: StringName
@export var label: String = ""
@export var description: String = ""
## 1 ラインだけのときに対する倍率（%）。
@export var percent: int = 100
## すべて必要なライン / どれか 1 本が必要なライン / 必要な本数。
@export var all_of: int = 0
@export var any_of: int = 0
@export var min_lines: int = 0
## 9 マスすべてが必要か。
@export var full: bool = false


func matches(mask: int, lines: int, is_full: bool) -> bool:
	if full:
		return is_full
	return mask & all_of == all_of and (any_of == 0 or mask & any_of != 0) and lines >= min_lines
