class_name PartyLinkData
extends Resource
## 仲間と条件がそろうと起きる連携（docs/MULTIPLAYER.md 8 章）。判定はターンの終わりに 1 回だけ。

@export var id: StringName
@export var label: String = ""
@export var description: String = ""
## 対象の役。空なら「全員が同じ役を 1 つ持っている」で判定する。
@export var roles: Array[StringName] = []
## キャラクターごとの担当 { キャラクターの id: 役 }。空でなければ roles の代わりに、それぞれ別の人がそろえたかで判定する。
@export var pair: Dictionary = {}
## 何人で成立するか（0 なら立っている全員。2 人未満では成立しない）。
@export var members: int = 2
## 同じ group の連携は、並びで先にあるものだけが起きる。
@export var group: StringName = &""

@export_group("効果")
## 対象の役で全員が与えたダメージの合計に対する追撃（%）。roles が空なら、そろった役で数える。
@export var strike_percent: int = 0
## 全員が得るブロック。
@export var block: int = 0
## 全員の回復。
@export var heal: int = 0
## 追撃が当たる前に加えるブレイク値。
@export var break_points: int = 0
