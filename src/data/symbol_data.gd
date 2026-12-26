class_name SymbolData
extends Resource
## 絵柄1種類の定義（定義データ。ラン中の個体は ReelCell）。
## 特殊絵柄（吸血の剣など）は base_symbol に元の絵柄を持ち、役の判定では元の絵柄として扱う。
## 能力は effect の「効果の部品」の組み合わせで表す（SymbolEffects）。絵柄ごとの分岐をコードに書かない。

@export var id: StringName
@export var display_name: String = ""
@export var texture: Texture2D
## リールと一覧に貼るときの絵（tools/art/build_reel_symbols.py が texture から整えたもの）。無ければ texture のまま。
@export var reel_texture: Texture2D
## 発光演出で使う色。
@export var glow_color: Color = Color(1.0, 0.85, 0.4)

@export_group("リール構築")
## 役の判定で使う元の絵柄（&"" なら id 自身）。吸血の剣 → &"sword"。
@export var base_symbol: StringName = &""
## common / rare / epic / legendary
@export var rarity: StringName = &"common"
## 属性（none / fire / ice / thunder / blood / light / time など）。見た目（VFX）の手がかり。
@export var element: StringName = &"none"
## 進化（報酬の「進化」）の元になる絵柄。&"" なら進化では手に入らない。1 つの絵柄から複数へ枝分かれしてよい。
@export var evolves_from: StringName = &""
## 進化でしか手に入らないか（「絵柄を足す」には出さない）。
@export var evolved_only: bool = false
## 系譜の名前（「連撃」「血」など）。進化を選ぶときに、戦い方の向きを短く示す。
@export var evolve_path: String = ""
@export_multiline var description: String = ""
## 効果の部品（SymbolEffects.KEYS）。例: { "lifesteal_percent": 10 }
@export var effect: Dictionary = {}


## 役の判定で使う絵柄。
func role_symbol() -> StringName:
	return base_symbol if base_symbol != &"" else id
