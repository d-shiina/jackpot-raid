class_name ReelCompareText
extends RefCounted
## 右の欄の文（発動中のシナジー・変更前後の比較・失われる効果・理由）を組み立てる。数値はすべて候補の計算結果から出す。
## 上昇 = 緑、低下 = 赤、新規 = 金。

const KIND_COLOR := {&"new": Color("FFC94D"), &"boost": Color("5AAEFF"), &"lost": Color("FF8A78"), &"bad": Color("FF8A78"), &"good": Color("7FE0A0"), &"plain": Color("AAB9BD")}


## c: PlacementAdvisor の候補（changes・base_state 付き）。空なら、いまの状態だけ。
static func make(c: Dictionary, state: Dictionary, game: SlotGame, catalog: ReelCatalog, rules: PlacementRules, strips: Array[ReelStrip]) -> String:
	var out := ""
	var base: Dictionary = c.get("base_state", state)
	var after: Dictionary = c.get("state", state)
	out += _head("発動中のシナジー")
	var any := false
	for s in game.synergies.list:
		var b := int(base.stacks.get(s.id, 0))
		var a := int(after.stacks.get(s.id, 0))
		if a <= 0:
			continue
		any = true
		var tag := ""
		var col := GameTheme.TEXT
		if b == 0:
			tag = "NEW "
			col = KIND_COLOR[&"new"]
		elif a > b:
			tag = "▲ "
			col = KIND_COLOR[&"boost"]
		elif a < b:
			tag = "▼ "
			col = GameTheme.BAD
		out += "%s\n%s\n" % [_c("[b]%s%s ×%d[/b]" % [tag, s.display_name, a], col), _c("　" + s.effect_text(a), GameTheme.SUB if tag == "" else col)]
	if not any:
		out += _c("まだない。同じリールで決まった並びを作ると、常に効く。", GameTheme.SUB) + "\n"
	if c.is_empty():
		return out + _resonances(ResonanceReport.spots(strips, game.rules, game.resonance_rules), strips, game, catalog) + _counts(game, catalog, strips)
	if not c.ok:
		return out + _head("置けない") + _c(c.error, GameTheme.BAD)
	# 失われる効果
	var lost: Array = c.diff.lost + c.diff.lowered
	if not lost.is_empty():
		out += _head("失われる効果")
		for id: StringName in lost:
			var s := game.synergies.get_synergy(id)
			var b := int(base.stacks.get(id, 0))
			var a := int(after.stacks.get(id, 0))
			out += _c("[b]× %s[/b]　%s" % [s.display_name, s.effect_text(b)] + ("" if a == 0 else "　→　%s" % s.effect_text(a)), GameTheme.BAD) + "\n"
	out += _resonance_change(c, game, catalog)
	# 比較
	var def := catalog.get_symbol(c.role)
	var name := def.display_name if def != null else String(c.role)
	out += _head("変更前後の比較")
	out += _c(ReelBuildEditor.REEL_NAMES[c.reel], GameTheme.SUB) + "\n[table=4]"
	var b: Dictionary = c.before
	var a: Dictionary = c.after
	out += _row("総コマ数", b.total, a.total, 0, "%d")
	out += _row(name + "の枚数", b.count, a.count, 1, "%d枚")
	out += _row(name + "の占有率", b.percent_x10 / 10.0, a.percent_x10 / 10.0, 1, "%.1f%%")
	out += _row("最大連続", b.max_run, a.max_run, 1, "%d")
	out += _row("最大出現間隔", b.max_gap, a.max_gap, -1, "%dコマ")
	out += _row("1周の時間", b.lap_ms / 1000.0, a.lap_ms / 1000.0, -1, "%.2f秒")
	for ch: Dictionary in c.get("changes", []):
		out += _row(ch.label, ch.before, ch.after, 1, "%d" + String(ch.unit).replace("%", "%%"))
	out += "[/table]\n"
	# 成立率（試算）
	out += _head("役の推定成立率")
	var s0: Array = c.get("base_sim", [])
	var s1: Array = c.get("sim", [])
	if s0.is_empty() or s1.is_empty():
		out += _c("計算中…", GameTheme.SUB) + "\n"
	else:
		out += "[table=4]"
		out += _row(name + "を狙う", _pct(s0[1].roles.get(c.role, 0.0)), _pct(s1[1].roles.get(c.role, 0.0)), 1, "%.1f%%")
		out += _row("適当に押す", _pct(s0[0].roles.get(c.role, 0.0)), _pct(s1[0].roles.get(c.role, 0.0)), 1, "%.1f%%")
		out += _row("横・斜めの役（狙う）", _pct(s0[1].any), _pct(s1[1].any), 1, "%.1f%%")
		out += _row("何か揃う（適当）", _pct(s0[0].any), _pct(s1[0].any), 1, "%.1f%%")
		var syms := []
		for sym: StringName in s0[1].resonance.keys() + s1[1].resonance.keys():
			if not syms.has(sym):
				syms.append(sym)
				out += _row(_name(catalog, sym) + "の共鳴（狙う）", _pct(s0[1].resonance.get(sym, 0.0)), _pct(s1[1].resonance.get(sym, 0.0)), 1, "%.1f%%")
		for f in game.resonance_rules.formations:
			var p0 := _pct(s0[1].formations.get(f.id, 0.0))
			var p1 := _pct(s1[1].formations.get(f.id, 0.0))
			if maxf(p0, p1) >= 0.05:
				out += _row(f.label, p0, p1, 1, "%.1f%%")
		for k: Array in [["damage", "平均ダメージ（狙う）"], ["block", "平均ブロック（狙う）"], ["heal", "平均回復（狙う）"]]:
			if maxf(s0[1][k[0]], s1[1][k[0]]) >= 0.05:
				out += _row(k[1], s0[1][k[0]], s1[1][k[0]], 1, "%.1f")
		out += "[/table]\n"
		out += _c("試算の条件：%s。「狙う」は中心より 0〜%d コマ早く押す想定。占有率とは別の値。" % [HitRateSim.CONDITIONS, rules.aim_error_mk * 2 / 1000], GameTheme.SUB) + "\n"
	if not (c.reasons as Array).is_empty():
		out += _head("この場所の理由")
		for r: Dictionary in c.reasons:
			out += _c("・" + r.text, KIND_COLOR.get(r.kind, GameTheme.TEXT)) + "\n"
	return out


## 縦役の変化: 停止位置の番号と、届く複合役。確率ではないので、成立率の欄とは分ける。
static func _resonance_change(c: Dictionary, game: SlotGame, catalog: ReelCatalog) -> String:
	var r: Dictionary = c.get("resonance", {})
	if r.is_empty():
		return ""
	var out := _head("縦役（共鳴）と複合役")
	var any := false
	for s: StringName in r.reach:
		var b: PackedInt32Array = r.spots0.get(s, PackedInt32Array())
		var a: PackedInt32Array = r.spots1.get(s, PackedInt32Array())
		if b.is_empty() and a.is_empty() and (r.reach[s].after as Array).is_empty() and (r.reach[s].before as Array).is_empty():
			continue
		any = true
		var col := GameTheme.TEXT
		var tag := ""
		if b.is_empty() and not a.is_empty():
			col = KIND_COLOR[&"new"]
			tag = "NEW "
		elif a.is_empty() and not b.is_empty():
			col = GameTheme.BAD
			tag = "× "
		elif a.size() != b.size():
			col = GameTheme.GOOD if a.size() > b.size() else GameTheme.BAD
		if not a.is_empty() or not b.is_empty():
			out += _c("[b]%s%sの共鳴[/b]　中段に来るコマ：%s" % [tag, _name(catalog, s), _places(a) if not a.is_empty() else "なし"], col) + "\n"
			var e := game.resonance_rules.effect_of(s)
			if e != null and not a.is_empty():
				out += _c("　" + e.description, GameTheme.SUB) + "\n"
		if not (r.reach[s].after as Array).is_empty():
			out += _c("　%sで届く複合役：" % _name(catalog, s), GameTheme.SUB) + _forms(r.reach[s].before, r.reach[s].after, game.resonance_rules) + "\n"
	return out if any else ""


static func _forms(before: Array, after: Array, res: ResonanceRules) -> String:
	var parts := PackedStringArray()
	for id: StringName in after:
		parts.append(_c(ResonanceReport.label_of(res, id), GameTheme.SUB if before.has(id) else KIND_COLOR[&"new"]))
	return "、".join(parts)


## いまのリールで成立する縦役（何も選んでいないとき）。
static func _resonances(spots: Array[Dictionary], strips: Array[ReelStrip], game: SlotGame, catalog: ReelCatalog) -> String:
	var out := _head("縦役（共鳴）")
	var seen := []
	for r in spots.size():
		for s: StringName in spots[r]:
			out += _c("[b]%s[/b]　%s　中段に来るコマ：%s" % [_name(catalog, s), ReelBuildEditor.REEL_NAMES[r], _places(spots[r][s])], GameTheme.TEXT) + "\n"
			if not seen.has(s):
				seen.append(s)
	if seen.is_empty():
		return out + _c("まだない。同じリールで同じ絵柄を 3 つ続けると、縦にそろう。", GameTheme.SUB) + "\n"
	for s: StringName in seen:
		var reach := ResonanceReport.reachable(strips, s, game.rules, game.resonance_rules)
		if not reach.is_empty():
			out += _c("%sで届く複合役：" % _name(catalog, s), GameTheme.SUB) + _forms(reach, reach, game.resonance_rules) + "\n"
	return out


static func _places(at: PackedInt32Array) -> String:
	return "、".join(Array(at).map(func(i: int) -> String: return "%d番" % (i + 1)))


static func _name(catalog: ReelCatalog, id: StringName) -> String:
	var def := catalog.get_symbol(id)
	return def.display_name if def != null else String(id)


## 整備所の並べ替え: 前と後のリール全体を比べる（枚数は変わらないので、続き方・間隔・縦役・そろいやすさだけ）。
static func make_arranged(before: ReelBuild, after: ReelBuild, game: SlotGame, catalog: ReelCatalog, rules: PlacementRules) -> String:
	var s0 := before.role_strips()
	var s1 := after.role_strips()
	var out := _head("並べ替えの前 → 後")
	var ctx := PlacementAdvisor.make_context(game)
	var sp0 := ResonanceReport.spots(s0, game.rules, game.resonance_rules)
	var sp1 := ResonanceReport.spots(s1, game.rules, game.resonance_rules)
	var syms := SymbolMarkInfo.available(s1, load("res://data/symbol_set.tres"), game.rules.blank_symbol).filter(func(x: StringName) -> bool:
		return not game.rules.is_bonus(x) and x != game.rules.wild_symbol and x != game.rules.blank_symbol)
	var row := func(b: Array, a: Array, better: int) -> String:   # 左・中央・右を 1 行に
		var line := ""
		for r in 3:
			var col: Color = GameTheme.SUB if a[r] == b[r] else (GameTheme.GOOD if (a[r] > b[r]) == (better > 0) else GameTheme.BAD)
			line += "[cell]%s[/cell]" % _c(str(a[r]) if a[r] == b[r] else "%d→%d" % [b[r], a[r]], col)
		return line
	for part: Array in [["最大の連続", "max_run", 1], ["最大の間隔（コマ）", "max_gap", -1]]:
		out += "[table=4]"
		for h in [part[0], "左", "中央", "右"]:
			out += "[cell]%s[/cell]" % _c(h, GameTheme.GOLD)
		for id: StringName in syms:
			var b := range(3).map(func(r: int) -> int: return ReelCompare.reel_metrics(s0[r].symbols, id, 18.0)[part[1]])
			var a := range(3).map(func(r: int) -> int: return ReelCompare.reel_metrics(s1[r].symbols, id, 18.0)[part[1]])
			out += "[cell]%s[/cell]" % _name(catalog, id) + row.call(b, a, part[2])
		out += "[/table]\n"
	out += _head("縦の 3 つ揃いになる停止位置") + "[table=4]"
	var any := false
	for id: StringName in syms:
		var b := sp0.map(func(d: Dictionary) -> int: return (d.get(id, PackedInt32Array()) as PackedInt32Array).size())
		var a := sp1.map(func(d: Dictionary) -> int: return (d.get(id, PackedInt32Array()) as PackedInt32Array).size())
		if b.max() + a.max() > 0:
			any = true
			out += "[cell]%s[/cell]" % _name(catalog, id) + row.call(b, a, 1)
	out += "[/table]\n" + ("" if any else _c("まだない", GameTheme.SUB) + "\n")
	out += _head("横・斜めの揃いやすさ（試算）") + "[table=4]"
	var in0 := HitRateSim.make_input(before, ctx)
	var in1 := HitRateSim.make_input(after, ctx)
	for id: StringName in syms.slice(0, 5):
		var prof := HitRateSim.profile(id, rules.aim_error_mk)
		out += _row("%sを狙う" % _name(catalog, id), _pct(HitRateSim.run(in0, prof).roles.get(id, 0.0)), _pct(HitRateSim.run(in1, prof).roles.get(id, 0.0)), 1, "%.1f%%")
	out += _row("何か揃う（適当）", _pct(HitRateSim.run(in0, HitRateSim.profile()).any), _pct(HitRateSim.run(in1, HitRateSim.profile()).any), 1, "%.1f%%")
	return out + "[/table]\n" + _c("目押しの正確さで変わる目安で、確定した確率ではない。", GameTheme.SUB) + "\n"


## 何も選んでいないとき: リールごとの絵柄の枚数。
static func _counts(game: SlotGame, catalog: ReelCatalog, strips: Array[ReelStrip]) -> String:
	var all := 0
	for strip in strips:
		all += strip.length()
	var out := _head("絵柄の枚数と割合") + "[table=6]" + "[cell][/cell]"
	for h in ["左", "中央", "右", "計", "割合"]:
		out += "[cell]%s[/cell]" % _c(h, GameTheme.SUB)
	for s in SymbolMarkInfo.available(strips, load("res://data/symbol_set.tres"), game.rules.blank_symbol):
		var total := 0
		out += "[cell]%s[/cell]" % catalog.get_symbol(s).display_name
		for strip in strips:
			var n := strip.symbols.count(s)
			total += n
			out += "[cell]%d[/cell]" % n
		out += "[cell][b]%d[/b][/cell][cell]%s[/cell]" % [total, _c("%.0f%%" % (total * 100.0 / maxi(all, 1)), GameTheme.SUB)]
	out += "[/table]\n" + _c("割合は枚数だけの値。そろう確率は、目押しと並びで決まる。", GameTheme.SUB) + "\n"
	return out


static func _pct(v: float) -> float:
	return v * 100.0


static func _head(text: String) -> String:
	return "[font_size=20][color=#%s][b]%s[/b][/color][/font_size]\n" % [GameTheme.GOLD.to_html(false), text]


static func _c(text: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), text]


## 1 行: 名前・前・矢印・後。better: 1 = 大きいほど良い、-1 = 小さいほど良い、0 = どちらでもない。
static func _row(label: String, b: Variant, a: Variant, better: int, fmt: String) -> String:
	var tb := fmt % b
	var ta := fmt % a
	var col := GameTheme.TEXT
	if tb != ta and better != 0:
		col = GameTheme.GOOD if (float(a) > float(b)) == (better > 0) else GameTheme.BAD
	if tb == ta:
		return "[cell]%s[/cell][cell][/cell][cell][/cell][cell]%s[/cell]" % [_c(label, GameTheme.SUB), _c(ta, GameTheme.SUB)]
	return "[cell]%s[/cell][cell]%s[/cell][cell]→[/cell][cell]%s[/cell]" % [label, tb, _c("[b]%s[/b]" % ta, col)]
