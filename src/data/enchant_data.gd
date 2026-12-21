class_name EnchantData
extends Resource
## エンチャント（コマに付ける属性・特殊能力）の定義。効果は SymbolData.effect と同じ部品。

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var element: StringName = &"none"
@export var effect: Dictionary = {}
