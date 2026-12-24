class_name NetParty
extends Party
## 人間どうしの協力（docs/MULTIPLAYER.md 0.5 章）。通信そのものは知らず、outgoing で送り、on_play と on_commit で受け取る。
##
## 決まりごと:
## - 抽選とリールは、回した本人の端末で決める（往復を待たないので、目押しに遅れが出ない）。
## - 戦闘への反映は、全員の行動を部屋の主が 1 つにまとめた「確定」が届いてから、どの端末でも席の順に同じ計算をする。
## - ターンの始めに状態の合計（sum）を比べ、ずれていたら部屋の主の状態に合わせ直してから計算する。
## - 決着したら知らせる（over）。戦闘が食い違って、ほかの人だけ先のターンへ進んでいたら、その人も同じ決着で終える。

## 送るもの。{ k: "lever" / "stop" / "spin" / "done" / "submit" / "over", b: 戦闘の番号, t: ターン, … }
signal outgoing(message: Dictionary)

var battle_no: int = 0
var my_seat: int = 0
## この戦闘にいる人 { 席: { name, character, profile } }（自分を含む）。
var members: Dictionary = {}
## 合わせ直しをした回数（確認用）。
var resyncs: int = 0

var _lead: WeakRef
var _turn: int = 0
var _began: int = 0
var _commit: Dictionary = {}
var _early: Array = []   # 先のターンの途中経過（こちらの演出が終わる前に届いたもの）
var _sum: int = 0
var _submitted: bool = false
## 仲間の端末で付いた決着 { t: ターン, outcome }。まだなら {}。
var _over: Dictionary = {}


static func open(lead: SlotGame, p_battle_no: int, p_my_seat: int, p_members: Dictionary, base: PartyRules = null) -> NetParty:
	var p := NetParty.new()
	p.online = true
	p.battle_no = p_battle_no
	p.my_seat = p_my_seat
	p.members = p_members
	p._lead = weakref(lead)
	p.rules = (base if base != null else load("res://data/party_rules.tres")).duplicate()
	var datas: Array[AllyData] = []
	var seats := p_members.keys()
	seats.sort()
	for s: int in seats:
		if s == p_my_seat:
			continue
		var d := AllyData.new()
		d.human = true
		d.id = StringName("seat%d" % s)
		d.display_name = str(p_members[s].get("name", "仲間"))
		d.character = StringName(str(p_members[s].get("character", "explorer")))
		d.front = d.character != &"mage"
		d.tint = seat_tint(s)
		datas.append(d)
		p.allies.append(NetAlly.new(d, datas.size(), s, p_members[s].get("profile", {}), lead))
	if not datas.is_empty():
		p.rules.allies = datas
	lead.machine.lever_pulled.connect(p._on_lever)
	lead.machine.reel_stop_accepted.connect(p._on_stop)
	lead.turn_resolved.connect(p._on_spin)
	lead.phase_changed.connect(p._on_phase)
	return p


## 席ごとの色（主人公 2 人のモデルを見分けるための仮の色）。
static func seat_tint(s: int) -> Color:
	return [Color.WHITE, Color(0.62, 0.8, 1.0), Color(1.0, 0.8, 0.55), Color(0.72, 1.0, 0.74)][clampi(s, 0, 3)]


## 戦闘が終わったら必ず呼ぶ（SlotGame は使い回すので、つなぎを外す）。
func close() -> void:
	var lead: SlotGame = _lead.get_ref()
	if lead == null or not lead.turn_resolved.is_connected(_on_spin):
		return
	lead.machine.lever_pulled.disconnect(_on_lever)
	lead.machine.reel_stop_accepted.disconnect(_on_stop)
	lead.turn_resolved.disconnect(_on_spin)
	lead.phase_changed.disconnect(_on_phase)


func assemble(lead: SlotGame) -> void:
	contribution = Contribution.new()
	lead.battle.seat = my_seat
	lead.battle.party_rules = rules
	lead.rush_phase = RushPhase.new(lead.rush_rules.spins_per_phase_multi)
	for a: NetAlly in allies:
		a.join_battle(lead, hash([lead.battle.ai_seed, a.seat, "party"]), act)
	lead.battle.everyone()[0].scale_enemies(size())


func begin_turn(lead: SlotGame) -> void:
	_turn = lead.battle.turn
	_began = Time.get_ticks_msec()
	_commit = {}
	_submitted = false
	for a: NetAlly in allies:
		a.begin()
	for b in lead.battle.everyone():
		b.ensure_target()
	_sum = BattleSync.sum(lead.battle)
	var held := _early
	_early = []
	for x: Array in held:
		on_play(x[0], x[1])


## ターンの始めからの経過（ms）。仲間のスピンは届いた時刻で見せる。
func now_ms() -> int:
	return Time.get_ticks_msec() - _began


func ally_at(s: int) -> NetAlly:
	for a: NetAlly in allies:
		if a.seat == s:
			return a
	return null


## 部屋で選んだキャラクター（どの端末でも同じ値を見る）。
func character_of(lead: SlotGame, m: int) -> StringName:
	return StringName(str(members[my_seat].get("character", "explorer"))) if m == 0 else super(lead, m)


## 支援を渡す相手を、まだ替えられるか（行動を送ったあとは替えられない）。
func can_change_aid() -> bool:
	return not _submitted


## ほかの全員がスピンを終えて、自分を待っているか。
func waiting_for_me() -> bool:
	var up := allies.filter(func(a: NetAlly) -> bool: return a.standing())
	return not up.is_empty() and not _submitted and up.all(func(a: NetAlly) -> bool: return a.finished)


# ---------------------------------------------------------------- 受け取る

func on_play(s: int, m: Dictionary) -> void:
	var a := ally_at(s)
	if a == null or int(m.get("b", -1)) != battle_no:
		return
	var t := int(m.get("t", 0))
	if m.get("k", "") == "over":
		if _over.is_empty() and int(m.get("outcome", 0)) in [Battle.Outcome.WIN, Battle.Outcome.LOSE]:
			_over = {"t": t, "outcome": int(m.outcome)}
		return
	if t > _turn:
		_early.append([s, m])
	elif t == _turn:
		a.on_play(m, now_ms())


## 部屋の主がまとめた、全員の行動。{ b, t, seats: { 席: { actions, target } }, gone: [抜けた席], snap? }
func on_commit(c: Dictionary) -> void:
	if int(c.get("b", -1)) == battle_no and int(c.get("t", 0)) == _turn:
		_commit = c
		for a: NetAlly in allies:
			a.finished = true


func can_resolve() -> bool:
	return not _commit.is_empty()


## 仲間の戦闘が、もう終わったターンで決着していたら、その決着（Battle.Outcome）。ふつうは ONGOING。
## 決着した人は次の行動を送らないので、そのまま待っても戦闘は進まない。
func settled_elsewhere() -> Battle.Outcome:
	return _over.outcome if not _over.is_empty() and int(_over.t) < _turn else Battle.Outcome.ONGOING


func _sides(lead: SlotGame) -> Array[Dictionary]:
	var out := super(lead)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.battle as Battle).order() < (b.battle as Battle).order())
	return out


func _before_resolve(lead: SlotGame, events: Array[Dictionary]) -> void:
	if _commit.has("snap"):
		BattleSync.apply(_commit.snap, lead.battle)
		resyncs += 1
	var seats: Dictionary = _commit.seats
	for b in lead.battle.everyone():
		var c: Dictionary = seats.get(b.order(), {})
		b.target = clampi(int(c.get("target", b.target)), 0, b.units.size() - 1)
		b.aid = int(c.get("aid", -1))
		if b.member == 0:
			continue   # 自分のぶんは、もう手元に貯まっている
		var stock := (allies[b.member - 1] as NetAlly).game.stock
		stock.clear()
		for a in ActionCodec.decode_all(c.get("actions", [])):
			stock.add(a)
		b.spin_count += stock.actions.size()
	for s: int in _commit.get("gone", []):
		for b in lead.battle.everyone():
			if b.order() == s and not b.absent:
				b.absent = true
				b.player_hp = 0
				var from := events.size()
				b._check_outcome(events)
				for i in range(from, events.size()):
					if not events[i].has("member"):
						events[i]["member"] = b.member


# ---------------------------------------------------------------- 送る

func _send(m: Dictionary) -> void:
	m["b"] = battle_no
	m["t"] = _turn
	outgoing.emit(m)


func _left(lead: SlotGame) -> int:
	return lead.spins_left + lead.free_spins


func _on_lever(_t: int, _lock: int) -> void:
	var lead: SlotGame = _lead.get_ref()
	_send({"k": "lever", "rush": lead.rush.is_active(), "left": _left(lead)})


func _on_stop(reel: int, info: Dictionary) -> void:
	_send({"k": "stop", "reel": reel, "index": int(info.target_index)})


func _on_spin(result: Dictionary) -> void:
	var lead: SlotGame = _lead.get_ref()
	_send({"k": "spin", "action": ActionCodec.encode(result.action), "rush_after": lead.rush.is_active(), "left": _left(lead)})


func _on_phase(p: SlotGame.Phase) -> void:
	var lead: SlotGame = _lead.get_ref()
	if p == SlotGame.Phase.VICTORY or p == SlotGame.Phase.DEFEAT:
		_send({"k": "over", "outcome": lead.battle.outcome})
		return
	if p != SlotGame.Phase.PARTY_WAIT or _submitted:
		return
	_submitted = true
	_send({"k": "done"})
	_send({"k": "submit", "actions": ActionCodec.encode_all(lead.stock.actions), "target": lead.battle.target, "aid": lead.battle.aid, "sum": _sum})
