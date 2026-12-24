class_name RushPhase
extends RefCounted
## RUSH フェーズの進行（何人でも同じ。ソロは 1 人）。全員の基本回転が終わったあとに開き、
## RUSH 中のプレイヤーは同時に消化する。1 フェーズの消化回数に上限を置き、残りは次ターンへ繰り越す。
## 基本回転の回転権とは独立に数える（ここは RUSH 回転・SECOND WIND 回転だけを数える）。

var spins_per_phase: int = 0
var _used: Dictionary = {}
var _open: bool = false


func _init(p_spins_per_phase: int) -> void:
	spins_per_phase = p_spins_per_phase


## フェーズを開く。players: プレイヤー ID の配列。
func begin(players: Array) -> void:
	_used.clear()
	for p in players:
		_used[p] = 0
	_open = true


func is_open() -> bool:
	return _open


## このフェーズでまだ回せるか（rush_active: そのプレイヤーが RUSH / SECOND WIND 中か）。
func can_spin(player: Variant, rush_active: bool) -> bool:
	if not _open or not rush_active or not _used.has(player):
		return false
	return spins_per_phase <= 0 or int(_used[player]) < spins_per_phase


func record_spin(player: Variant) -> void:
	_used[player] = int(_used.get(player, 0)) + 1


func used(player: Variant) -> int:
	return int(_used.get(player, 0))


## まだ回せる人がいなければフェーズを閉じる。actives: { プレイヤー ID: RUSH 中か }
func finish_if_done(actives: Dictionary) -> bool:
	for p in actives:
		if can_spin(p, actives[p]):
			return false
	_open = false
	return true
