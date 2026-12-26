class_name HitRateSim
extends RefCounted
## 役の成立率と 1 回転あたりの効果の試算。乱数を使わず、押し位置をすべて数えて重みを付けて足す（推定ではなく、条件を決めたときの厳密な値）。
## 本番と同じ規則（ReelControl の滑り、LineJudge の 5 ライン判定、レリックの成立条件、目押し判定、同時成立ボーナス）を、
## 配列を整数の表に直して速く計算する。本番との一致は tests/test_synergy.gd で全押し位置について確かめている。
##
## 計算の条件（画面にも出す。CONDITIONS）:
##   順押し（左→中→右）、内部成立なし、通常の回転速度の回転。RUSH・宝石の段階・敵のブロック・HP の上限は含めない。
##   縦役（共鳴）と複合役は含める。前後の回転に続くもの（ワイルドの共鳴の強化、FULL BOARD の繰り返しの減衰、ターンごとの上限）は含めない。
## make_input() はメインスレッドで呼ぶ。run() は入力の表だけを読むので、別スレッドで呼んでよい。

const CONDITIONS := "順押し・内部成立なしの通常回転"
## 押す位置を 1/2 コマ単位で扱う（判定幅 ±500 / 1000 / 1500mk の境目に合わせる）。
const HALF := 500
## 9 マスそろいの判定で、3 マスともワイルドのリール（どの絵柄にも合う）。
const ANY := -2


## 押し方の想定。aim: 狙う役（刻印もその役に付けている想定。&"" なら刻印なしの無作為押し）、error_mk: 誤差（早めを狙う。押す位置は中心の 0〜2×error_mk 手前で一様）。
static func profile(aim: StringName = &"", error_mk: int = 0) -> Dictionary:
	return {"aim": aim, "error_mk": error_mk}


## 計算に必要なものを、すべて値の表にまとめる。
## ctx: { rules: GameRules, template: SlotConfig, battle_mods: BattleModifiers, gear_power: Dictionary（レリック・装備の役 +%）,
##        attack_percent: int, synergies: SynergyCatalog, upgrade_percent: int }
static func make_input(build: ReelBuild, ctx: Dictionary) -> Dictionary:
	var rules: GameRules = ctx.rules
	var cfg: SlotConfig = ctx.template
	var bm: BattleModifiers = ctx.battle_mods
	var strips := build.role_strips()
	var ids: Array[StringName] = [rules.blank_symbol, rules.wild_symbol, &"bolt"]
	for s in strips:
		for x in s.symbols:
			if not ids.has(x):
				ids.append(x)
	var k := ids.size()
	var reels: Array[PackedInt32Array] = []
	var power: Array[PackedInt32Array] = []
	var hits: Array[PackedInt32Array] = []
	for r in strips.size():
		var arr := PackedInt32Array()
		var pw := PackedInt32Array()
		var ht := PackedInt32Array()
		for i in strips[r].length():
			arr.append(ids.find(strips[r].symbols[i]))
			var eff := SymbolEffects.cell_effect(build.reels[r][i], build.catalog, ctx.upgrade_percent)
			pw.append(int(eff.get(&"power_percent", 100)) - 100)
			ht.append(int(eff.get(&"hits", 1)))
		reels.append(arr)
		power.append(pw)
		hits.append(ht)
	var judge := bm.judge_mods()
	var tables := _tables(ids, rules, judge)
	var syn := SynergyModifiers.from_state(SynergyDetector.detect(strips, ctx.synergies, rules.wild_symbol), ctx.synergies)
	var role_power := PackedInt32Array()
	var role_add := PackedInt32Array()
	var bonus := PackedByteArray()
	var kind := PackedByteArray()   # 0 なし / 1 ダメージ / 2 雷 / 3 ブロック / 4 回復
	for id in ids:
		role_power.append(int(rules.role_power.get(id, 0)))
		role_add.append(100 + int(ctx.gear_power.get(id, 0)) + int(syn.role_power.get(id, 0)))
		bonus.append(1 if rules.is_bonus(id) else 0)
		kind.append({&"sword": 1, &"skull": 1, &"wild": 1, &"bolt": 2, &"shield": 3, &"heart": 4}.get(id, 0))
	var rows := PackedInt32Array()
	var line_mult := PackedInt32Array()
	var line_diag := PackedInt32Array()
	for line in cfg.paylines:
		for r in 3:
			rows.append(line.rows[r] if r < line.rows.size() else 0)
		var flat: bool = line.rows.count(line.rows[0]) == line.rows.size()
		line_mult.append(line.multiplier)
		line_diag.append(100 if flat else bm.diagonal_line_percent)
	var line_bonus := PackedInt32Array([0])
	for i in cfg.paylines.size():
		line_bonus.append(cfg.line_bonus(i + 1))
	# 目押しの効果（%）。判定の段階 → uniq の番号
	var effect := PackedInt32Array()
	var uniq: Array[int] = []
	for g in rules.aim_grade_names.size():
		var v := rules.aim_effect(g) + (bm.perfect_effect_add if g == 0 else 0)
		if not uniq.has(v):
			uniq.append(v)
		effect.append(uniq.find(v))
	# 3 リールの効果の組 → 平均の種類（grades の番号）
	var grades: Array[int] = []
	var grade_of := PackedInt32Array()
	for a in uniq:
		for b in uniq:
			for c in uniq:
				var g := (a + b + c) / 3
				if not grades.has(g):
					grades.append(g)
				grade_of.append(grades.find(g))
	var follows := []
	for f in syn.follows:
		follows.append([ids.find(f.role), float(f.chance_bp) / 10000.0, int(f.power_percent)])
	# 縦役: 停止位置ごとの共鳴の絵柄（-1 = なし）と、3 マスがすべて同じ絵柄か（FULL BOARD の判定用）、ワイルドの枚数
	var res: ResonanceRules = ctx.get("resonance", preload("res://data/resonance.tres"))
	var vert: Array[PackedInt32Array] = []
	var mono: Array[PackedInt32Array] = []
	var wilds: Array[PackedInt32Array] = []
	var adds: Array[PackedInt32Array] = []   # 停止位置ごとの共鳴の強さへの上乗せ（刻印・黄金）
	for r in strips.size():
		var s := strips[r]
		var ad := PackedInt32Array()
		for i in s.length():
			ad.append(build.resonance_add(r, i, SymbolEffects.RULES))
		adds.append(ad)
		var v := PackedInt32Array()
		var mo := PackedInt32Array()
		var wi := PackedInt32Array()
		for i in s.length():
			var sym := ResonanceJudge.vertical_at(s, i, rules, res)
			var n := 0
			for d in [-1, 0, 1]:
				n += 1 if s.symbol_at(i + d) == rules.wild_symbol else 0
			v.append(ids.find(sym) if sym != &"" else -1)
			# 9 マスそろい用: この 3 マスが 1 種類の絵柄（とワイルド）だけなら、その絵柄
			var only: StringName = &""
			for d in [-1, 0, 1]:
				var x := s.symbol_at(i + d)
				if x != rules.wild_symbol:
					only = x if only == &"" or only == x else rules.blank_symbol
			mo.append(ANY if n == 3 else ids.find(only) if only != &"" and only != rules.blank_symbol and not (n > 0 and rules.is_bonus(only)) else -1)
			wi.append(n)
		vert.append(v)
		mono.append(mo)
		wilds.append(wi)
	var bits := PackedInt32Array()
	for line in cfg.paylines:
		bits.append(ResonanceRules.line_bit(line))
	# 複合役の表 [ラインの組（8 ビット） + 256 × 9 マスそろったか] → 倍率と番号（-1 = なし）
	var form_percent := PackedInt32Array()
	var form_index := PackedInt32Array()
	for i in 512:
		var n := 0
		for b in 8:
			n += (i >> b) & 1
		var f := res.formation_for(i & 255, n, i >= 256)
		form_percent.append(f.percent if f != null else 100)
		form_index.append(res.formations.find(f) if f != null else -1)
	var effects := []
	for id in ids:
		var e := res.effect_of(id)
		effects.append({} if e == null else {"attack": e.attack_percent, "block": e.block_percent, "strike": e.strike_power, "heal": e.heal_percent, "gold": e.gold_percent,
			"mana": e.mana, "full_attack": e.full_attack, "full_block": e.full_block, "full_heal": e.full_heal_percent, "full_gem": e.full_gem})
	# 共鳴に続く追撃（% 。絵柄ごと）
	var chase := PackedInt32Array()
	var ability: CharacterAbility = ctx.get("ability")
	for id in ids:
		chase.append((bm.bolt_resonance_chase if id == &"bolt" else 0) + (ability.chase_percent if ability != null and ability.chase_role == id else 0))
	var resonance := {"vert": vert, "mono": mono, "wilds": wilds, "bits": bits, "form_percent": form_percent, "form_index": form_index,
		"form_ids": res.formations.map(func(f: FormationData) -> StringName: return f.id), "effects": effects, "max_wild": res.full_max_wild,
		"strength": 100 + bm.resonance_power_add, "adds": adds, "twin": bm.twin_strike_power, "chase": chase, "perfect_add": res.perfect_add_percent, "perfect_mana": res.perfect_mana, "max_hp": int(ctx.get("max_hp", rules.player_max_hp))}
	return {"resonance": resonance, "ids": ids, "k": k, "reels": reels, "power": power, "hits": hits, "t1": tables[0], "t2": tables[1], "t3": tables[2], "judge": tables[3],
		"center_wild": judge.has("center_wild"), "copy_left": judge.has("copy_left_to_right"), "role_power": role_power, "role_add": role_add, "line_diag": line_diag, "uniq": uniq, "grades": grades, "grade_of": grade_of, "bonus": bonus, "kind": kind,
		"rows": rows, "line_mult": line_mult, "line_bonus": line_bonus, "effect": effect, "windows": rules.aim_window_mk, "free_windows": rules.aim_window_free_mk, "max_slip": cfg.max_slip,
		"assist_slip": rules.assist_slip, "follow_slip": rules.follow_slip, "bonus_pull_slip": rules.bonus_pull_slip, "attack": int(ctx.get("attack_percent", 100)), "follows": follows, "wild": ids.find(rules.wild_symbol), "line_max_wild": rules.line_bonus_max_wild,
		"bolt": ids.find(&"bolt"), "heal_to_block": syn.heal_to_block_percent / 100.0}


## 入力が同じなら結果も同じ。キャッシュの鍵。
static func key_of(input: Dictionary, profiles: Array) -> int:
	var r: Dictionary = input.resonance
	return hash([r.vert, r.strength, r.adds, r.twin, r.chase, r.max_hp, input.reels, input.ids, input.power, input.hits, input.role_power, input.role_add, input.line_diag, input.grades, input.judge, input.center_wild, input.copy_left, input.attack,
		input.follows, input.heal_to_block, input.line_mult, input.effect, input.uniq, input.windows, input.free_windows, input.assist_slip, input.follow_slip, input.bonus_pull_slip, input.line_max_wild, profiles])


## 試算。戻り値:
## { roles: { 役: 1 ライン以上そろう割合 }, lines: { 役: 平均ライン数 }, any, multi, perfect（1 リールあたり）,
##   damage, block, heal, gem（1 回転あたりの平均）,
##   resonance: { 役: その縦役が 1 本以上成立する割合 }, perfect_resonance, formations: { 複合役: 割合 }, resonance_damage（damage のうち縦役と FULL BOARD のぶん）, gold（+%）, mana }
static func run(input: Dictionary, prof: Dictionary) -> Dictionary:
	var reels: Array = input.reels
	var k: int = input.k
	var t1: PackedInt32Array = input.t1
	var t2: PackedInt32Array = input.t2
	var t3: PackedInt32Array = input.t3
	var judge: PackedInt32Array = input.judge
	var rows: PackedInt32Array = input.rows
	var bonus: PackedByteArray = input.bonus
	var kind: PackedByteArray = input.kind
	var role_power: PackedInt32Array = input.role_power
	var role_add: PackedInt32Array = input.role_add
	var line_mult: PackedInt32Array = input.line_mult
	var line_diag: PackedInt32Array = input.line_diag
	var line_bonus: PackedInt32Array = input.line_bonus
	var u: int = (input.uniq as Array).size()
	var grades: Array = input.grades
	var grade_of: PackedInt32Array = input.grade_of
	var attack: int = input.attack
	var center_wild: bool = input.center_wild
	var copy_left: bool = input.copy_left
	var wild: int = input.wild
	var line_max_wild: int = input.line_max_wild
	var bolt: int = input.bolt
	var lines := line_mult.size()
	var rz: Dictionary = input.resonance
	var vert: Array[PackedInt32Array] = rz.vert
	var mono: Array[PackedInt32Array] = rz.mono
	var wilds: Array[PackedInt32Array] = rz.wilds
	var bits: PackedInt32Array = rz.bits
	var form_percent: PackedInt32Array = rz.form_percent
	var form_index: PackedInt32Array = rz.form_index
	var effects: Array = rz.effects
	var perfect_gain: int = rz.perfect_add
	var strength0: int = rz.strength
	var res_p := PackedFloat32Array()
	res_p.resize(k)
	var form_p := PackedFloat32Array()
	form_p.resize((rz.form_ids as Array).size())
	var perfect_res := 0.0
	var res_damage := 0.0
	var gold := 0.0
	var mana := 0.0
	var masks := PackedInt32Array()
	masks.resize(k)
	var aim: int = (input.ids as Array).find(prof.aim) if prof.aim != &"" else -1
	var w: Array[PackedFloat32Array] = []
	var mix: Array[PackedFloat32Array] = []
	for r in 3:
		mix.append(_grade_mix(reels[r], aim, input))
		w.append(_weights(reels[r], aim, int(prof.error_mk), _stand_in(aim, input)))
	var n0: int = reels[0].size()
	var n1: int = reels[1].size()
	var n2: int = reels[2].size()
	var role_p := PackedFloat32Array()
	role_p.resize(k)
	var role_l := PackedFloat32Array()
	role_l.resize(k)
	var any := 0.0
	var multi := 0.0
	var perfect := 0.0
	var damage := 0.0
	var block := 0.0
	var heal := 0.0
	var gem := 0.0
	# リールごとの、窓に見える雷の数
	var bolts: Array[PackedInt32Array] = []
	for r in 3:
		var b := PackedInt32Array()
		var arr: PackedInt32Array = reels[r]
		for i in arr.size():
			b.append(int(arr[i] == bolt) + int(arr[(i + 1) % arr.size()] == bolt) + int(arr[(i - 1 + arr.size()) % arr.size()] == bolt))
		bolts.append(b)
	# 第 1 停止
	var live := PackedInt32Array()
	live.resize(n0)
	for i in n0:
		for l in lines:
			var m := t1[reels[0][posmod(i - rows[l * 3], n0)]]
			if m >= 0 and bonus[m] == 0:
				live[i] += 1
	# 狙った役の見込み（ReelControl の 3。ボーナスと、狙いなしは引き込まない）
	var pull: int = aim if aim >= 0 and bonus[aim] == 0 else -1
	# 刻印したボーナス絵柄（ReelControl の 5）。2 本目までは成立中と同じに引き込む
	var tease: int = aim if aim >= 0 and bonus[aim] == 1 else -1
	var marked: bool = prof.aim != &""
	var rings: Array[PackedInt32Array] = []
	for r in 3:
		rings.append(_rings(reels[r], bonus, tease, marked))
	var hot := PackedInt32Array()
	hot.resize(n0)
	var lure := PackedInt32Array()
	lure.resize(n0)
	if tease >= 0:
		for i in n0:
			for l in lines:
				lure[i] += int(reels[0][posmod(i - rows[l * 3], n0)] == tease)
			lure[i] += 10 if reels[0][i] == tease else 0
	if pull >= 0:
		for i in n0:
			for l in lines:
				var m := t1[reels[0][posmod(i - rows[l * 3], n0)]]
				if m == pull or m == wild:
					hot[i] += ReelControl.ROW_REACH[rows[l * 3 + 1] + 1] * ReelControl.ROW_REACH[rows[l * 3 + 2] + 1]
	var s0 := _stops(live, PackedInt32Array(), w[0], mix[0], input, hot, false, reels[0], rings[0], lure, -1)
	perfect += s0.perfect
	var seen := PackedByteArray()
	seen.resize(k)
	for a in n0:
		var pa: float = s0.p[a]
		if pa <= 0.0:
			continue
		var l0 := PackedInt32Array()
		for l in lines:
			l0.append(reels[0][posmod(a - rows[l * 3], n0)])
		var shown_a := -1 if marked else _shown(reels[0], a, bonus)
		live = PackedInt32Array()
		live.resize(n1)
		hot = PackedInt32Array()
		hot.resize(n1)
		lure = PackedInt32Array()
		lure.resize(n1)
		for i in n1:
			for l in lines:
				var m := t2[l0[l] * k + reels[1][posmod(i - rows[l * 3 + 1], n1)]]
				if m >= 0 and bonus[m] == 0:
					live[i] += 1
					if pull >= 0 and (m == pull or m == wild):
						hot[i] += ReelControl.ROW_REACH[rows[l * 3 + 2] + 1]
				elif m >= 0 and m == tease:
					lure[i] += 1
			if lure[i] > 0 and reels[1][i] == tease:
				lure[i] += 10
		var s1 := _stops(live, PackedInt32Array(), w[1], mix[1], input, hot, marked, reels[1], rings[1], lure, shown_a)
		perfect += pa * s1.perfect
		for b in n1:
			var pb: float = s1.p[b]
			if pb <= 0.0:
				continue
			var l01 := PackedInt32Array()
			for l in lines:
				l01.append((l0[l] * k + reels[1][posmod(b - rows[l * 3 + 1], n1)]) * k)
			live = PackedInt32Array()
			live.resize(n2)
			var bad := PackedInt32Array()
			bad.resize(n2)
			hot = PackedInt32Array()
			hot.resize(n2)
			for i in n2:
				for l in lines:
					var m := t3[l01[l] + reels[2][posmod(i - rows[l * 3 + 2], n2)]]
					if m >= 0:
						if bonus[m] == 0:
							live[i] += 1
							hot[i] += int(m == pull)
						else:
							bad[i] += 1
			var s2 := _stops(live, bad, w[2], mix[2], input, hot, marked, reels[2], rings[2], PackedInt32Array(), shown_a | (0 if marked else _shown(reels[1], b, bonus)))
			perfect += pa * pb * s2.perfect
			for c in n2:
				var pc: float = s2.p[c]
				if pc <= 0.0:
					continue
				var p := pa * pb * pc
				# 役の判定（レリックの成立条件を含む）
				var count := 0
				var counted := 0   # 同時成立の倍率に数えるライン（LineJudge.bonus_lines）
				var win_l := PackedInt32Array()
				var win_m := PackedInt32Array()
				for l in lines:
					var x := l0[l]
					var y: int = reels[1][posmod(b - rows[l * 3 + 1], n1)]
					var wild_n := int(x == wild) + int(y == wild)
					if center_wild and rows[l * 3 + 1] == 0 and bonus[y] == 0:
						y = wild
					var z: int = reels[0][posmod(a - rows[l * 3 + 2], n0)] if copy_left else reels[2][posmod(c - rows[l * 3 + 2], n2)]
					var m := judge[(x * k + y) * k + z]
					if m >= 0 and bonus[m] == 0:
						count += 1
						counted += int(wild_n + int(z == wild) <= line_max_wild)
						win_l.append(l)
						win_m.append(m)
				var v := [vert[0][a], vert[1][b], vert[2][c]]
				var has_vert: bool = v[0] >= 0 or v[1] >= 0 or v[2] >= 0
				if count == 0 and not has_vert:
					continue
				if count > 0:
					any += p
				if count >= 2:
					multi += p
				# 縦役と複合役（ResonanceJudge.evaluate と同じ）
				masks.fill(0)
				for i in count:
					masks[win_m[i]] |= bits[win_l[i]]
				for r in 3:
					if v[r] >= 0:
						masks[v[r]] |= ResonanceRules.VERTICAL << r
				var full := -1
				var same := maxi(mono[0][a], maxi(mono[1][b], mono[2][c]))
				if same >= 0 and (mono[0][a] == same or mono[0][a] == ANY) and (mono[1][b] == same or mono[1][b] == ANY) and (mono[2][c] == same or mono[2][c] == ANY) \
						and masks[same] != 0 and wilds[0][a] + wilds[1][b] + wilds[2][c] <= rz.max_wild and not (bonus[same] == 1 and (mono[0][a] == ANY or mono[1][b] == ANY or mono[2][c] == ANY)):
					full = same
				if has_vert or count >= 2:
					for m in k:
						if masks[m] != 0 and (full < 0 or m == full):
							var fi := form_index[masks[m] + (256 if m == full else 0)]
							if fi >= 0:
								form_p[fi] += p
				# 目押しの効果の分布（3 リールの平均。端数の切り捨ても本番と同じ）
				var gp := PackedFloat32Array()
				gp.resize(grades.size())
				for x in u:
					for y in u:
						var pxy: float = s0.e[a * u + x] * s1.e[b * u + y]
						if pxy > 0.0:
							for z in u:
								gp[grade_of[(x * u + y) * u + z]] += pxy * s2.e[c * u + z]
				seen.fill(0)
				var lb := line_bonus[maxi(counted, 1) if count > 0 else 0]
				var bolt_n := maxi(bolts[0][a] + bolts[1][b] + bolts[2][c], 3)
				if full >= 0:
					var fe: Dictionary = effects[full]
					for gi in gp.size():
						var g: int = grades[gi]
						var d: int = int(fe.full_attack) * g / 100 * role_add[full] / 100 * attack / 100
						damage += gp[gi] * d
						res_damage += gp[gi] * d
						for f: Array in input.follows:
							if f[0] == full:
								damage += gp[gi] * f[1] * d * f[2] / 100.0
						block += gp[gi] * (int(fe.full_block) * g / 100 * role_add[full] / 100)
					var fh: int = int(rz.max_hp) * int(fe.full_heal) / 100
					heal += p * fh
					block += p * fh * input.heal_to_block
					gem += p * int(fe.full_gem)
				elif has_vert:
					var stops: Array = [s0, s1, s2]
					var at := [a, b, c]
					for r in 3:
						var m: int = v[r]
						if m < 0:
							continue
						if seen[m] == 0:
							seen[m] = 1
							res_p[m] += p
						var q: float = stops[r].q[at[r]] / stops[r].p[at[r]]
						perfect_res += p * q
						var ef: Dictionary = effects[m]
						if ef.is_empty():
							continue
						var fo := form_percent[masks[m]]
						mana += p * (int(ef.mana) + q * int(rz.perfect_mana))
						var pw: int = role_power[m] * (bolt_n if m == bolt else 1)
						for x in 2:
							var st: int = strength0 + rz.adds[r][at[r]] + (perfect_gain if x == 1 else 0)
							var pr := p * (q if x == 1 else 1.0 - q)
							var d := ResonanceJudge.amount(pw, ef.attack, st, fo) + ResonanceJudge.amount(ef.strike, 100, st, fo)
							d = d * role_add[m] / 100 * attack / 100
							d += d * int(rz.chase[m]) / 100
							damage += pr * d
							res_damage += pr * d
							block += pr * (ResonanceJudge.amount(pw, ef.block, st, fo) * role_add[m] / 100)
							var hl: int = (int(rz.max_hp) * int(ef.heal) * st + 9999) / 10000
							heal += pr * hl
							block += pr * hl * input.heal_to_block
							gold += pr * (int(ef.gold) * st / 100)
					if rz.twin > 0 and int(v[0] >= 0) + int(v[1] >= 0) + int(v[2] >= 0) >= 2:
						var td: float = p * (int(rz.twin) * attack / 100)
						damage += td
						res_damage += td
					seen.fill(0)
				for i in count:
					var l := win_l[i]
					var m := win_m[i]
					role_l[m] += p
					if seen[m] == 0:
						seen[m] = 1
						role_p[m] += p
					if full >= 0:
						continue
					var form := form_percent[masks[m]] - 100
					var i0 := posmod(a - rows[l * 3], n0)
					var i1 := posmod(b - rows[l * 3 + 1], n1)
					var i2 := posmod(c - rows[l * 3 + 2], n2)
					var mod: int = 100 + input.power[0][i0] + input.power[1][i1] + input.power[2][i2]
					mod = maxi(mod, 0) * line_diag[l] / 100
					var kd := kind[m]
					if kd == 0:
						gem += p * lb * line_mult[l]
						gold += p * (form / 10)
						continue
					var h: int = maxi(input.hits[0][i0], maxi(input.hits[1][i1], input.hits[2][i2]))
					for gi in gp.size():
						var q := gp[gi]
						if q <= 0.0:
							continue
						var amount: int = role_power[m] * line_mult[l] * (lb * 100 + (form if kd != 4 else 0)) * int(grades[gi]) / 10000 * role_add[m] / 100
						match kd:
							1, 2:
								var d: int = amount * (bolt_n if kd == 2 else 1) * mod / 100 * attack / 100 * h
								damage += q * d
								for f: Array in input.follows:
									if f[0] == m:
										damage += q * f[1] * d * f[2] / 100.0
							3:
								block += q * (amount * mod / 100)
							4:
								heal += q * (amount * mod / 100)
								block += q * ((amount * mod / 100) * input.heal_to_block + role_power[m] * line_mult[l] * form * int(grades[gi]) / 10000)
	var roles := {}
	var lines_out := {}
	var resonance := {}
	var formations := {}
	for i in form_p.size():
		if form_p[i] > 0.0:
			formations[rz.form_ids[i]] = form_p[i]
	for i in k:
		if role_p[i] > 0.0:
			roles[input.ids[i]] = role_p[i]
			lines_out[input.ids[i]] = role_l[i]
		if res_p[i] > 0.0:
			resonance[input.ids[i]] = res_p[i]
	return {"roles": roles, "lines": lines_out, "any": any, "multi": multi, "perfect": perfect / 3.0, "damage": damage, "block": block, "heal": heal, "gem": gem,
		"resonance": resonance, "perfect_resonance": perfect_res, "formations": formations, "resonance_damage": res_damage, "gold": gold, "mana": mana}


## 1 リールぶんの滑り制御（ReelControl.choose_slip と同じ。フラグなし）。停止位置ごとの確率 p と、
## 目押しの効果の種類ごとに分けた確率 e [停止位置 * 種類の数 + 種類]。hot: 狙った役の見込み、can_follow: 届かないときフォロー役を拾うか。
## rings: 押した位置（半コマごと）に狙っているボーナス絵柄（_rings）、lure: 刻印したボーナス絵柄の引き込みの強さ（空なら無し）、shown: 残してよいボーナス絵柄（番号のビット。−1 なら全部）。
static func _stops(live: PackedInt32Array, bad: PackedInt32Array, w: PackedFloat32Array, mix: PackedFloat32Array, input: Dictionary, hot: PackedInt32Array, can_follow: bool, arr: PackedInt32Array, rings: PackedInt32Array, lure: PackedInt32Array, shown: int) -> Dictionary:
	var n := live.size()
	var p := PackedFloat32Array()
	p.resize(n)
	var q := PackedFloat32Array()   # そのうち PERFECT で止めた確率
	q.resize(n)
	var e := PackedFloat32Array()
	var u: int = (input.uniq as Array).size()
	e.resize(n * u)
	var perfect := 0.0
	var max_slip: int = input.max_slip
	var assist: int = input.assist_slip
	var has_bad := not bad.is_empty()
	var pull_slip: int = max_slip if input.bonus_pull_slip < 0 else mini(input.bonus_pull_slip, max_slip)
	for base in n:
		var slips := PackedInt32Array([-1, -1])
		for h in 2:
			if h == 1 and rings[base * 2 + 1] == rings[base * 2]:
				slips[1] = slips[0]
				continue
			var ring := rings[base * 2 + h]
			if ring >= 0 and (shown >> ring) & 1 == 0:
				ring = -1
			var best := -1
			var best_score := -1
			var fall := 0
			var fall_bad := 1 << 30
			var reach := maxi(assist, input.follow_slip) if can_follow else assist
			var hots := PackedInt32Array()
			for slip in max_slip + 1:
				var i := (base + slip) % n
				var v := hot[i] * ReelControl.AIM_WEIGHT if slip <= assist else 0
				if ring >= 0 and slip <= assist and (arr[i] == ring or arr[(i + 1) % n] == ring or arr[(i + n - 1) % n] == ring):
					v = ReelControl.AIM_WEIGHT
				if not lure.is_empty() and slip <= pull_slip:
					v += lure[i] * ReelControl.FLAG_WEIGHT
				hots.append(v)
				if v > 0 and not (has_bad and bad[i] > 0):
					reach = assist
			for slip in max_slip + 1:
				var i := (base + slip) % n
				if has_bad and bad[i] > 0:
					if bad[i] < fall_bad:
						fall_bad = bad[i]
						fall = slip
					continue
				var score := hots[slip] + (live[i] if slip <= reach else 0)
				if score > best_score:
					best_score = score
					best = slip
			slips[h] = best if best >= 0 else fall
		for h in 2:
			var weight := w[base * 2 + h]
			if weight <= 0.0:
				continue
			var stop := (base + slips[h]) % n
			var at := (base * 2 + h) * (u + 1)
			p[stop] += weight
			for x in u:
				e[stop * u + x] += weight * mix[at + x]
			q[stop] += weight * mix[at + u]
			perfect += weight * mix[at + u]
	return {"p": p, "q": q, "e": e, "perfect": perfect}


## 停止位置 at の窓に見えているボーナス絵柄（番号のビット）。
static func _shown(arr: PackedInt32Array, at: int, bonus: PackedByteArray) -> int:
	var out := 0
	for d in 3:
		var s := arr[posmod(at + d - 1, arr.size())]
		if bonus[s] == 1:
			out |= 1 << s
	return out


## 押した位置 [滑りなしで止まるコマ * 2 + 半コマ] ごとに、狙っているボーナス絵柄（無ければ −1）。ReelControl.near_bonus と同じ決まり。
static func _rings(arr: PackedInt32Array, bonus: PackedByteArray, tease: int, marked: bool) -> PackedInt32Array:
	var n := arr.size()
	var out := PackedInt32Array()
	for base in n:
		for h in 2:
			var s := arr[posmod(base - h, n)]
			out.append(tease if marked else (s if bonus[s] == 1 and arr.count(s) == 1 else -1))
	return out


## 押す位置の区間ごとの目押しの評価 [(滑りなしで止まるコマ * 2 + 半コマ) * (u + 1) + 効果の種類]。最後の 1 つは PERFECT の割合。
## 評価は押した位置だけで決まる（SlotGame.judge_press）。半コマの区間の中では、いちばん近い中心との距離は 500mk 幅で一様になる。
static func _grade_mix(arr: PackedInt32Array, aim: int, input: Dictionary) -> PackedFloat32Array:
	var n := arr.size()
	var u: int = (input.uniq as Array).size()
	var effect: PackedInt32Array = input.effect
	var wild := _stand_in(aim, input)
	var free := aim < 0 or (arr.find(aim) < 0 and arr.find(wild) < 0)
	var windows: PackedInt32Array = input.free_windows if free else input.windows
	var out := PackedFloat32Array()
	out.resize(n * 2 * (u + 1))
	for base in n:
		for h in 2:
			var d := h * HALF + HALF / 2
			var near := mini(d, 1000 - d)
			if not free:
				near = n * 1000
				for i in n:
					if arr[i] == aim or arr[i] == wild:
						var x := posmod((i - base) * 1000 + d, n * 1000)
						near = mini(near, mini(x, n * 1000 - x))
			var lo := near - HALF / 2
			var at := (base * 2 + h) * (u + 1)
			var from := 0
			for g in windows.size() + 1:
				var to: int = windows[g] if g < windows.size() else n * 1000
				var part := float(maxi(mini(to, lo + HALF) - maxi(from, lo), 0)) / HALF
				out[at + effect[mini(g, effect.size() - 1)]] += part
				if g == 0:
					out[at + u] = part
				from = maxi(from, to)
	return out


## 狙った絵柄の代わりに狙ってよいワイルド（SlotGame.judge_press と同じ。ボーナスを狙うときは -1）。
static func _stand_in(aim: int, input: Dictionary) -> int:
	return input.wild if aim >= 0 and input.bonus[aim] == 0 else -1


## 押す位置の重み [滑りなしで止まるコマ * 2 + 半コマ]（合計 1）。半コマ 0 = 中心まで 0〜500mk、1 = 500〜1000mk。
static func _weights(arr: PackedInt32Array, aim: int, error_mk: int, wild: int = -1) -> PackedFloat32Array:
	var n := arr.size()
	var out := PackedFloat32Array()
	out.resize(n * 2)
	var copies := PackedInt32Array()
	if aim >= 0:
		for i in n:
			if arr[i] == aim or arr[i] == wild:
				copies.append(i)
	if copies.is_empty():
		out.fill(1.0 / (n * 2))
		return out
	var span := maxi(error_mk * 2, HALF)
	for ci in copies.size():
		# 狙い始める時刻は一様なので、次に来る 1 枚が選ばれる割合は、手前の空き（前の同じ絵柄からのコマ数）に比例する
		var gap := posmod(copies[ci] - copies[(ci - 1 + copies.size()) % copies.size()], n)
		if gap == 0:
			gap = n
		var share := float(gap) / n
		var d := 0
		while d < span:
			var part := mini(HALF, span - d)
			var half := d / HALF
			var base := posmod(copies[ci] - half / 2, n)
			out[base * 2 + half % 2] += share * part / span
			d += HALF
	return out


static var _table_cache: Dictionary = {}

static func _tables(ids: Array[StringName], rules: GameRules, judge: Dictionary) -> Array:
	var ck := hash([ids, judge.get("extra_wild", []), judge.get("min_match", 3), rules.bonus_symbols])
	if _table_cache.has(ck):
		return _table_cache[ck]
	var k := ids.size()
	var t1 := PackedInt32Array()
	var t2 := PackedInt32Array()
	var t3 := PackedInt32Array()
	var j3 := PackedInt32Array()
	var extra: Array = judge.get("extra_wild", [])
	var need: int = judge.get("min_match", 3)
	for a in k:
		t1.append(ids.find(LineJudge.match_symbol([ids[a]], rules)))
		for b in k:
			t2.append(ids.find(LineJudge.match_symbol([ids[a], ids[b]], rules)))
			for c in k:
				var syms := [ids[a], ids[b], ids[c]]
				var m := LineJudge.match_symbol(syms, rules)
				t3.append(ids.find(m))
				if m == &"" and not extra.is_empty():
					m = LineJudge.match_symbol(syms.map(func(s: StringName) -> StringName: return rules.wild_symbol if extra.has(s) else s), rules)
				if m == &"" and need < 3:
					m = LineJudge._match_partial(syms, rules, extra, need)
				j3.append(ids.find(m))
	var out := [t1, t2, t3, j3]
	_table_cache[ck] = out
	return out
