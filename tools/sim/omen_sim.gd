extends SceneTree
## 予告・運命干渉の期待度の実測（ゲーム本体の SlotGame をそのまま回す）。
## 使い方: godot --headless --path . -s tools/sim/omen_sim.gd -- [回転数] [出力先]
## 既定: 各条件 100000 回転 → res://docs/reports/OMEN_REPORT.md
##
## プレイヤーの想定（2 種）:
##   random: いつも適当な時刻に押す（目押ししない）
##   aimer : 確定告知・運命干渉・「狙え！」を見たら、残りのリールでボーナス絵柄を狙う（狙いは ±aim_error_mk でぶれる）
## 期待度は「予告を抽選した回転（レバーオンでフラグを持っていなかった回転）」の母集団で数える。
##   内部期待度 = 予告が出た回転で、その回転に対象のボーナスが成立していた割合
##   最終期待度 = 予告が出た回転で、その回転のうちにボーナスが揃った割合（目押し失敗で下がる）

const SETTINGS := [1, 6]
const PLAYERS := [&"random", &"aimer"]
const AIM_ERROR_MK := 250

var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var spins := int(args[0]) if args.size() > 0 else 100000
	var out_path: String = args[1] if args.size() > 1 else "res://docs/reports/OMEN_REPORT.md"
	var lines := PackedStringArray()
	lines.append("# 予告・運命干渉の期待度レポート（自動生成）")
	lines.append("")
	lines.append("`tools/sim/omen_sim.gd` が生成。ゲーム本体の `SlotGame`（内部抽選・滑り制御・目押し判定・予告の抽選）を各条件 **%d 回転** 回した実測。" % spins)
	lines.append("告知カスタムは normal。レリックなし。期待度の目標は `data/omen_config.tres`。")
	lines.append("")
	lines.append("- random: 適当な時刻に押す。aimer: 確定告知・運命干渉・「狙え！」のあとはボーナス絵柄を狙う（ぶれ ±%d mk）。" % AIM_ERROR_MK)
	lines.append("- 母集団はレバーオンでフラグを持っていなかった回転（持ち越し中の回転では予告を抽選しない）。")
	lines.append("- 内部 = 対象のボーナスが成立していた割合。最終 = その回転で揃った割合（目押しの失敗で内部より下がる）。")
	lines.append("")
	var started := Time.get_ticks_msec()
	var reach_rows := PackedStringArray()
	for setting: int in SETTINGS:
		for player: StringName in PLAYERS:
			var r := _run(setting, player, spins, 1000 + setting * 10 + PLAYERS.find(player))
			lines.append("## 設定 %d / %s" % [setting, player])
			lines.append("")
			lines.append("| 段階 | 目標 | 発生回数 | 発生率（母集団比） | 内部期待度 | 最終期待度 |")
			lines.append("| --- | ---: | ---: | ---: | ---: | ---: |")
			var cfg: OmenConfig = load("res://data/omen_config.tres")
			for tier in OmenConfig.LEVER_TIERS + OmenConfig.FATE_TIERS:
				var n: int = r.shown.get(tier, 0)
				lines.append("| %s | %d%% | %d | %.3f%% | %s | %s |" % [tier, int(cfg.expect_bp[tier]) / 100, n,
					100.0 * n / maxi(r.fresh, 1), _pct(r.hit.get(tier, 0), n), _pct(r.won.get(tier, 0), n)])
			lines.append("| 確定告知 | 100%% | %d | %.3f%% | %s | %s |" % [r.confirm, 100.0 * r.confirm / maxi(r.fresh, 1), _pct(r.confirm_hit, r.confirm), _pct(r.confirm_won, r.confirm)])
			lines.append("")
			lines.append("母集団 %d 回転、そのうち成立 %d、予告なしの成立 %d（%s）。神域干渉 %d 回。" % [r.fresh, r.fresh_flag, r.silent_flag,
				_pct(r.silent_flag, r.fresh_flag), r.divine])
			lines.append("")
			for sym: StringName in r.reach_flag:
				reach_rows.append("| 設定 %d / %s | %s | %s | %s |" % [setting, player, sym, _pct(r.reach_flag[sym], r.flag_n.get(sym, 0)), _pct(r.reach_noflag.get(sym, 0), r.noflag_n.get(sym, 0))])
	lines.append("## リーチの起こりやすさ（運命干渉の非成立時の発生率の計算に使う値）")
	lines.append("")
	lines.append("`OmenConfig.reach_bp` の [成立時, 非成立時] の実測。運命干渉の期待度が目標から外れるときは、想定するプレイヤーの値に合わせる。")
	lines.append("")
	lines.append("| 条件 | 絵柄 | 成立時 | 非成立時 |")
	lines.append("| --- | --- | ---: | ---: |")
	lines.append_array(reach_rows)
	lines.append("")
	lines.append("<!-- 所要時間: %.1f 秒 -->" % ((Time.get_ticks_msec() - started) / 1000.0))
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("\n".join(lines))
	quit()


func _pct(a: int, b: int) -> String:
	return "%.1f%%" % (100.0 * a / b) if b > 0 else "-"


func _run(setting: int, player: StringName, spins: int, seed_value: int) -> Dictionary:
	_rng.seed = seed_value
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.change_setting(setting - 1, &"debug")
	var r := {"fresh": 0, "fresh_flag": 0, "silent_flag": 0, "shown": {}, "hit": {}, "won": {}, "confirm": 0, "confirm_hit": 0,
		"confirm_won": 0, "divine": 0, "reach_flag": {}, "reach_noflag": {}, "flag_n": {}, "noflag_n": {}}
	var spin := {"tiers": [], "confirm": false, "fate": false, "prompt": false}
	g.announce_cue.connect(func(c: Dictionary) -> void:
		if c.kind == &"omen":
			spin.tiers.append(c.tier)
		elif c.kind == &"confirm":
			spin.confirm = true)
	g.fate_intervention.connect(func(f: Dictionary) -> void:
		spin.tiers.append(f.tier)
		spin.fate = true)
	g.aim_prompt.connect(func(_i: Dictionary) -> void: spin.prompt = true)
	var result := [{}]
	g.turn_resolved.connect(func(res: Dictionary) -> void: result[0] = res)
	var t := 0
	for i in spins:
		# 戦闘が終わらないように（期待度の測定だけが目的）
		g.battle.enemy_hp = 1000000
		g.battle.player_hp = g.battle.player_max_hp
		if not g.can_play():
			g.start_battle()
		# ラムダが同じ辞書を見ているので、作り直さずに中身を戻す
		spin.tiers = []
		spin.confirm = false
		spin.fate = false
		spin.prompt = false
		var fresh := g.bonus_flag == &""
		if not m.lever_on(t):
			t += 1000000
			continue
		var flag := g.bonus_flag
		t += 800000
		var stopped := {}
		for reel in [0, 1, 2]:
			t += _rng.randi_range(100000, 700000)
			var knows: bool = player == &"aimer" and flag != &"" and (spin.confirm or spin.fate or spin.prompt)
			var tt := _aim_time(g, reel, t, flag) if knows else t
			m.stop_reel(reel, tt)
			t = tt
			if reel == 1:
				# 2 本の停止位置が決まった時点のリーチ（運命干渉の条件）を記録
				var idx: Dictionary = g._stopped.duplicate()
				if idx.size() == 2 and fresh:
					for sym in FateLogic.reach_symbols(m.config, g.rules, idx):
						var key := "reach_flag" if sym == flag else "reach_noflag"
						r[key][sym] = int(r[key].get(sym, 0)) + 1
		t += 3000000
		m.advance(t)
		t += 200000
		var res: Dictionary = result[0]
		if res.get("divine", false):
			r.divine += 1
		if not fresh:
			continue
		r.fresh += 1
		for sym in g.lottery.rules.roles:
			if sym == flag:
				r.flag_n[sym] = int(r.flag_n.get(sym, 0)) + 1
			else:
				r.noflag_n[sym] = int(r.noflag_n.get(sym, 0)) + 1
		var won: bool = res.get("bonus", &"") != &""
		if flag != &"":
			r.fresh_flag += 1
			if spin.tiers.is_empty() and not spin.confirm:
				r.silent_flag += 1
		for tier: StringName in spin.tiers:
			r.shown[tier] = int(r.shown.get(tier, 0)) + 1
			if flag != &"":
				r.hit[tier] = int(r.hit.get(tier, 0)) + 1
			if won:
				r.won[tier] = int(r.won.get(tier, 0)) + 1
		if spin.confirm:
			r.confirm += 1
			r.confirm_hit += 1 if flag != &"" else 0
			r.confirm_won += 1 if won else 0
	return r


## 中段に symbol が来るように押す時刻（±AIM_ERROR_MK のぶれ）。見つからなければ t0。
func _aim_time(g: SlotGame, reel: int, t0: int, symbol: StringName) -> int:
	var model := g.machine.reels[reel]
	var strip: ReelStrip = g.machine.config.strips[reel]
	var span := strip.length() * ReelModel.MK
	var err := _rng.randi_range(-AIM_ERROR_MK, AIM_ERROR_MK)
	var t := t0
	for k in 3000:
		t = t0 + k * 1000
		var pos := model.pos_mk_at(t)
		for idx in strip.length():
			if strip.symbols[idx] == symbol:
				var d := posmod(idx * ReelModel.MK - pos + err, span)
				if d <= 30:
					return t
	return t0
