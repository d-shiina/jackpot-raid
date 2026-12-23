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
