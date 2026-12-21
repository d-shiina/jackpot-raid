class_name SlotGame
extends RefCounted
## スロット1台と戦闘1つをつなぐ進行役（ロジック層）。
## レバーオンで内部抽選 → 停止のたびにリール制御 → 全停止で役判定・目押し判定 → 戦闘を解決。
## 表示側は turn_resolved / battle_started を聞いて見せるだけで、結果には関与しない。

signal lottery_drawn(jackpot_flag: bool)
signal reel_graded(reel: int, slip: int, grade: String)
## result: { wins, grade_percent, grade_name, line_bonus, player_events, enemy_events, jackpot }
signal turn_resolved(result: Dictionary)
signal battle_started

var machine: SlotMachine
var rules: GameRules
var rng: RngService
var battle: Battle
## 大当たりフラグ（揃うまで持ち越す）。
var jackpot_flag: bool = false
## デバッグ用: 次のレバーオンで必ず大当たりフラグを立てる。
var force_jackpot: bool = false

var _stopped: Dictionary = {}
var _slips: Array[int] = []


func _init(p_machine: SlotMachine, p_rules: GameRules, p_rng: RngService) -> void:
	machine = p_machine
	rules = p_rules
	rng = p_rng
	machine.lever_pulled.connect(_on_lever)
	machine.reel_stop_accepted.connect(_on_stop_accepted)
	machine.all_reels_stopped.connect(_on_all_stopped)
	start_battle()


func start_battle() -> void:
	battle = Battle.new(rules)
	jackpot_flag = false
	battle_started.emit()


## レバーを引けるか（勝敗が付いたら引けない）。
func can_play() -> bool:
	return battle.outcome == Battle.Outcome.ONGOING


## SlotMachine.slip_provider に渡す関数。
func provide_slip(reel: int, _press_pos_mk: int, base_index: int) -> int:
	return ReelControl.choose_slip(machine.config, rules, _stopped, reel, base_index, jackpot_flag)


func _on_lever(_t: int, _lock: int) -> void:
	_stopped.clear()
	_slips.clear()
	# 抽選はレバーオンのたびに必ず1回引く（フラグ持ち越し中でも乱数の消費数を変えない）
	var roll := rng.game.randi_range(1, maxi(rules.jackpot_odds, 1))
	if roll == 1 or force_jackpot:
		jackpot_flag = true
	force_jackpot = false
	lottery_drawn.emit(jackpot_flag)


func _on_stop_accepted(reel: int, info: Dictionary) -> void:
	_stopped[reel] = info.target_index
	# 最初に止めたリールには狙う相手がいないので、目押し判定は2本目以降で行う
	if _stopped.size() >= 2:
		_slips.append(info.slip)
		reel_graded.emit(reel, info.slip, rules.grade_name(info.slip))


func _on_all_stopped(indices: PackedInt32Array) -> void:
	var config := machine.config
	var wins := LineJudge.evaluate(config, rules, indices)
	var percent_sum := 0
	var worst := 0
	for s in _slips:
		percent_sum += rules.grade_percent(s)
		worst = maxi(worst, s)
	var grade_percent := percent_sum / _slips.size() if not _slips.is_empty() else 100
	var jackpot := false
	var bolt_count := 0
	for w in wins:
		if w.symbol == rules.jackpot_symbol:
			jackpot = true
	for r in indices.size():
		for row in [-1, 0, 1]:
			if config.strips[r].symbol_at(indices[r] - row) == &"bolt":
				bolt_count += 1
	if jackpot:
		jackpot_flag = false
	var mults := PackedInt32Array()
	for line in config.paylines:
		mults.append(line.multiplier)
	var bonus := config.line_bonus(wins.size())
	var result := {
		"wins": wins,
		"grade_percent": grade_percent,
		"grade_name": rules.grade_name(worst) if not wins.is_empty() else "",
		"line_bonus": bonus,
		"jackpot": jackpot,
		"player_events": [] as Array[Dictionary],
		"enemy_events": [] as Array[Dictionary],
	}
	if battle.outcome == Battle.Outcome.ONGOING:
		result.player_events = battle.resolve_player(wins, grade_percent, bonus, mults, bolt_count)
		result.enemy_events = battle.resolve_enemy()
	turn_resolved.emit(result)
