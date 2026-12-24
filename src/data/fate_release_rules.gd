class_name FateReleaseRules
extends Resource
## 魔力ゲージ（FATE GAUGE）と運命解放（FATE RELEASE）の調整値。結果に効く値。
## 仕様: docs/FATE_RELEASE.md

@export_group("魔力ゲージ")
## 貯まる条件はデータではなく SlotGame が決める: 刻印（マーキング）がある回転で、3 リールとも自分で止めて ALL PERFECT。
@export var gauge_max: int = 10
## ALL PERFECT の連続回数ごとの獲得量（1 回目, 2 連続, 3 連続以上）。最後の値がそれ以降ずっと使われる。
@export var gain_by_streak: PackedInt32Array = PackedInt32Array([1, 2, 3])
@export_group("運命解放")
## 発動に要る魔力。gauge_max 以下にする（余った魔力は残る）。
@export var release_cost: int = 6
## いま使う効果の組（profiles のキー）。
@export var profile: StringName = &"three_spins"
## 効果の組: { spins: 続く回転数, speed_percent: リールの実速度 % }
@export var profiles: Dictionary = {
	&"three_spins": {"spins": 3, "speed_percent": 70},
	&"one_spin": {"spins": 1, "speed_percent": 50},
}
## 通常役の効果（%）。ボーナス役・防御回転の固定ブロック・自傷には掛けない。
@export var attack_percent: int = 200
@export var guard_percent: int = 200
@export var heal_percent: int = 200
## 目押し倍率との重ね方。&"multiply" = 掛ける（150% × 200% = 300%）、&"add" = 増加分を足す（150% + 100% = 250%）。
@export var combine: StringName = &"multiply"


func gain_for(streak: int) -> int:
	if gain_by_streak.is_empty() or streak <= 0:
		return 0
	return gain_by_streak[mini(streak, gain_by_streak.size()) - 1]


func spins() -> int:
	return maxi(int((profiles.get(profile, {}) as Dictionary).get("spins", 1)), 1)


func speed_percent() -> int:
	return clampi(int((profiles.get(profile, {}) as Dictionary).get("speed_percent", 100)), 1, 100)
