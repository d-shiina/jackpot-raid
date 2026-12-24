extends SceneTree
## RUSH のバランス検証シミュレーション。ゲーム本体と同じ RushController・BonusLottery をそのまま使う。
## 使い方: godot --headless --path . -s tools/sim/rush_sim.gd -- [試行回数] [出力先.md] [章（例 1,2,3,4,5）]
## 前提値は data/rush_sim_config.tres、規則は data/rush_rules.tres と data/bonus_lottery.tres、
## 演出の所要時間は data/rush_fx_config.tres。章ごとに別プロセスで回して結果をつなげられる（tools/sim/run_rush_sim.sh）。

const ALL_RELICS := ["embers", "indomitable", "rebirth_feather", "miracle_wind", "endless_festival", "thunder_blessing"]
const RANK_LABEL := ["JACKPOT RUSH", "HEAVEN'S GATE", "GOD'S DOMAIN"]

var sim: RushSimConfig
var base_rules: RushRules
var lot_rules: BonusLotteryRules
var lottery: BonusLottery
var fx_full: RushFxConfig
var fx_short: RushFxConfig
var trials: int
## 役の確率を何倍にするか（%）。最悪ケース用。
var role_scale: int = 100


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	sim = load("res://data/rush_sim_config.tres")
	base_rules = load("res://data/rush_rules.tres")
	lot_rules = load("res://data/bonus_lottery.tres")
	lottery = BonusLottery.new(lot_rules)
	fx_full = load("res://data/rush_fx_config.tres")
	fx_short = fx_full.duplicate()
	fx_short.skip_level = RushFxConfig.SkipLevel.SHORT
	trials = int(args[0]) if args.size() > 0 else sim.trials
	var out_path: String = args[1] if args.size() > 1 else "res://docs/reports/RUSH_SIM_REPORT.md"
	var sections: PackedStringArray = (args[2] if args.size() > 2 else "0,1,2,3,4,5").split(",")
	var started := Time.get_ticks_msec()
	var md := PackedStringArray()
	if sections.has("0"):
		md.append("# RUSH バランス検証レポート（自動生成）")
		md.append("")
		md.append("`tools/sim/rush_sim.gd` が生成。各条件 **%d 回** の RUSH を、ゲーム本体と同じ `RushController` と `BonusLottery` で最後まで消化した結果。" % trials)
		md.append("")
		md.append("前提（すべて暫定）:")
		md.append("- ボーナスは本番の内部抽選（設定別、`data/bonus_lottery.tres`）で引き、フラグは揃うまで持ち越す。")
		md.append("- フラグがある回転で揃えられる確率 %.0f%%。揃えたときの判定は PERFECT %.0f%%・GREAT %.0f%%、残りは恩恵なし。" % [sim.aim_success_bp / 100.0, sim.bonus_grade_bp[0] / 100.0, sim.bonus_grade_bp[1] / 100.0])
		md.append("- 雷（雷鳴の祝福の条件）は 1 回転 %.0f%%。攻撃倍率 100%% の 1 回転の与ダメージ %d。1 回転 %.1f 秒＋演出（`data/rush_fx_config.tres`）。" % [sim.normal_role_bp.get(&"bolt", 0) / 100.0, sim.base_damage_per_spin, sim.spin_ms / 1000.0])
		md.append("- 連チャン数 = 消化した RUSH 回転数（SECOND WIND の回転は含まない）。1 回の RUSH の上限は %d 回転（安全装置）。" % base_rules.max_spins_per_rush)
		md.append("- 列: 平均・中央値・90/99% 点・最大は連チャン数。SW 発動 = SECOND WIND に入った割合、SW 復帰 = そのうち復帰した割合。")
		md.append("")
	if sections.has("1"):
		md.append("## 1. モード別・設定別（ストック・昇格・SECOND WIND あり、レリックなし）")
		md.append("")
		md.append(_header())
		for rank in 3:
			for s in range(1, 7):
				md.append(_row("%s / 設定%d" % [RANK_LABEL[rank], s], _run(base_rules, [], s, rank, true)))
		md.append("")
	if sections.has("2"):
		md.append("## 2. ストックと SECOND WIND の寄与（設定 1 と 6）")
		md.append("")
		md.append("「素」= 継続抽選だけ（ボーナスによるストック・昇格なし、SECOND WIND なし）。")
		md.append("")
		md.append(_header())
		var no_sw := base_rules.duplicate(true)
		no_sw.second_wind_enabled = false
		for rank in 3:
			for s in [1, 6]:
				md.append(_row("%s / 設定%d / 素" % [RANK_LABEL[rank], s], _run(no_sw, [], s, rank, false)))
				md.append(_row("%s / 設定%d / ＋ストック" % [RANK_LABEL[rank], s], _run(no_sw, [], s, rank, true)))
				md.append(_row("%s / 設定%d / ＋SECOND WIND" % [RANK_LABEL[rank], s], _run(base_rules, [], s, rank, false)))
		md.append("")
		md.append("「全部」は 1 章の同じ行を参照。")
		md.append("")
	if sections.has("3"):
		md.append("## 3. レリック（JACKPOT RUSH 突入、設定 1 と 6）")
		md.append("")
		md.append(_header())
		for s in [1, 6]:
			for id: String in ALL_RELICS:
				md.append(_row("%s / 設定%d" % [id, s], _run(base_rules, [id], s, 0, true)))
			md.append(_row("全部（%d 種） / 設定%d" % [ALL_RELICS.size(), s], _run(base_rules, ALL_RELICS, s, 0, true)))
		md.append("")
	if sections.has("4"):
		md.append("## 4. 最悪ケース（GOD'S DOMAIN・設定 6・全レリック、ボーナス確率 3 倍、目押し 100% 成功・全 PERFECT）")
		md.append("")
		md.append(_header())
		role_scale = 300
		var saved_aim := sim.aim_success_bp
		var saved_grade := sim.bonus_grade_bp
		sim.aim_success_bp = 10000
		sim.bonus_grade_bp = PackedInt32Array([10000, 0])
		md.append(_row("最悪ケース", _run(base_rules, ALL_RELICS, 6, 2, true)))
		role_scale = 100
		sim.aim_success_bp = saved_aim
		sim.bonus_grade_bp = saved_grade
		md.append("")
	if sections.has("5"):
		md.append("## 5. 協力プレイの待機時間（%d 人、各 %d ターン、設定 1、レリックなし）" % [sim.players, sim.multi_turns])
		md.append("")
		md.append("基本回転 1 回で RUSH に突入する確率 %.1f%%、1 ターン %d 回転。RUSH フェーズは同時消化で、フェーズの長さ = いちばん長く回した人の時間（演出フル）。" % [sim.entry_bp_per_basic_spin / 100.0, sim.basic_spins_per_turn])
		md.append("待機時間 = RUSH に入っていない人（観戦）が RUSH フェーズで待つ時間。")
		md.append("")
		md.append("| 1 フェーズの上限 | RUSH フェーズがあるターン | 平均待機（秒、フェーズありのみ） | 99% 点（秒） | 最大待機（秒） | 繰り越しが起きたターン | 最長の繰り越し（ターン） |")
		md.append("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
		for cap in sim.phase_caps:
			md.append(_multi_row(cap))
		md.append("")
	if sections.has("6"):
		# 調整前後の比較（U-411・U-501）。args: [3] プロフィール 名前:揃える確率bp:PERFECTbp:GREATbp、[4] before / after / attack
		var prof := PackedStringArray((args[3] if args.size() > 3 else "旧想定:6000:500:1500").split(":"))
		var variant: String = args[4] if args.size() > 4 else "after"
		sim.aim_success_bp = int(prof[1])
		sim.bonus_grade_bp = PackedInt32Array([int(prof[2]), int(prof[3])])
		var rules := base_rules.duplicate(true)
		match variant:
			"before":
				rules.stock_gain_percent_by_rank = PackedInt32Array([100, 100, 100])
				rules.stock_cut_attack_percent = 0
			"attack":
				rules.stock_cut_attack_percent = 10
				rules.stock_cut_attack_cap_percent = 100
			# 追加調整の候補（目標に届かないときの比較用。既定値は変えない）
			"promote10":
				lot_rules.perfect_promote_bp = 1000
			"stockmax3":
				rules.stock_max = 3
		if variant.begins_with("gain_"):
			# gain_上位_最上位（例 gain_25_10 = 倍率 100/25/10）
			var g := variant.split("_")
			rules.stock_gain_percent_by_rank = PackedInt32Array([100, int(g[1]), int(g[2])])
		md.append("### %s / %s（揃える確率 %.0f%%、PERFECT %.1f%%・GREAT %.1f%%、ストック倍率 %s、振り替え %d%%、PERFECT 昇格 %.0f%%、ストック上限 %d、%d 回）" % [prof[0], variant,
			sim.aim_success_bp / 100.0, sim.bonus_grade_bp[0] / 100.0, sim.bonus_grade_bp[1] / 100.0, str(rules.stock_gain_percent_by_rank), rules.stock_cut_attack_percent,
			lot_rules.perfect_promote_bp / 100.0, rules.stock_max, trials])
		md.append("")
		md.append("| 条件 | 平均連チャン | 99% 点 | 100連 | 500 回転到達 | 平均総ダメージ | 平均ストック獲得 |")
		md.append("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
		for rank in 3:
			for st in range(1, 7):
				md.append(_compact_row("%s / 設定%d" % [RANK_LABEL[rank], st], _run(rules, [], st, rank, true)))
		md.append("")
	md.append("<!-- 章 %s の所要時間: %.1f 秒 -->" % [",".join(sections), (Time.get_ticks_msec() - started) / 1000.0])
	md.append("")
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string("\n".join(md))
	f.close()
	print("\n".join(md))
	quit(0)


func _header() -> String:
	return "| 条件 | 平均連チャン | 中央値 | 90% 点 | 99% 点 | 最大 | 10連 | 30連 | 50連 | 100連 | SW 発動 | SW 復帰 | 平均総ダメージ | 平均消化（秒、フル / 短縮 / スキップ） | 上限打ち切り |\n| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"


## プレイヤーの 1 回転を近似する。flag は [持っているボーナス] の 1 要素配列（持ち越しのため参照で渡す）。
## 戻り値: [成立した役の配列, 目押しの恩恵]
func _player_spin(c: RushController, flag: Array, rng: RandomNumberGenerator, bonus_on: bool) -> Array:
	var syms: Array[StringName] = []
	var extra := {}
	# 内部抽選は毎回 1 回引く（フラグ保持中は捨てる）
	var rank := c.state.rank if c.mode() == RushState.Mode.RUSH else -1
	var mods: Array = [] if role_scale == 100 else [{"source": &"event", "role": &"all", "percent": role_scale}]
	var drawn := lottery.draw(rng, lottery.table(c.setting.value(), rank, mods))
	if flag[0] == &"" and drawn != &"":
		flag[0] = drawn
	if flag[0] != &"" and rng.randi_range(0, 9999) < sim.aim_success_bp:
		if bonus_on:
			syms.append(flag[0])
			var g := rng.randi_range(0, 9999)
			if g < sim.bonus_grade_bp[0]:
				extra = {"stock": lot_rules.perfect_stock, "promote_bp": lot_rules.perfect_promote_bp}
			elif g < sim.bonus_grade_bp[0] + sim.bonus_grade_bp[1]:
				extra = {"stock": lot_rules.great_stock}
		flag[0] = &""
	for k: StringName in sim.normal_role_bp:
		if rng.randi_range(0, 9999) < int(sim.normal_role_bp[k]):
			syms.append(k)
	return [syms, extra]


## 1 条件を trials 回まわして集計する。bonus_on = false なら、ボーナスを揃えてもストック・昇格にしない（「素」）。
func _run(rules: RushRules, relics: Array, setting: int, rank: int, bonus_on: bool) -> Dictionary:
	var mods := RushModifiers.new()
	for id: String in relics:
		mods.add_relic(load("res://data/relics/rush/%s.tres" % id))
	var ms := MachineSetting.new(rules)
	ms.change(setting - 1, &"debug")
	var c := RushController.new(rules, ms, mods)
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.seed_value + setting * 101 + rank * 7 + relics.size() * 1009 + (13 if bonus_on else 0)
	var chains := PackedInt32Array()
	chains.resize(trials)
	var dmg_sum := 0
	var full_ms := 0
	var short_ms := 0
	var skip_ms := 0
	var sw_start := 0
	var sw_back := 0
	var capped := 0
	var stock_sum := 0
	var flag: Array = [&""]
	for i in trials:
		flag[0] = &""
		var ev := c.enter(rank, &"sim")
		var tf := _cue_ms(ev, fx_full)
		var ts := _cue_ms(ev, fx_short)
		var n_spins := 0
		while c.is_active():
			var dmg := sim.base_damage_per_spin * c.spin_attack_percent() / 100
			var ps := _player_spin(c, flag, rng, bonus_on)
			ev = c.on_spin_end(ps[0], dmg, rng, ps[1])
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
		stock_sum += c.state.stock_gained
		full_ms += tf + n_spins * sim.spin_ms
		short_ms += ts + n_spins * sim.spin_ms
		skip_ms += n_spins * sim.spin_ms
	return {"chains": chains, "dmg": dmg_sum, "full": full_ms, "short": short_ms, "skip": skip_ms, "sw_start": sw_start, "sw_back": sw_back, "capped": capped, "stock": stock_sum}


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


func _compact_row(label: String, r: Dictionary) -> String:
	var chains: PackedInt32Array = r.chains
	var n := chains.size()
	var sum := 0
	var c100 := 0
	for v in chains:
		sum += v
		if v >= 100:
			c100 += 1
	var sorted := chains.duplicate()
	sorted.sort()
	return "| %s | %.2f | %d | %s | %s | %d | %.2f |" % [label, float(sum) / n, sorted[n * 99 / 100], _pct(c100, n), _pct(r.capped, n),
		r.dmg / n, float(r.stock) / n]


func _pct(a: int, n: int) -> String:
	return "%.2f%%" % (100.0 * a / n)


## 協力プレイ: ターンごとに基本回転 → RUSH フェーズ（同時消化、上限 cap、繰り越し）を回して待機時間を測る。
func _multi_row(cap: int) -> String:
	var rules := base_rules
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.seed_value + cap
	var ctrls: Array[RushController] = []
	var flags: Array = []
	var carry: PackedInt32Array = PackedInt32Array()
	for p in sim.players:
		ctrls.append(RushController.new(rules, MachineSetting.new(rules), RushModifiers.new()))
		flags.append([&""])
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
				var ps := _player_spin(c, flags[p], rng, true)
				var ev := c.on_spin_end(ps[0], dmg, rng, ps[1])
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
