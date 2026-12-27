class_name Battle
extends RefCounted
## ターン制戦闘の状態と解決。ノードにも乱数にも依存しない。計算はすべて整数。
## 各メソッドは起きた出来事を [{ "type": ..., ... }] で返し、表示側はそれを順に見せるだけ。

enum Outcome { ONGOING, WIN, LOSE }

## units[target] を読み書きするだけの変数（写しを作るときは飛ばす）。
const VIEW_PROPS: Array[String] = ["units", "enemy", "enemy_hp", "enemy_block", "enemy_name", "enemy_max_hp", "enemy_strength_percent", "player_status", "mates", "_leader"]

var rules: GameRules
## 協力（docs/MULTIPLAYER.md）: この Battle は「1 人から見た戦闘」で、敵（units）だけを全員で共有する。
## mates は仲間の Battle（代表だけが持つ）。1 人で戦うときは空で、これまでと同じ動きをする。
var mates: Array[Battle] = []
## 自分の番号（0 = 代表。出来事の member に入る）。
var member: int = 0
## オンライン協力での席の番号（0 = 部屋を作った人）。全員の端末で同じ順に計算するための並びで、-1 なら member と同じ。
## member は端末ごとに違う（自分がいつも 0）ので、計算の順番や狙いの決定には使わない。
var seat: int = -1
## いっしょに戦う人数（写しでも変わらない）。
var head_count: int = 1
## 通信が切れて抜けた人。勝っても起き上がらない。
var absent: bool = false
var party_rules: PartyRules
## 協力: 支援（盾・ハート・宝石）を渡す相手（order の番号。-1 なら自分に使う）。
var aid: int = -1
## このターンに仲間から渡されたブロック・宝石の段と、渡した人（貢献度と救援の判定に使う）。
var lent_block: int = 0
var lent_gem: int = 0
var lent_by: int = -1
var _leader: WeakRef
## 最大 HP（レリックで増減する。GameRules.player_max_hp × max_hp_percent / 100）。
var player_max_hp: int
var player_hp: int
var player_block: int = 0
## 敵（1〜3 体、docs/ENEMIES.md）。状態は 1 体ずつ EnemyUnit が持つ。
var units: Array[EnemyUnit] = []
## 攻撃が向かう敵（units の番号）。倒れたら次の敵へ自動で移る。
var target: int = 0
## 狙っている敵の HP とブロック（敵が 1 体の画面・テスト・試算はこれだけで足りる）。
var enemy_hp: int:
	get: return units[target].hp
	set(v): units[target].hp = v
var enemy_block: int:
	get: return units[target].block
	set(v): units[target].block = v
var gem_stacks: int = 0
## いまのターン（1 始まり）。敵が行動し終えるたびに進む。
var turn: int = 1
## これまでに解決したスピンの数（通算）。
var spin_count: int = 0
## 特殊絵柄の蓄電: { 役: 次の成立の威力 +% }。成立したら消える。
var charge_percent: Dictionary = {}
## このターン、ブロックで防いだダメージの何 % を反撃するか（反射の盾など）。ターンの終わりに 0。
var reflect_percent: int = 0
## 常に効く反撃（%。シナジー「反撃の構え」など）。reflect_percent に足して使い、ターンの終わりにも消えない。
var counter_percent: int = 0
var outcome: Outcome = Outcome.ONGOING
## 協力で倒れたことを知らせたか。
var fallen: bool = false
## 狙っている敵の定義（EnemyData）。null で作ると GameRules の旧形式から作る。
var enemy: EnemyData:
	get: return units[target].data
var enemy_name: String:
	get: return units[target].data.display_name
var enemy_max_hp: int:
	get: return units[target].max_hp
	set(v): units[target].max_hp = v
## 敵の攻撃力の増加（%）。buff の行動で増える。
var enemy_strength_percent: int:
	get: return units[target].strength_percent
	set(v): units[target].strength_percent = v
## 敵の行動の選択に使う種。スロットの乱数とは別に、戦闘ごとに 1 つ決める。
var ai_seed: int = 0
var break_rules: BreakRules = preload("res://data/break_rules.tres")
var overkill_rules: OverkillRules = preload("res://data/overkill_rules.tres")
var resonance_rules: ResonanceRules = preload("res://data/resonance.tres")
## このターンに共鳴で回復した量と、この戦闘で共鳴・複合役から得たゴールド（+%）。どちらも上限がある。
var resonance_healed: int = 0
var resonance_gold: int = 0
## 狂戦士の刻印: ドクロの共鳴で払った HP の見返り（この戦闘の攻撃力 +%）。
var resonance_rage: int = 0
## 電力（雷霆の核・過充電。GameRules.volt_cap までたまると放電する）。戦闘のあいだ残る。
var volt: int = 0
## このターンに反映した行動での、役ごとの成立回数（追撃の剣が見る）と、払った HP。
var turn_roles: Dictionary = {}
var turn_paid: int = 0
## このターンの締めに使うもの: ブロックで殴る割合・次へ持ち越すブロックの割合・あふれた回復の打撃・攻撃役がほかの敵へ届く割合。
var bash_percent: int = 0
var keep_block_percent: int = 0
var banked_strike: int = 0
var turn_splash: int = 0
## 真覚醒・融合覚醒の戦い方（AwakenStyleData.pack。{} なら無し）と、ゲージ・灯った役・放った回数。
var awaken: Dictionary = {}
var awaken_gauge: int = 0
## ターンの始めのゲージ（暴食の顎: 空腹で始まったターンは弱い）。
var turn_start_gauge: int = 0
var awaken_lit: Dictionary = {}
var awaken_bursts: int = 0
## 直前の回転の役（天球の機構: 同じ役が続くと弱まる）と、この行動だけの攻撃力の増減（%）。
var awaken_prev: Array = []
var _action_add: int = 0
## 詠唱（CharacterArt）: 前の大魔法のあとに与えたダメージ。大魔法の威力の元になる。
var art_bank: int = 0
## 最後に倒れた敵の番号（余りのダメージを足す相手）。
var last_down: int = -1
## シリーズが変える戦い方の決まり（BattleRelicData.play）と、それで次のターンの回転をもう得たか（1 ターンに 1 回）。
var play: Dictionary = {}
var play_spin: bool = false
## プレイヤーの状態異常（毒だけは以前からの player_poison）。
var player_status := StatusSet.new()
## 最後に成立した役（模倣・図柄を奪う能力が見る）。
var last_role: StringName = &""
## 次のターンに速くなるリール { reel, percent, unit }。{} なら無し。
var reel_haste: Dictionary = {}
## 奪われた図柄 { role, turns, unit }。その役は効果が出ない。大当たりの図柄は奪われない。
var sealed: Dictionary = {}
## 一時的に強い役 { role, percent, turns }。
var role_boost: Dictionary = {}
## 次のターンの追加スピン（敵の能力を止めたごほうび）。SlotGame がターン開始時に読んで 0 に戻す。
var bonus_spins: int = 0
## spin_penalty が時間窃盗によるものか（RUSH 中に始まるターンには効かせない）。
var time_stolen: bool = false
## プレイヤーの毒。敵のターンの終わりに、この量のダメージ（ブロック無視）を受けて 1 減る。
var player_poison: int = 0
## 次のターンの回転権の減少（jam）。SlotGame がターン開始時に読んで 0 に戻す。
var spin_penalty: int = 0
## レリック（BattleModifiers）から: 宝石 1 段の増加に足す %、ドクロの自傷に足す量、絵柄ごとの効果 +%。
var gem_bonus_add: int = 0
var skull_self_add: int = 0
var role_power_bonus: Dictionary = {}
## 3 スピンの組み合わせの一撃に足す（%）{ TurnComboData.id: +% }（作戦札）。
var combo_strike_bonus: Dictionary = {}
## 運命解放中の通常役の効果。{} なら無し。{ attack, guard, heal（%）, add（真なら目押し倍率へ増加分を足す。偽なら掛ける） }
var release_effect: Dictionary = {}
var _break_scale: int = 100
var _fresh_status: Dictionary = {}   # この敵の番に付いた状態（付いた直後の終わりには効かない）


## p_others: 2 体目以降の敵。p_ai_seed: 敵の行動の選択に使う種。
## start_index: 行動の並びのどこから始めるか（EnemyData.start_random のとき、ランの乱数で決めて渡す）。
func _init(p_rules: GameRules, max_hp_percent: int = 100, p_enemy: EnemyData = null, start_index: int = 0, p_others: Array[EnemyData] = [], p_ai_seed: int = 0) -> void:
	rules = p_rules
	player_max_hp = maxi(rules.player_max_hp * max_hp_percent / 100, 1)
	player_hp = player_max_hp
	ai_seed = p_ai_seed
	units.append(EnemyUnit.new(p_enemy if p_enemy != null else EnemyData.from_rules(rules), 0, start_index))
	for o in p_others:
		units.append(EnemyUnit.new(o, units.size(), start_index + units.size() if o.start_random else 0))   # 同じ敵でも行動をずらす
	for u in units:
		EnemyTraits.setup(u)
		EnemyMutations.setup(u)
	_plan_all()


## 状態の写し（予告の計算用）。敵の定義と規則は共有し、戦闘中に変わるものは独立させる。
func clone() -> Battle:
	var b := Battle.new(rules, 100, enemy)
	b.units.clear()
	for u in units:
		b.units.append(u.copy())
	for p in (get_script() as Script).get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not VIEW_PROPS.has(p.name):
			var v: Variant = get(p.name)
			b.set(p.name, v.duplicate() if v is Dictionary else v)
	b.player_status = player_status.copy()
	for m in mates:
		var c := m.clone()
		b.join(c, m.member)
	return b


## 仲間を加える。敵の実体を共有させる。
func join(mate: Battle, p_member: int) -> void:
	mate.units = units
	mate.member = p_member
	mate.party_rules = party_rules
	mate.ai_seed = ai_seed
	mate.turn = turn
	mate._leader = weakref(self)
	mates.append(mate)
	for b in everyone():
		b.head_count = mates.size() + 1


## 計算の並びでの番号。
func order() -> int:
	return seat if seat >= 0 else member


## 全員（席の順。通信のない協力では代表が先頭）。1 人なら自分だけ。
func everyone() -> Array[Battle]:
	var lead: Battle = _leader.get_ref() if _leader != null else self
	if lead == null:
		lead = self   # 写しだけが残っているとき
	var out: Array[Battle] = [lead]
	out.append_array(lead.mates)
	if lead.seat >= 0:
		out.sort_custom(func(a: Battle, b: Battle) -> bool: return a.order() < b.order())
	return out


func standing() -> bool:
	return player_hp > 0


## 人数に合わせて敵を強くする（戦闘の始めに 1 回）。
func scale_enemies(size: int) -> void:
	for u in units:
		var pct := party_rules.at(party_rules.enemy_hp_percent, size)
		u.max_hp = u.max_hp * pct / 100
		u.hp = u.max_hp
		u.barrier = u.barrier * pct / 100
		u.party_attack_percent = party_rules.at(party_rules.enemy_attack_percent, size)
		u.break_max = u.break_max * party_rules.at(party_rules.break_percent, size) / 100
		for i in u.part_hp.size():
			u.part_hp[i] = maxi(u.part_hp[i] * pct / 100, 1)
	_plan_all()


## この敵が狙っている、まだ立っている人。狙った人が全員倒れていれば、立っている先頭の人。
func aimed_by(u: EnemyUnit) -> Array[Battle]:
	var all := everyone()
	if all.size() == 1:
		return all
	var out: Array[Battle] = []
	for b in all:
		if u.aims.has(b.member) and b.standing():
			out.append(b)
	if out.is_empty():
		for b in all:
			if b.standing():
				return [b]
		return [all[0]]
	return out


## 狙う相手を決める（ターンの始め）。大技は全員、ふつうの行動は人数に応じた数。乱数は使わず、戦闘の種から決まる。
func _aim(u: EnemyUnit) -> void:
	var alive := everyone().filter(func(b: Battle) -> bool: return b.standing())
	var n := party_rules.at(party_rules.targets, everyone().size())
	if party_rules.hits_all(u):
		n = alive.size()
	alive.sort_custom(func(a: Battle, b: Battle) -> bool:
		return hash([ai_seed, turn, u.index, a.order(), "aim"]) < hash([ai_seed, turn, u.index, b.order(), "aim"]))
	u.aims = PackedInt32Array()
	for b in alive.slice(0, n):
		u.aims.append(b.member)


## 狙っている敵。
func target_unit() -> EnemyUnit:
	return units[target]


func alive_units() -> Array[EnemyUnit]:
	return units.filter(func(u: EnemyUnit) -> bool: return u.alive())


## 狙う敵を替える。倒れた敵は選べない。
func set_target(i: int) -> bool:
	if i < 0 or i >= units.size() or not units[i].alive():
		return false
	target = i
	return true


## 狙っている敵が倒れていたら、次の敵へ替える（ほかの人が倒したあと）。
func ensure_target() -> void:
	if not units[target].alive():
		for u in units:
			if u.alive():
				target = u.index
				return


## 生きている敵の次の行動を決める（ターンの始めに 1 回）。
func _plan_all() -> void:
	for u in units:
		if u.alive():
			u.plan = EnemyAI.plan(self, u)
			if head_count > 1:
				_aim(u)


## 最大 HP の割合を変える（戦闘中にレリックを得たとき）。今の HP は新しい最大値を超えないように切り詰める。
func set_max_hp_percent(max_hp_percent: int) -> void:
	player_max_hp = maxi(rules.player_max_hp * max_hp_percent / 100, 1)
	player_hp = mini(player_hp, player_max_hp)


## 敵が次に取る行動。{ kind, value, hits, label, damage（強化込みの 1 発）, next_label（charge のとき次の大技の名前）, note（変わる条件） }
## i: 敵の番号（-1 なら狙っている敵）。
func enemy_intent(i: int = -1) -> Dictionary:
	var u := units[target if i < 0 else i]
	var a := u.plan
	if a == null:
		return {"kind": &"attack", "value": 0, "hits": 1, "label": "攻撃", "damage": 0, "next_label": "", "note": "", "extra": 0}
	var d := {"kind": a.kind, "value": a.value, "hits": EnemyTraits.hits(u, a), "label": a.default_label(),
		"damage": _attack_damage(u, a.value) if a.is_attack() or a.kind == &"count" else 0, "next_label": "", "note": "",
		"extra": _attack_damage(u, EnemyMutations.shock_value(self, u))}
	match a.kind:
		&"charge":
			var nx := u.action_at(u.intent_index + 1)
			if nx != null:
				d.next_label = nx.default_label()
		&"gaze":
			d.note = "%sリール" % ["左", "中", "右"][u.note(&"reel")]
		&"mimic":
			d.damage = _attack_damage(u, a.value)
			d.note = {&"attack": "攻撃", &"guard": "防御", &"heal": "回復", &"boost": "強化", &"bonus": "大技"}[EnemyTraits.mimic_kind(self)]
	if u.broken == 2 or u.note(&"halt") > 0 or u.statuses.has(&"stun"):
		d.kind = &"broken"
		d.label = "行動できない"
		d.damage = 0
		d.extra = 0
	return d


## 次の敵の行動で受ける見込み（状態を変えない）。写しで実際に行動させて数えるので、本番と必ず一致する。
## { damage: ブロック後に受けるダメージ（毒を含む）, blocked, hp_after, poison }
func preview_incoming() -> Dictionary:
	var out := {"damage": 0, "blocked": 0, "hp_after": player_hp, "poison": 0}
	if outcome == Outcome.WIN:
		return out
	var c := clone()
	c.outcome = Outcome.ONGOING
	for b in c.everyone():
		b.player_hp = 1 << 30   # 途中で倒れて数え落とさないように
	for e in c.resolve_enemy():
		if e.type == &"damage_player" and int(e.get("member", 0)) == member:
			out.damage += int(e.amount)
			out.blocked += int(e.blocked)
			if e.get("source", &"") == &"poison":
				out.poison = int(e.amount)
	out.hp_after = maxi(player_hp - int(out.damage), 0)
	return out


func _attack_damage(u: EnemyUnit, value: int) -> int:
	var v := value * (100 + u.strength_percent + EnemyTraits.attack_add(self, u) + EnemyMutations.attack_add(u)) / 100
	v = v * u.party_attack_percent / 100
	return v * (100 - mini(u.statuses.power(&"attack_down"), 75)) / 100


## 与ダメージの倍率（%）。宝石の段階で増える。
func damage_percent() -> int:
	var add := gem_stacks * (rules.gem_bonus_percent + gem_bonus_add)
	if rules.gem_bonus_cap_percent > 0:
		add = mini(add, rules.gem_bonus_cap_percent)
	add += resonance_rage + _action_add
	if not awaken.is_empty():
		add += int((awaken.passive as Dictionary).get("wound_attack", 0)) * (player_max_hp - player_hp) / player_max_hp
	return maxi(100 + add, 10) * (100 - mini(player_status.power(&"attack_down"), 75)) / 100


## 効果によらないブロックの獲得（防御回転・戦闘開始時のレリック）。
func add_block(amount: int, source: StringName) -> Dictionary:
	amount = _gain_block(amount)
	return {"type": &"block", "amount": amount, "symbol": &"", "line": -1, "source": source}


func _gain_block(amount: int) -> int:
	var n := maxi(amount, 0) * (100 - mini(player_status.power(&"defense_down"), 75)) / 100
	if not awaken.is_empty():
		n = n * int((awaken.passive as Dictionary).get("block_percent", 100)) / 100
	player_block += n
	return n


## 成立した 1 スピンが戦闘に反映されるとき、攻撃が当たる前に呼ぶ: 敵の固有能力の反応と、目押しによるブレイク値。
func on_action(action: SpinAction, rush: bool) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING:
		return events
	for r in action.roles():
		turn_roles[r] = int(turn_roles.get(r, 0)) + 1
		for b in everyone():
			b.last_role = r
	_awaken_action(action, rush, events)
	if play.has("perfect_volt") and action.grades.count(0) >= 2:
		volt_gain(int(play.perfect_volt), events)
	for u in units:
		if u.alive():
			EnemyTraits.on_action(self, u, action, rush, events)
	var points := 0
	for g: int in action.grades:
		points += break_rules.grade_points[g] if g < break_rules.grade_points.size() else 0
	_break_scale = break_rules.rush_percent if rush else 100
	add_break(points, events)
	_check_outcome(events)
	return events


## 覚醒の戦い方: 1 つの行動のはじめに、払う HP・この行動だけの増減・ゲージの溜まりを決める。
func _awaken_action(action: SpinAction, rush: bool, events: Array[Dictionary]) -> void:
	_action_add = 0
	if awaken.is_empty():
		return
	var p: Dictionary = awaken.passive
	var g: Dictionary = awaken.gain
	var roles := action.roles()
	for r: Dictionary in action.resonances:
		if not roles.has(r.symbol):
			roles.append(r.symbol)
	var attacks := roles.any(func(r: StringName) -> bool: return not SpinAction.is_support(r))
	if attacks and not rush and int(p.get("pay_percent", 0)) > 0:
		var pay := mini(maxi(player_max_hp * int(p.pay_percent) / 100, 1), player_hp - 1)
		if pay > 0:
			events.append(_hit_player(pay, true))
	if int(p.get("hungry", 0)) != 0 and turn_start_gauge == 0 and not rush:
		_action_add += int(p.hungry)
	if int(p.get("repeat", 0)) != 0 and not rush and roles.any(func(r: StringName) -> bool: return awaken_prev.has(r)):
		_action_add += int(p.repeat)
	awaken_prev = roles
	var n := int(g.get("rush", 0)) if rush else 0
	if roles.is_empty():
		n += int(g.get("miss", 0))
	for r in roles:
		n += int(g.get(String(r), 0))
		if not awaken_lit.has(r):
			awaken_lit[r] = true
			n += int(g.get("distinct", 0))
	n += action.grades.count(0) * int(g.get("perfect", 0))
	awaken_gain(n, events)


## 覚醒ゲージを溜める。放つのは、攻撃が終わったあと（BattleFinishers）。
func awaken_gain(n: int, events: Array[Dictionary]) -> void:
	if awaken.is_empty() or n <= 0:
		return
	awaken_gauge = mini(awaken_gauge + n, int(awaken.cap) * 2)
	events.append({"type": &"awaken_gauge", "id": StringName(awaken.id), "amount": n, "value": awaken_gauge, "max": int(awaken.cap)})


func _awaken_on(what: String, events: Array[Dictionary], times: int = 1) -> void:
	if not awaken.is_empty():
		awaken_gain(int((awaken.gain as Dictionary).get(what, 0)) * times, events)


## 暴食: 敵を崩すか倒すと、次のターンの回転 +1（1 ターンに 1 回）。
func _hunt_spin() -> void:
	if play.has("hunt_spin") and not play_spin:
		play_spin = true
		bonus_spins += 1


## ドクロで払う HP。血族は、払うだけでは倒れない（HP 1 で止まる）。
func _blood_toll(n: int) -> int:
	n = maxi(n, 0)
	return mini(n, maxi(player_hp - 1, 0)) if play.has("skull_drain") else n


## 電力をためる。
func volt_gain(n: int, events: Array[Dictionary]) -> void:
	volt = mini(volt + n, rules.volt_cap)
	events.append({"type": &"volt", "value": volt, "max": rules.volt_cap, "used": 0})


## ブレイク値をためる（狙っている敵）。満ちたら崩れ、予告した行動が取り消される。
func add_break(points: int, events: Array[Dictionary], u: EnemyUnit = null) -> void:
	if u == null:
		u = units[target]
	points = points * _break_scale / 100
	if u.break_max <= 0 or points <= 0 or u.broken > 0 or u.break_immune > 0 or not u.alive():
		return
	u.break_value = mini(u.break_value + points, u.break_max)
	events.append({"type": &"break_gain", "unit": u.index, "amount": points, "value": u.break_value, "max": u.break_max})
	if u.break_value < u.break_max:
		return
	var label := u.plan.default_label() if u.plan != null else ""
	u.broken = 2
	u.break_count += 1
	u.break_value = 0
	u.break_max = u.data.break_max * (100 + break_rules.growth_percent * u.break_count) / 100
	u.block = 0
	u.barrier = 0
	events.append({"type": &"enemy_break", "unit": u.index, "cancelled": label})
	EnemyTraits.on_break(self, u, events)
	_hunt_spin()
	_awaken_on("break", events)


## 固有能力などによる直接のダメージ（ブロックも割合も掛からない）。
func hurt_unit(u: EnemyUnit, amount: int, source: StringName, events: Array[Dictionary]) -> void:
	var n := mini(maxi(amount, 0), u.hp)
	if n <= 0:
		return
	u.hp -= n
	events.append({"type": &"damage_enemy", "amount": n, "blocked": 0, "symbol": source, "line": -1, "unit": u.index, "source": source})


## 敵へ状態異常を付ける。
func add_enemy_status(u: EnemyUnit, id: StringName, stacks: int, turns: int, events: Array[Dictionary]) -> void:
	var resist := int(u.data.status_resist.get(id, 0))
	if id == &"stun" and (u.note(&"stun_rest") > 0 or u.broken > 0):
		resist = 100   # 続けては効かない
	var n := u.statuses.add(id, stacks, turns, resist)
	events.append({"type": &"enemy_status", "unit": u.index, "id": id, "stacks": n})


## プレイヤーの 1 スピンを解決する（1 ターンに複数回。結果はすぐ反映し、ブロックは敵の行動まで積み上がる）。
## wins: LineJudge.evaluate の結果。grade_percent: 目押しの倍率（%）。line_bonus: 同時成立ボーナス（倍）。
## line_multipliers: ラインごとの倍率。bolt_count: 盤面に見えている雷の数（連鎖攻撃の威力）。
## attack_percent: 攻撃倍率（%）。RUSH のランク倍率など。敵へのダメージだけに掛かる。
## line_mods: wins と同じ並びの { power_percent, hits }（特殊絵柄・強化・エンチャント。SymbolEffects.line_mods）。
func resolve_player(wins: Array[Dictionary], grade_percent: int, line_bonus: int, line_multipliers: PackedInt32Array, bolt_count: int, attack_percent: int = 100, line_mods: Array = [], count_spin: bool = true) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING:
		return events
	if count_spin:
		spin_count += 1
	var used_charge := {}
	for wi in wins.size():
		var w: Dictionary = wins[wi]
		var sym: StringName = w.symbol
		var base: int = rules.role_power.get(sym, 0)
		var mult: int = line_multipliers[w.line] if w.line < line_multipliers.size() else 1
		# 整数のまま: 基本値 × ライン倍率 × 同時成立ボーナス × 目押し% ÷ 100
		# 目押しの効果は通常役だけ。ボーナス役の恩恵は RUSH 側（ストック・昇格）で与える。
		var aim := 100 if rules.is_bonus(sym) else grade_percent
		var rel := _release_percent(sym)
		if rel != 100 and release_effect.get("add", false):
			aim += rel - 100
			rel = 100
		# 複合役は、同時成立ボーナスに足す（掛けない。倍率の上に倍率が重なって膨らむのを防ぐ）
		var form := 0
		if wi < line_mods.size():
			form = int((line_mods[wi] as Dictionary).get("formation_add", 0))
		var amount := base * mult * (line_bonus * 100 + (form if sym != &"heart" else 0)) * aim / 10000
		if rel != 100:
			amount = amount * rel / 100
		if sealed.get("role", &"") == sym:
			events.append({"type": &"sealed", "symbol": sym, "line": w.line})
			continue
		if role_boost.get("role", &"") == sym:
			amount = amount * (100 + int(role_boost.percent)) / 100
		if role_power_bonus.has(sym):
			amount = amount * (100 + int(role_power_bonus[sym])) / 100
		# 特殊絵柄・強化・エンチャントによるラインの威力（mod %）と攻撃回数。蓄電は同じ役の次の成立に足す。
		var mod := 100
		var hits := 1
		if wi < line_mods.size():
			var lm: Dictionary = line_mods[wi]
			mod = int(lm.get("power_percent", 100))
			hits = maxi(int(lm.get("hits", 1)), 1)
			if lm.has("wound"):
				mod = mod * (100 + int(lm.wound) * (player_max_hp - player_hp) / player_max_hp) / 100
		if charge_percent.has(sym):
			mod = mod * (100 + int(charge_percent[sym])) / 100
			used_charge[sym] = true
		if mod != 100 and not (sym in [&"sword", &"seven", &"wild", &"bar", &"rainbow_seven", &"skull", &"bolt"]):
			amount = amount * mod / 100
		match sym:
			&"sword", &"seven", &"wild", &"bar", &"rainbow_seven":
				for h in hits:
					_attack_enemies(amount * mod / 100 * damage_percent() / 100 * attack_percent / 100, sym, w.line, events)
			&"bolt":
				for h in hits:
					_attack_enemies(amount * maxi(bolt_count, 3) * mod / 100 * damage_percent() / 100 * attack_percent / 100, sym, w.line, events)
			&"skull":
				for h in hits:
					_attack_enemies(amount * mod / 100 * damage_percent() / 100 * attack_percent / 100, sym, w.line, events)
				events.append(_hit_player(_blood_toll(rules.skull_self_damage + skull_self_add), true))
				if play.has("skull_drain") and standing():
					var drained := 0
					for e in events:
						if e.type == &"damage_enemy" and e.symbol == &"skull" and e.line == w.line:
							drained += int(e.amount)
					var from_hp := player_hp
					player_hp = mini(player_hp + mini(drained * int(play.skull_drain) / 100, player_max_hp * 15 / 100), player_max_hp)
					events.append({"type": &"heal", "amount": player_hp - from_hp, "symbol": &"heart", "line": -1, "source": &"lifesteal"})
			&"shield":
				amount = _gain_block(amount * (100 - int(play.get("shield_cut", 0))) / 100)
				events.append({"type": &"block", "amount": amount, "symbol": sym, "line": w.line})
			&"heart":
				var bite := amount * int(play.get("heart_strike", 0)) / 100   # 血族: ハートはターンの終わりに牙となって敵へ向かう（HP が満タンでも減らない）
				banked_strike += bite
				amount = amount * (100 - int(play.get("heart_cut", 0))) / 100
				var before := player_hp
				player_hp = mini(player_hp + amount, player_max_hp)
				events.append({"type": &"heal", "amount": player_hp - before, "symbol": sym, "line": w.line, "over": amount - (player_hp - before), "bite": bite})
				if form > 0:   # 回復は増やさず、増えるはずのぶんをブロックにする（無限に回復し続けられないように）
					events.append(add_block(base * mult * form * aim / 10000, &"formation"))
			&"gem":
				var add := maxi(base * mult * line_bonus, 1)
				gem_stacks += add
				events.append({"type": &"gem", "amount": add, "symbol": sym, "line": w.line})
				_gain_gold(form / 10, events)
		if _check_outcome(events):
			break
	for sym in used_charge:
		charge_percent.erase(sym)
	return events


## 狙い撃ち。狙った役が 1 ラインだけ（中段に）揃ったのと同じ計算で、出来事はライン無しにする。add: ターンの組み合わせによる増加（%）。
func snipe(action: SpinAction, add: int) -> Array[Dictionary]:
	var s := action.snipe
	var m: Dictionary = (s.mods as Dictionary).duplicate()
	m["power_percent"] = int(m.get("power_percent", 100)) * (100 + add) / 100
	var win: Array[Dictionary] = [{"symbol": s.symbol, "line": 0}]
	var events := resolve_player(win, action.grade_percent * int(s.percent) / 100, 1, PackedInt32Array([int(s.multiplier)]),
		action.bolt_count, action.attack_percent, [m], false)
	for e in events:
		if e.has("line"):
			e["line"] = -1
		if not e.has("source"):
			e["source"] = &"snipe"
	return events


## 逆さの星座: ハズレた回転の役 1 つを、中段に揃ったときの割合で反映する。
func star(action: SpinAction, role: StringName) -> Array[Dictionary]:
	var win: Array[Dictionary] = [{"symbol": role, "line": 0}]
	var events := resolve_player(win, action.grade_percent * int(action.stars.percent) / 100, 1, PackedInt32Array([1]), 3, action.attack_percent, [], false)
	for e in events:
		if e.has("line"):
			e["line"] = -1
		if not e.has("source"):
			e["source"] = &"star"
	return events


## 縦役（共鳴）1 つを反映する。r は SpinAction.resonances の 1 件。乱数も時刻も使わない。
## 計算順: 役の威力 × 共鳴の割合 × 強さ（PERFECT・レリック）× 複合役（切り上げ）→ 役の強化 → 宝石 → 攻撃力 → 弱点など。
## 目押しの平均・同時成立・運命解放・ターンの組み合わせの倍率は掛からない。
## support / attack: この段で扱うのが、支援（ブロック・回復・ゴールド）か攻撃か。
func resonate(r: Dictionary, bolt_count: int, attack_percent: int, support: bool, attack: bool) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var sym: StringName = r.symbol
	var e := resonance_rules.effect_of(sym)
	if e == null or outcome != Outcome.ONGOING or sealed.get("role", &"") == sym:
		return events
	var strength := int(r.get("strength", 100))
	var formation := int(r.get("formation", 100))
	var power := int(rules.role_power.get(sym, 0))
	if support:
		if e.block_percent > 0:
			events.append(add_block(_role_scaled(ResonanceJudge.amount(power, e.block_percent, strength, formation), sym), &"resonance"))
		if e.heal_percent > 0:
			var want := (player_max_hp * e.heal_percent * strength + 9999) / 10000
			var healed := _resonance_heal(want)
			events.append(healed)
			var spill := (want - int(healed.amount)) * int(r.get("overflow", 0)) / 100
			if spill > 0:
				events.append(add_block(spill, &"resonance"))
		_gain_gold(e.gold_percent * strength / 100 + int(r.get("gold", 0)), events)
		if int(r.get("gem", 0)) > 0:
			gem_stacks += int(r.gem)
			events.append({"type": &"gem", "amount": int(r.gem), "symbol": &"gem", "line": -1, "source": &"resonance"})
	if attack:
		if e.self_damage > 0:
			events.append(_hit_player(_blood_toll(e.self_damage + skull_self_add), true))
			var rage := mini(int(r.get("rage", 0)), resonance_rules.rage_battle_cap - resonance_rage)
			if rage > 0:
				resonance_rage += rage
				events.append({"type": &"rage", "percent": rage, "total": resonance_rage, "source": &"resonance"})
		var amount := ResonanceJudge.amount(power * (maxi(bolt_count, 3) if sym == &"bolt" else 1), e.attack_percent, strength, formation)
		if e.strike_power > 0:
			amount += ResonanceJudge.amount(e.strike_power, 100, strength, formation)
		if amount > 0:
			var strike := _role_scaled(amount, sym) * damage_percent() / 100 * attack_percent / 100
			_attack_enemies(strike, sym, -1, events)
			# 追撃（連鎖する雷・剣士の剣の共鳴）。元になるのは共鳴の威力だけで、追撃がさらに追撃を呼ぶことはない
			var chase := strike * int(r.get("chase", 0)) / 100
			if chase > 0 and not alive_units().is_empty():
				_attack_enemies(chase, sym, -1, events)
		if int(r.get("twin", 0)) > 0 and not alive_units().is_empty():
			_attack_enemies(int(r.twin) * damage_percent() / 100 * attack_percent / 100, sym, -1, events)
	for x in events:
		if not x.has("source") and (x.type == &"damage_enemy" or x.type == &"damage_player"):
			x["source"] = &"resonance"
		x["reel"] = r.reel
	_check_outcome(events)
	return events


## FULL BOARD の専用の報酬。目押しの平均と、同じ戦闘での繰り返しによる減衰が掛かる。
func strike_full_board(f: Dictionary, grade_percent: int, attack_percent: int, support: bool, attack: bool, line_mods: Array = []) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var sym: StringName = f.symbol
	var e := resonance_rules.effect_of(sym)
	if e == null or outcome != Outcome.ONGOING or sealed.get("role", &"") == sym:
		return events
	var pct := int(f.get("percent", 100))
	if support:
		if e.full_heal_percent > 0:
			var before := player_hp
			player_hp = mini(player_hp + player_max_hp * e.full_heal_percent * pct / 10000, player_max_hp)
			events.append({"type": &"heal", "amount": player_hp - before, "symbol": sym, "line": -1, "source": &"full_board"})
		if e.full_block > 0:
			events.append(add_block(_role_scaled(e.full_block * pct / 100 * grade_percent / 100, sym), &"full_board"))
		if e.full_gem > 0:
			var add := maxi(e.full_gem * pct / 100, 1)
			gem_stacks += add
			events.append({"type": &"gem", "amount": add, "symbol": sym, "line": -1, "source": &"full_board"})
		_gain_gold(e.full_gold_percent * pct / 100, events)
	if attack:
		if e.full_self_damage > 0:
			events.append(_hit_player(mini(e.full_self_damage, maxi(player_hp - 1, 0)), true))
		if e.full_attack > 0:
			var amount := _role_scaled(e.full_attack * pct / 100 * grade_percent / 100, sym) * damage_percent() / 100 * attack_percent / 100
			amount = amount * _best_line_percent(line_mods) / 100
			var main := units[target]
			for u in units:
				if u == main or (u.alive() and e.full_others_percent > 0):
					_attack_unit(u, amount if u == main else amount * e.full_others_percent / 100, sym, -1, events)
			_retarget(events)
	for x in events:
		if not x.has("source"):
			x["source"] = &"full_board"
	_check_outcome(events)
	return events


## いちばん強いラインの、コマの強化と進化の倍率（%）。FULL BOARD にも掛け、進化したリールで 9 マスそろえるほうが損にならないようにする。
func _best_line_percent(line_mods: Array) -> int:
	var best := 100
	for lm: Dictionary in line_mods:
		var p := int(lm.get("power_percent", 100)) * int(lm.get("hits", 1))
		if lm.has("wound"):
			p = p * (100 + int(lm.wound) * (player_max_hp - player_hp) / player_max_hp) / 100
		best = maxi(best, p)
	return best


## 役の強化（一時的な強化・レリック・装備・シナジー・キャラクターの得意な役）。通常役と同じ段で掛ける。
func _role_scaled(amount: int, sym: StringName) -> int:
	if role_boost.get("role", &"") == sym:
		amount = amount * (100 + int(role_boost.percent)) / 100
	return amount * (100 + int(role_power_bonus.get(sym, 0))) / 100


## 共鳴による回復。1 ターンの合計に上限がある。
func _resonance_heal(amount: int) -> Dictionary:
	var left := maxi(player_max_hp * resonance_rules.heal_turn_cap_percent / 100 - resonance_healed, 0)
	var before := player_hp
	player_hp = mini(player_hp + mini(amount, left), player_max_hp)
	resonance_healed += player_hp - before
	return {"type": &"heal", "amount": player_hp - before, "symbol": &"heart", "line": -1, "source": &"resonance"}


## 共鳴・複合役のゴールド（戦闘後の報酬の +%）。1 戦闘の合計に上限がある。
func _gain_gold(percent: int, events: Array[Dictionary]) -> void:
	var n := mini(percent, resonance_rules.gold_battle_cap - resonance_gold)
	if n > 0:
		resonance_gold += n
		events.append({"type": &"gold_bonus", "percent": n, "source": &"resonance"})


## 運命解放による通常役の効果（%）。ボーナス役と宝石（倍率の段階）には掛けない。
func _release_percent(sym: StringName) -> int:
	if release_effect.is_empty() or rules.is_bonus(sym):
		return 100
	match sym:
		&"shield":
			return int(release_effect.get("guard", 100))
		&"heart":
			return int(release_effect.get("heal", 100))
		&"gem":
			return 100
	return int(release_effect.get("attack", 100))


## 特殊絵柄の発動系の効果（コマごと 1 回）を解決する。triggers: [{ "cell": instance_id, "effect": {...}, "symbol": 役, "line_damage": そのコマを含むラインの与ダメージ }]
## 戻り値は出来事の配列。最大 HP の増加はラン中ずっと残すため、呼び出し側が記録する（type = max_hp_gain）。
func apply_triggers(triggers: Array) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING:
		return events
	for t: Dictionary in triggers:
		var e: Dictionary = t.effect
		var cell: int = t.get("cell", 0)
		if e.has(&"self_damage"):
			var ev := _hit_player(int(e[&"self_damage"]), true)
			ev["cell"] = cell
			events.append(ev)
		if e.has(&"lifesteal_percent"):
			var before := player_hp
			player_hp = mini(player_hp + int(t.get("line_damage", 0)) * int(e[&"lifesteal_percent"]) / 100, player_max_hp)
			events.append({"type": &"heal", "amount": player_hp - before, "cell": cell, "source": &"lifesteal"})
		if e.has(&"reflect_percent"):
			reflect_percent = maxi(reflect_percent, int(e[&"reflect_percent"]))
			events.append({"type": &"reflect_ready", "percent": reflect_percent, "cell": cell})
		if e.has(&"charge_next_percent"):
			var sym: StringName = t.get("symbol", &"")
			charge_percent[sym] = int(charge_percent.get(sym, 0)) + int(e[&"charge_next_percent"])
			events.append({"type": &"charge", "symbol": sym, "percent": charge_percent[sym], "cell": cell})
		if e.has(&"max_hp_gain"):
			var g := int(e[&"max_hp_gain"])
			player_max_hp += g
			player_hp += g
			events.append({"type": &"max_hp_gain", "amount": g, "cell": cell})
		if e.has(&"gold_percent"):
			events.append({"type": &"gold_bonus", "percent": int(e[&"gold_percent"]), "cell": cell})
		if e.has(&"golden"):
			_gain_gold(int(e[&"golden"]), events)
		if e.has(&"chase_percent"):
			var times := mini(int(turn_roles.get(t.symbol, 0)) - 1, rules.chase_cap)
			for ev in strike(int(t.get("line_damage", 0)) * int(e[&"chase_percent"]) * times / 100, &"chase") if times > 0 else []:
				ev["cell"] = cell
				events.append(ev)
		if e.has(&"volt"):
			volt_gain(int(e[&"volt"]), events)
		if e.has(&"shock") and units[target].alive():
			add_enemy_status(units[target], &"vulnerable", int(e[&"shock"]), rules.shock_turns, events)
		if e.has(&"bash_percent"):
			bash_percent = maxi(bash_percent, int(e[&"bash_percent"]))
		if e.has(&"splash_percent"):
			turn_splash = maxi(turn_splash, int(e[&"splash_percent"]))
		if e.has(&"keep_block_percent"):
			keep_block_percent = maxi(keep_block_percent, int(e[&"keep_block_percent"]))
		if e.has(&"share_block_percent"):
			_share_block(int(t.get("line_block", 0)) * int(e[&"share_block_percent"]) / 100, events)
		if e.has(&"overheal_percent"):
			banked_strike += int(t.get("line_over", 0)) * int(e[&"overheal_percent"]) / 100
		if _check_outcome(events):
			break
	return events


## いちばん傷ついている仲間（HP の割合。同じなら席の順）。いなければ null。
func neediest_mate() -> Battle:
	var out: Battle = null
	for b in everyone():
		if b != self and b.standing() and (out == null or b.player_hp * out.player_max_hp < out.player_hp * b.player_max_hp):
			out = b
	return out


## 守護の盾: 仲間にも盾を張る。
func _share_block(amount: int, events: Array[Dictionary]) -> void:
	var mate := neediest_mate()
	if mate == null or amount <= 0:
		return
	var ev := mate.add_block(amount, &"share")
	mate.lent_block += int(ev.amount)
	mate.lent_by = member
	ev["member"] = mate.member
	ev["from"] = member
	events.append(ev)


## 効果による直接の攻撃（因果の魔導基板の追加攻撃など）。出来事を返す。
func strike(amount: int, source: StringName) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING or fallen or amount <= 0:
		return events
	_attack_enemies(amount, source, -1, events)
	for e in events:
		if e.type == &"damage_enemy" and not e.has("source"):
			e["source"] = source
	_check_outcome(events)
	return events


## 必殺技。u は UltimateData.pack の値。1 発ごとに狙っている敵へ当て、倒したら次の敵へ続く。
## 役の攻撃と同じ補正（役の効果の増加・宝石・攻撃力の増減・弱点・ブレイク）を受け、目押しと運命解放の倍率は受けない。
func cast_ultimate(u: Dictionary, attack_percent: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var role := StringName(str(u.get("role", "sword")))
	_break_scale = 100
	if int(u.get("blood", 0)) > 0:   # 足りない魔力の代わりに払う HP（払うだけでは倒れない）
		events.append(_hit_player(mini(int(u.blood), maxi(player_hp - 1, 0)), true))
	var pct := 100 + int(role_power_bonus.get(role, 0)) + mini(gem_stacks * int(u.get("gem", 0)), int(u.get("gem_cap", 0)))
	var amount := int(u.get("power", 0)) * pct / 100 * damage_percent() / 100 * attack_percent / 100
	for h in clampi(int(u.get("hits", 1)), 0, 30):
		if outcome != Outcome.ONGOING or fallen:
			break
		var from := events.size()
		var main := units[target]
		for x in units:
			if x == main or (x.alive() and int(u.get("others", 0)) > 0):
				_attack_unit(x, amount if x == main else amount * int(u.others) / 100, role, -1, events)
				add_break(int(u.get("break", 0)), events, x)
		_retarget(events)
		for i in range(from, events.size()):
			if events[i].type == &"damage_enemy" and not events[i].has("source"):
				events[i]["source"] = &"ultimate"
			events[i]["hit"] = h
		_check_outcome(events)
	if not fallen and int(u.get("heal", 0)) + int(u.get("block", 0)) > 0:   # 祈り: 味方全員の回復とブロック
		for m in everyone():
			if not m.standing():
				continue
			var gain := mini(int(u.heal), m.player_max_hp - m.player_hp)
			m.player_hp += gain
			if gain > 0:
				events.append({"type": &"heal", "amount": gain, "symbol": &"heart", "line": -1, "source": &"prayer", "member": m.member, "from": member})
			var ev := m.add_block(int(u.block), &"prayer")
			ev["member"] = m.member
			ev["from"] = member
			events.append(ev)
			if m != self:
				m.lent_block += int(ev.amount)
				m.lent_by = member
	if standing() and outcome == Outcome.ONGOING and int(u.get("ward", 0)) > 0:   # 星の障壁: 自分だけのブロック
		var ward := add_block(int(u.ward), &"ward")
		ward["member"] = member
		events.append(ward)
	return events


## 回し方の技 1 つ（CharacterArt）。払う HP → 打撃 → 吸血・回復・ブロックの順。s はほかの端末にもそのまま届く、確定した値。
## base: 威力の元になるダメージ（その回転・そのターン・前の大魔法からの合計）。echo % が、決まった威力に足される。
## 絵柄を育てた強さがそのまま乗るので、終盤でも技が置いていかれない。
func cast_skill(s: Dictionary, base: int = 0) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING or fallen:
		return events
	if int(s.get("pay", 0)) > 0:
		events.append(_hit_player(mini(player_max_hp * int(s.pay) / 100, maxi(player_hp - 1, 0)), true))
	var role := StringName(str(s.role))
	var amount := _role_scaled(int(s.power), role) * damage_percent() / 100 * int(s.get("attack", 100)) / 100
	amount += base * int(s.get("echo", 0)) / 100 / maxi(int(s.hits), 1)
	var dealt := 0
	for h in clampi(int(s.hits), 0, 30):
		if outcome != Outcome.ONGOING or amount <= 0:
			break
		var from := events.size()
		var main := units[target]
		for u in units:
			if u == main or (u.alive() and int(s.others) > 0):
				if s.get("pierce", false):
					u.block = 0
				_attack_unit(u, amount if u == main else amount * int(s.others) / 100, role, -1, events)
		_retarget(events)
		for i in range(from, events.size()):
			if events[i].type == &"damage_enemy":
				dealt += int(events[i].amount)
		_check_outcome(events)
	var gain := mini(int(s.heal) + mini(dealt * int(s.leech) / 100, player_max_hp * 15 / 100), player_max_hp - player_hp)
	if gain > 0:
		player_hp += gain
		events.append({"type": &"heal", "amount": gain, "symbol": &"heart", "line": -1})
	if int(s.block) > 0:
		events.append(add_block(int(s.block), &"art"))
	if int(s.volt) > 0:
		volt_gain(int(s.volt), events)
	for e in events:
		if not e.has("source") or e.source == &"":
			e["source"] = &"art"
		e["art"] = StringName(str(s.art))
	return events


## 出来事のうち、いちばん多く受けた敵 1 体ぶんのダメージ（全体攻撃を人数ぶん数えない）。締めの一撃と技のぶんは除く。
static func plain_damage(events: Array[Dictionary]) -> int:
	var by := {}
	for e in events:
		if e.type == &"damage_enemy" and not e.has("finisher") and not e.has("art"):
			by[e.unit] = int(by.get(e.unit, 0)) + int(e.amount) + int(e.blocked)
	return by.values().max() if not by.is_empty() else 0


## 仲間の盾が無ければ倒れていた人がいたら、救援の出来事を足す（1 人 1 回）。
func _tell_rescues(events: Array[Dictionary]) -> void:
	var seen := {}
	for e in events.duplicate():
		if e.type == &"damage_player" and e.get("saved", false) and not seen.has(e.get("member", 0)):
			seen[e.get("member", 0)] = true
			events.append({"type": &"rescue", "member": int(e.get("member", 0)), "by": int(e.lent_by)})


## 敵の行動を解決する。生きている敵が並び順に 1 回ずつ動く。
func resolve_enemy() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING:
		return events
	var all := everyone()
	if all[0] != self and seat >= 0:
		return all[0].resolve_enemy()   # どの端末でも、先頭の席の人の Battle が敵の番を進める
	for b in all:
		b.reel_haste = {}   # 前のターンの干渉は 1 ターンだけ
		b.resonance_healed = 0
	for u in units:
		if not u.alive():
			continue
		var from := events.size()
		var who := aimed_by(u)[0]   # 妨害や状態異常は、最初に狙われた人に掛かる
		var over := who._act(u, events)
		for i in range(from, events.size()):
			if not events[i].has("unit"):
				events[i]["unit"] = u.index
			if all.size() > 1 and not events[i].has("member"):
				events[i]["member"] = who.member
		if over and outcome != Outcome.ONGOING:
			return events
	_end_enemy_statuses(events)
	for b in all:
		var from := events.size()
		if b.standing() or all.size() == 1:
			b._end_player_turn(events)
		if all.size() > 1:
			for i in range(from, events.size()):
				if not events[i].has("member"):
					events[i]["member"] = b.member
	_tell_rescues(events)
	if outcome == Outcome.ONGOING:
		for b in all:
			b.turn += 1
		_plan_all()
	return events


## 自分のターンの終わり: 状態異常・毒・ブロック・図柄の封印。
func _end_player_turn(events: Array[Dictionary]) -> void:
	if not _check_outcome(events):
		_end_player_statuses(events)
	# 毒: ブロック無視で受けて 1 減る
	if player_poison > 0 and not _check_outcome(events):
		var p := _hit_player(player_poison, true)
		p["source"] = &"poison"
		events.append(p)
		player_poison -= 1
	# ブロックと反撃の準備はターンの終わりに消える（守護の盾は、残ったブロックの一部を持ち越す）
	player_block = player_block * keep_block_percent / 100
	reflect_percent = 0
	keep_block_percent = 0
	bash_percent = 0
	banked_strike = 0
	turn_splash = 0
	turn_paid = 0
	play_spin = false
	turn_roles = {}
	turn_start_gauge = awaken_gauge
	for d: Dictionary in [sealed, role_boost]:
		if not d.is_empty():
			d.turns = int(d.turns) - 1
	if not sealed.is_empty() and int(sealed.turns) < 0:
		events.append({"type": &"trait", "unit": int(sealed.unit), "key": &"unseal", "text": "%sの図柄が戻った" % SpinAction.NAMES.get(sealed.role, ""), "good": true})
		sealed = {}
	if not role_boost.is_empty() and int(role_boost.turns) <= 0:
		role_boost = {}
	_check_outcome(events)


## 敵 1 体の番。勝敗が付いたら true。
func _act(u: EnemyUnit, events: Array[Dictionary]) -> bool:
	u.block = 0
	var a := u.plan
	var stop := ""
	if u.broken == 2:
		stop = "体勢を崩している"
		u.broken = 1
	else:
		if u.broken == 1:
			u.broken = 0
			u.break_immune = int(break_rules.immune_turns.get(u.data.tier, 1)) + 1
		stop = EnemyTraits.halted(u)
		if stop == "" and u.statuses.has(&"stun"):
			stop = "しびれている"
			u.statuses.clear(&"stun")
			u.memo[&"stun_rest"] = 3
	u.break_immune = maxi(u.break_immune - 1, 0)
	u.memo[&"stun_rest"] = maxi(u.note(&"stun_rest") - 1, 0)
	if stop != "" or a == null:
		if a != null:
			events.append({"type": &"enemy_action", "kind": &"broken", "label": stop, "value": 0, "hits": 1, "cancelled": a.default_label()})
		EnemyAI.advance(u)
		return false
	EnemyTraits.before_act(self, u, events)
	if _check_outcome(events):
		return true
	var hits := EnemyTraits.hits(u, a)
	var shown := {"type": &"enemy_action", "kind": a.kind, "label": a.default_label(), "value": a.value, "hits": hits}
	var next := u.action_at(u.intent_index + 1)
	EnemyAI.advance(u)
	if not EnemyTraits.execute(self, u, a, events):
		match a.kind:
			&"attack", &"multi_attack", &"devour", &"count":
				enemy_attack(u, a.value, hits, events)
			&"guard":
				u.block += a.value
				events.append({"type": &"enemy_block", "amount": a.value})
			&"buff":
				u.strength_percent += a.value
				events.append({"type": &"enemy_buff", "percent": u.strength_percent})
			&"poison":
				player_poison += a.value
				events.append({"type": &"poisoned", "amount": player_poison})
			&"jam":
				spin_penalty += a.value
				events.append({"type": &"jammed", "amount": spin_penalty})
			&"charge":
				events.append({"type": &"enemy_charge", "next_label": next.default_label() if next != null else ""})
	if a.status != &"" and outcome == Outcome.ONGOING:
		var n := player_status.add(a.status, a.status_stacks, a.status_turns + 1)   # 付いた直後のターンの終わりは数えない
		if n > 0:
			_fresh_status[a.status] = true
			events.append({"type": &"player_status", "id": a.status, "stacks": player_status.stacks(a.status)})
	# どの行動だったか（表示用。並びの最後に置く）
	if outcome == Outcome.ONGOING and u.alive():
		EnemyTraits.after_act(self, u, a, events)
		EnemyMutations.after_act(self, u, a, events)
	events.append(shown)
	return _check_outcome(events)


## 敵の攻撃。狙われている人の全員に当たる。fixed: 強化を掛けない（反撃の構えの返し）。
func enemy_attack(u: EnemyUnit, value: int, hits: int, events: Array[Dictionary], fixed: bool = false) -> void:
	var who := aimed_by(u)
	for b in who:
		if not u.alive() or outcome != Outcome.ONGOING:
			return
		var from := events.size()
		b._take_attack(u, value, hits, events, fixed)
		if mates.size() > 0 or _leader != null:
			for i in range(from, events.size()):
				if not events[i].has("member"):
					events[i]["member"] = b.member


## 1 発ずつブロックを削り、反撃があれば返す。
func _take_attack(u: EnemyUnit, value: int, hits: int, events: Array[Dictionary], fixed: bool) -> void:
	for h in hits:
		var hit := _hit_player(value if fixed else _attack_damage(u, value), false)
		hit["hit"] = h
		events.append(hit)
		var back := reflect_percent + counter_percent
		if back > 0 and int(hit.blocked) > 0:
			var counter := _hit_unit(u, int(hit.blocked) * back / 100, &"reflect", -1)
			counter["type"] = &"reflect"
			events.append(counter)
			EnemyTraits.after_hit(self, u, int(counter.amount), &"reflect", events)
		if player_hp <= 0 or not u.alive():
			_check_outcome(events)
			return


## ターンの終わり: 状態異常（毎ターンのダメージ・回復と、残りの減り）。敵のぶんは全員で 1 回。
func _end_enemy_statuses(events: Array[Dictionary]) -> void:
	for u in units:
		if not u.alive():
			continue
		for t in u.statuses.tick():
			if int(t.amount) < 0:
				var n := mini(-int(t.amount), u.max_hp - u.hp)
				u.hp += n
				events.append({"type": &"enemy_heal", "unit": u.index, "amount": n, "from": u.index})
			else:
				hurt_unit(u, int(t.amount), t.id, events)
		if u.alive():
			EnemyMutations.end_turn(self, u, events)
	_check_outcome(events)


func _end_player_statuses(events: Array[Dictionary]) -> void:
	for t in player_status.tick():
		if _fresh_status.has(t.id):
			continue
		if int(t.amount) < 0:
			var n := mini(-int(t.amount), player_max_hp - player_hp)
			player_hp += n
			events.append({"type": &"heal", "amount": n, "source": t.id, "unit": -1})
		else:
			var e := _hit_player(int(t.amount), true)
			e["source"] = t.id
			e["unit"] = -1
			events.append(e)
	_fresh_status.clear()


## 狙った敵への攻撃。役によっては、ほかの敵にも届く。
func _attack_enemies(amount: int, sym: StringName, line: int, events: Array[Dictionary]) -> void:
	var main := units[target]
	_attack_unit(main, amount, sym, line, events)
	var splash := maxi(int(break_rules.splash_percent.get(sym, 0)), turn_splash)
	if splash > 0:
		for u in units:
			if u != main and u.alive():
				_attack_unit(u, amount * splash / 100, sym, line, events)
	_retarget(events)


func _attack_unit(u: EnemyUnit, amount: int, sym: StringName, line: int, events: Array[Dictionary]) -> void:
	var weak := u.data.weak_roles.has(sym)
	var pct := EnemyTraits.damage_percent(self, u, sym) + u.statuses.power(&"vulnerable")
	if weak:
		pct = pct * break_rules.weak_damage_percent / 100
	if u.broken > 0:
		pct = pct * break_rules.broken_damage_percent / 100
	var before := u.hp
	var e := _hit_unit(u, amount * pct / 100 if pct != 100 else amount, sym, line)
	u.max_hit = maxi(u.max_hit, int(e.amount))
	if before > 0 and u.hp == 0:
		u.overkill = int(e.amount) - before
	if weak:
		e["weak"] = true
	events.append(e)
	EnemyTraits.after_hit(self, u, int(e.amount), sym, events)
	add_break(break_rules.role_break(sym) * (break_rules.weak_percent if weak else 100) / 100, events, u)


## 倒れた敵の後始末と、狙いの付け替え。
func _retarget(events: Array[Dictionary]) -> void:
	for u in units:
		if not u.alive() and not u.down:
			u.down = true
			for b in everyone():
				b.last_down = u.index
			events.append({"type": &"enemy_down", "unit": u.index})
			_hunt_spin()
			_awaken_on("kill", events)
			release_holds(u)
			EnemyMutations.on_ally_down(self, u, events)
	if units[target].alive():
		return
	for u in units:
		if u.alive():
			target = u.index
			events.append({"type": &"retarget", "unit": u.index})
			return


## いなくなった敵が掛けていた図柄の封印とリールの干渉を解く。
func release_holds(u: EnemyUnit) -> void:
	for b in everyone():
		if int(b.sealed.get("unit", -1)) == u.index:
			b.sealed = {}
		if int(b.reel_haste.get("unit", -1)) == u.index:
			b.reel_haste = {}


## 倒した敵の余りのダメージの格付け（0 = 無し）。
func overkill_rank(u: EnemyUnit) -> int:
	return overkill_rules.rank(u.overkill, u.max_hp) if u.down and not u.fled else 0


func _hit_unit(u: EnemyUnit, amount: int, sym: StringName, line: int) -> Dictionary:
	var blocked := mini(u.block, amount)
	u.block -= blocked
	var shield := mini(u.barrier, amount - blocked)
	u.barrier -= shield
	blocked += shield
	var dealt := amount - blocked
	u.hp = maxi(u.hp - dealt, 0)
	return {"type": &"damage_enemy", "amount": dealt, "blocked": blocked, "shield": shield, "symbol": sym, "line": line, "unit": u.index}


func _hit_player(amount: int, self_inflicted: bool) -> Dictionary:
	if not self_inflicted and player_status.has(&"vulnerable"):
		amount = amount * (100 + player_status.power(&"vulnerable")) / 100
	var blocked := 0 if self_inflicted else mini(player_block, amount)
	player_block -= blocked
	var dealt := amount - blocked
	player_hp = maxi(player_hp - dealt, 0)
	if self_inflicted:
		turn_paid += dealt
		if not awaken.is_empty():   # 溜まったことは、締めの計算が知らせる
			awaken_gauge = mini(awaken_gauge + dealt * int((awaken.gain as Dictionary).get("paid", 0)), int(awaken.cap) * 2)
	var out := {"type": &"damage_player", "amount": dealt, "blocked": blocked, "self": self_inflicted}
	if lent_block > 0 and blocked > 0:   # 仲間の盾で防いだぶん。無ければ倒れていたら救援
		out["lent"] = mini(blocked, lent_block)
		out["lent_by"] = lent_by
		out["saved"] = player_hp > 0 and player_hp <= int(out.lent)
		lent_block -= int(out.lent)
	return out


## 勝敗を調べる。true なら、この人の行動はもう続かない（勝敗が付いた、またはこの人が倒れた）。
## 協力では、全員が倒れたときだけ負け。勝ったとき、倒れていた人は少しの HP で起き上がる。
func _check_outcome(events: Array[Dictionary]) -> bool:
	if outcome != Outcome.ONGOING:
		return true
	_retarget(events)
	var all := everyone()
	if units.all(func(u: EnemyUnit) -> bool: return not u.alive()):
		for b in all:
			b.outcome = Outcome.WIN
			if all.size() > 1 and not b.standing() and not b.absent:
				b.player_hp = maxi(b.player_max_hp * party_rules.revive_percent / 100, 1)
				events.append({"type": &"revive", "member": b.member, "amount": b.player_hp})
		events.append({"type": &"win"})
		return true
	if player_hp <= 0:
		if all.size() > 1 and not fallen:
			fallen = true
			player_block = 0
			events.append({"type": &"member_down", "member": member})
		if all.all(func(b: Battle) -> bool: return not b.standing()):
			for b in all:
				b.outcome = Outcome.LOSE
			events.append({"type": &"lose"})
		return true
	return false
