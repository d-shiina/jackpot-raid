class_name CharacterState
extends RefCounted
## 1 人ぶんの固有能力と必殺技の途中経過（連撃の段階・共鳴の魔力・必殺技の回数）。乱数・時刻・ノードに依存しない。
## キャラクターを選んでいない（kit == null）ときは、何も起きない。

var kit: CharacterKit
## このターンの攻撃役の回数と、連撃の段階（ALL PERFECT で多く進む）。
var chain_count: int = 0
var chain_stage: int = 0
## このターンに共鳴で得た魔力。
var resonance: int = 0
## この戦闘で必殺技を使った回数。
var used: int = 0
## 予約した必殺技に払った魔力（0 なら予約していない）。
var paid: int = 0
## 複合役でたまった、次の必殺技の威力（+%）。使うと 0 に戻る。
var ultimate_boost: int = 0


func _init(p_kit: CharacterKit = null) -> void:
	kit = p_kit


func begin_battle() -> void:
	used = 0
	ultimate_boost = 0
	begin_turn()


func begin_turn() -> void:
	chain_count = 0
	chain_stage = 0
	resonance = 0
	paid = 0


static func is_attack_spin(roles: Array) -> bool:
	return roles.any(func(r: StringName) -> bool: return not SpinAction.is_support(r))


## 連撃: 攻撃役の成立したスピンで段階を進め、このスピンの与ダメージの増加（%）を返す。
func advance_chain(roles: Array, all_perfect: bool) -> int:
	if kit == null or kit.ability == null or kit.ability.chain_percent.is_empty() or not is_attack_spin(roles):
		return 0
	chain_count += 1
	chain_stage = mini(chain_stage + 1 + (kit.ability.chain_perfect_steps if all_perfect else 0), max_stage())
	return chain_bonus()


## 攻撃役の複合役: 連撃を余分に進め、増えたぶんの与ダメージ（%）を返す。連撃が始まっている回転だけ。
func advance_formation(formations: Array) -> int:
	if kit == null or kit.ability == null:
		return 0
	var a := kit.ability
	if a.formation_ultimate_percent > 0 and not formations.is_empty():
		ultimate_boost = mini(ultimate_boost + a.formation_ultimate_percent, a.formation_ultimate_cap)
	if a.formation_chain_steps == 0 or chain_stage == 0 or not formations.any(func(f: Dictionary) -> bool: return not SpinAction.is_support(f.symbol)):
		return 0
	var before := chain_bonus()
	chain_stage = mini(chain_stage + a.formation_chain_steps, max_stage())
	return chain_bonus() - before


## 縦役で得る、固有能力の魔力（魔力共鳴と同じ上限）。
func resonance_mana(resonances: Array) -> int:
	if kit == null or kit.ability == null:
		return 0
	var n := 0
	for r: Dictionary in resonances:
		n += int(kit.ability.resonance_mana.get(r.symbol, 0))
	if kit.ability.mana_turn_cap > 0:
		n = clampi(n, 0, maxi(kit.ability.mana_turn_cap - resonance, 0))
	resonance += n
	return n


func max_stage() -> int:
	return kit.ability.chain_percent.size() if kit != null and kit.ability != null else 0


## いまの段階の与ダメージの増加（%）。
func chain_bonus() -> int:
	return kit.ability.chain_percent[chain_stage - 1] if chain_stage > 0 else 0


## このスピンで得る魔力（連撃と共鳴の合計）。advance_chain のあとに 1 回だけ呼ぶ。
func mana_for(roles: Array, all_perfect: bool) -> int:
	if kit == null or kit.ability == null:
		return 0
	var a := kit.ability
	var out := 0
	if is_attack_spin(roles) and chain_count > 0 and chain_count <= a.chain_mana.size():
		out += a.chain_mana[chain_count - 1]
	if roles.any(func(r: StringName) -> bool: return a.mana_roles.has(r)):
		var n := a.mana_per_spin + (a.mana_perfect_add if all_perfect else 0)
		if a.mana_turn_cap > 0:
			n = mini(n, a.mana_turn_cap - resonance)
		resonance += n
		out += n
	return out


## 次の必殺技に要る魔力。
func cost(gauge_max: int) -> int:
	if kit == null or kit.ultimate == null:
		return 0
	return mini(kit.ultimate.cost + kit.ultimate.cost_step * used, gauge_max)
