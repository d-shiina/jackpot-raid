class_name SymbolData
extends Resource
## 絵柄1種類の定義（定義データ。ラン中の個体は ReelCell）。
## 特殊絵柄（吸血の剣など）は base_symbol に元の絵柄を持ち、役の判定では元の絵柄として扱う。
## 能力は effect の「効果の部品」の組み合わせで表す（SymbolEffects）。絵柄ごとの分岐をコードに書かない。

@export var id: StringName
@export var display_name: String = ""
@export var texture: Texture2D
## 発光演出で使う色。
@export var glow_color: Color = Color(1.0, 0.85, 0.4)

@export_group("リール構築")
## 役の判定で使う元の絵柄（&"" なら id 自身）。吸血の剣 → &"sword"。
@export var base_symbol: StringName = &""
## common / rare / epic / legendary
@export var rarity: StringName = &"common"
## 属性（none / fire / ice / thunder / blood / light / time など）。見た目（VFX）の手がかり。
@export var element: StringName = &"none"
@export_multiline var description: String = ""
## 効果の部品（SymbolEffects.KEYS）。例: { "lifesteal_percent": 10 }
@export var effect: Dictionary = {}


## 役の判定で使う絵柄。
func role_symbol() -> StringName:
	return base_symbol if base_symbol != &"" else id
