class_name SymbolData
extends Resource
## 絵柄1種類の定義。効果（戦闘への影響）は Phase 1D で追加する。

@export var id: StringName
@export var display_name: String = ""
@export var texture: Texture2D
## 発光演出で使う色。
@export var glow_color: Color = Color(1.0, 0.85, 0.4)
