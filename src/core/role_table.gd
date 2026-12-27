class_name RoleTable
extends RefCounted
## 役の一覧（何をそろえると、いくつになるか）。SlotGame を読むだけで、状態も乱数も変えない。
## 数字は「次の回転でそろえたら」の見込みで、レリック・装備・宝石・連撃・RUSH・運命解放・狙っている敵の弱点まで、
## 本番と同じ計算（TurnActionBuffer.preview_action）を通す。コマの強化・進化と、確率で出る追撃は入らない。

## 盤面の雷は、1 ライン そろえば少なくとも 3 つ見えている。
const BOLTS := 3


## いまのリールにある役（役にならない絵柄は除く）。
static func roles(game: SlotGame) -> Array[StringName]:
	return SpinAction.ROLES.filter(func(s: StringName) -> bool:
		return game.machine.config.strips.any(func(strip: ReelStrip) -> bool: return strip.symbols.has(s)))


## 横 1 ラインの一覧 [{ symbol, kind, value, base: 何も掛かっていないときの値, sealed }]
static func lines(game: SlotGame) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in roles(game):
		out.append(line(game, s))
	return out


## 横 1 ライン。kind: attack（ダメージ）/ guard（ブロック）/ heal（回復）/ boost（この戦闘の攻撃力 +%）
## grade_percent: 目押しの倍率。skilled: 刻印した絵柄で ALL PERFECT だったか（連撃が多く進む）。
static func line(game: SlotGame, symbol: StringName, grade_percent: int = 100, skilled: bool = false, bolts: int = BOLTS) -> Dictionary:
	var a := _action(game, symbol, grade_percent, skilled, bolts)
	a.wins = [{"line": 0, "symbol": symbol}] as Array[Dictionary]
	var boost := game.next_role_percent() if not game.rules.is_bonus(symbol) else 0
	a.line_mods = [{"power_percent": 100 + boost} if boost > 0 else {}]
	var events := game.stock.preview_action(game.battle, a)
	var base := int(game.rules.role_power.get(symbol, 0))
	if symbol == &"bolt":
		base *= bolts
	elif symbol == &"gem":
		base *= game.rules.gem_bonus_percent
	return {"symbol": symbol, "kind": kind(symbol), "base": base,
		"value": _sum(game, symbol, events, func(e: Dictionary) -> bool: return int(e.get("line", -1)) == 0),
		"bite": _bite(game, events) if symbol == &"heart" else 0,
		"sealed": game.battle.sealed.get("role", &"") == symbol}


## 血族: そのハートが、ターンの終わりに敵へ与える牙のダメージ。
static func _bite(game: SlotGame, events: Array[Dictionary]) -> int:
	var out := 0
	for e in events:
		out += int(e.get("bite", 0))
	return out * game.battle.damage_percent() / 100


## 縦に 3 つ（共鳴、PERFECT なし）の効果の短い文。
static func resonance_text(game: SlotGame, symbol: StringName) -> String:
	var e := game.resonance_rules.effect_of(symbol)
	if e == null or not game.resonance_rules.enabled:
		return "―"
	var strength := 100 + game.battle_mods.resonance_power_add
	if e.gold_percent > 0:
		return "ゴールド +%d%%" % (e.gold_percent * strength / 100)
	if e.next_role_percent > 0:
		return "次の役 +%d%%" % (e.next_role_percent * strength / 100)
	if e.spin_attack_percent > 0:
		return "この回転の攻撃 +%d%%" % (e.spin_attack_percent * strength / 100)
	if e.rush_stock > 0:
		return "RUSH ストック +%d" % e.rush_stock
	if e.heal_percent > 0:
		return "回復 %d" % ((game.battle.player_max_hp * e.heal_percent * strength + 9999) / 10000)
	var v := {"reel": 0, "symbol": symbol, "perfect": false, "strength": strength, "formation": 100}
	game.resonance_perks(v)
	var a := _action(game, symbol, 100, false, BOLTS)
	a.resonances = [v]
	return _text(game, symbol, a, &"resonance")


## 9 マスすべて（FULL BOARD）の効果の短い文。
static func full_text(game: SlotGame, symbol: StringName) -> String:
	var e := game.resonance_rules.effect_of(symbol)
	if e == null or not game.resonance_rules.enabled:
		return "―"
	var percent := game.next_full_percent()
	if e.full_heal_percent > 0:
		return "HP %d%% 回復" % (e.full_heal_percent * percent / 100)
	if e.full_gem > 0:
		return "攻撃力 最大"
	if e.full_attack <= 0 and e.full_block <= 0:
		return "―"
	var a := _action(game, symbol, 100, false, BOLTS)
	a.wins = [{"line": 0, "symbol": symbol}] as Array[Dictionary]
	a.full_board = {"symbol": symbol, "percent": percent}
	return _text(game, symbol, a, &"full_board")


static func kind(symbol: StringName) -> StringName:
	var c := SpinAction.category(symbol)
	return &"attack" if c == &"bonus" else c


## 「攻撃 6」「防御 6」「回復 5」「攻撃力 +25%」。
static func text(row: Dictionary) -> String:
	if row.sealed:
		return "封印中"
	if row.kind == &"boost":
		return "攻撃力 +%d%%" % row.value if row.value > 0 else "攻撃力は最大"
	return "%s %d%s" % [LABEL[row.kind], row.value, "〜" if row.symbol == &"bolt" else ""]


const LABEL := {&"attack": "攻撃", &"guard": "防御", &"heal": "回復", &"boost": "強化"}


## 次の回転の行動の土台。攻撃力は SlotGame._on_all_stopped と同じ順に掛ける（tests/test_role_table.gd で本番と比べる）。
static func _action(game: SlotGame, symbol: StringName, grade_percent: int, skilled: bool, bolts: int) -> SpinAction:
	var a := SpinAction.new()
	a.rush = game.rush_spin_available()
	a.grade_percent = grade_percent
	a.grades = [0, 0, 0] if skilled else [2, 2, 2]
	a.bolt_count = bolts if symbol == &"bolt" else 0
	for p in game.machine.config.paylines:
		a.line_multipliers.append(p.multiplier)
	var attack := game.rush.spin_attack_percent() + game.battle_mods.attack_bonus_percent
	if not game.rules.is_bonus(symbol):
		attack = attack * game.lot_mods.normal_power_percent / 100
	if not a.rush:
		var h := game.hero.copy()
		attack = attack * (100 + h.advance_chain([symbol], skilled)) / 100
		attack = attack * (100 + h.creed_percent([symbol], false, game.battle.player_hp, game.battle.player_max_hp)) / 100
	a.attack_percent = attack
	if game.gauge.is_active():
		var gr := game.gauge.rules
		a.release_effect = {"attack": gr.attack_percent, "guard": gr.guard_percent, "heal": gr.heal_percent, "add": gr.combine == &"add"}
	return a


static func _text(game: SlotGame, symbol: StringName, a: SpinAction, source: StringName) -> String:
	var events := game.stock.preview_action(game.battle, a)
	var row := {"symbol": &"", "kind": kind(symbol), "sealed": game.battle.sealed.get("role", &"") == symbol,
		"value": _sum(game, symbol, events, func(e: Dictionary) -> bool: return e.get("source", &"") == source)}
	return text(row)


## 役の種類に合う数字だけを足す。敵の障壁で止まるぶんと、満タンであふれる回復も入れる（役そのものの強さを見せるため）。
static func _sum(game: SlotGame, symbol: StringName, events: Array[Dictionary], pick: Callable) -> int:
	var out := 0
	for e in events:
		if e.get("symbol", symbol) != symbol and e.type != &"block" or not pick.call(e):
			continue
		match [kind(symbol), e.type]:
			[&"attack", &"damage_enemy"]: out += int(e.amount) + int(e.blocked)
			[&"guard", &"block"]: out += int(e.amount)
			[&"heal", &"heal"]: out += int(e.amount) + int(e.get("over", 0))
			[&"boost", &"gem"]: out += int(e.amount)
	if symbol == &"gem":
		var step := game.rules.gem_bonus_percent + game.battle.gem_bonus_add
		out *= step
		if game.rules.gem_bonus_cap_percent > 0:   # 上限までの残り
			out = clampi(game.rules.gem_bonus_cap_percent - game.battle.gem_stacks * step, 0, out)
	return out
