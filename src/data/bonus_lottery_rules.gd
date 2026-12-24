class_name BonusLotteryRules
extends Resource
## ボーナス役（BAR・赤 777・虹 777）の内部抽選と、目押しの恩恵の調整値（すべて暫定）。
## 確率は「分母」で持ち、抽選は 100 万分率（ppm）の整数で行う。浮動小数は使わない。
## 仕様: docs/SLOT_SPEC.md 6〜9 章

const PPM := 1000000

## 抽選する役（この順に排他で区間を割り当てる）。
@export var roles: Array[StringName] = [&"bar", &"seven", &"rainbow_seven"]
## 設定ごとの分母。[設定 - 1][役]。1/30 なら 30。0 は「成立しない」。
@export var denominators: Array[PackedInt32Array] = [
	PackedInt32Array([30, 80, 500]),
	PackedInt32Array([28, 75, 450]),
	PackedInt32Array([26, 70, 400]),
	PackedInt32Array([24, 65, 350]),
	PackedInt32Array([22, 60, 300]),
	PackedInt32Array([20, 50, 250]),
]
## 補正後の合計確率の上限（ppm）。補正を重ねても「毎回成立」にはしない。
@export var total_cap_ppm: int = 500000
## RUSH のランクごとの確率補正（%）。[通常時, JACKPOT RUSH, HEAVEN'S GATE, GOD'S DOMAIN]。
@export var rush_percent: PackedInt32Array = PackedInt32Array([100, 100, 100, 100])

@export_group("目押しの恩恵（ボーナス）")
## PERFECT で揃えたときの上位 RUSH への昇格抽選の確率（bp）。仕様に値が無いので暫定。
@export var perfect_promote_bp: int = 3000
@export var perfect_stock: int = 1
@export var great_stock: int = 1

@export_group("狙え演出")
## 告知済みのボーナスを持ち越している回転で「狙え！」を出す。
@export var aim_prompt_after_announce: bool = true
## 狙え中のリール速度（%）。100 は変えない（未確定 U-512。速度は目押しの難しさを直接変えるため既定は据え置き）。
@export var aim_reel_speed_percent: int = 100


## 設定 setting の基本確率（ppm）。[役] の並び。
func base_ppm(setting: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if denominators.is_empty():
		for r in roles:
			out.append(0)
		return out
	var row: PackedInt32Array = denominators[clampi(setting - 1, 0, denominators.size() - 1)]
	for i in roles.size():
		var den := row[i] if i < row.size() else 0
		out.append((PPM + den / 2) / den if den > 0 else 0)
	return out
