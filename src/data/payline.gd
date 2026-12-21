class_name Payline
extends Resource
## 有効ライン1本の定義。各リールでどの段を通るかを並べる。
## 段は -1 = 上段, 0 = 中段, 1 = 下段。レリックで V字などを追加するときもこのデータを足すだけ。

@export var id: StringName
@export var display_name: String = ""
## リールごとの段（左から順）。
@export var rows: PackedInt32Array = PackedInt32Array([0, 0, 0])
## このライン固有の倍率（レリックで変更可能にするための受け口）。
@export var multiplier: int = 1
