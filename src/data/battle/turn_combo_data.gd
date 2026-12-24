class_name TurnComboData
extends Resource
## 1 ターンに貯めた成立役の組み合わせ 1 つ（docs/BATTLE_PHASE.md 4 章）。
## 条件は「そのタグを持つスピンの数」。タグは SpinAction.tags() のもの（役の名前と、attack / guard / heal / boost / bonus）。

@export var id: StringName
@export var label: String = ""
@export var description: String = ""
## { タグ: 必要なスピン数 }。すべて満たすと成立する。
@export var requires: Dictionary = {}
## これらのタグが 1 つでもあると成立しない。
@export var excludes: Array[StringName] = []
## 順番のある条件。タグをこの順に成立させると成立する（あいだに別の役やハズレが挟まってもよい）。空なら順番を見ない。
## タグ attack は大当たりの役でもよい。miss は何も成立しなかった回転。
@export var sequence: Array[StringName] = []
## 同じ役が何スピンで成立すればよいか（0 なら見ない）。成立した役だけに効果が掛かる。
@export var same_role: int = 0
## 同じ group の組み合わせは、並びで先にあるものだけが効く（3 連と 2 連の重複を防ぐ）。
@export var group: StringName = &""

@export_group("効果（%）")
@export var attack_add: int = 0
@export var guard_add: int = 0
@export var heal_add: int = 0
## ブロックで防いだダメージのうち反撃する割合。
@export var reflect_percent: int = 0

@export_group("締めの一撃（攻撃のあとに 1 回。BattleFinishers）")
## いまのブロックの % で殴る。
@export var block_strike: int = 0
## たまった電力に、この量を足して敵全体へ放電する。
@export var volt_strike: int = 0
## このターンに自分で払った HP の % で殴り、与えたダメージの strike_heal % を回復する（最大 HP の strike_heal_cap % まで）。
@export var paid_strike: int = 0
@export var strike_heal: int = 0
@export var strike_heal_cap: int = 15
## このターンに与えたダメージの % を、敵全体へもう一度。echo_symbol の役として扱う。shock は付ける脆弱。
@export var echo_all: int = 0
@export var echo_symbol: StringName = &"wild"
@export var shock: int = 0
## 敵の行動の前に得るブロック。
@export var end_block: int = 0


func is_finisher() -> bool:
	return block_strike + volt_strike + paid_strike + echo_all + end_block > 0


## 1 スピンのタグが、条件のタグ want を満たすか。
static func fits(tags: Array[StringName], want: StringName) -> bool:
	return tags.has(want) or (want == &"attack" and tags.has(&"bonus"))
