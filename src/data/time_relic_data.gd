class_name TimeRelicData
extends Resource
## 時間干渉に効くレリック・装備・セット効果 1 種類の定義。効果は値の組み合わせで表す。
## 装備（レバー・魔導基板・リール）とセット効果も同じ形で TimeModifiers に足し込む（装備システムは未実装、docs/EQUIPMENT_SYSTEM.md）。

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
## 入手の形（relic / lever / board / reel / set）。効果の計算では区別しない。
@export var kind: StringName = &"relic"

@export_group("ASSIST_SLOW")
## 「狙え！」・リーチでの減速の確率に足す（bp）。
@export var assist_bp: int = 0
## 減速の段階を指定する（空なら TimeRules の既定）。
@export var assist_level: StringName = &""
## 減速が続く回転数に足す。
@export var assist_extra_spins: int = 0
## この絵柄のリーチで、残りのリールを確率 reach_slow_bp で減速する（時詠みのリール）。
@export var reach_slow_symbol: StringName = &""
@export var reach_slow_bp: int = 0
@export var reach_slow_level: StringName = &"light"
## 通常時のリール速度（%）。100 で変化なし。110 = 1.1 倍速（時間系の代償）。複数あれば掛け合わせる。
@export var base_speed_percent: int = 100

@export_group("目押し")
## 減速中のリールを PERFECT・GREAT で止めたときの追加攻撃（1 リールごと）。
@export var slow_success_damage: int = 0
## 減速中の目押し成功で得る魔力（魔力の仕組みは未実装。出来事だけ出す）。
@export var slow_success_mana: int = 0

@export_group("予告")
## 内部成立時に、対象絵柄が短く光る演出を出す確率（bp）。告知用の乱数で抽選（結果には効かない）。
@export var foresight_bp: int = 0
## 運命干渉の発生率の倍率（%）。期待度は変わらない。
@export var fate_rate_percent: int = 100

@export_group("FATE REVERSAL")
## 1 戦闘ごとの運命逆転の回数（モルの懐中時計）。
@export var reversal_charges: int = 0
## 回数がある間の運命逆転の確率（bp）。
@export var reversal_bp: int = 0
