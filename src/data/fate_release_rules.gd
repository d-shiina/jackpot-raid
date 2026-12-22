class_name FateReleaseRules
extends Resource
## 魔力ゲージ（FATE GAUGE）と運命解放（FATE RELEASE）の調整値。結果に効く値。
## 仕様: docs/FATE_RELEASE.md

@export_group("魔力ゲージ")
@export var gauge_max: int = 10
## ALL PERFECT の連続回数ごとの獲得量（1 回目, 2 連続, 3 連続以上）。最後の値がそれ以降ずっと使われる。
@export var gain_by_streak: PackedInt32Array = PackedInt32Array([1, 2, 3])
## 「PERFECT」とみなす基準。
##   &"grade" : 画面に出る判定（滑りを含む）
##   &"press" : 滑りを除いた押し位置だけで見る（リール制御に滑らされても損をしない。適当に押しても半分は通る）
##   &"target": 狙うと決めた絵柄（SlotGame.aim_target。マーキング）の中心と押し位置の差だけで見る。早い側・遅い側の両方を許し、
##              滑りは関係しない。狙いを決めていない回転では魔力は増えない。
##              2026-12-22 に人間が選んだ既定
@export var perfect_basis: StringName = &"target"

@export_group("運命解放")
## いま使う効果の組（profiles のキー）。
@export var profile: StringName = &"three_spins"
## 効果の組: { spins: 続く回転数, speed_percent: リールの実速度 % }
@export var profiles: Dictionary = {
	&"three_spins": {"spins": 3, "speed_percent": 70},
	&"one_spin": {"spins": 1, "speed_percent": 50},
}
## 通常役の効果（%）。ボーナス役・防御回転の固定ブロック・自傷には掛けない。
@export var attack_percent: int = 150
@export var guard_percent: int = 150
@export var heal_percent: int = 150
## 目押し倍率との重ね方。&"multiply" = 掛ける（150% × 150% = 225%）、&"add" = 増加分を足す（150% + 50% = 200%）。
@export var combine: StringName = &"multiply"


func gain_for(streak: int) -> int:
	if gain_by_streak.is_empty() or streak <= 0:
		return 0
	return gain_by_streak[mini(streak, gain_by_streak.size()) - 1]


func spins() -> int:
	return maxi(int((profiles.get(profile, {}) as Dictionary).get("spins", 1)), 1)


func speed_percent() -> int:
	return clampi(int((profiles.get(profile, {}) as Dictionary).get("speed_percent", 100)), 1, 100)
