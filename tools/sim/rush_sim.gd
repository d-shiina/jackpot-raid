extends SceneTree
## RUSH のバランス検証シミュレーション。ゲーム本体と同じ RushController をそのまま使う。
## 使い方: godot --headless --path . -s tools/sim/rush_sim.gd -- [試行回数] [出力先.md]
## 前提値は data/rush_sim_config.tres、規則は data/rush_rules.tres、演出の所要時間は data/rush_fx_config.tres。

const ALL_RELICS := ["embers", "indomitable", "rebirth_feather", "miracle_wind", "endless_festival", "thunder_blessing"]
const RANK_LABEL := ["JACKPOT RUSH", "HEAVEN'S GATE", "GOD'S DOMAIN"]

var sim: RushSimConfig
var base_rules: RushRules
var fx_full: RushFxConfig
var fx_short: RushFxConfig
var trials: int
var _role_ids: Array[StringName] = []
var _role_cum: PackedInt32Array = PackedInt32Array()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	sim = load("res://data/rush_sim_config.tres")
	base_rules = load("res://data/rush_rules.tres")
	fx_full = load("res://data/rush_fx_config.tres")
	fx_short = fx_full.duplicate()
	fx_short.skip_level = RushFxConfig.SkipLevel.SHORT
	trials = int(args[0]) if args.size() > 0 else sim.trials
	var out_path: String = args[1] if args.size() > 1 else "res://docs/reports/RUSH_SIM_REPORT.md"
	var acc := 0
	for k: StringName in sim.role_bp:
		acc += int(sim.role_bp[k])
		_role_ids.append(k)
		_role_cum.append(acc)
	var started := Time.get_ticks_msec()
	var md := PackedStringArray()
	md.append("# RUSH バランス検証レポート（自動生成）")
	md.append("")
	md.append("`tools/sim/rush_sim.gd` が生成。各条件 **%d 回** の RUSH を、ゲーム本体と同じ `RushController` で最後まで消化した結果。" % trials)
	md.append("前提値（すべて暫定）: RUSH 中の役の確率 %s（bp、1 回転に 1 役）、攻撃倍率 100%% での 1 回転の与ダメージ %d、1 回転 %.1f 秒＋演出。" % [str(sim.role_bp), sim.base_damage_per_spin, sim.spin_ms / 1000.0])
	md.append("BAR と虹 7 はまだリールに無いため、確率は仮置き。連チャン数 = 消化した RUSH 回転数（SECOND WIND の回転は含まない）。")
	md.append("")

	# 1. モード（突入ランク）× 設定（全部入り: ストック・昇格・SECOND WIND）
	md.append("## 1. モード別・設定別（ストック・昇格・SECOND WIND あり、レリックなし）")
	md.append("")
	md.append(_header())
	for rank in 3:
		for s in range(1, 7):
			md.append(_row("%s / 設定%d" % [RANK_LABEL[rank], s], _run(base_rules, [], s, rank, true)))
	md.append("")

	# 2. 要素ごとの寄与
	md.append("## 2. ストックと SECOND WIND の寄与（設定 1 と 6）")
	md.append("")
	md.append("「素」= 継続抽選だけ（役によるストック・昇格なし、SECOND WIND なし）。")
	md.append("")
	md.append(_header())
	var no_sw := base_rules.duplicate(true)
	no_sw.second_wind_enabled = false
	for rank in 3:
		for s in [1, 6]:
			md.append(_row("%s / 設定%d / 素" % [RANK_LABEL[rank], s], _run(no_sw, [], s, rank, false)))
			md.append(_row("%s / 設定%d / ＋ストック" % [RANK_LABEL[rank], s], _run(no_sw, [], s, rank, true)))
			md.append(_row("%s / 設定%d / ＋SECOND WIND" % [RANK_LABEL[rank], s], _run(base_rules, [], s, rank, false)))
			md.append(_row("%s / 設定%d / 全部" % [RANK_LABEL[rank], s], _run(base_rules, [], s, rank, true)))
	md.append("")

	# 3. レリック
	md.append("## 3. レリック（JACKPOT RUSH 突入、設定 1 と 6）")
	md.append("")
	md.append(_header())
	for s in [1, 6]:
		md.append(_row("なし / 設定%d" % s, _run(base_rules, [], s, 0, true)))
		for id: String in ALL_RELICS:
			md.append(_row("%s / 設定%d" % [id, s], _run(base_rules, [id], s, 0, true)))
		md.append(_row("全部（%d 種） / 設定%d" % [ALL_RELICS.size(), s], _run(base_rules, ALL_RELICS, s, 0, true)))
	md.append("")

	# 4. 最悪ケース
	md.append("## 4. 最悪ケース（GOD'S DOMAIN・設定 6・全レリック、役の確率 3 倍）")
	md.append("")
	md.append(_header())
	var saved := sim.role_bp.duplicate()
	for k: StringName in sim.role_bp:
		sim.role_bp[k] = int(saved[k]) * 3
	_rebuild_roles()
	md.append(_row("最悪ケース", _run(base_rules, ALL_RELICS, 6, 2, true)))
	sim.role_bp = saved
	_rebuild_roles()
	md.append("")

	# 5. 協力プレイ
	md.append("## 5. 協力プレイの待機時間（%d 人、各 %d ターン、設定 1、レリックなし）" % [sim.players, sim.multi_turns])
	md.append("")
	md.append("基本回転 1 回で RUSH に突入する確率 %.1f%%、1 ターン %d 回転。RUSH フェーズは同時消化で、フェーズの長さ = いちばん長く回した人の時間。" % [sim.entry_bp_per_basic_spin / 100.0, sim.basic_spins_per_turn])
	md.append("待機時間 = RUSH に入っていない人（観戦）が RUSH フェーズで待つ時間。")
	md.append("")
	md.append("| 1 フェーズの上限 | RUSH フェーズがあるターン | 平均待機（秒、フェーズありのみ） | 99% 点（秒） | 最大待機（秒） | 繰り越しが起きたターン | 最長の繰り越し（ターン） |")
	md.append("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
	for cap in sim.phase_caps:
		md.append(_multi_row(cap))
	md.append("")
	md.append("所要時間: %.1f 秒" % ((Time.get_ticks_msec() - started) / 1000.0))
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string("\n".join(md) + "\n")
	f.close()
	print("\n".join(md))
	quit(0)


func _rebuild_roles() -> void:
	_role_ids.clear()
	_role_cum.clear()
	var acc := 0
	for k: StringName in sim.role_bp:
		acc += int(sim.role_bp[k])
		_role_ids.append(k)
		_role_cum.append(acc)


func _header() -> String:
	return "| 条件 | 平均連チャン | 中央値 | 90% 点 | 99% 点 | 最大 | 10連 | 30連 | 50連 | 100連 | SW 発動 | SW 復帰 | 平均総ダメージ | 平均消化（秒、フル / 短縮 / スキップ） | 上限打ち切り |\n| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"


func _draw_role(rng: RandomNumberGenerator) -> Array[StringName]:
	var out: Array[StringName] = []
	var r := rng.randi_range(0, 9999)
	for i in _role_cum.size():
		if r < _role_cum[i]:
			out.append(_role_ids[i])
			break
	return out


## 1 条件を trials 回まわして集計する。
func _run(rules: RushRules, relics: Array, setting: int, rank: int, roles: bool) -> Dictionary:
	var mods := RushModifiers.new()
	for id: String in relics:
		mods.add_relic(load("res://data/relics/rush/%s.tres" % id))
	var ms := MachineSetting.new(rules)
	ms.change(setting - 1, &"debug")
	var c := RushController.new(rules, ms, mods)
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.seed_value + setting * 101 + rank * 7 + relics.size() * 1009 + (13 if roles else 0)
	var chains := PackedInt32Array()
	chains.resize(trials)
	var dmg_sum := 0
	var full_ms := 0
	var short_ms := 0
	var skip_ms := 0
	var sw_start := 0
	var sw_back := 0
	var capped := 0
	var empty: Array[StringName] = []
	for i in trials:
		var ev := c.enter(rank, &"sim")
		var tf := _cue_ms(ev, fx_full)
		var ts := _cue_ms(ev, fx_short)
		var n_spins := 0
		while c.is_active():
			var dmg := sim.base_damage_per_spin * c.spin_attack_percent() / 100
			ev = c.on_spin_end(_draw_role(rng) if roles else empty, dmg, rng)
			n_spins += 1
			for e in ev:
				match e.type:
					&"second_wind_start": sw_start += 1
					&"second_wind_return": sw_back += 1
					&"rush_end":
						if e.reason == &"safety_cap":
							capped += 1
			tf += _cue_ms(ev, fx_full)
			ts += _cue_ms(ev, fx_short)
		chains[i] = c.state.chain
		dmg_sum += c.state.total_damage
		full_ms += tf + n_spins * sim.spin_ms
		short_ms += ts + n_spins * sim.spin_ms
		skip_ms += n_spins * sim.spin_ms
	return {"chains": chains, "dmg": dmg_sum, "full": full_ms, "short": short_ms, "skip": skip_ms, "sw_start": sw_start, "sw_back": sw_back, "capped": capped}


func _cue_ms(events: Array[Dictionary], fx: RushFxConfig) -> int:
	var t := 0
	for e in events:
		t += fx.cue_for(e, base_rules).ms
	return t


func _row(label: String, r: Dictionary) -> String:
	var chains: PackedInt32Array = r.chains
	var n := chains.size()
	var sum := 0
	var reach := [0, 0, 0, 0]
	var marks := [10, 30, 50, 100]
	for v in chains:
		sum += v
		for k in 4:
			if v >= marks[k]:
				reach[k] += 1
	var sorted := chains.duplicate()
	sorted.sort()
	return "| %s | %.2f | %d | %d | %d | %d | %s | %s | %s | %s | %s | %s | %d | %.1f / %.1f / %.1f | %d |" % [
		label, float(sum) / n, sorted[n / 2], sorted[n * 9 / 10], sorted[n * 99 / 100], sorted[n - 1],
		_pct(reach[0], n), _pct(reach[1], n), _pct(reach[2], n), _pct(reach[3], n),
		_pct(r.sw_start, n), _pct(r.sw_back, maxi(r.sw_start, 1)),
		r.dmg / n, r.full / 1000.0 / n, r.short / 1000.0 / n, r.skip / 1000.0 / n, r.capped]


func _pct(a: int, n: int) -> String:
	return "%.2f%%" % (100.0 * a / n)


## 協力プレイ: ターンごとに基本回転 → RUSH フェーズ（同時消化、上限 cap、繰り越し）を回して待機時間を測る。
func _multi_row(cap: int) -> String:
	var rules := base_rules
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.seed_value + cap
	var ctrls: Array[RushController] = []
	var carry: PackedInt32Array = PackedInt32Array()
	for p in sim.players:
		var c := RushController.new(rules, MachineSetting.new(rules), RushModifiers.new())
		c.record_events = true
		ctrls.append(c)
		carry.append(0)
	var phase := RushPhase.new(cap)
	var ids := range(sim.players)
	var phases := 0
	var waits := PackedInt32Array()
	var carry_turns := 0
	var max_carry := 0
	for turn in sim.multi_turns:
		# 基本回転（RUSH を持ち越している人は突入抽選をしない）
		for p in sim.players:
			if ctrls[p].is_active():
				continue
			for s in sim.basic_spins_per_turn:
				if rng.randi_range(0, 9999) < sim.entry_bp_per_basic_spin:
					ctrls[p].enter(0, &"sim")
					break
		var any := false
		for c in ctrls:
			any = any or c.is_active()
		if not any:
			continue
		phases += 1
		phase.begin(ids)
		var longest := 0
		var waiting := false
		for p in sim.players:
			var c := ctrls[p]
			if not c.is_active():
				waiting = true
				continue
			var t := 0
			while phase.can_spin(p, c.is_active()):
				var dmg := sim.base_damage_per_spin * c.spin_attack_percent() / 100
				var ev := c.on_spin_end(_draw_role(rng), dmg, rng)
				phase.record_spin(p)
				t += sim.spin_ms + _cue_ms(ev, fx_full)
			longest = maxi(longest, t)
			if c.is_active():
				carry[p] += 1
				max_carry = maxi(max_carry, carry[p])
			else:
				carry[p] = 0
		var carried := false
		for c in ctrls:
			carried = carried or c.is_active()
		if carried:
			carry_turns += 1
		if waiting:
			waits.append(longest)
	var sorted := waits.duplicate()
	sorted.sort()
	var n := maxi(sorted.size(), 1)
	var sum := 0
	for w in sorted:
		sum += w
	return "| %s | %s | %.1f | %.1f | %.1f | %s | %d |" % [
		"無制限" if cap <= 0 else "%d 回転" % cap, _pct(phases, sim.multi_turns),
		sum / 1000.0 / n, (sorted[sorted.size() * 99 / 100] if not sorted.is_empty() else 0) / 1000.0,
		(sorted[sorted.size() - 1] if not sorted.is_empty() else 0) / 1000.0, _pct(carry_turns, sim.multi_turns), max_carry]
