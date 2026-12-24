class_name PlacementAdvisor
extends RefCounted
## 配置候補の評価。選べる場所をすべて試し、シナジー・成立率・並び方の変化を調べて、おすすめ・集中・均等の候補を理由つきで返す。
## 乱数は使わない。調べるのは下書きの複製だけで、下書きも本物のリールも変えない。
##
## 使い方: scan() で全候補（すぐ終わる）→ simulate() を結果がそろうまで毎フレーム呼ぶ → suggest(mode)。

## コマの並びを変えず、コマに力を足す操作。
const MARK_OPS: Array[StringName] = [&"upgrade", &"enchant", &"engrave", &"gild", &"evolve"]
## 場所が「絵柄の間」になる操作（ほかはコマそのものを選ぶ）。
const SLOT_OPS: Array[StringName] = [&"add", &"transplant"]
const REEL_NAMES := ReelBuildEditor.REEL_NAMES

## 敵にダメージを与える絵柄（与ダメージの回復が乗る）。
const ATTACK_ROLES: Array[StringName] = [&"sword", &"bolt", &"skull"]
## 3 つ続いたときに、どんなビルドと合うか。
const BUILD_NAMES := {&"sword": "剣の連続攻撃", &"bolt": "雷と魔力", &"shield": "防御", &"heart": "回復", &"gem": "ゴールド", &"skull": "捨て身の攻撃"}

var session: ReelEditSession
var service: HitRateService
var rules: PlacementRules
var ctx: Dictionary
## 操作と品（自由編集では外から変える）。
var op: StringName
var arg: StringName
## 移植の 2 段目: 抜いたコマ { from_reel, from_index }。空なら 1 段目（op は &"take"）。
var origin: Dictionary = {}
## 全候補 [{ target, reel, slot, ok, error, status, status2, role, build, diff, metrics, progress, sim, score, reasons }]
var candidates: Array[Dictionary] = []
var base_sim: Array = []
var ready: bool = false
var _base_state: Dictionary
var _base_spots: Array[Dictionary] = []
var _base_reach: Dictionary = {}
var _base_input: Dictionary
var _base_seals: int = 0
var _todo: Array[Dictionary] = []


func _init(p_session: ReelEditSession, p_service: HitRateService, p_rules: PlacementRules = null) -> void:
	session = p_session
	service = p_service
	rules = p_rules if p_rules != null else load("res://data/placement_rules.tres")
	op = session.op()
	arg = session.arg()
	ctx = make_context(session.game)


## 試算に渡す、いまのラン（レリック・装備）の条件。
static func make_context(game: SlotGame) -> Dictionary:
	return {"rules": game.rules, "template": game.base_config, "battle_mods": game.battle_mods, "gear_power": game.battle_mods.role_power_bonus,
		"attack_percent": (100 + game.battle_mods.attack_bonus_percent) * game.lot_mods.normal_power_percent / 100,
		"max_hp": game.player_max_hp(), "ability": game.hero.kit.ability if game.hero.kit != null else null, "resonance": game.resonance_rules,
		"synergies": game.synergies, "upgrade_percent": game.build_rules.upgrade_power_percent}


## 試算の押し方: [無作為, role を狙う]
func profiles(role: StringName) -> Array:
	return [HitRateSim.profile(), HitRateSim.profile(role, rules.aim_error_mk)]


func scan() -> void:
	begin_scan()
	step_scan(1 << 30)


## 分けて調べる（画面用。全部で 50ms ほどかかるので、毎フレーム step_scan() を true が返るまで呼ぶ）。
func begin_scan() -> void:
	candidates.clear()
	ready = false
	base_sim = []
	var draft := session.draft()
	_base_state = SynergyDetector.detect(draft.role_strips(), ctx.synergies, ctx.rules.wild_symbol)
	_base_spots = ResonanceReport.spots(draft.role_strips(), ctx.rules, ctx.resonance)
	_base_reach = {}
	_base_input = HitRateSim.make_input(draft, ctx)
	_todo.clear()
	_base_seals = _seals(draft)
	for r in draft.reel_count():
		for i in draft.length(r):
			_todo.append(target_of(r, i))


## 場所の番号から、操作の対象を作る。
func target_of(reel: int, slot: int) -> Dictionary:
	var t := {"reel": reel, ("at" if op in SLOT_OPS else "index"): slot}
	t.merge(origin)
	return t


## role を 1 つ入れると共鳴になる場所（reel 以外で最初に見つかったもの）。{ reel, slot }
func _pair_slot(role: StringName, reel: int) -> Dictionary:
	if role == ctx.rules.wild_symbol or role == ctx.rules.blank_symbol:
		return {}
	for r in _base_spots.size():
		if r == reel or _base_spots[r].has(role) or not session.editor.has_room(r, role):
			continue
		var syms: Array[StringName] = session.draft().role_strips()[r].symbols
		for i in syms.size():
			if syms[i] == role and syms[(i + 1) % syms.size()] == role:
				return {"reel": r, "slot": (i + 1) % syms.size()}
	return {}


## 共鳴刻印が生きている停止位置の数。
func _seals(build: ReelBuild) -> int:
	var n := 0
	for r in build.reel_count():
		for i in build.length(r):
			var s := build.cell_at(r, i).seal
			n += int(s > 0 and build.cell_at(r, i - 1).seal == s and build.cell_at(r, i + 1).seal == s)
	return n


func step_scan(count: int) -> bool:
	for i in mini(count, _todo.size()):
		candidates.append(evaluate(_todo.pop_front()))
	return _todo.is_empty()


func scanning() -> bool:
	return not _todo.is_empty()


## いまの下書きのシナジー（SynergyDetector.detect の結果）。
func base_state() -> Dictionary:
	return _base_state


## いまの下書きの縦役の停止位置（ResonanceReport.spots）。
func base_spots() -> Array[Dictionary]:
	return _base_spots


## 縦役と複合役の変化。{ spots0, spots1（このリールの停止位置）, diff, reach: { 役: { before, after }（変わったものだけ）} }
func _resonance_of(strips: Array[ReelStrip], reel: int, role: StringName) -> Dictionary:
	var after := ResonanceReport.spots([strips[reel]] as Array[ReelStrip], ctx.rules, ctx.resonance)[0]
	var before := _base_spots[reel]
	var out := {"spots0": before, "spots1": after, "diff": ResonanceReport.diff(before, after), "reach": {}}
	var syms := [role]
	for k in before.keys() + after.keys():
		if not syms.has(k):
			syms.append(k)
	for s: StringName in syms:
		if s == ctx.rules.wild_symbol or s == ctx.rules.blank_symbol:
			continue
		if not _base_reach.has(s):
			_base_reach[s] = ResonanceReport.reachable(session.draft().role_strips(), s, ctx.rules, ctx.resonance)
		out.reach[s] = {"before": _base_reach[s], "after": ResonanceReport.reachable(strips, s, ctx.rules, ctx.resonance)}
	return out


## 効果の倍率の「前 → 後」（ReelCompare.effect_changes）。
func changes_of(c: Dictionary) -> Array[Dictionary]:
	var cat: SynergyCatalog = ctx.synergies
	return ReelCompare.effect_changes(SynergyModifiers.from_state(_base_state, cat), SynergyModifiers.from_state(c.state, cat), cat,
		ctx.gear_power, session.game.battle_mods.gold_percent)


## 強化・刻印が効く絵柄か（揃っても何も起きないブランクや、攻撃しない絵柄への「与ダメージの回復」は無駄になる）。
func _worth(role: StringName) -> bool:
	if role == ctx.rules.wild_symbol or op == &"engrave" or (op == &"gild" and ctx.rules.is_bonus(role)):
		return true
	if int(ctx.rules.role_power.get(role, 0)) <= 0:
		return false
	var ench: EnchantData = session.draft().catalog.enchants.get(arg) if op == &"enchant" else null
	return ench == null or not ench.effect.has(&"lifesteal_percent") or role in ATTACK_ROLES


## 候補 1 つの、すぐ分かる評価（成立率の試算を除く）。
func evaluate(target: Dictionary) -> Dictionary:
	var draft := session.draft()
	var reel: int = target.reel
	var slot: int = target.get("at", target.get("index", 0))
	var role := draft.catalog.role_of(arg if op in [&"add", &"convert", &"transplant"] else draft.cell_at(reel, slot).symbol_id)
	var p := session.preview(target, op, arg)
	var c := {"target": target, "reel": reel, "slot": slot, "ok": p.ok, "error": p.error, "role": role, "status": &"blocked", "status2": &"",
		"build": p.build, "diff": {}, "progress": [], "score": -INF, "reasons": [], "sim": []}
	if not p.ok:
		return c
	var strips: Array[ReelStrip] = (p.build as ReelBuild).role_strips()
	var state := SynergyDetector.detect(strips, ctx.synergies, ctx.rules.wild_symbol)
	var diff := ReelCompare.synergy_diff(_base_state, state)
	var speed: float = session.game.machine.koma_per_sec()
	c["state"] = state
	c.diff = diff
	c["before"] = ReelCompare.reel_metrics(draft.role_strips()[reel].symbols, role, speed)
	c["after"] = ReelCompare.reel_metrics(strips[reel].symbols, role, speed)
	# 色分け: 新規成立 → 金、強化 → 青、消失 → 赤、それ以外 → 白。成立と消失が同時なら両方（status2）
	var res := _resonance_of(strips, reel, role)
	c["resonance"] = res
	if not origin.is_empty() and int(origin.from_reel) != reel:
		c["resonance_from"] = _resonance_of(strips, origin.from_reel, role)
	if op == &"take":
		var dest := _pair_slot(role, reel)
		if not dest.is_empty():
			c["dest"] = dest
	c["seals_lost"] = maxi(_base_seals - _seals(p.build), 0)
	var bad: bool = not diff.lost.is_empty() or not diff.lowered.is_empty() or not res.diff.lost.is_empty() or c.seals_lost > 0 \
		or (c.has("resonance_from") and not c.resonance_from.diff.lost.is_empty())
	if not diff.gained.is_empty() or not res.diff.gained.is_empty():
		c.status = &"new"
	elif not diff.raised.is_empty() or not res.diff.raised.is_empty() or (op in MARK_OPS and _worth(role)):
		c.status = &"boost"
	elif bad:
		c.status = &"lost"
	else:
		c.status = &"plain"
	if bad and c.status != &"lost":
		c.status2 = &"lost"
	# 「あと 1 枚」に近づいたか（この操作の前は 2 枚以上足りなかった）
	if op in [&"add", &"convert", &"remove", &"align", &"transplant", &"duplicate"]:
		for s: SynergyData in (ctx.synergies as SynergyCatalog).list:
			if int(_base_state.stacks.get(s.id, 0)) > 0 or int(state.stacks.get(s.id, 0)) > 0:
				continue
			if SynergyDetector.nearest(strips[reel].symbols, s).missing.size() == 1 and SynergyDetector.nearest(draft.role_strips()[reel].symbols, s).missing.size() > 1:
				c.progress.append(s.id)
	return c


## 成立率の試算を頼み、そろったら点と理由を付ける。そろっていれば true。
## budget: 1 回の呼び出しで新しく頼む候補の数（頼む準備に 1 件 1ms 近くかかるため）。
func simulate(wait: bool = false, budget: int = 1 << 30) -> bool:
	if ready:
		return true
	if scanning():
		return false
	var roles := {}
	var done := true
	for c in candidates:
		if not c.ok:
			continue
		var prof := profiles(c.role)
		if not roles.has(c.role):
			roles[c.role] = service.compute(_base_input, prof) if wait else service.request(_base_input, prof)
		if (c.sim as Array).is_empty():
			if not c.has("input"):
				if budget <= 0:
					done = false
					continue
				budget -= 1
				c["input"] = HitRateSim.make_input(c.build, ctx)
			c.sim = service.compute(c.input, prof) if wait else service.request(c.input, prof)
		if (c.sim as Array).is_empty() or (roles[c.role] as Array).is_empty():
			done = false
	if not done:
		return false
	for c in candidates:
		if c.ok:
			c["base_sim"] = roles[c.role]
			_score(c)
	ready = true
	return true


## 候補 1 つだけ、その場で試算する。
func simulate_one(c: Dictionary) -> void:
	var prof := profiles(c.role)
	c["base_sim"] = service.compute(_base_input, prof)
	c.sim = service.compute(HitRateSim.make_input(c.build, ctx), prof)
	_score(c)


func find(reel: int, slot: int) -> Dictionary:
	for c in candidates:
		if c.reel == reel and c.slot == slot:
			return c
	return {}


## mode: &"best"（おすすめ）/ &"cluster"（集中）/ &"even"（均等）。候補を良い順に最大 suggestions 個。
func suggest(mode: StringName = &"best") -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for c in candidates:
		if c.ok:
			pool.append(c)
	if op in MARK_OPS:
		var worth := pool.filter(func(c: Dictionary) -> bool: return _worth(c.role))
		if not worth.is_empty():
			pool.assign(worth)
	if mode == &"best":
		return _pick_best(pool)
	# 集中・均等は、リールごとにいちばん良い場所を 1 つずつ
	var out: Array[Dictionary] = []
	for r in 3:
		var best := {}
		for c in pool:
			if c.reel == r and (best.is_empty() or _better(c, best, mode)):
				best = c
		if not best.is_empty():
			out.append(best)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _better(a, b, mode))
	return out.slice(0, rules.suggestions)


func _better(a: Dictionary, b: Dictionary, mode: StringName) -> bool:
	var ka: int = a.after.max_run if mode == &"cluster" else -a.after.max_gap
	var kb: int = b.after.max_run if mode == &"cluster" else -b.after.max_gap
	if ka != kb:
		return ka > kb
	return a.score > b.score or (a.score == b.score and [a.reel, a.slot] < [b.reel, b.slot])


func _pick_best(pool: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var used := {}
	while out.size() < rules.suggestions and out.size() < pool.size():
		var best := {}
		var best_score := -INF
		for c in pool:
			if out.has(c):
				continue
			var s: float = c.score - rules.same_reason_penalty * int(used.get(_signature(c), 0))
			if s > best_score:
				best_score = s
				best = c
		if best.is_empty():
			break
		out.append(best)
		used[_signature(best)] = int(used.get(_signature(best), 0)) + 1
	return out


## 何を理由にすすめるか（同じものばかり並べないための目印）。
func _signature(c: Dictionary) -> String:
	var d: Dictionary = c.diff
	var why: Array = d.gained + d.raised
	for s: StringName in c.resonance.diff.gained + c.resonance.diff.raised:
		why.append("共鳴" + String(s))
	if why.is_empty():
		why = c.progress
	if why.is_empty() and op in MARK_OPS:
		return String(c.role)   # 強化と刻印は、リールより「どの絵柄か」が選ぶ理由になる
	return str(why) if not why.is_empty() else "reel%d" % c.reel


func power_of(sim: Dictionary) -> float:
	return sim.damage + sim.block * rules.block_value + sim.heal * rules.heal_value


func _score(c: Dictionary) -> void:
	var d: Dictionary = c.diff
	var b: Array = c.base_sim
	var a: Array = c.sim
	# ボーナス絵柄は狙っても通常回転では揃わないので、適当に押したときの値で比べる。
	# 狙う絵柄の効果がもともと小さいと割合だけが大きく出るため、分母は「適当に押したとき」を下限にする
	var pi := 0 if ctx.rules.is_bonus(c.role) else 1
	var p0 := power_of(b[pi])
	var floor_power := maxf(power_of(b[0]), 0.001)
	var power := (power_of(a[pi]) - p0) / maxf(p0, floor_power) * 100.0
	var hit := (float(a[1].roles.get(c.role, 0.0)) - float(b[1].roles.get(c.role, 0.0))) * 100.0
	var any := (float(a[0].any) - float(b[0].any)) * 100.0
	var gap: int = (int(c.before.max_gap) - int(c.after.max_gap)) if c.before.max_gap > 0 else 0
	c["power_delta"] = power
	c["power_shown"] = pi == 1 and p0 >= floor_power   # 割合をそのまま文にしてよいか
	c["hit_delta"] = hit
	c.score = power * rules.weight_power + d.gained.size() * rules.weight_new + d.raised.size() * rules.weight_stack \
		+ (d.lost.size() + d.lowered.size()) * rules.weight_lost + c.progress.size() * rules.weight_progress \
		+ hit * rules.weight_hit + any * rules.weight_any + gap * rules.weight_gap
	var rd: Dictionary = c.resonance.diff
	c.score += rd.gained.size() * rules.weight_resonance_new + rd.raised.size() * rules.weight_resonance_more \
		+ rd.lowered.size() * rules.weight_resonance_less + rd.lost.size() * rules.weight_resonance_lost
	if c.has("resonance_from"):
		var fd: Dictionary = c.resonance_from.diff
		c.score += fd.gained.size() * rules.weight_resonance_new + fd.lost.size() * rules.weight_resonance_lost
	if c.has("dest"):
		c.score += rules.weight_resonance_new
	c.score += int(c.seals_lost) * rules.weight_resonance_lost
	for s in c.resonance.reach:
		c.score += ((c.resonance.reach[s].after as Array).size() - (c.resonance.reach[s].before as Array).size()) * rules.weight_formation
	if op in MARK_OPS and _worth(c.role):
		c.score += float(b[1].roles.get(c.role, 0.0)) * 100.0 * rules.weight_hit
	c.reasons = _reasons(c, power, hit, any)


## 理由の文。[{ kind: &"new" / &"boost" / &"lost" / &"good" / &"plain" / &"bad", text }]。数値はすべて上の計算から出す。
func _reasons(c: Dictionary, power: float, hit: float, any: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cat: SynergyCatalog = ctx.synergies
	var d: Dictionary = c.diff
	var name := role_name(c.role)
	_resonance_reasons(c, out)
	for id: StringName in d.gained:
		out.append({"kind": &"new", "text": "「%s」が新たに発動　%s" % [cat.get_synergy(id).display_name, cat.get_synergy(id).effect_text(c.state.stacks[id])]})
	for id: StringName in d.raised:
		out.append({"kind": &"boost", "text": "「%s」が %d つに重なる　%s" % [cat.get_synergy(id).display_name, c.state.stacks[id], cat.get_synergy(id).effect_text(c.state.stacks[id])]})
	for id: StringName in d.lost + d.lowered:
		out.append({"kind": &"lost", "text": "「%s」が%s" % [cat.get_synergy(id).display_name, "消える" if d.lost.has(id) else "弱まる"]})
	_formation_reasons(c, out)
	for id: StringName in d.capped:
		out.append({"kind": &"plain", "text": "「%s」は重複の上限で、効果は増えない" % cat.get_synergy(id).display_name})
	if d.lost.is_empty() and d.lowered.is_empty() and not (_base_state.counts as Dictionary).is_empty():
		out.append({"kind": &"good", "text": "既存シナジーの消失なし"})
	for id: StringName in c.progress:
		out.append({"kind": &"good", "text": "「%s」まで、あと 1 枚" % cat.get_synergy(id).display_name})
	if op == &"add" and c.before.max_gap > 0 and c.after.max_gap < c.before.max_gap:
		out.append({"kind": &"good", "text": "%sの最大出現間隔が %d → %d コマ。待ちが短くなる" % [name, c.before.max_gap, c.after.max_gap]})
	if absf(hit) >= 0.5:
		out.append({"kind": &"good" if hit > 0 else &"bad", "text": "%sを狙ったときの成立率 %.1f%% → %.1f%%" % [name, c.base_sim[1].roles.get(c.role, 0.0) * 100.0, c.sim[1].roles.get(c.role, 0.0) * 100.0]})
	var gear := int(ctx.gear_power.get(c.role, 0))
	if gear > 0:
		out.append({"kind": &"good", "text": "装備・レリックの%s +%d%% が乗る" % [name, gear]})
	var strong := _strengthened(c.build, c.reel, c.role)
	if strong > 0 and op == &"add":
		out.append({"kind": &"good", "text": "このリールには強化・刻印済みの%sが %d 枚ある" % [name, strong]})
	if any <= -0.5:
		out.append({"kind": &"bad", "text": "適当に押したときに何か揃う割合が %.1f ポイント下がる" % -any})
	if absf(power) >= 0.5 and c.power_shown:
		out.append({"kind": &"good" if power > 0 else &"bad", "text": "%sを狙ったときの 1 回転の効果 %+.1f%%" % [name, power]})
	if op in MARK_OPS:
		if not _worth(c.role):
			out.append({"kind": &"bad", "text": "%sに付けても効果が出ない" % name})
		elif c.role != ctx.rules.wild_symbol:
			out.append({"kind": &"good", "text": "%sは狙うと %.1f%% で揃うので、効果が出やすい" % [name, c.base_sim[1].roles.get(c.role, 0.0) * 100.0]})
	if out.is_empty():
		out.append({"kind": &"plain", "text": "大きな変化はない"})
	return out


## 縦役と複合役の理由の文。いちばん先に出す。
func _resonance_reasons(c: Dictionary, out: Array[Dictionary]) -> void:
	var r: Dictionary = c.resonance
	var act: String = {&"add": "ここに%sを追加すると" % role_name(c.role), &"remove": "ここを取り除くと", &"convert": "ここを%sに変えると" % role_name(c.role),
		&"duplicate": "ここを複製すると", &"align": "ここに%sを集めると" % role_name(c.role),
		&"transplant": "ここに%sを移すと" % role_name(c.role), &"take": "ここを抜くと"}.get(op, "この操作で")
	for s: StringName in r.diff.gained:
		out.append({"kind": &"new", "text": "%s、%sの共鳴が解放されます" % [act, role_name(s)]})
		if c.role == s and int(c.after.max_run) >= 3 and BUILD_NAMES.has(s) and int(ctx.gear_power.get(s, 0)) + int(session.game.role_power_total().get(s, 0)) > 0:
			out.append({"kind": &"good", "text": "%sが %d 連続になり、%sのビルドと相性が良くなります" % [role_name(s), c.after.max_run, BUILD_NAMES[s]]})
	for s: StringName in r.diff.lost:
		out.append({"kind": &"lost", "text": "%s、既存の%sの共鳴が失われます" % [act, role_name(s)]})
	for s: StringName in r.diff.raised + r.diff.lowered:
		var b := (r.spots0[s] as PackedInt32Array).size()
		var a := (r.spots1[s] as PackedInt32Array).size()
		out.append({"kind": &"boost" if a > b else &"bad", "text": "%sの共鳴になる停止位置が %d → %d か所" % [role_name(s), b, a]})
	if c.has("resonance_from"):
		var from: String = REEL_NAMES[origin.from_reel]
		for s: StringName in c.resonance_from.diff.gained:
			out.append({"kind": &"new", "text": "抜いた%sでは、%sの共鳴が解放されます" % [from, role_name(s)]})
		for s: StringName in c.resonance_from.diff.lost:
			out.append({"kind": &"lost", "text": "抜いた%sでは、%sの共鳴が失われます" % [from, role_name(s)]})
	if c.has("dest"):
		out.append({"kind": &"new", "text": "%sへ移すと、%sの共鳴が解放されます" % [describe(session.draft(), &"add", c.dest.reel, c.dest.slot), role_name(c.role)]})
	if c.seals_lost > 0:
		out.append({"kind": &"lost", "text": "並びが崩れて、共鳴刻印が効かなくなります"})
	if op == &"engrave":
		out.append({"kind": &"boost", "text": "この 3 マスの%sの共鳴の効果が +%d%%" % [role_name(_center_role(c)), session.game.build_rules.seal_strength]})
	if op == &"gild":
		out.append({"kind": &"boost", "text": "このコマが揃うと効果 +%d%%、戦闘後のゴールド +%d%%" % [session.game.build_rules.golden_power, session.game.build_rules.golden_gold]})
	if op == &"evolve":
		var def := session.draft().catalog.get_symbol(arg)
		var n := ReelBuildEditor.evolve_targets(session.draft(), c.reel, c.slot, session.game.build_rules.evolve_cells).size()
		out.append({"kind": &"new", "text": "%s（%d コマ）　%s" % [def.display_name, n, def.description]})
	if op in [&"add", &"transplant"] and r.diff.gained.is_empty() and int(c.before.max_run) < 2 and int(c.after.max_run) == 2:
		out.append({"kind": &"good", "text": "%sの共鳴まで、あと 1 枚" % role_name(c.role)})


## 刻む 3 マスの共鳴の絵柄（ワイルド混じりなら、代用している絵柄）。
func _center_role(c: Dictionary) -> StringName:
	var v := ResonanceJudge.vertical_at(session.draft().role_strips()[c.reel], c.slot, ctx.rules, ctx.resonance)
	return v if v != &"" else c.role


func _formation_reasons(c: Dictionary, out: Array[Dictionary]) -> void:
	var r: Dictionary = c.resonance
	for s: StringName in r.reach:
		var got := (r.reach[s].after as Array).filter(func(id: StringName) -> bool: return not (r.reach[s].before as Array).has(id))
		var gone := (r.reach[s].before as Array).filter(func(id: StringName) -> bool: return not (r.reach[s].after as Array).has(id))
		if not got.is_empty():
			out.append({"kind": &"new", "text": "%sの %s に届くようになります" % [role_name(s), "・".join(got.map(func(id: StringName) -> String: return ResonanceReport.label_of(ctx.resonance, id)))]})
		if not gone.is_empty():
			out.append({"kind": &"lost", "text": "%sの %s に届かなくなります" % [role_name(s), "・".join(gone.map(func(id: StringName) -> String: return ResonanceReport.label_of(ctx.resonance, id)))]})


## そのリールの、強化かエンチャントの付いた role のコマの数。
func _strengthened(build: ReelBuild, reel: int, role: StringName) -> int:
	var n := 0
	for cell: ReelCell in build.reels[reel]:
		if build.catalog.role_of(cell.symbol_id) == role and (cell.upgrade_level > 0 or cell.enchantment_id != &""):
			n += 1
	return n


func role_name(role: StringName) -> String:
	var s := session.draft().catalog.get_symbol(role)
	return s.display_name if s != null else String(role)


## 場所の名前（番号は 1 から）。「左リール 7番と8番の間」
func place_text(c: Dictionary) -> String:
	return describe(session.draft(), op, c.reel, c.slot)


static func describe(build: ReelBuild, p_op: StringName, reel: int, slot: int) -> String:
	if not p_op in SLOT_OPS:
		return "%s %d番" % [REEL_NAMES[reel], slot + 1]
	var n := build.length(reel)
	return "%s %d番と%d番の間" % [REEL_NAMES[reel], n if slot % n == 0 else slot, slot % n + 1]
