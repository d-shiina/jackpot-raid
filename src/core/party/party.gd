class_name Party
extends RefCounted
## 協力の進行（いまは仲間がコンピューターの擬似マルチ。通信はない）。代表の SlotGame が持ち、
## 戦闘の始まり・ターンの始まり・ターンの解決で呼ぶ。敵は 1 つの実体を全員の Battle が共有する。
##
## 解決の順番（毎回同じ）: 全員の支援 → 代表の攻撃 → 仲間の攻撃（番号順）→ 連携 → 敵の行動。
## 仲間のスピンはターンの始めに決まっているので、プレイヤーがどれだけ速く回しても結果は変わらない。

var rules: PartyRules
var allies: Array[PartyAlly] = []
## 人間どうしの通信か（NetParty）。仲間のスピンはあとから届く。
var online: bool = false
## いまの幕（仲間の成長に使う）。
var act: int = 1
## この戦闘の貢献度。
var contribution := Contribution.new()


## size: 自分を含む人数（2〜4）。1 以下なら null。
static func create(lead: SlotGame, size: int, p_rules: PartyRules = null) -> Party:
	if size <= 1:
		return null
	var p := Party.new()
	p.rules = p_rules if p_rules != null else load("res://data/party_rules.tres")
	for i in mini(size, PartyRules.MAX) - 1:
		p.allies.append(PartyAlly.new(p.rules.allies[i % p.rules.allies.size()], i + 1, lead))
	return p


func size() -> int:
	return allies.size() + 1


## 戦闘の始まり。
func assemble(lead: SlotGame) -> void:
	contribution = Contribution.new()
	lead.battle.party_rules = rules
	for a in allies:
		a.join_battle(lead, hash([lead.battle.ai_seed, a.member, "party"]), act)
	lead.battle.scale_enemies(size())


## ターンの始まり: 仲間のスピンをすべて決める。
func begin_turn(lead: SlotGame) -> void:
	if lead.battle.outcome != Battle.Outcome.ONGOING:
		return
	var threat := threats(lead.battle)
	for a in allies:
		if lead.battle.turn > 1:
			a.game.next_ally_turn()
		a.play_turn(int(threat.get(a.member, 0)))


## 敵の次の行動で、それぞれが受ける見込み { 番号: ダメージ }。
static func threats(battle: Battle) -> Dictionary:
	var out := {}
	var c := battle.clone()
	for b in c.everyone():
		b.player_hp = 1 << 30
	for e in c.resolve_enemy():
		if e.type == &"damage_player":
			var m := int(e.get("member", 0))
			out[m] = int(out.get(m, 0)) + int(e.amount)
	return out


## 全員がスピンを終える時刻（ms、ターンの始めから）。
func ready_ms() -> int:
	return allies.reduce(func(m: int, a: PartyAlly) -> int: return maxi(m, a.ready_ms()), 0)


## 仲間のスピンが出そろい、解決へ進めるか（コンピューターの仲間はターンの始めに決まっている）。
func can_resolve() -> bool:
	return true


func can_change_aid() -> bool:
	return true


## 1 人ずつの戦闘と貯めた行動。計算する順（NetParty は席の順）。
func _sides(lead: SlotGame) -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"battle": lead.battle, "stock": lead.stock}]
	for a in allies:
		out.append({"battle": a.game.battle, "stock": a.game.stock})
	return out


## 全員の行動をまとめて反映する。戻り値は TurnActionBuffer.resolve と同じ形に、party（人ごとの計画）と links を足したもの。
func resolve(lead: SlotGame) -> Dictionary:
	var plans: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	_before_resolve(lead, events)
	var sides := _sides(lead)
	for b in lead.battle.everyone():
		b.lent_block = 0
		b.lent_gem = 0
		b.lent_by = -1
	if not online:
		for a in allies:
			a.choose_aid(rules)
	var chief: Battle = sides[0].battle   # 全員にかかる計算をする人（どの端末でも同じ人）
	for s in sides:
		var stock: TurnActionBuffer = s.stock
		var b: Battle = s.battle
		var actions: Array[SpinAction] = []
		if not b.fallen:
			actions = stock.actions
		var plan := stock.begin_plan(b, actions)
		_take(plan, b.member, events)
		plans.append(plan)
		stock.actions = []
	_lend(lead.battle, events)
	for i in sides.size():
		var b: Battle = sides[i].battle
		if online:
			b.ensure_target()   # それぞれが自分の狙った敵を攻撃する
		else:
			b.target = lead.battle.target   # 全員が、代表の狙っている敵を攻撃する
		if not b.fallen:
			(sides[i].stock as TurnActionBuffer).finish_plan(b, plans[i])
			_credit_gems(b, plans[i].events)
			_take(plans[i], b.member, events)
			if not online:
				lead.battle.target = b.target
	chief.ensure_target()
	var links := _links(chief, plans, events, lead)
	BattleResolver.tell_overkill(chief, events)
	contribution.tally(events, links)
	for b in lead.battle.everyone():
		b.ensure_target()
	var out: Dictionary = plans.filter(func(x: Dictionary) -> bool: return x.member == 0)[0].duplicate()
	out.events = events
	out.damage = TurnActionBuffer.summarize(events).damage
	out.killed = lead.battle.outcome == Battle.Outcome.WIN
	out["party"] = plans
	out["links"] = links
	return out


## 解決の直前（NetParty が、届いた行動と抜けた人を反映する）。
func _before_resolve(_lead: SlotGame, _events: Array[Dictionary]) -> void:
	pass


## 番号 m の人のキャラクター。
func character_of(lead: SlotGame, m: int) -> StringName:
	if m > 0:
		return allies[m - 1].data.character
	return lead.hero.kit.id if lead.hero.kit != null else &"explorer"


## 支援を渡す相手を選んだ人の、盾・ハート・宝石を仲間へ移す（攻撃の前。出来事も書き換える）。
## 渡すと rules.aid_percent の強さになる。相手が倒れている・自分が倒れているときは、自分に使う。
func _lend(lead: Battle, events: Array[Dictionary]) -> void:
	var all := lead.everyone()
	var by_order := {}
	for b in all:
		by_order[b.order()] = b
	var rescued := {}
	for i in events.size():
		var e := events[i]
		if e.get("step", &"") != &"support" or e.has("from") or not e.type in [&"block", &"heal", &"gem"]:
			continue
		var giver: Battle = all.filter(func(x: Battle) -> bool: return x.member == int(e.member))[0]
		var mate: Battle = by_order.get(giver.aid)
		if mate == null or mate == giver or not mate.standing() or giver.fallen:
			continue
		var n := int(e.amount)
		match e.type:
			&"block":
				n = mini(n, giver.player_block)
				giver.player_block -= n
				var got := mate.add_block((n * rules.aid_percent + 99) / 100, &"aid")
				e["amount"] = got.amount
				mate.lent_block += int(got.amount)
			&"heal":
				giver.player_hp = maxi(giver.player_hp - n, 1)
				var low := mate.player_hp * 100 < mate.player_max_hp * rules.rescue_hp_percent
				var gain := mini(((n + int(e.get("over", 0))) * rules.aid_percent + 99) / 100, mate.player_max_hp - mate.player_hp)
				mate.player_hp += gain
				e["amount"] = gain
				e["over"] = 0
				if low and gain > 0 and not rescued.has(mate.member):
					rescued[mate.member] = giver.member
			&"gem":
				n = mini(n, giver.gem_stacks)
				giver.gem_stacks -= n
				mate.gem_stacks += n
				mate.lent_gem += n
		mate.lent_by = giver.member
		e["from"] = giver.member
		e["member"] = mate.member
	for m: int in rescued:
		events.append({"type": &"rescue", "member": m, "by": rescued[m], "spin": 0, "step": &"support"})


## 渡された宝石で増えたダメージを、渡した人の貢献に数える。
func _credit_gems(b: Battle, events: Array) -> void:
	if b.lent_gem <= 0:
		return
	var full := b.damage_percent()
	b.gem_stacks -= b.lent_gem
	var without := b.damage_percent()
	b.gem_stacks += b.lent_gem
	var dealt := 0
	for e: Dictionary in events:
		if e.type == &"damage_enemy":
			dealt += int(e.amount)
	contribution.add(b.lent_by, &"assist", dealt * (full - without) / maxi(full, 1))


## 1 人ぶんの出来事に番号を付けて、全体の並びへ移す。
static func _take(plan: Dictionary, member: int, events: Array[Dictionary]) -> void:
	for e: Dictionary in plan.events:
		if not e.has("member"):
			e["member"] = member
	events.append_array(plan.events)
	plan["member"] = member
	plan.events = [] as Array[Dictionary]


## 成立した連携を調べて反映する。[{ id, label, description, role, members }]
func _links(b: Battle, plans: Array[Dictionary], events: Array[Dictionary], lead: SlotGame) -> Array[Dictionary]:
	var have: Array[Dictionary] = []   # 人ごとの { 役: true }
	for p in plans:
		var h := {}
		for a: SpinAction in p.actions:
			for r in a.roles():
				h[r] = true
		have.append(h)
	var up := b.everyone().filter(func(m: Battle) -> bool: return m.standing()).size()
	var out: Array[Dictionary] = []
	var used := {}
	for l in rules.links:
		if l.group != &"" and used.has(l.group):
			continue
		var need := l.members if l.members > 0 else up
		if need < 2:
			continue
		var found: Array[StringName] = []
		var who := []
		if not l.pair.is_empty():   # キャラクターごとの担当: 別々の人が、それぞれの役をそろえた
			for id: String in l.pair:
				for i in have.size():
					var m := int(plans[i].member)
					if not who.has(m) and character_of(lead, m) == StringName(id) and have[i].has(StringName(l.pair[id])):
						who.append(m)
						found.append(StringName(l.pair[id]))
						break
			need = l.pair.size()
		for role: StringName in ([] if not l.pair.is_empty() else l.roles if not l.roles.is_empty() else SpinAction.ROLES):
			var m := []
			for i in have.size():
				if have[i].has(role):
					m.append(int(plans[i].member))
			if not l.roles.is_empty():   # どれか 1 つでも持っていればよい
				found.append(role)
				for x in m:
					if not who.has(x):
						who.append(x)
			elif m.size() >= need:
				found = [role]
				who = m
				break
		if who.size() < need:
			continue
		if l.group != &"":
			used[l.group] = true
		out.append({"id": l.id, "label": l.label, "description": l.description, "role": found[0], "members": who})
		_apply_link(b, l, found, events)
	return out


func _apply_link(b: Battle, l: PartyLinkData, roles: Array[StringName], events: Array[Dictionary]) -> void:
	var got: Array[Dictionary] = []
	if l.block > 0 and b.outcome == Battle.Outcome.ONGOING:
		for m in b.everyone():
			if m.standing():
				var e := m.add_block(l.block, &"link")
				e["member"] = m.member
				got.append(e)
	if l.heal > 0 and b.outcome == Battle.Outcome.ONGOING:
		for m in b.everyone():
			if m.standing():
				var gain := mini(l.heal, m.player_max_hp - m.player_hp)
				m.player_hp += gain
				if gain > 0:
					got.append({"type": &"heal", "amount": gain, "symbol": &"heart", "line": -1, "source": &"link", "member": m.member})
	if l.break_points > 0 and b.outcome == Battle.Outcome.ONGOING:
		b.add_break(l.break_points, got)
	if l.strike_percent > 0:
		var base := 0
		for e in events:
			if e.type == &"damage_enemy" and roles.has(e.symbol) and e.get("source", &"") != &"link":
				base += int(e.amount) + int(e.blocked)
		var lead := b.fallen
		b.fallen = false   # 代表が倒れていても、立っている仲間の連携は出る
		got.append_array(b.strike(base * l.strike_percent / 100, &"link"))
		b.fallen = lead
	for e in got:
		e["spin"] = 0
		e["step"] = &"attack"
		e["link"] = l.id
		if not e.has("member"):
			e["member"] = -1
	events.append_array(got)
