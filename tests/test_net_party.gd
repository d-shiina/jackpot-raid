extends SceneTree
## 人間どうしの協力の自動テスト（描画も通信もなし。docs/MULTIPLAYER.md 0.5 章）。
## 1 つのプロセスの中に 2〜4 台ぶんのゲームを作り、送るものを本番と同じ形（バイト列）にして配り、全員の戦闘が一致するかを調べる。
## 使い方: godot --headless --path . -s tests/test_net_party.gd

const P := SlotGame.Phase

var _fail := 0
var _count := 0


## 1 つの部屋。peers[席] = { game, party }
class Room:
	var peers: Array[Dictionary] = []
	var host := TurnCollector.new()
	var clock: Array[int] = []
	var rng := RandomNumberGenerator.new()
	var wire: Array = []        # [送り主の席, バイト列]
	var commits: Array = []
	var bytes_max := 0


func _initialize() -> void:
	_test_codec()
	_test_sync_roundtrip()
	for n in [2, 3, 4]:
		for enemy: String in ["mosslim", "fate_warden", "odds_eater", "float_eye", "mol", "ordia"]:
			_test_battle(n, enemy, n * 100 + enemy.length())
	_test_packs()
	_test_resync()
	_test_leave()
	_test_own_target()
	_test_aid_and_awaken()
	_test_gear()
	_test_rush_waits()
	_test_early_messages()
	_test_solo_seat_untouched()
	_test_run_is_shared()
	_test_past_run_is_forgotten()
	_test_settled_elsewhere()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _slot(seed_value: int) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.auto_advance = false
	return g


class Pack:
	extends RefCounted
	var hp := 0
	var list: Array[EnemyData] = []
	func other_enemies(_first: EnemyData) -> Array[EnemyData]:
		var out: Array[EnemyData] = []
		out.assign(list.slice(1))
		return out


func _room(n: int, enemies: Array, seed_value: int) -> Room:
	var r := Room.new()
	r.rng.seed = seed_value
	var profiles := {}
	var games: Array[SlotGame] = []
	for s in n:
		var g := _slot(seed_value * 10 + s)
		var relic := BattleRelicData.new()   # 人ごとに違う強さ
		relic.max_hp_add = 5 * s
		g.add_battle_relic(relic)
		games.append(g)
		profiles[s] = {"name": "P%d" % (s + 1), "character": "mage" if s % 2 else "explorer", "profile": NetProfile.of(g, 80 - s * 7)}
	var seats: Array[int] = []
	seats.assign(range(n))
	r.host.start(1, seats)
	r.host.snapshot = func() -> Dictionary: return BattleSync.snapshot(games[0].battle)
	for s in n:
		var g := games[s]
		var party := NetParty.open(g, 1, s, bytes_to_var(var_to_bytes(profiles)))
		party.outgoing.connect(func(m: Dictionary) -> void:
			var b := var_to_bytes(m)
			r.bytes_max = maxi(r.bytes_max, b.size())
			r.wire.append([s, b]))
		g.party = party
		g.rng.enemy.seed = 777
		var pack := Pack.new()
		pack.hp = 80 - s * 7
		for id: String in enemies:
			pack.list.append(load("res://data/enemies/%s.tres" % id))
		g.start_battle(pack.list[0], pack)
		r.peers.append({"game": g, "party": party})
		r.clock.append(0)
	return r


## 届いていないものを配る。
func _deliver(r: Room, only: Array = []) -> void:
	while not r.wire.is_empty():
		var x: Array = r.wire.pop_front()
		var m: Dictionary = bytes_to_var(x[1])
		if m.k == "submit":
			r.host.submit(x[0], m)
		else:
			for s in r.peers.size():
				if s != x[0]:
					(r.peers[s].party as NetParty).on_play(x[0], m)
	var c := r.host.take()
	if not c.is_empty():
		r.commits.append(c)
		var b := var_to_bytes(c)
		r.bytes_max = maxi(r.bytes_max, b.size())
		for s in r.peers.size():
			if not r.host.gone.has(s) and (only.is_empty() or only.has(s)):
				(r.peers[s].party as NetParty).on_commit(bytes_to_var(b))


func _spin(r: Room, s: int) -> void:
	var g: SlotGame = r.peers[s].game
	r.clock[s] += 5_000_000
	if r.rng.randi_range(0, 4) == 0:
		g.set_guard_spin(true)
	g.machine.lever_on(r.clock[s])
	r.clock[s] += 800_000 + r.rng.randi_range(0, 400_000)
	for reel in 3:
		g.machine.stop_reel(reel, r.clock[s])
		r.clock[s] += 150_000 + r.rng.randi_range(0, 90_000)
	r.clock[s] += 600_000
	g.machine.advance(r.clock[s])
	g.finish_player_presentation()


## 1 ターン。回す順は人をまたいで混ぜる。
func _turn(r: Room) -> void:
	var guard := 0
	for s in r.peers.size():   # 支援の宛先もばらばらに選ぶ（自分・いない席も混ぜる）
		(r.peers[s].game as SlotGame).battle.aid = r.rng.randi_range(-1, r.peers.size())
	while guard < 400:
		guard += 1
		var up := range(r.peers.size()).filter(func(s: int) -> bool: return not r.host.gone.has(s) and (r.peers[s].game as SlotGame).can_play())
		if up.is_empty():
			break
		_spin(r, up[r.rng.randi_range(0, up.size() - 1)])
		_deliver(r)
	_deliver(r)
	_finish(r)


func _finish(r: Room) -> void:
	for s in r.peers.size():
		if r.host.gone.has(s):
			continue
		var g: SlotGame = r.peers[s].game
		g.finish_party_wait()
		g.finish_player_battle()
		g.finish_enemy_turn()


func _sums(r: Room) -> Array:
	var out := []
	for s in r.peers.size():
		if not r.host.gone.has(s):
			out.append(BattleSync.sum((r.peers[s].game as SlotGame).battle))
	return out


func _same(r: Room) -> bool:
	var a := _sums(r)
	return a.all(func(x: int) -> bool: return x == a[0])


func _test_codec() -> void:
	var r := _room(2, ["mosslim"], 5)
	var g: SlotGame = r.peers[0].game
	g.force_bonus = &"seven"
	_spin(r, 0)
	var a := g.stock.actions[0]
	var d: Dictionary = bytes_to_var(var_to_bytes(ActionCodec.encode(a)))
	_check(not d.has("flag"), "内部成立の情報は送らない")
	var b := ActionCodec.decode(d)
	b.flag = a.flag
	_check(str(a) == str(b), "行動は送って戻しても同じ")
	_check(ActionCodec.decode({"wins": 3, "grades": "x", "bolt_count": []}).wins.is_empty(), "壊れた値は捨てる")
	_check(ActionCodec.decode_all("x").is_empty(), "配列でない行動は空になる")


## 支援の宛先・真覚醒・電力・進化した図柄が混ざっても、全員の計算が同じ。貢献度も、席で見れば同じ。
func _test_aid_and_awaken() -> void:
	for seed_value in 4:
		var r := _room(3, ["fate_warden", "gear_rat"], 50 + seed_value)
		var sets := ["thunder_legacy", "blood_pact", "orrery_core"]
		for s in 3:
			var st: AwakenStyleData = load("res://data/equipment/sets/%s.tres" % sets[s]).style
			for p in 3:   # 各端末が持つ、席 s の人の Battle
				for b in (r.peers[p].game as SlotGame).battle.everyone():
					if b.order() == s:
						b.awaken = AwakenStyleData.pack(st, null, &"")
						b.volt = 3
						b.player_max_hp = 400
						b.player_hp = 150
			for reel in 3:
				var build: ReelBuild = (r.peers[s].game as SlotGame).build
				for i in build.length(reel):
					var to: StringName = {&"sword": &"chase_blade", &"bolt": &"storm_core", &"shield": &"oath_shield", &"heart": &"overflow_heart", &"gem": &"prism_gem"}.get(build.cell_at(reel, i).symbol_id, &"")
					if to != &"":
						build.cell_at(reel, i).symbol_id = to
			var own: SlotGame = r.peers[s].game
			own.machine.config = ReelBuildEditor.new(own.build_rules, own.rules, own.base_config).config_of(own.build)
			own.machine.rebuild_reels()
		for u in (r.peers[0].game as SlotGame).battle.units:
			for p in 3:
				(r.peers[p].game as SlotGame).battle.units[u.index].hp = 30000
				(r.peers[p].game as SlotGame).battle.units[u.index].max_hp = 30000
		var ok := true
		for t in 6:
			_turn(r)
			ok = ok and _same(r)
		_check(ok, "支援・真覚醒・進化した図柄でもずれない（%d）" % seed_value)
		var cards := []
		for p in 3:
			var party: NetParty = r.peers[p].party
			var by_seat := {}
			for b in (r.peers[p].game as SlotGame).battle.everyone():
				var row := []
				for k in Contribution.KEYS:
					row.append(party.contribution.value(b.member, k))
				by_seat[b.order()] = row
			cards.append([by_seat[0], by_seat[1], by_seat[2]])
		_check(cards[0] == cards[1] and cards[1] == cards[2], "貢献度はどの端末でも同じ（%s）" % str(cards[0]))
		_check(cards[0].any(func(x: Array) -> bool: return x[1] + x[2] > 0), "攻撃以外の貢献も数える")


## 武器と心得が人ごとに違っても、全員の計算が同じ。祈りの杖は味方全員に届く。
func _test_gear() -> void:
	var table := CharacterGearTable.table()
	var kits: Array[CharacterKit] = [
		CharacterKit.load_id(&"explorer").with_gear(table.get_item(&"twin_fang"), table.get_item(&"closing")),
		CharacterKit.load_id(&"mage").with_gear(table.get_item(&"prayer_staff"), table.get_item(&"breath")),
		CharacterKit.load_id(&"mage").with_gear(table.get_item(&"storm_rod"), table.get_item(&"variety"))]
	for seed_value in 3:
		var r := _room(3, ["fate_warden", "gear_rat"], 90 + seed_value)
		for s in 3:
			var g: SlotGame = r.peers[s].game
			g.hero = CharacterState.new(kits[s])
			g.hero.begin_battle()
			for b in g.battle.everyone():
				b.player_max_hp = 500
				b.player_hp = 200
			for u in g.battle.units:
				u.max_hp = 30000
				u.hp = 30000
		var ok := true
		var used := 0
		for t in 5:
			for s in 3:
				var g: SlotGame = r.peers[s].game
				g.gauge.mana = g.gauge.rules.gauge_max
				used += 1 if g.use_ultimate() else 0
			_turn(r)
			ok = ok and _same(r)
		_check(ok and used > 5, "武器と心得が違ってもずれない（%d、必殺技 %d 回）" % [seed_value, used])


func _test_sync_roundtrip() -> void:
	var r := _room(3, ["fate_warden", "gear_rat"], 6)
	for i in 3:
		_turn(r)
	var a: Battle = r.peers[1].game.battle
	var snap: Dictionary = bytes_to_var(var_to_bytes(BattleSync.snapshot(a)))
	var before := BattleSync.sum(a)
	a.units[0].hp -= 7
	a.player_hp -= 1
	_check(BattleSync.sum(a) != before, "状態が違えば合計も違う")
	BattleSync.apply(snap, a)
	_check(BattleSync.sum(a) == before, "写しから戻すと合計も戻る")


func _test_battle(n: int, enemy: String, seed_value: int) -> void:
	var r := _room(n, [enemy], seed_value)
	_check(_same(r), "%d 人 %s: 始まりの状態が同じ" % [n, enemy])
	var lead: SlotGame = r.peers[0].game
	var turns := 0
	while lead.battle.outcome == Battle.Outcome.ONGOING and turns < 40:
		turns += 1
		_turn(r)
		if not _same(r):
			_check(false, "%d 人 %s: %d ターン目で状態がずれた" % [n, enemy, turns])
			return
	_check(lead.battle.outcome != Battle.Outcome.ONGOING, "%d 人 %s: 決着が付く（%d ターン）" % [n, enemy, turns])
	_check(r.peers.all(func(p: Dictionary) -> bool: return p.game.battle.outcome == lead.battle.outcome), "%d 人 %s: 全員の勝敗が同じ" % [n, enemy])
	_check(r.commits.all(func(c: Dictionary) -> bool: return not c.has("snap")), "%d 人 %s: 合わせ直しは一度も要らない" % [n, enemy])
	_check(r.bytes_max < 200_000, "1 つの知らせは小さい（最大 %d バイト）" % r.bytes_max)


func _test_packs() -> void:
	for i in 6:
		var r := _room(2 + i % 3, [["gear_rat", "lamp_wisp", "moss_crab"], ["mosslim", "clock_bird"], ["scrap_golem", "gear_rat"]][i % 3], 900 + i)
		for t in 25:
			for s in r.peers.size():   # それぞれが違う敵を狙う
				(r.peers[s].game as SlotGame).set_target((s + t) % r.peers[0].game.battle.units.size())
			_turn(r)
			if not _same(r):
				_check(false, "複数の敵 %d: %d ターン目でずれた" % [i, t + 1])
				break
			if r.peers[0].game.battle.outcome != Battle.Outcome.ONGOING:
				break
		_check(_same(r) and r.commits.all(func(c: Dictionary) -> bool: return not c.has("snap")), "複数の敵 %d: 最後まで同じ" % i)


func _test_resync() -> void:
	var r := _room(3, ["fate_warden"], 31)
	_turn(r)
	var g: SlotGame = r.peers[2].game
	g.battle.units[0].hp -= 5
	(r.peers[2].party as NetParty)._sum = BattleSync.sum(g.battle)
	_turn(r)
	_check(r.commits.back().has("snap"), "ずれたら部屋の主の状態を配る")
	_check(_same(r) and (r.peers[2].party as NetParty).resyncs == 1, "そのターンのうちに元どおり一致する")
	_turn(r)
	_check(_same(r) and not r.commits.back().has("snap"), "次のターンからはふつうに進む")


func _test_leave() -> void:
	var r := _room(3, ["fate_warden"], 41)
	_turn(r)
	r.host.leave(2)
	_turn(r)
	var g: SlotGame = r.peers[0].game
	_check(g.battle.turn == 3 and _same(r), "1 人が抜けても、残りで進む")
	var b := (r.peers[0].party as NetParty).ally_at(2).game.battle
	_check(b.fallen and b.absent and b.player_hp == 0, "抜けた人は倒れた扱い")
	for u in g.battle.units:
		u.hp = 1
	for u in (r.peers[1].game as SlotGame).battle.units:
		u.hp = 1
	for s in 2:
		(r.peers[s].party as NetParty)._sum = 1
	_turn(r)
	_check(g.battle.outcome == Battle.Outcome.WIN and b.player_hp == 0, "勝っても、抜けた人は起き上がらない")


func _test_own_target() -> void:
	var r := _room(2, ["gear_rat", "gear_rat"], 51)
	(r.peers[1].game as SlotGame).set_target(1)
	for s in 2:
		(r.peers[s].game as SlotGame).pass_turn()
	_deliver(r)
	for s in 2:
		(r.peers[s].game as SlotGame).finish_party_wait()
	for s in 2:
		var b: Battle = r.peers[s].game.battle
		_check(b.units[0].hp < b.units[0].max_hp and b.units[1].hp < b.units[1].max_hp, "席 %d の画面でも、2 人が別々の敵を攻撃している" % s)
	_check(_same(r), "狙いが違っても状態は同じ")


func _test_rush_waits() -> void:
	var r := _room(2, ["mol"], 61)
	var g: SlotGame = r.peers[0].game
	g.debug_enabled = true
	g.debug_enter_rush(0)
	var hp := g.battle.enemy_hp
	_spin(r, 0)
	_check(g.battle.enemy_hp == hp and g.stock.actions.size() == 1, "RUSH の回転も、その場では敵に入らない")
	_turn(r)
	_check(_same(r), "RUSH のあとも状態が同じ")
	g.debug_enter_rush(0)
	_check(g.force_end_turn() and g.phase == P.PARTY_WAIT, "時間切れでは RUSH 中でもターンを終えられる")


func _test_early_messages() -> void:
	var r := _room(2, ["mol"], 71)
	for s in 2:
		(r.peers[s].game as SlotGame).pass_turn()
	_deliver(r)
	var a: SlotGame = r.peers[0].game
	a.finish_party_wait()
	a.finish_player_battle()
	a.finish_enemy_turn()
	_spin(r, 0)   # 1 人目は次のターンへ。2 人目はまだ演出の途中
	_deliver(r)
	var late: NetParty = r.peers[1].party
	_check(late.ally_at(0).timeline.is_empty(), "先のターンの知らせは、まだ見せない")
	var b: SlotGame = r.peers[1].game
	b.finish_party_wait()
	b.finish_player_battle()
	b.finish_enemy_turn()
	_check(late.ally_at(0).timeline.size() == 1, "自分も次のターンに入ったら見える")
	_check(b.phase == P.PLAYER_READY and not late.can_resolve(), "前のターンの確定で先へ進まない")


func _test_solo_seat_untouched() -> void:
	var g := _slot(3)
	g.start_battle(load("res://data/enemies/mosslim.tres"))
	_check(g.battle.seat == -1 and not g.defers_rush, "1 人のときは何も変わらない")


## ランの進行: 席が違っても、マップ・敵・変異・出来事は同じ。報酬は別。
func _test_run_is_shared() -> void:
	var runs: Array[RunState] = []
	for s in 3:
		var run := RunState.new()
		run.shared = true
		run.seat = s
		run.start(4242, _slot(100 + s))
		runs.append(run)
	_check(runs.all(func(x: RunState) -> bool: return str(x.map.to_array()) == str(runs[0].map.to_array())), "マップが同じ")
	var rewards := {}
	for step in 6:
		var id: int = runs[0].next_nodes()[0].id
		for x in runs:
			x.choose_node(id)
		_check(runs.all(func(x: RunState) -> bool: return x.screen == runs[0].screen), "%d 歩目: 同じ画面" % step)
		if runs[0].screen == RunState.Screen.BATTLE:
			var ids := runs.map(func(x: RunState) -> String: return str(x.enemies.map(func(e: EnemyData) -> Array: return [e.id, e.max_hp, e.mutations])))
			_check(ids.all(func(x: String) -> bool: return x == ids[0]), "%d 歩目: 敵が同じ" % step)
			for x in runs:
				x.begin_battle()
			_check(runs.all(func(x: RunState) -> bool: return x.game.battle.ai_seed == runs[0].game.battle.ai_seed), "敵の行動の種が同じ")
			for x in runs:
				for u in x.game.battle.units:
					u.hp = 0
				x.game.battle._check_outcome([] as Array[Dictionary])
				x.finish_battle()
				rewards[str(x.rewards())] = true
				x.skip_rewards()
		elif runs[0].screen == RunState.Screen.EVENT:
			_check(runs.all(func(x: RunState) -> bool: return x.event_view().id == runs[0].event_view().id), "出来事が同じ")
		elif runs[0].screen == RunState.Screen.TRIAL:
			_check(runs.all(func(x: RunState) -> bool: return not x.trial_view().is_empty()), "試練に全員が入る")
		for x in runs:
			x.screen = RunState.Screen.MAP
	_check(rewards.size() > 2, "報酬は席ごとに違う")


## 前のランで最後に戦った敵が違う端末どうしでも、次のオンラインのランでは同じ敵が出る。
func _test_past_run_is_forgotten() -> void:
	var olds: Array[StringName] = [&"", &"mosslim", &"gear_rat", &"moss_crab"]
	for sd in 12:
		var met := {}
		for s in olds.size():
			var run := RunState.new()
			run._last_enemy_id = olds[s]
			run.shared = true
			run.seat = s
			run.start(9000 + sd, _slot(sd * 10 + s))
			var fights := run.next_nodes().filter(func(n: Dictionary) -> bool: return n.type == &"battle")
			if fights.is_empty():
				continue
			run.choose_node(fights[0].id)
			met[str(run.enemies.map(func(e: EnemyData) -> Array: return [e.id, e.max_hp]))] = true
		_check(met.size() <= 1, "種 %d: 前のランに関係なく同じ敵 %s" % [sd, met.keys()])


## 戦闘が食い違って片方だけ決着しても、もう片方は同じ決着で終わる（待ち続けない）。
func _test_settled_elsewhere() -> void:
	for result: Battle.Outcome in [Battle.Outcome.WIN, Battle.Outcome.LOSE]:
		var r := _room(2, ["fate_warden"], 87)
		var a: SlotGame = r.peers[0].game
		var b: SlotGame = r.peers[1].game
		_turn(r)
		while a.can_play():
			_spin(r, 0)
		while b.can_play():
			_spin(r, 1)
		_deliver(r)
		_check(not b.adopt_party_outcome(), "食い違っていなければ何も起きない")
		a.finish_party_wait()
		a.battle.settle(result)   # 部屋の主の端末だけ、このターンで決着した
		a.finish_player_battle()
		_deliver(r)
		_check(not b.adopt_party_outcome() and b.battle.outcome == Battle.Outcome.ONGOING, "同じターンを見せ終わるまでは待つ")
		b.finish_party_wait()
		b.finish_player_battle()
		b.finish_enemy_turn()
		_check(b.phase == P.PLAYER_READY and b.battle.turn == a.battle.turn + 1, "もう片方だけ次のターンへ進んでいる")
		var won := result == Battle.Outcome.WIN
		_check(b.adopt_party_outcome() and b.battle.outcome == result and b.phase == (P.VICTORY if won else P.DEFEAT), "取り残された端末も同じ決着で終わる")
		_check(b.battle.units.any(func(u: EnemyUnit) -> bool: return u.alive()) != won, "勝ちなら敵は残らない")
