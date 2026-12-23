class_name RushController
extends RefCounted
## 1 人ぶんの RUSH・SECOND WIND の進行（ロジック層）。ノード・描画・実時間に依存しない。計算はすべて整数。
##
## 回転が終わるたびに on_spin_end() を 1 回呼ぶ。処理順は仕様（docs/RUSH_SYSTEM.md 3 章）どおり:
##   1. 成立役の戦闘効果（呼び出し側の Battle が済ませ、与えたダメージを渡す）
##   2. ストック獲得・昇格
##   3. 継続抽選 → 4. 成功なら次回転 → 5〜6. 失敗ならストックを 1 個消費して続行
##   7. ストックが無ければ SECOND WIND → 8. それも無ければ RUSH 終了
## 戻り値は出来事の配列 [{ "type": ..., ... }]。表示側（HUD・演出）はそれを順に見せるだけで、結果には関与しない。

var rules: RushRules
var setting: MachineSetting
var mods: RushModifiers
var state: RushState = RushState.new()
## false にすると出来事の辞書を作らない（シミュレーションの高速化用。状態の変化は同じ）。
var record_events: bool = true


func _init(p_rules: RushRules, p_setting: MachineSetting, p_mods: RushModifiers = null) -> void:
	rules = p_rules
	setting = p_setting
	mods = p_mods if p_mods != null else RushModifiers.new()


func is_active() -> bool:
	return state.mode != RushState.Mode.NONE


func mode() -> RushState.Mode:
	return state.mode


## 次の回転の攻撃倍率（%）。RUSH 中はランクの倍率、SECOND WIND と通常時は 100%。レリックの加算を掛ける。
func spin_attack_percent() -> int:
	var base := rules.attack_percent(state.rank) if state.mode == RushState.Mode.RUSH else 100
	if state.mode == RushState.Mode.RUSH:
		base += state.cut_attack_percent
	return base * (100 + mods.attack_bonus_percent) / 100


## いまのランク・設定での継続率（bp）。
func continue_bp() -> int:
	return mini(rules.continue_bp(state.rank, setting.value()) + mods.continue_bonus_bp, rules.continue_bp_cap)


## SECOND WIND をまだ使えるか。
func second_wind_available() -> bool:
	return rules.second_wind_enabled and state.second_wind_used < rules.second_wind_uses_per_rush


## 成立した絵柄から、突入するランクを返す（突入しないなら -1）。
func entry_rank_for(symbols: Array) -> int:
	var best := -1
	for s in symbols:
		if rules.entry_rank_by_symbol.has(s):
			best = maxi(best, int(rules.entry_rank_by_symbol[s]))
	return mini(best, rules.top_rank())


## RUSH へ突入する。すでに RUSH 中なら、より高いランクへの昇格として扱う。
func enter(rank: int, reason: StringName) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	rank = clampi(rank, 0, rules.top_rank())
	match state.mode:
		RushState.Mode.RUSH:
			while state.rank < rank:
				_promote(events, reason)
			return events
		RushState.Mode.SECOND_WIND:
			state.rank = maxi(state.rank, rank)
			_return_from_second_wind(events, reason)
			return events
	state.clear()
	state.mode = RushState.Mode.RUSH
	state.rank = rank
	state.max_rank = rank
	_ev(events, {"type": &"rush_enter", "rank": rank, "reason": reason})
	if mods.entry_stock > 0:
		_gain_stock(events, mods.entry_stock, &"entry", &"")
	return events


## 回転の終了処理。symbols は成立したラインの絵柄（1 ラインにつき 1 個。複数ラインならその数だけ並ぶ）。
## damage はこの回転で敵に与えたダメージ（累計表示用）。rng はゲーム進行用の乱数（RngService.game）。
## extra: 目押しの恩恵 { "stock": 追加ストック, "promote_bp": 昇格抽選の確率 }（ボーナスを揃えた回転だけ）。
func on_spin_end(symbols: Array, damage: int, rng: RandomNumberGenerator, extra: Dictionary = {}) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	match state.mode:
		RushState.Mode.RUSH:
			_rush_spin_end(events, symbols, damage, rng, extra)
		RushState.Mode.SECOND_WIND:
			_second_wind_spin_end(events, symbols, damage, rng, extra)
	return events


## 目押しの恩恵（ストック・昇格抽選）を与える。突入した回転（通常時に揃えた回転）で使う。
func apply_aim_reward(extra: Dictionary, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if state.mode == RushState.Mode.RUSH:
		_apply_extra(events, extra, rng)
	return events


## 役以外の効果でストックを得る（赤 7 の共鳴など）。RUSH 中だけ。突入や昇格は起こさない。
func grant_stock(amount: int, source: StringName) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if state.mode == RushState.Mode.RUSH and amount > 0:
		_gain_stock(events, amount, source, &"")
	return events


## 設定の出来事（MachineSetting.change の戻り値）を受け取り、天国への扉などの効果を起こす。
func on_setting_events(setting_events: Array[Dictionary]) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for e in setting_events:
		if e.type == &"setting_max_reached" and mods.rank_on_first_max_setting >= 0:
			_ev(events, {"type": &"heaven_door", "rank": mods.rank_on_first_max_setting})
			events.append_array(enter(mods.rank_on_first_max_setting, &"setting_max"))
	return events


## 外からの強制終了（戦闘の決着など）。SECOND WIND は起こさない。
func force_end(reason: StringName) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if is_active():
		_end(events, reason)
	return events


## HUD に常時出す値。表示側はこれを読むだけ。
func hud_snapshot() -> Dictionary:
	var in_rush := state.mode == RushState.Mode.RUSH
	return {
		"active": is_active(),
		"mode": state.mode,
		"rush_name": rules.rank_name(state.rank) if in_rush else ("SECOND WIND" if state.mode == RushState.Mode.SECOND_WIND else ""),
		"rank": state.rank,
		"continue_bp": continue_bp() if in_rush else 0,
		"setting": setting.value(),
		"chain": state.chain,
		"stock": state.stock,
		"stock_max": rules.stock_max,
		"total_damage": state.total_damage,
		"attack_percent": spin_attack_percent(),
		"second_wind_available": second_wind_available(),
		"second_wind_left": state.second_wind_left,
	}


func _rush_spin_end(events: Array[Dictionary], symbols: Array, damage: int, rng: RandomNumberGenerator, extra: Dictionary) -> void:
	state.chain += 1
	state.spins_since_entry += 1
	state.total_damage += damage
	_ev(events, {"type": &"rush_spin_end", "rank": state.rank, "chain": state.chain, "damage": damage})
	# 2. ストック獲得・昇格（役 → 目押しの恩恵の順）
	_apply_roles(events, symbols, rng)
	_apply_extra(events, extra, rng)
	# 安全装置: 1 回の RUSH の回転数の上限
	if rules.max_spins_per_rush > 0 and state.chain >= rules.max_spins_per_rush:
		_end(events, &"safety_cap")
		return
	# 3. 継続抽選（最低保証中も乱数は必ず 1 回引く。保証の有無で以後の乱数がずれないように）
	var roll := rng.randi_range(0, 9999)
	if state.spins_since_entry < rules.min_guaranteed_spins:
		_ev(events, {"type": &"continue_roll", "rank": state.rank, "bp": 10000, "success": true, "guaranteed": true})
		return
	var bp := continue_bp()
	var ok := roll < bp
	_ev(events, {"type": &"continue_roll", "rank": state.rank, "bp": bp, "success": ok, "guaranteed": false})
	if ok:
		return
	# 5〜6. ストックで復活
	if state.stock > 0:
		state.stock -= 1
		_ev(events, {"type": &"stock_consume", "stock": state.stock, "rank": state.rank})
		return
	# 7. SECOND WIND
	if second_wind_available():
		state.second_wind_used += 1
		state.second_wind_total = maxi(rules.second_wind_spins + mods.second_wind_extra_spins, 1)
		state.second_wind_left = state.second_wind_total
		state.mode = RushState.Mode.SECOND_WIND
		_ev(events, {"type": &"second_wind_start", "spins": state.second_wind_left, "from_rank": state.rank})
		return
	# 8. 終了
	_end(events, &"lost")


func _second_wind_spin_end(events: Array[Dictionary], symbols: Array, damage: int, rng: RandomNumberGenerator, extra: Dictionary) -> void:
	state.total_damage += damage
	state.second_wind_spins += 1
	state.second_wind_left -= 1
	if rules.second_wind_allows_stock:
		_apply_roles(events, symbols, rng)
		_apply_extra(events, extra, rng)
	var bp := rules.second_wind_return_bp
	var last := state.second_wind_left <= 0
	if last:
		bp = bp * mods.second_wind_last_spin_percent / 100
	bp = mini(bp, 10000)
	var ok := rng.randi_range(0, 9999) < bp
	_ev(events, {"type": &"second_wind_spin", "left": state.second_wind_left, "bp": bp, "success": ok, "last": last, "damage": damage})
	if ok:
		_return_from_second_wind(events, &"second_wind")
	elif last:
		_end(events, &"second_wind_failed")


func _return_from_second_wind(events: Array[Dictionary], reason: StringName) -> void:
	state.mode = RushState.Mode.RUSH
	state.second_wind_left = 0
	state.spins_since_entry = 0
	_ev(events, {"type": &"second_wind_return", "rank": state.rank, "reason": reason})
	if mods.second_wind_return_stock > 0:
		_gain_stock(events, mods.second_wind_return_stock, &"second_wind_return", &"")
	for i in mods.second_wind_return_rank_up:
		_promote(events, &"second_wind_return")


func _apply_roles(events: Array[Dictionary], symbols: Array, rng: RandomNumberGenerator) -> void:
	for s in symbols:
		if s == rules.upgrade_symbol:
			_promote(events, &"symbol")
		elif rules.stock_by_symbol.has(s):
			_gain_stock(events, int(rules.stock_by_symbol[s]), &"symbol", s)
		for t: Dictionary in mods.stock_triggers:
			if t.symbol == s and rng.randi_range(0, 9999) < int(t.bp):
				_gain_stock(events, int(t.amount), t.source, s)


func _apply_extra(events: Array[Dictionary], extra: Dictionary, rng: RandomNumberGenerator) -> void:
	if extra.is_empty():
		return
	var bp: int = extra.get("promote_bp", 0)
	if bp > 0:
		var ok := rng.randi_range(0, 9999) < bp
		_ev(events, {"type": &"promote_roll", "bp": bp, "success": ok})
		if ok:
			_promote(events, &"aim")
	var st: int = extra.get("stock", 0)
	if st > 0:
		_gain_stock(events, st, &"aim", &"")


func _promote(events: Array[Dictionary], source: StringName) -> void:
	if state.rank < rules.top_rank():
		var before := state.rank
		state.rank += 1
		state.max_rank = maxi(state.max_rank, state.rank)
		_ev(events, {"type": &"rank_up", "from": before, "to": state.rank, "source": source})
	else:
		_gain_stock(events, rules.top_rank_upgrade_stock, &"top_rank_upgrade", &"")


func _gain_stock(events: Array[Dictionary], amount: int, source: StringName, symbol: StringName) -> void:
	# ランク別の倍率（U-411）。端数は積み立てる。減らしたぶんは攻撃倍率へ振り替えられる。
	var pct := rules.stock_gain_percent(state.rank)
	if pct != 100 and amount > 0:
		state.stock_fraction += amount * pct
		var cut := amount * (100 - pct)
		state.stock_cut_units += cut
		if rules.stock_cut_attack_percent > 0:
			state.cut_attack_percent = mini(state.cut_attack_percent + cut * rules.stock_cut_attack_percent / 100,
				rules.stock_cut_attack_cap_percent)
		amount = state.stock_fraction / 100
		state.stock_fraction %= 100
		if amount <= 0:
			_ev(events, {"type": &"stock_gain", "amount": 0, "overflow": 0, "stock": state.stock, "source": source, "symbol": symbol,
				"fraction": state.stock_fraction, "rank_percent": pct})
			return
	var add := clampi(amount, 0, maxi(rules.stock_max - state.stock, 0))
	state.stock += add
	state.stock_gained += add
	state.stock_lost_to_cap += amount - add
	_ev(events, {"type": &"stock_gain", "amount": add, "overflow": amount - add, "stock": state.stock, "source": source, "symbol": symbol})


func _end(events: Array[Dictionary], reason: StringName) -> void:
	_ev(events, {"type": &"rush_end", "reason": reason, "chain": state.chain, "total_damage": state.total_damage, "max_rank": state.max_rank})
	state.mode = RushState.Mode.NONE
	state.second_wind_left = 0


func _ev(events: Array[Dictionary], e: Dictionary) -> void:
	if record_events:
		events.append(e)
