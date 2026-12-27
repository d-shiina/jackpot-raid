class_name TrialPlay
extends RefCounted
## 試し打ち。仮のリール配列で、本番と同じ SlotMachine・SlotGame をもう 1 組作って回す。
## 本物の SlotGame・RunState・乱数・セーブには一切書き込まない（読むのは作るときの 1 回だけ）。
## ボーナスのフラグは写さない（いま内部で成立しているかどうかの手がかりになるため）。抽選は試し打ち専用の乱数。

const DUMMY_HP := 9999999
const DUMMY_ATTACK := 12

var game: SlotGame
var machine: SlotMachine
## 集計 { spins, damage, block, heal, max_hit, perfects, stops, wins: { 役: 回数 }, synergy: { ID: 回数 } }
var totals: Dictionary = {}
var last: Dictionary = {}


## source: 本物のゲーム（読むだけ）。build: 試す構成（複製して使う）。
static func create(source: SlotGame, build: ReelBuild, seed_value: int = 0) -> TrialPlay:
	var t := TrialPlay.new()
	t.machine = SlotMachine.new(source.base_config)
	t.machine.base_koma_per_sec = source.machine.base_koma_per_sec
	var g := SlotGame.new(t.machine, source.rules, RngService.new(seed_value), source.rush_rules, source.lottery.rules,
		source.announcer.config, source.omen.config, source.time_rules)
	t.game = g
	t.machine.slip_provider = g.provide_slip
	g.aim_offset_usec = source.aim_offset_usec
	g.aim_window_percent = source.aim_window_percent
	g.aim_chain = source.aim_chain
	g.synergies = source.synergies
	g.run_max_hp_bonus = source.run_max_hp_bonus
	for r in source._rush_relics:
		g.add_rush_relic(r)
	for r in source._time_relics:
		g.add_time_relic(r)
	for r in source._battle_relics:
		g.add_battle_relic(r)
	for r in source._lottery_relics:
		g.add_lottery_relic(r)
	g.awaken_styles = source.awaken_styles
	g.set_equipment_effects(source.equipment_effects.duplicate())
	if g.setting.value() != source.setting.value():
		g.setting.change(source.setting.value() - g.setting.value(), &"load")
	var ed := ReelBuildEditor.new(source.build_rules, source.rules, source.base_config)
	g.build.assign(build)
	t.machine.config = ed.config_of(g.build)
	t.machine.rebuild_reels()
	g.reel_build_changed.emit(g.build)
	g.turn_resolved.connect(t._on_spin)
	g.enemy_turn_resolved.connect(t._on_enemy)
	t.reset()
	return t


func reset() -> void:
	totals = {"spins": 0, "damage": 0, "block": 0, "heal": 0, "max_hit": 0, "perfects": 0, "stops": 0, "counter": 0, "wins": {}, "synergy": {}}
	last = {}
	var e := EnemyData.new()
	e.id = &"trial_dummy"
	e.display_name = "試し打ちの的"
	e.max_hp = DUMMY_HP
	var a := EnemyActionData.new()
	a.kind = &"attack"
	a.value = DUMMY_ATTACK
	e.actions.assign([a])
	game.start_battle(e)
	_refill()


func lever(t: int) -> bool:
	if machine.state != SlotMachine.State.IDLE or not game.can_play():
		return false
	_refill()
	return machine.lever_on(t)


func stop(reel: int, t: int) -> bool:
	return machine.stop_reel(reel, t)


func advance(t: int) -> void:
	machine.advance(t)


## 直前の回転で、その絵柄が有効ラインにそろったか（ワイルドで補ったものも含む）。
func lined_up(symbol: StringName) -> bool:
	return last.get("wins", []).any(func(w: Dictionary) -> bool: return w.symbol == symbol)


func is_spinning() -> bool:
	return machine.state != SlotMachine.State.IDLE


## 負けず・倒さずに続けられるように戻す。HP は半分にして、回復の量が見えるようにする。
func _refill() -> void:
	game.battle.player_hp = maxi(game.battle.player_max_hp / 2, 1)
	game.battle.player_poison = 0
	game.battle.enemy_hp = game.battle.enemy_max_hp


func _on_spin(r: Dictionary) -> void:
	last = r
	totals.spins += 1
	var dealt := 0
	for e: Dictionary in r.player_events:
		match e.type:
			&"damage_enemy":
				dealt += int(e.amount) + int(e.blocked)
			&"block":
				totals.block += int(e.amount)
			&"heal":
				totals.heal += int(e.amount)
		if e.has("synergy"):
			totals.synergy[e.synergy] = int(totals.synergy.get(e.synergy, 0)) + 1
	totals.damage += dealt
	totals.max_hit = maxi(totals.max_hit, dealt)
	last["dealt"] = dealt
	var seen := {}
	for w: Dictionary in r.wins:
		if not seen.has(w.symbol):
			seen[w.symbol] = true
			totals.wins[w.symbol] = int(totals.wins.get(w.symbol, 0)) + 1
	for g: int in r.reel_grades:
		totals.stops += 1
		if g == 0:
			totals.perfects += 1


func _on_enemy(events: Array) -> void:
	for e: Dictionary in events:
		if e.type == &"reflect":
			totals.counter += int(e.amount)
	_refill()
