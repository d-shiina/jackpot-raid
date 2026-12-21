class_name RushRelicData
extends Resource
## RUSH・設定・SECOND WIND に効くレリック 1 種類の定義。効果は値の組み合わせで表す（コードに個別の分岐を書かない）。
## 装備・セット効果も同じ形（RushModifiers に足し込む）で効かせる。

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""

@export_group("設定")
## 取得時に設定を増減する量。
@export var setting_delta: int = 0
## 0 以外なら設定をこの値に固定する（ほかの増減を無視）。
@export var setting_fixed: int = 0
## 設定が最大に初めて到達したとき、このランクへ突入（昇格）する。-1 で効果なし。
@export var rank_on_first_max_setting: int = -1

@export_group("戦闘")
## 最大 HP の増減（%）。-20 = 20% 低下。
@export var max_hp_percent: int = 0
## 攻撃倍率の加算（%）。通常戦闘と RUSH の両方に掛かる（未確定 U-407）。
@export var attack_bonus_percent: int = 0

@export_group("RUSH")
## RUSH 突入時に得るストック。
@export var entry_stock: int = 0
## この絵柄が成立したとき（RUSH 中、1 ラインごと）に、確率 stock_trigger_bp でストックを stock_trigger_amount 得る。
@export var stock_trigger_symbol: StringName = &""
@export var stock_trigger_bp: int = 0
@export var stock_trigger_amount: int = 1

@export_group("SECOND WIND")
@export var second_wind_extra_spins: int = 0
## 最終回転の引き戻し確率の倍率（%）。200 = 2 倍。0 は効果なし。
@export var second_wind_last_spin_percent: int = 0
## 復帰時に得るストック。
@export var second_wind_return_stock: int = 0
## 復帰時に上げるランクの段数。
@export var second_wind_return_rank_up: int = 0
