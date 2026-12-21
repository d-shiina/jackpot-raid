class_name SlotGame
extends RefCounted
## スロット1台と戦闘1つをつなぐ進行役（ロジック層）。
## レバーオンで内部抽選 → 停止のたびにリール制御 → 全停止で役判定・目押し判定 → 戦闘を解決。
## 表示側は turn_resolved / battle_started を聞いて見せるだけで、結果には関与しない。

signal lottery_drawn(jackpot_flag: bool)
signal reel_graded(reel: int, slip: int, grade: String)
## result: { wins, grade_percent, grade_name, line_bonus, player_events, enemy_events, jackpot,
##           spin_mode, attack_percent, rush_events, rush, enemy_acted }
signal turn_resolved(result: Dictionary)
signal battle_started
## RUSH・設定の出来事 1 件ごと（演出の入口。種類は docs/RUSH_SYSTEM.md 7 章）。turn_resolved より先に届く。
signal rush_event(event: Dictionary)
## RUSH の HUD に出す値が変わった（RushController.hud_snapshot()）。
signal rush_changed(snapshot: Dictionary)

var machine: SlotMachine
var rules: GameRules
var rng: RngService
var battle: Battle
## RUSH の調整値。
var rush_rules: RushRules
## 筐体の設定（ランをまたがない。start_run でリセット）。
var setting: MachineSetting
## レリック・装備による RUSH 関連の修正値（ランごと）。
var rush_mods: RushModifiers
var rush: RushController
## RUSH フェーズ（1 フェーズの消化上限と繰り越し）。ソロはプレイヤー 0 の 1 人。
var rush_phase: RushPhase
## 大当たりフラグ（揃うまで持ち越す）。
var jackpot_flag: bool = false
## デバッグ用: 次のレバーオンで必ず大当たりフラグを立てる。
var force_jackpot: bool = false

var _stopped: Dictionary = {}
var _slips: Array[int] = []
## レバーオン時点の RUSH の状態（この回転がどの種類か）と攻撃倍率。
var _spin_mode: RushState.Mode = RushState.Mode.NONE
var _spin_attack: int = 100


func _init(p_machine: SlotMachine, p_rules: GameRules, p_rng: RngService, p_rush_rules: RushRules = null) -> void:
	machine = p_machine
	rules = p_rules
	rng = p_rng
	rush_rules = p_rush_rules if p_rush_rules != null else RushRules.new()
	machine.lever_pulled.connect(_on_lever)
	machine.reel_stop_accepted.connect(_on_stop_accepted)
	machine.all_reels_stopped.connect(_on_all_stopped)
	start_run()


## ラン開始。設定を初期値へ戻し、RUSH 関連のレリック効果を外す。
func start_run() -> void:
	setting = MachineSetting.new(rush_rules)
	rush_mods = RushModifiers.new()
	rush = RushController.new(rush_rules, setting, rush_mods)
	rush_phase = RushPhase.new(rush_rules.spins_per_phase_solo)
	start_battle()


func start_battle() -> void:
	if rush != null and rush.is_active():
		_emit_rush(rush.force_end(&"battle_reset"))
	battle = Battle.new(rules, 100 + rush_mods.max_hp_percent)
	jackpot_flag = false
	battle_started.emit()
	rush_changed.emit(rush.hud_snapshot())


## RUSH 関連のレリックを得る（レリック・ショップ・ボス報酬など入手経路は問わない）。出来事を返す。
func add_rush_relic(relic: RushRelicData) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	rush_mods.add_relic(relic)
	battle.set_max_hp_percent(100 + rush_mods.max_hp_percent)
	if relic.setting_fixed != 0:
		events.append_array(setting.set_fixed(relic.setting_fixed, &"relic"))
	if relic.setting_delta != 0:
		events.append_array(setting.change(relic.setting_delta, &"relic"))
	events.append_array(rush.on_setting_events(events.duplicate()))
	_emit_rush(events)
	return events


## 設定を変える（魔導基板・ショップ・特殊イベント・ボス報酬など。source は MachineSetting.SOURCES）。
func change_setting(delta: int, source: StringName) -> Array[Dictionary]:
	var events := setting.change(delta, source)
	events.append_array(rush.on_setting_events(events.duplicate()))
	_emit_rush(events)
	return events


## レバーを引けるか（勝敗が付いたら引けない）。
func can_play() -> bool:
	return battle.outcome == Battle.Outcome.ONGOING


## SlotMachine.slip_provider に渡す関数。
func provide_slip(reel: int, _press_pos_mk: int, base_index: int) -> int:
	return ReelControl.choose_slip(machine.config, rules, _stopped, reel, base_index, jackpot_flag)


func _on_lever(_t: int, _lock: int) -> void:
	_stopped.clear()
	_slips.clear()
	_spin_mode = rush.mode()
	_spin_attack = rush.spin_attack_percent()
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
		"spin_mode": _spin_mode,
		"attack_percent": _spin_attack,
		"rush_events": [] as Array[Dictionary],
		"enemy_acted": false,
	}
	if battle.outcome == Battle.Outcome.ONGOING:
		# 1. 成立役の戦闘効果（RUSH 中はランクの攻撃倍率、SECOND WIND と通常時は 100%）
		result.player_events = battle.resolve_player(wins, grade_percent, bonus, mults, bolt_count, _spin_attack)
		# 2〜8. RUSH の進行
		result.rush_events = _advance_rush(wins, result.player_events)
		# 敵の行動: RUSH フェーズ中は止める。RUSH が終わった回転、またはフェーズの上限に達した回転のあとに動く。
		if _enemy_should_act():
			result.enemy_events = battle.resolve_enemy()
			result.enemy_acted = true
			if rush.is_active():
				rush_phase.begin([0])   # 上限で区切ったぶんは次ターンの RUSH フェーズへ繰り越す
	if battle.outcome != Battle.Outcome.ONGOING and rush.is_active() and rush_rules.end_rush_on_battle_end:
		result.rush_events.append_array(rush.force_end(&"battle_end"))
	result["rush"] = rush.hud_snapshot()
	_emit_rush(result.rush_events)
	turn_resolved.emit(result)


func _advance_rush(wins: Array[Dictionary], player_events: Array[Dictionary]) -> Array[Dictionary]:
	var symbols: Array[StringName] = []
	for w in wins:
		symbols.append(w.symbol)
	if _spin_mode == RushState.Mode.NONE:
		var entry := rush.entry_rank_for(symbols)
		if entry < 0 or battle.outcome != Battle.Outcome.ONGOING:
			return []
		rush_phase.begin([0])
		return rush.enter(entry, &"symbol")
	var dealt := 0
	for e in player_events:
		if e.type == &"damage_enemy":
			dealt += int(e.amount)
	rush_phase.record_spin(0)
	return rush.on_spin_end(symbols, dealt, rng.game)


func _enemy_should_act() -> bool:
	if battle.outcome != Battle.Outcome.ONGOING:
		return false
	return not rush_phase.can_spin(0, rush.is_active())


func _emit_rush(events: Array[Dictionary]) -> void:
	for e in events:
		rush_event.emit(e)
	if not events.is_empty():
		rush_changed.emit(rush.hud_snapshot())
