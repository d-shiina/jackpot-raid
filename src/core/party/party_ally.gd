class_name PartyAlly
extends RefCounted
## コンピューターが操作する仲間 1 人。プレイヤーと同じ SlotGame（抽選・リール制御・目押し・RUSH）を 1 台持つ。
## ターンの始めに、そのターンのスピンを仮の時刻で最後まで回し、結果と時刻表（timeline）を残す。
## 画面は時刻表に合わせて少しずつ見せるだけなので、見る速さも待つ長さも結果を変えない。乱数はすべて自分専用。

const GUESSES: Array[StringName] = [&"seven", &"bar", &"rainbow_seven"]
const GAP_US := 500_000

var data: AllyData
var member: int = 1
var game: SlotGame
## このターンのスピン。[{ lever, stops: [ms ×3], done（ms。ターンの始めから）, indices, action, rush, title, bonus }]
var timeline: Array[Dictionary] = []

var _rng := RandomNumberGenerator.new()
var _clock: int = 0
var _hinted: bool = false
var _fate: Dictionary = {}
var _guess: int = 0
var _result: Dictionary = {}


func _init(p_data: AllyData, p_member: int, lead: SlotGame) -> void:
	data = p_data
	member = p_member
	var machine := SlotMachine.new(lead.base_config)
	game = SlotGame.new(machine, lead.rules, RngService.new(1), lead.rush_rules, lead.lottery.rules, lead.announcer.config)
	machine.slip_provider = game.provide_slip
	game.is_ally = true
	if not data.human:
		game.set_character(CharacterKit.load_id(data.character))
		game.start_run()
	game.rush_phase = RushPhase.new(lead.rush_rules.spins_per_phase_multi)
	game.announce_cue.connect(_on_cue)
	game.aim_prompt.connect(_on_prompt)
	game.fate_intervention.connect(_on_fate)
	game.turn_resolved.connect(_on_result)


## 次の戦闘へ加わる。lead の敵を共有する。
func join_battle(lead: SlotGame, seed_value: int, act: int) -> void:
	var rules := lead.battle.party_rules
	game.rng.reseed(seed_value)
	_rng.seed = hash([seed_value, "ally"])
	game.battle_mods.attack_bonus_percent = data.attack_percent * rules.at(rules.ally_attack_by_act, act) / 100 - 100
	game.start_battle(lead.battle.enemy)
	game.battle.player_max_hp = maxi(lead.rules.player_max_hp * data.hp_percent * rules.at(rules.ally_hp_by_act, act) / 10000, 1)
	game.battle.player_hp = game.battle.player_max_hp
	lead.battle.join(game.battle, member)
	timeline.clear()


## 支援を渡す相手を決める: 自分より傷ついている仲間が目安を下回っていたら、その人へ。
func choose_aid(rules: PartyRules) -> void:
	var b := game.battle
	var mate := b.neediest_mate()
	var low := mate != null and mate.player_hp * 100 < mate.player_max_hp * rules.ally_aid_hp_percent and mate.player_hp * b.player_max_hp < b.player_hp * mate.player_max_hp
	b.aid = mate.order() if low else -1


func standing() -> bool:
	return game.battle.standing()


## このターンのスピンを最後まで回す。threat: 敵の行動でこの人が受ける見込み。
func play_turn(threat: int) -> void:
	timeline.clear()
	if not standing():
		game.stock.clear()
		return
	var start := _clock
	var guard := 0
	while game.can_play() and guard < 64:
		guard += 1
		game.use_ultimate()   # 魔力が足りれば、ためらわずに使う
		_spin(threat, start, timeline.size())


func _spin(threat: int, start: int, n: int) -> void:
	var b := game.battle
	var rush := game.rush_spin_available()
	var want: StringName = data.favors[n % data.favors.size()] if not data.favors.is_empty() else &"sword"
	var hurt := b.player_hp * 100 < b.player_max_hp * 40
	if not rush and threat * 100 >= maxi(b.player_hp, 1) * data.guard_percent and n == 0:
		game.set_guard_spin(true)
		want = &"shield"
	elif hurt and n == 1:
		want = &"heart"
	game.aim_target = want
	_hinted = false
	_fate = {}
	_result = {}
	while not game.machine.lever_on(_clock):
		_clock += 100_000
	var t := {"lever": (_clock - start) / 1000, "stops": [], "rush": rush}
	_clock += 800_000
	for reel in SlotMachine.REEL_COUNT:
		_clock += _rng.randi_range(200_000, 450_000)
		var symbol := want
		var row := 0
		if not _fate.is_empty() and reel == int(_fate.reel):
			symbol = _fate.symbol
			row = int(_fate.get("row", 0))
		elif _hinted:
			symbol = GUESSES[_guess % GUESSES.size()]
		if _rng.randi_range(0, 99) < data.aim_percent:
			_clock = _aim_time(reel, symbol, row)
		game.machine.stop_reel(reel, _clock)
		t.stops.append((_clock - start) / 1000)
	_clock += 1_500_000
	game.machine.advance(_clock)
	t["done"] = int(t.stops.back()) + 300
	if _hinted:
		_guess = 0 if _result.get("bonus", &"") != &"" else _guess + 1
	var a: SpinAction = _result.action
	t.merge({"indices": a.stop_indices, "action": a, "title": a.title(), "bonus": a.bonus, "rush_after": game.rush.is_active()})
	timeline.append(t)
	_clock = start + int(t.done) * 1000 + GAP_US


## symbol が段 row に来る時刻（誤差つき）。定速で回っている前提で解く。見つからなければ今。
func _aim_time(reel: int, symbol: StringName, row: int) -> int:
	var model := game.machine.reels[reel]
	var strip := game.machine.config.strips[reel]
	var span := strip.length() * ReelModel.MK
	var v := model.velocity_at(_clock)
	if v <= 0:
		return _clock
	var pos := model.pos_mk_at(_clock)
	var err := _rng.randi_range(-data.aim_error_mk, data.aim_error_mk)
	var best := -1
	for i in strip.length():
		if strip.symbols[i] == symbol:
			var d := posmod((i + row) * ReelModel.MK + err - pos, span)
			if best < 0 or d < best:
				best = d
	return _clock if best < 0 else _clock + best * 1_000_000 / v


## ターンの始めからこの時刻（ms）までに終えたスピンの数。
func done_at(ms: int) -> int:
	var n := 0
	for t in timeline:
		n += 1 if ms >= int(t.done) else 0
	return n


## 全部を終える時刻（ms）。
func ready_ms() -> int:
	return int(timeline.back().done) if not timeline.is_empty() else 0


func _on_cue(c: Dictionary) -> void:
	_hinted = _hinted or c.kind == &"confirm"


func _on_prompt(_i: Dictionary) -> void:
	_hinted = true


func _on_fate(f: Dictionary) -> void:
	_fate = f


func _on_result(r: Dictionary) -> void:
	_result = r
