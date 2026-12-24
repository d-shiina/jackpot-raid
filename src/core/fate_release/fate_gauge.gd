class_name FateGauge
extends RefCounted
## 1 人ぶんの魔力ゲージと運命解放の状態。乱数・時刻・ノードに依存しない。
## マルチプレイではプレイヤーごと（SlotGame ごと）に 1 つ持つ。共有しない。

var rules: FateReleaseRules
var mana: int = 0
## ALL PERFECT の連続回数。運命解放中は数えない。
var streak: int = 0
## 運命解放の残り回転数（0 なら解放中ではない）。
var release_left: int = 0


func _init(p_rules: FateReleaseRules) -> void:
	rules = p_rules


## 戦闘の開始・終了で空にする。
func reset() -> void:
	mana = 0
	streak = 0
	release_left = 0


## 発動に要るぶんの魔力があるか。
func is_ready() -> bool:
	return mana >= cost()


func is_active() -> bool:
	return release_left > 0


## 発動に要る魔力。
func cost() -> int:
	return clampi(rules.release_cost, 1, rules.gauge_max)


func can_release() -> bool:
	return is_ready() and not is_active()


## 発動。要るぶんだけ魔力を使い、余りは残す。
func release() -> bool:
	if not can_release():
		return false
	mana -= cost()
	streak = 0
	release_left = rules.spins()
	return true


## キャラクターの固有能力で得た魔力。実際に増えたぶんを返す。
func gain(amount: int) -> int:
	var before := mana
	mana = clampi(mana + amount, 0, rules.gauge_max)
	return mana - before


## 1 回転の終わり。all_perfect: プレイヤー自身が 3 リールを止めて、すべて PERFECT だったか。
## released: この回転が運命解放中だったか。
## 戻り値: { gained, streak, became_ready, release_ended }
func on_spin_end(all_perfect: bool, released: bool) -> Dictionary:
	var out := {"gained": 0, "streak": streak, "became_ready": false, "release_ended": false}
	if released:
		# 自己循環を防ぐ: 解放中は魔力も連続回数も動かない
		release_left = maxi(release_left - 1, 0)
		out.release_ended = release_left == 0
		return out
	if not all_perfect:
		streak = 0
		out.streak = 0
		return out
	streak += 1
	var before := mana
	mana = mini(mana + rules.gain_for(streak), rules.gauge_max)
	out.gained = mana - before
	out.streak = streak
	out.became_ready = before < cost() and is_ready()
	return out


func snapshot() -> Dictionary:
	return {"mana": mana, "max": rules.gauge_max, "cost": cost(), "streak": streak, "ready": can_release(), "active": is_active(),
		"release_left": release_left, "release_spins": rules.spins(), "speed_percent": rules.speed_percent(),
		"power_percent": rules.attack_percent}
