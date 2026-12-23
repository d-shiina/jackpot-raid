extends SceneTree
## 協力（仲間 3 人はコンピューター）の決まりごとの自動テスト（描画なし。docs/MULTIPLAYER.md）。
## 使い方: godot --headless --path . -s tests/test_party.gd

const P := SlotGame.Phase

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_solo_untouched()
	_test_shared_enemies()
	_test_scaling()
	_test_ally_turn()
	_test_speed_does_not_matter()
	_test_wait_phase()
	_test_only_own_log()
	_test_aims_match()
	_test_preview_keeps_state()
	_test_big_attack_hits_all()
	_test_fallen_member()
	_test_fallen_ally_next_turn()
	_test_all_fallen()
	_test_revive()
	_test_links()
	_test_pair_links()
	_test_aid()
	_test_rescue()
	_test_contribution()
	_test_link_after_leader_down()
	_test_break_shared()
	_test_ally_rush_is_kept()
	_test_overkill_once()
	_test_reproducible()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _enemy(id: String) -> EnemyData:
	return load("res://data/enemies/%s.tres" % id)


func _game(size: int, enemy: String = "mosslim", seed_value: int = 1, auto: bool = true) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.auto_advance = auto
	g.party = Party.create(g, size)
	g.start_battle(_enemy(enemy))
	return g


func _spin(g: SlotGame, clock: Array, v: int = 0) -> bool:
	if not g.can_play() or not g.machine.lever_on(clock[0]):
		return false
	clock[0] += 800000 + (v * 37123) % 400000
	for reel in 3:
		g.machine.stop_reel(reel, clock[0])
		clock[0] += 150000 + (v * 7919 + reel * 1237) % 90000
	clock[0] += 600000
	g.machine.advance(clock[0])
	return true


func _action(role: StringName) -> SpinAction:
	var a := SpinAction.new()
	if role != &"":
		a.wins = [{"line": 0, "symbol": role, "count": 3}]
		a.line_mods = [{}]
	a.line_multipliers = PackedInt32Array([1, 1, 1, 1, 1])
	return a


## 全員の貯めた役を入れ替える（[[代表], [仲間 1], …]）。
func _stock(g: SlotGame, roles: Array) -> void:
	for i in roles.size():
		var s := g.stock if i == 0 else g.party.allies[i - 1].game.stock
		s.clear()
		for r: StringName in roles[i]:
			s.add(_action(r))


func _state(g: SlotGame) -> String:
	var out := []
	for b in g.battle.everyone():
		out.append([b.player_hp, b.player_block, b.gem_stacks, b.fallen])
	for u in g.battle.units:
		out.append([u.hp, u.block, u.break_value, u.memo, u.intent_index, u.aims])
	return str(out)


func _test_solo_untouched() -> void:
	var g := _game(1)
	_check(g.party == null and g.battle.everyone().size() == 1, "1 人なら協力の仕組みは入らない")
	var ev := g.battle.resolve_enemy()
	_check(ev.all(func(e: Dictionary) -> bool: return not e.has("member")), "1 人の出来事に番号は付かない")


func _test_shared_enemies() -> void:
	var g := _game(4)
	var all := g.battle.everyone()
	_check(all.size() == 4, "4 人がそろう")
	_check(all.all(func(b: Battle) -> bool: return b.units[0] == g.battle.units[0]), "敵の実体は 1 つ")
	all[2].strike(5, &"sword")
	_check(g.battle.enemy_hp < g.battle.enemy_max_hp, "仲間が与えたダメージが代表の画面の敵にも入る")
	_check(all.map(func(b: Battle) -> int: return b.member) == [0, 1, 2, 3], "番号が並び順どおり")


func _test_scaling() -> void:
	var solo := _game(1).battle.enemy_max_hp
	var last := solo
	for n in [2, 3, 4]:
		var g := _game(n)
		_check(g.battle.enemy_max_hp == solo * g.party.rules.enemy_hp_percent[n - 1] / 100 and g.battle.enemy_max_hp > last, "%d 人の敵の HP" % n)
		last = g.battle.enemy_max_hp


func _test_ally_turn() -> void:
	var g := _game(4)
	for a in g.party.allies:
		_check(a.timeline.size() >= 3, "%s が 3 回まわす" % a.data.display_name)
		_check(a.game.stock.actions.size() == a.timeline.size(), "回したぶんがすべて貯まる")
		var prev := -1
		for t in a.timeline:
			_check(int(t.lever) > prev and int(t.stops[0]) > int(t.lever) and int(t.done) > int(t.stops[2]), "時刻表が順番どおり")
			prev = int(t.done)
		_check(a.done_at(0) == 0 and a.done_at(a.ready_ms()) == a.timeline.size(), "見せる数が時刻で決まる")
	_check(g.battle.enemy_hp == g.battle.enemy_max_hp, "スピンの間、敵の HP は動かない")


## プレイヤーがどれだけ待っても、仲間の結果は同じ。
func _test_speed_does_not_matter() -> void:
	var out := []
	for wait in [0, 9_000_000]:
		var g := _game(4, "mosslim", 5)
		out.append(str(g.party.allies.map(func(a: PartyAlly) -> Array: return a.timeline.map(func(t: Dictionary) -> String: return str(t.indices)))))
		var c := [1000000 + wait]
		_spin(g, c, 3)
		out[-1] += str(g.party.allies.map(func(a: PartyAlly) -> int: return a.game.battle.player_hp))
	_check(out[0] == out[1], "待つ長さで仲間の結果が変わらない")


func _test_wait_phase() -> void:
	var g := _game(4, "mosslim", 2, false)
	var c := [1000000]
	var hp := g.battle.enemy_hp
	for i in 40:
		if g.phase == P.PARTY_WAIT:
			break
		_spin(g, c, i)
		g.finish_player_presentation()
	_check(g.phase == P.PARTY_WAIT, "自分のスピンが終わると仲間を待つ")
	_check(not g.can_play() and g.battle.enemy_hp == hp, "待っている間はレバーを引けず、敵も減らない")
	var got := [0]
	g.player_battle_resolved.connect(func(_p: Dictionary) -> void: got[0] += 1)
	g.finish_party_wait()
	g.finish_party_wait()
	_check(got[0] == 1 and g.phase == P.SLOT_TO_BATTLE, "二重に呼んでも 1 回だけ戦闘へ進む")
	_check(g.party.allies.all(func(a: PartyAlly) -> bool: return a.game.stock.actions.is_empty()), "仲間の貯めた役も使い切る")


func _test_only_own_log() -> void:
	var g := _game(4, "scrap_golem", 2, false)
	_stock(g, [[&"sword"], [&"bolt"], [&"sword"], [&"heart"]])
	var plan := g.party.resolve(g)
	g._log_events(plan.events)
	var mine := 0
	var total := 0
	for e: Dictionary in plan.events:
		if e.type == &"damage_enemy":
			total += int(e.amount)
			mine += int(e.amount) if int(e.member) == 0 else 0
	_check(int(g.battle_log.dealt) == mine and total > mine and mine > 0, "戦績には自分のぶんだけが入る")
	_check(g.battle.enemy_max_hp - g.battle.enemy_hp == total, "敵の減りは全員の合計と一致")
	_check((plan.party as Array).size() == 4, "人ごとの計画が残る")


## 予告した相手だけが攻撃を受ける。
func _test_aims_match() -> void:
	var seen := {}
	for s in 12:
		var g := _game(4, "mosslim", s + 1)
		var aims := g.battle.units[0].aims
		_check(aims.size() == g.party.rules.targets[3], "狙う人数")
		for m in aims:
			seen[m] = true
		var t := Party.threats(g.battle)
		for e in g.battle.resolve_enemy():
			if e.type == &"damage_player":
				_check(aims.has(int(e.member)), "予告した人だけが攻撃を受ける")
				t[int(e.member)] = int(t.get(int(e.member), 0)) - int(e.amount)
		_check(t.values().all(func(v: int) -> bool: return v == 0), "見込みと実際のダメージが一致")
	_check(seen.size() == 4, "全員が狙われることがある")


func _test_preview_keeps_state() -> void:
	var g := _game(4, "clock_bird", 3)
	var before := _state(g)
	g.stock_preview()
	g.battle.preview_incoming()
	Party.threats(g.battle)
	_check(before == _state(g), "見込みの計算で状態が変わらない")


func _test_big_attack_hits_all() -> void:
	var g := _game(4, "scrap_golem", 1)
	var hit := {}
	for i in 8:
		var u := g.battle.units[0]
		var all_out := g.party.rules.hits_all(u)
		if all_out:
			_check(u.aims.size() == 4, "溜めたあとの大技は全員を狙う")
		for b in g.battle.everyone():
			b.player_hp = 9999
		var ev := g.battle.resolve_enemy()
		if all_out:
			for e in ev:
				if e.type == &"damage_player":
					hit[int(e.member)] = true
			break
	_check(hit.size() == 4, "大技が全員に当たる")


func _test_fallen_member() -> void:
	var g := _game(4, "mosslim", 4)
	var m := g.battle.everyone()[1]
	m.player_hp = 1
	var ev: Array[Dictionary] = []
	g.battle.units[0].aims = PackedInt32Array([1])
	g.battle.enemy_attack(g.battle.units[0], 50, 3, ev)
	_check(m.fallen and ev.filter(func(e: Dictionary) -> bool: return e.type == &"member_down").size() == 1, "倒れたことを 1 回だけ知らせる")
	_check(g.battle.outcome == Battle.Outcome.ONGOING, "1 人倒れただけでは負けない")
	_check(ev.filter(func(e: Dictionary) -> bool: return e.type == &"damage_player").size() == 1, "倒れたあとは続けて殴られない")
	g.party.begin_turn(g)
	_check(g.party.allies[0].timeline.is_empty(), "倒れた仲間は回さない")
	_stock(g, [[&"sword"], [&"sword"], [&"sword"], []])
	var plan := g.party.resolve(g)
	_check(plan.events.all(func(e: Dictionary) -> bool: return e.type != &"damage_enemy" or int(e.member) != 1), "倒れた仲間は攻撃しない")
	g.battle._plan_all()
	_check(not g.battle.units[0].aims.has(1), "倒れた人は狙われない")


## 倒れた仲間の筐体は、次のターンが始まっても何も解決しない（以前は仲間だけで敵の番まで進めてしまった）。
func _test_fallen_ally_next_turn() -> void:
	for seed_value in 6:
		var g := _game(4, "fate_warden", seed_value + 1, false)
		var ally: PartyAlly = g.party.allies[seed_value % 3]
		ally.game.battle.player_hp = 0
		ally.game.battle.fallen = true
		g.pass_turn()
		g.finish_party_wait()
		g.begin_player_battle()
		g.finish_player_battle()
		g.finish_enemy_turn()
		if g.battle.outcome == Battle.Outcome.ONGOING:
			_check(g.battle.turn == 2, "倒れた仲間がいても 1 ターンずつ進む（%d）" % g.battle.turn)
			_check(ally.timeline.is_empty() and ally.game.phase == P.PARTY_WAIT, "倒れた仲間は回さず待つ")


func _test_all_fallen() -> void:
	var g := _game(3, "mosslim", 4, false)
	for b in g.battle.everyone():
		b.player_hp = 1
	g.battle.units[0].aims = PackedInt32Array([0, 1, 2])
	var ev: Array[Dictionary] = []
	g.battle.enemy_attack(g.battle.units[0], 50, 1, ev)
	_check(g.battle.everyone().all(func(b: Battle) -> bool: return b.outcome == Battle.Outcome.LOSE), "全員が倒れたら負け")
	_check(ev.filter(func(e: Dictionary) -> bool: return e.type == &"lose").size() == 1, "負けの知らせは 1 回")
	# 代表だけが倒れたら、仲間が戦い続ける
	var g2 := _game(4, "mosslim", 6, true)
	g2.battle.player_hp = 0
	g2.battle._check_outcome([] as Array[Dictionary])
	g2._start_player_battle()
	_check(g2.battle.outcome != Battle.Outcome.ONGOING, "自分が倒れても、仲間だけで決着まで進む")
	_check(not g2.can_play(), "倒れている間はレバーを引けない")


func _test_revive() -> void:
	var g := _game(4, "mosslim", 4)
	g.battle.player_hp = 0
	g.battle.fallen = true
	for u in g.battle.units:
		u.hp = 1
	var ev := g.battle.everyone()[1].strike(500, &"sword")
	_check(g.battle.outcome == Battle.Outcome.WIN, "仲間の攻撃で勝てば全員の勝ち")
	_check(g.battle.player_hp == g.battle.player_max_hp * g.party.rules.revive_percent / 100, "勝つと少しの HP で起き上がる")
	_check(ev.filter(func(e: Dictionary) -> bool: return e.type == &"win").size() == 1, "勝ちの知らせは 1 回")


func _test_links() -> void:
	var cases := [
		[[[&"bolt"], [&"bolt"], [], []], ["linked_bolt"]],
		[[[&"shield"], [&"heart"], [&"shield"], []], ["sanctified_guard", "joint_guard"]],
		[[[&"sword"], [&"sword"], [&"sword"], [&"sword"]], ["resonance"]],
		[[[&"bolt"], [&"bolt"], [&"bolt"], [&"bolt"]], ["resonance"]],
		[[[&"seven"], [&"seven"], [], []], ["double_jackpot"]],
		[[[&"seven"], [&"seven"], [&"rainbow_seven"], [&"seven"]], ["ultimate"]],
		[[[&"bolt", &"bolt"], [], [], []], []],
		[[[&"sword"], [&"gem"], [&"heart"], [&"skull"]], []],
	]
	for c in cases:
		var g := _game(4, "scrap_golem", 3)
		g.battle.units[0].max_hp = 100000
		g.battle.units[0].hp = 100000
		_stock(g, c[0])
		var plan := g.party.resolve(g)
		var ids: Array = plan.links.map(func(l: Dictionary) -> String: return String(l.id))
		_check(ids == c[1], "連携 %s → %s（実際 %s）" % [c[0], c[1], ids])
		var strikes: Array = plan.events.filter(func(e: Dictionary) -> bool: return e.type == &"damage_enemy" and e.has("link"))
		_check(strikes.size() <= 1, "連携の追撃は 1 回だけ")
		if ids.has("joint_guard"):
			_check(g.battle.everyone().all(func(b: Battle) -> bool: return b.player_block >= 4), "共同防衛は全員にブロック")


func _test_pair_links() -> void:
	# 仲間は 星読み（魔法使い）・盾守（剣士）・治療師（魔法使い）。代表は剣士
	for c in [[[[&"sword"], [&"bolt"], [], []], "spellblade"], [[[&"shield"], [], [], [&"heart"]], "sanctified_guard"], [[[], [&"gem"], [&"skull"], []], "star_offering"],
			[[[&"bolt"], [&"sword"], [], []], ""], [[[&"sword", &"bolt"], [], [], []], ""]]:
		var g := _game(4, "scrap_golem", 3)
		g.battle.units[0].max_hp = 100000
		g.battle.units[0].hp = 100000
		_stock(g, c[0])
		var ids: Array = g.party.resolve(g).links.map(func(l: Dictionary) -> String: return String(l.id))
		_check(ids == ([c[1]] if c[1] != "" else []), "キャラクターの組 %s → %s（実際 %s）" % [c[0], c[1], ids])


## 支援を渡す: 自分には残らず、相手に 125% が入る。倒れた相手には渡さない。
func _test_aid() -> void:
	var own := _game(3, "scrap_golem", 3)
	_stock(own, [[&"shield"], [], []])
	own.party.resolve(own)
	var base := own.battle.player_block
	var g := _game(3, "scrap_golem", 3)
	g.battle.aid = 1
	_stock(g, [[&"shield"], [], []])
	var plan := g.party.resolve(g)
	var mate := g.party.allies[0].game.battle
	_check(base > 0 and g.battle.player_block == 0 and mate.player_block == (base * 125 + 99) / 100, "盾を渡すと相手に 125%%（%d → %d）" % [base, mate.player_block])
	_check(plan.events.any(func(e: Dictionary) -> bool: return e.type == &"block" and e.member == 1 and e.from == 0), "出来事も相手のものになる")
	var h := _game(3, "scrap_golem", 3)
	h.party.allies[0].game.battle.player_hp = 5
	h.battle.player_hp -= 30
	var hp := h.battle.player_hp
	h.battle.aid = 1
	_stock(h, [[&"heart"], [], []])
	plan = h.party.resolve(h)
	_check(h.battle.player_hp == hp and h.party.allies[0].game.battle.player_hp > 5, "回復を渡す")
	_check(plan.events.any(func(e: Dictionary) -> bool: return e.type == &"rescue" and e.member == 1 and e.by == 0), "瀕死の仲間への回復は救援")
	var d := _game(3, "scrap_golem", 3)
	d.party.allies[0].game.battle.player_hp = 0
	d.party.allies[0].game.battle.fallen = true
	d.battle.aid = 1
	_stock(d, [[&"shield"], [], []])
	d.party.resolve(d)
	_check(d.battle.player_block == base, "倒れた相手には渡さず、自分に使う")
	# 宝石: 仲間のダメージが増え、増えたぶんが自分の貢献になる
	var dmg := []
	for aid in [-1, 1]:
		var x := _game(3, "scrap_golem", 3)
		x.battle.units[0].hp = 90000
		x.battle.aid = aid
		_stock(x, [[&"gem"], [&"sword"], []])
		x.party.resolve(x)
		dmg.append(x.party.contribution.value(1, &"damage"))
		if aid == 1:
			_check(x.party.contribution.value(0, &"assist") == dmg[1] - dmg[0], "宝石で増えたぶんは渡した人の貢献（%d）" % x.party.contribution.value(0, &"assist"))
	_check(dmg[1] > dmg[0], "渡した宝石で仲間の攻撃が強くなる（%d → %d）" % dmg)


## 仲間の盾が無ければ倒れていた攻撃は、救援として数える。
func _test_rescue() -> void:
	var g := _game(2, "scrap_golem", 3)
	var mate := g.party.allies[0].game.battle
	mate.player_hp = 6
	mate.player_block = 20
	mate.lent_block = 20
	mate.lent_by = 0
	var e := mate._hit_player(24, false)
	_check(mate.player_hp == 2 and e.saved and int(e.lent) == 20, "渡した盾で踏みとどまった")
	var list: Array[Dictionary] = [e]
	e["member"] = 1
	g.battle._tell_rescues(list)
	_check(list.size() == 2 and list[1].type == &"rescue" and list[1].by == 0, "救援の出来事")
	g.party.contribution = Contribution.new()
	g.party.contribution.tally(list)
	_check(g.party.contribution.value(0, &"guard") == 20 and g.party.contribution.value(1, &"guard") == 0, "防いだダメージは盾を渡した人の貢献")
	_check(g.party.contribution.title(0) == "守りの要" or g.party.contribution.title(0) == "救い手", "攻撃しなくても役割が付く")


func _test_contribution() -> void:
	var c := Contribution.new()
	c.tally([{"type": &"damage_enemy", "amount": 100, "member": 0}, {"type": &"damage_enemy", "amount": 60, "member": -1, "link": &"x"}, {"type": &"heal", "amount": 30, "member": 0, "from": 2},
		{"type": &"break_gain", "amount": 25, "member": 1}], [{"id": &"x", "members": [0, 1]}])
	_check(c.value(0, &"damage") == 100 and c.value(0, &"assist") == 30 and c.value(1, &"assist") == 30, "連携の追撃は組んだ人で分ける")
	_check(c.value(2, &"heal") == 30 and c.best(2) == &"heal" and c.best(0) == &"damage" and c.best(3) == &"", "回復役は回復で光る")


func _test_link_after_leader_down() -> void:
	var g := _game(4, "scrap_golem", 3)
	g.battle.player_hp = 0
	g.battle.fallen = true
	g.battle.units[0].hp = 90000
	_stock(g, [[], [&"bolt"], [&"bolt"], []])
	var plan := g.party.resolve(g)
	_check((plan.links as Array).size() == 1 and plan.events.any(func(e: Dictionary) -> bool: return e.has("link")), "代表が倒れていても仲間の連携は出る")
	_check(g.battle.fallen, "連携のあとも倒れたまま")


func _test_break_shared() -> void:
	var g := _game(4, "mosslim", 3)
	var u := g.battle.units[0]
	u.hp = 99999
	var ev: Array[Dictionary] = []
	for b in g.battle.everyone():
		b.add_break(u.break_max / 4 + 1, ev)
	_check(u.broken == 2, "ブレイクゲージは全員で 1 本")


## 仲間の RUSH は途中で打ち切らず、1 ターンの上限で区切って次のターンへ続く。
func _test_ally_rush_is_kept() -> void:
	var g := _game(4, "scrap_golem", 3)
	var a := g.party.allies[0]
	g.battle.units[0].hp = 1 << 30
	g.battle.units[0].max_hp = 1 << 30
	a.game.next_ally_turn()
	a.game.rush.enter(1, &"symbol")
	a.game.rush_phase.begin([0])
	a.play_turn(0)
	var cap := g.rush_rules.spins_per_phase_multi
	var n := a.timeline.filter(func(t: Dictionary) -> bool: return t.rush).size()
	_check(n > 0 and n <= cap, "RUSH の回転は 1 ターンに %d 回まで（%d）" % [cap, n])
	_check(a.game.stock.actions.filter(func(x: SpinAction) -> bool: return x.rush).size() == n, "RUSH の回転も貯まる")
	_check(g.battle.units[0].hp == 1 << 30, "仲間の RUSH はその場で敵を減らさない")
	if a.game.rush.is_active():
		a.game.next_ally_turn()
		_check(a.game.rush_spin_available(), "RUSH が残っていれば次のターンへ続く")
	var plan := g.party.resolve(g)
	_check((plan.party[1].actions as Array).size() >= n, "貯めた RUSH がまとめて反映される")


func _test_overkill_once() -> void:
	var g := _game(4, "mosslim", 3)
	g.battle.units[0].hp = 1
	g.battle.units[0].max_hp = 40
	_stock(g, [[&"sword", &"seven"], [&"seven"], [&"seven"], [&"seven"]])
	var plan := g.party.resolve(g)
	_check(plan.killed and plan.events.filter(func(e: Dictionary) -> bool: return e.type == &"enemy_down").size() == 1, "敵が倒れるのは 1 回")
	_check(plan.events.filter(func(e: Dictionary) -> bool: return e.type == &"overkill").size() == 1, "オーバーキルの格付けも 1 回（%s）" % str(plan.events.filter(func(e: Dictionary) -> bool: return e.type == &"overkill" or e.type == &"enemy_down")))
	_check(g.battle.units[0].overkill > 50, "全員の余りのダメージが足される")


func _test_reproducible() -> void:
	var out := []
	for k in 2:
		var g := _game(4, "fate_warden", 11)
		var c := [1000000]
		for i in 200:
			if not _spin(g, c, i):
				break
		out.append(_state(g) + str(g.battle.turn) + str(g.battle.outcome))
		_check(g.battle.outcome != Battle.Outcome.ONGOING, "決着まで進む")
	_check(out[0] == out[1], "同じ種と同じ操作なら同じ結果")
