class_name SlotGame
extends RefCounted
## スロット1台と戦闘1つをつなぐ進行役（ロジック層）。
## レバーオンで内部抽選 → 停止のたびにリール制御 → 全停止で役判定・目押し判定 → 戦闘を解決。
## 表示側は turn_resolved / battle_started を聞いて見せるだけで、結果には関与しない。

## 戦闘の進行状態。レバーを引けるのは PLAYER_READY だけ。
## 表示側は「見せ終わった」ことを finish_player_presentation() / finish_enemy_turn() で知らせ、
## それまで次の PLAYER_READY へは進まない（固定の秒数ではなく、演出の完了で進む）。
enum Phase {
	TURN_START, PLAYER_READY, SPINNING, REEL_STOPPING, RESULT_RESOLVING, PLAYER_ATTACK, RUSH,
	ENEMY_PREPARING, ENEMY_ATTACK, ENEMY_RESOLVING, TURN_END, VICTORY, DEFEAT,
}

signal lottery_drawn(jackpot_flag: bool)
signal phase_changed(phase: Phase)
## ターンが始まった（残りスピンが回復した）。
signal turn_started(turn: int)
## 残りスピンを使い切り、敵が行動した。events は Battle.resolve_enemy の結果（確定済み）。
signal enemy_turn_resolved(events: Array)
signal reel_graded(reel: int, slip: int, grade: String)
## 1 スピンの結果。result: { wins, grade_percent, grade_name, line_bonus, player_events, jackpot, turn, spins_left }
## 名前は以前のまま（1 ターン 1 スピンだった頃の名残）。敵の行動は enemy_turn_resolved で別に届く。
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
var phase: Phase = Phase.TURN_START
## このターンの残りスピン。
var spins_left: int = 0
## 通常スピンを消費しない追加スピン（RUSH など）。残っている間はこちらから先に使い、敵のターンへは移らない。
var free_spins: int = 0
## 真なら演出の完了を待たずに進める（表示のないテスト・シミュレーション用）。
## 表示側は偽にして、finish_player_presentation() / finish_enemy_turn() で進める。
var auto_advance: bool = true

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
	free_spins = 0
	battle_started.emit()
	_begin_turn()


## レバーを引けるか。PLAYER_READY で、残りスピン（か追加スピン）があるときだけ。
## キーボード・マウスなど、どの入力経路もここを通す（SlotMachine の lever_gate）。
func can_play() -> bool:
	return phase == Phase.PLAYER_READY and (spins_left > 0 or free_spins > 0) and battle.outcome == Battle.Outcome.ONGOING


## 表示側: スピンの結果（当たりの演出・攻撃）を見せ終わった。
func finish_player_presentation() -> void:
	if phase != Phase.PLAYER_ATTACK:
		return
	if battle.outcome == Battle.Outcome.WIN:
		_set_phase(Phase.VICTORY)
	elif battle.outcome == Battle.Outcome.LOSE:
		_set_phase(Phase.DEFEAT)
	elif spins_left > 0 or free_spins > 0:
		_set_phase(Phase.PLAYER_READY)
	else:
		_start_enemy_turn()


## 表示側: 敵の攻撃の動きが始まった / 攻撃が届いて被弾・防御を見せている。
func begin_enemy_attack() -> void:
	if phase == Phase.ENEMY_PREPARING:
		_set_phase(Phase.ENEMY_ATTACK)


func begin_enemy_resolving() -> void:
	if phase == Phase.ENEMY_PREPARING or phase == Phase.ENEMY_ATTACK:
		_set_phase(Phase.ENEMY_RESOLVING)


## 表示側: 敵の行動（待機への復帰とカメラの戻りまで）を見せ終わった。二重に呼ばれても 1 回しか進まない。
func finish_enemy_turn() -> void:
	if phase != Phase.ENEMY_PREPARING and phase != Phase.ENEMY_ATTACK and phase != Phase.ENEMY_RESOLVING:
		return
	_set_phase(Phase.TURN_END)
	if battle.outcome == Battle.Outcome.LOSE:
		_set_phase(Phase.DEFEAT)
	elif battle.outcome == Battle.Outcome.WIN:
		_set_phase(Phase.VICTORY)
	else:
		_begin_turn()


func _set_phase(p: Phase) -> void:
	if phase == p:
		return
	phase = p
	phase_changed.emit(p)


func _begin_turn() -> void:
	spins_left = rules.spins_per_turn
	_set_phase(Phase.TURN_START)
	turn_started.emit(battle.turn)
	_set_phase(Phase.PLAYER_READY)


func _start_enemy_turn() -> void:
	_set_phase(Phase.ENEMY_PREPARING)
	var events := battle.resolve_enemy()
	enemy_turn_resolved.emit(events)
	if auto_advance:
		finish_enemy_turn()


## SlotMachine.slip_provider に渡す関数。
func provide_slip(reel: int, _press_pos_mk: int, base_index: int) -> int:
	return ReelControl.choose_slip(machine.config, rules, _stopped, reel, base_index, jackpot_flag)


func _on_lever(_t: int, _lock: int) -> void:
	# 追加スピン（RUSH など）が残っていればそちらを使い、通常の残りスピンは減らさない
	if free_spins > 0:
		free_spins -= 1
	else:
		spins_left = maxi(spins_left - 1, 0)
	_set_phase(Phase.SPINNING)
	_stopped.clear()
	_slips.clear()
	# 抽選はレバーオンのたびに必ず1回引く（フラグ持ち越し中でも乱数の消費数を変えない）
	var roll := rng.game.randi_range(1, maxi(rules.jackpot_odds, 1))
	if roll == 1 or force_jackpot:
		jackpot_flag = true
	force_jackpot = false
	lottery_drawn.emit(jackpot_flag)


func _on_stop_accepted(reel: int, info: Dictionary) -> void:
	_set_phase(Phase.REEL_STOPPING)
	_stopped[reel] = info.target_index
	# 最初に止めたリールには狙う相手がいないので、目押し判定は2本目以降で行う
	if _stopped.size() >= 2:
		_slips.append(info.slip)
		reel_graded.emit(reel, info.slip, rules.grade_name(info.slip))


func _on_all_stopped(indices: PackedInt32Array) -> void:
	_set_phase(Phase.RESULT_RESOLVING)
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
		"turn": battle.turn,
		"spins_left": spins_left,
	}
	if battle.outcome == Battle.Outcome.ONGOING:
		result.player_events = battle.resolve_player(wins, grade_percent, bonus, mults, bolt_count)
	_set_phase(Phase.PLAYER_ATTACK)
	turn_resolved.emit(result)
	if auto_advance:
		finish_player_presentation()
