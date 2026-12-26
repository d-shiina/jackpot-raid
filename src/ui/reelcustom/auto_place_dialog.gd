class_name AutoPlaceDialog
extends Control
## 手に入れた絵柄の置き方を 1 回で決める窓。おまかせ・均等 / 連続配置 / 手動配置から選び、置く前と後を見比べて決める。
## 場所は AutoPlacer、理由と試算は PlacementAdvisor、確定は ReelEditSession が受け持つ。ここは並べて見せるだけ。
## 前回の置き方を覚えていて、はじめから選んである（そのままでよければ Enter 1 回で終わる）。

## result: &"committed" / &"cancelled" / &"manual"（リールの画面で自分で置く）
signal closed(result: StringName)

const PATH := "user://reel_place.cfg"
const NOTES := {&"even": "同じ絵柄から離して入れる", &"cluster": "同じ絵柄の隣へ入れて、縦の 3 つ揃いを狙う", &"manual": "3 本のリールを見ながら、自分で場所を選ぶ"}

## 真を返す間はキーを受けない（設定メニューが上に出ているとき）。
var blocked: Callable = func() -> bool: return false
var mode: StringName = AutoPlacer.EVEN
## 置き方ごとの内容（PlacementAdvisor.evaluate の結果）。{ even, cluster }
var plans: Dictionary = {}

var _game: SlotGame
var _offer: Dictionary = {}
var _session: ReelEditSession
var _advisor: PlacementAdvisor
var _service := HitRateService.new()
var _places: Dictionary = {}
var _try: Dictionary = {}
var _want := false
var _give_up := false
var _error := ""

var _title: Label
var _sub: Label
var _tile_box: HBoxContainer
var _cards: VBoxContainer
var _reels: Array[MiniReel] = []
var _heads: Array[Label] = []
var _table: RichTextLabel
var _note: Label
var _ok: FantasyButton
var _by_mode: Dictionary = {}


static func last_mode() -> StringName:
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	var m := StringName(cfg.get_value("place", "mode", AutoPlacer.EVEN))
	return m if m in AutoPlacer.MODES else AutoPlacer.EVEN


static func remember(m: StringName) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("place", "mode", String(m))
	cfg.save(PATH)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(GameTheme.BG, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := OrnamentPanel.make(&"panel", Vector2(40, 28))
	add_child(panel)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -820
	panel.offset_right = 820
	panel.offset_top = -470
	panel.offset_bottom = 470
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 16)
	panel.add_child(root)
	_tile_box = HBoxContainer.new()
	_tile_box.add_theme_constant_override("separation", 20)
	root.add_child(_tile_box)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 34)
	root.add_child(row)
	_cards = VBoxContainer.new()
	_cards.custom_minimum_size.x = 520
	_cards.add_theme_constant_override("separation", 12)
	row.add_child(_cards)
	var strips := HBoxContainer.new()
	strips.add_theme_constant_override("separation", 26)
	row.add_child(strips)
	for r in 3:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		strips.add_child(col)
		var h := GameTheme.label("", &"note", GameTheme.HILITE)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(h)
		_heads.append(h)
		var v := MiniReel.new()
		v.custom_minimum_size = Vector2(104, 0)
		v.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(v)
		_reels.append(v)
	_table = RichTextLabel.new()
	_table.bbcode_enabled = true
	_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_table.add_theme_font_override("normal_font", GameTheme.sans())
	_table.add_theme_font_override("bold_font", GameTheme.sans(true))
	_table.add_theme_font_size_override("normal_font_size", GameTheme.SIZE_NOTE)
	_table.add_theme_font_size_override("bold_font_size", GameTheme.SIZE_NOTE)
	_table.add_theme_color_override("default_color", GameTheme.TEXT)
	_table.add_theme_constant_override("table_h_separation", 12)
	_table.add_theme_constant_override("table_v_separation", 3)
	row.add_child(_table)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	root.add_child(bar)
	_note = GameTheme.label("", &"note", GameTheme.SUB)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.size_flags_vertical = Control.SIZE_FILL
	bar.add_child(_note)
	var no := FantasyButton.make("置かずにやめる", cancel)
	no.focus_mode = Control.FOCUS_NONE
	bar.add_child(no)
	_ok = FantasyButton.make("この配置で決定", accept, true)
	_ok.focus_mode = Control.FOCUS_NONE
	_ok.custom_minimum_size.x = 240
	bar.add_child(_ok)


## offer: RunState.pending_reel_edit()（op が add のもの）。
func open(game: SlotGame, offer: Dictionary, run: RunState) -> bool:
	if visible and offer == _offer and game == _game:
		return true
	close()
	_game = game
	_offer = offer.duplicate()
	_session = ReelEditSession.open(game, _offer, run)
	if _session == null:
		return false
	_advisor = PlacementAdvisor.new(_session, _service)
	_advisor.begin_scan()
	_advisor._todo.clear()   # 全部の場所は調べず、2 つの置き方だけを比べる
	plans = {}
	for m: StringName in [AutoPlacer.EVEN, AutoPlacer.CLUSTER]:
		_places[m] = AutoPlacer.places(game, _session.draft(), _session.arg(), m)
		_try[m] = 0
		if not (_places[m] as Array).is_empty():
			var p: Dictionary = _places[m][0]
			plans[m] = _advisor.evaluate(_advisor.target_of(p.reel, p.at))
			_advisor.candidates.append(plans[m])
	mode = last_mode()
	_want = false
	_give_up = false
	_error = ""
	visible = true
	_build_head()
	set_mode(mode, true)
	return true


func close() -> void:
	if _session != null:
		_session.close()
		_session = null
	_advisor = null
	_service.finish()
	_places = {}
	plans = {}
	_try = {}
	visible = false


func _exit_tree() -> void:
	close()


func _build_head() -> void:
	for c in _tile_box.get_children():
		_tile_box.remove_child(c)
		c.queue_free()
	var def := _game.catalog.get_symbol(_session.arg())
	var tile := SymbolTile.make(_session.arg(), SymbolThumb.of(def.texture), 92.0)
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tile_box.add_child(tile)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	_tile_box.add_child(texts)
	_title = GameTheme.label("%s を 3 本のリールに入れる" % def.display_name, &"title", GameTheme.HILITE)
	texts.add_child(_title)
	_sub = GameTheme.label(def.description if def.description != "" else SymbolMarkInfo.effect_text(_game, _game.catalog.role_of(def.id)), &"body", GameTheme.TEXT)
	texts.add_child(_sub)


## 点の高いほうの置き方。試算がそろうまでは空。
func recommended() -> StringName:
	if _advisor == null or not _advisor.ready or plans.size() < 2:
		return &""
	return AutoPlacer.CLUSTER if plans[AutoPlacer.CLUSTER].score > plans[AutoPlacer.EVEN].score else AutoPlacer.EVEN


func set_mode(m: StringName, quiet: bool = false) -> void:
	mode = m
	_want = false
	_error = "" if m == AutoPlacer.MANUAL or plans.has(m) else "この置き方で入れられる場所がない（どのリールも上限）。"
	if not quiet:
		AudioManager.play(&"ui_select")
	_place()
	_refresh()


## 選んだ置き方を下書きに施す（検査を始めるため）。確定までは本物のリールは変わらない。
func _place() -> void:
	while _session.undo():
		pass
	if mode != AutoPlacer.MANUAL and plans.has(mode):
		var r := _session.place(plans[mode].target)
		if not r.ok:
			_error = r.error


func _refresh() -> void:
	for c in _cards.get_children():
		_cards.remove_child(c)
		c.queue_free()
	_by_mode.clear()
	var best := recommended()
	for i in AutoPlacer.MODES.size():
		var m: StringName = AutoPlacer.MODES[i]
		var on := m == mode
		var reasons: Array = [{"kind": &"plain", "text": NOTES[m]}]
		var place: String = AutoPlacer.NAMES[m] + ("　★おすすめ" if m == best else "")
		if plans.has(m):
			reasons = [{"kind": &"plain", "text": "%s（%s）" % [_where(plans[m]), NOTES[m]]}]
			reasons.append_array((plans[m].reasons as Array).slice(0, 1))
		var card := PlacementCard.make(i + 1, place, reasons, &"new" if m == best else &"plain", &"", on)
		card.custom_minimum_size.y = 108
		card.pressed.connect(func() -> void:
			if m == mode:
				accept()
			else:
				set_mode(m))
		_cards.add_child(card)
		_by_mode[m] = card
	if best != &"":
		var why := _why(best)
		if why != "":
			var l := GameTheme.label("%sをすすめる理由：%s" % [AutoPlacer.NAMES[best], why], &"note", GameTheme.TEXT)
			l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			l.custom_minimum_size.x = 200
			_cards.add_child(l)
	var c: Dictionary = plans.get(mode, {})
	var before := _session.before
	var after: ReelBuild = c.build if not c.is_empty() and c.ok else before
	var role := before.catalog.role_of(_session.arg())
	for r in 3:
		_reels[r].show_reel(after, r, role, _new_cell(before, after, r))
		var a := after.length(r)
		var b := before.length(r)
		_heads[r].text = "%s　%s コマ" % [["左", "中央", "右"][r], str(b) if a == b else "%d→%d" % [b, a]]
	_table.text = _text(c, before, after, role)


## そのリールで新しく入ったコマの番号（3 本まとめて入るので、選んだ場所のほかにもある）。無ければ -1。
static func _new_cell(before: ReelBuild, after: ReelBuild, reel: int) -> int:
	for i in after.length(reel):
		if before.find(after.cell_at(reel, i).instance_id).x < 0:
			return i
	return -1


## 下書きに施したあとは番号がずれるので、施す前のリールで場所の名前を作る。
func _where(c: Dictionary) -> String:
	var at := PlacementAdvisor.describe(_session.before, &"add", c.reel, c.slot)
	return at + "と、ほかの 2 本" if _session.editor.spreads(_session.arg()) else at


## すすめる置き方の、いちばん強い理由（もう一方の置き方には無いもの）。
func _why(best: StringName) -> String:
	var other: Dictionary = plans[AutoPlacer.EVEN if best == AutoPlacer.CLUSTER else AutoPlacer.CLUSTER]
	var had := (other.reasons as Array).map(func(r: Dictionary) -> String: return r.text)
	for r: Dictionary in plans[best].reasons:
		if r.kind in [&"new", &"boost", &"good"] and not had.has(r.text):
			return r.text
	for r: Dictionary in other.reasons:
		if r.kind in [&"lost", &"bad"]:
			return "もう一方では、%s" % r.text
	return ""


## 右の欄: 枚数・割合・連続と、横・縦のそろいやすさ。すべて実際の判定か、試算（HitRateSim）の値。
func _text(c: Dictionary, before: ReelBuild, after: ReelBuild, role: StringName) -> String:
	var name := before.catalog.get_symbol(role).display_name
	var out := ReelCompareText._head("%sの数（前 → 後）" % name) + "[table=4]"
	var sum := [0, 0, 0, 0]
	var run := [0, 0]
	for r in 3:
		var m0 := ReelCompare.reel_metrics(before.role_strips()[r].symbols, role, 18.0)
		var m1 := ReelCompare.reel_metrics(after.role_strips()[r].symbols, role, 18.0)
		out += ReelCompareText._row(["左リール", "中央リール", "右リール"][r], m0.count, m1.count, 1, "%d枚")
		sum[0] += m0.count
		sum[1] += m1.count
		sum[2] += m0.total
		sum[3] += m1.total
		run[0] = maxi(run[0], m0.max_run)
		run[1] = maxi(run[1], m1.max_run)
	out += ReelCompareText._row("全体の割合", sum[0] * 100.0 / sum[2], sum[1] * 100.0 / sum[3], 1, "%.1f%%")
	out += ReelCompareText._row("最大の連続", run[0], run[1], 1, "%d")
	out += ReelCompareText._row("全体のコマ数", sum[2], sum[3], 0, "%d")
	out += "[/table]\n"
	if c.is_empty():
		return out + ReelCompareText._c("\n決定を押すと、リールの画面で場所を選べる。", GameTheme.SUB)
	if not c.ok:
		return out + ReelCompareText._c(c.error, GameTheme.BAD)
	out += ReelCompareText._head("縦の 3 つ揃い（%s）" % ["左", "中央", "右"][c.reel])
	var b: int = (c.resonance.spots0.get(role, PackedInt32Array()) as PackedInt32Array).size()
	var a: int = (c.resonance.spots1.get(role, PackedInt32Array()) as PackedInt32Array).size()
	out += "[table=4]" + ReelCompareText._row("揃う停止位置", b, a, 1, "%dか所") + "[/table]\n"
	out += ReelCompareText._head("横・斜めの揃いやすさ（試算）")
	if (c.get("sim", []) as Array).is_empty() or (c.get("base_sim", []) as Array).is_empty():
		out += ReelCompareText._c("計算中…", GameTheme.SUB) + "\n"
	else:
		out += "[table=4]"
		out += ReelCompareText._row("%sを狙う" % name, c.base_sim[1].roles.get(role, 0.0) * 100.0, c.sim[1].roles.get(role, 0.0) * 100.0, 1, "%.1f%%")
		out += ReelCompareText._row("適当に押す", c.base_sim[0].roles.get(role, 0.0) * 100.0, c.sim[0].roles.get(role, 0.0) * 100.0, 1, "%.1f%%")
		out += ReelCompareText._row("何か揃う（適当）", c.base_sim[0].any * 100.0, c.sim[0].any * 100.0, 1, "%.1f%%") + "[/table]\n"
		out += ReelCompareText._c("目押しの正確さで変わる目安。確定した確率ではない（狙う＝中心より 0〜%d コマ早く押す想定）。" % (_advisor.rules.aim_error_mk * 2 / 1000), GameTheme.SUB)
	return out


func _process(_delta: float) -> void:
	if not visible or _session == null:
		return
	_service.poll()
	if not _advisor.ready and not plans.is_empty() and _advisor.simulate(false, 2):
		_refresh()
	var text := "この配置で決定"
	var ok := true
	if mode == AutoPlacer.MANUAL:
		text = "リールを開く"
	elif not plans.has(mode) or not plans[mode].ok:
		ok = false
	else:
		match _session.check_state():
			&"checking":
				text = "検査中…"
			&"bad":
				_next_place()
				return
			&"ok":
				if _want:
					_commit()
					return
	_ok.text = text
	_ok.disabled = not ok
	if _error != "":
		_say(_error, GameTheme.BAD)
	elif not _give_up:
		_say("1〜3　置き方　　　Enter　決定　　　Esc　置かずにやめる", GameTheme.SUB)


## ボーナス絵柄の揃い方を崩すなど、使えない配列になる場所だった。次に良い場所へ進む。
func _next_place() -> void:
	_try[mode] += 1
	if _try[mode] >= (_places[mode] as Array).size():
		_error = "この置き方で入れられる場所がない。手動で選んでほしい。"
		plans.erase(mode)
		_place()
		_refresh()
		return
	while _session.undo():
		pass
	var p: Dictionary = _places[mode][_try[mode]]
	_advisor.candidates.erase(plans[mode])
	plans[mode] = _advisor.evaluate(_advisor.target_of(p.reel, p.at))
	_advisor.candidates.append(plans[mode])
	_advisor.ready = false
	_place()
	_refresh()


## 決定。検査が終わっていなければ、終わりしだい確定する（押し直さなくてよい）。
func accept() -> void:
	if _session == null:
		return
	remember(mode)
	if mode == AutoPlacer.MANUAL:
		AudioManager.play(&"ui_open")
		close()
		closed.emit(&"manual")
		return
	if not plans.has(mode) or not plans[mode].ok:
		AudioManager.play(&"ui_cancel")
		return
	_want = true


func _commit() -> void:
	_want = false
	var r := _session.commit()
	if not r.ok:
		_error = r.error
		AudioManager.play(&"ui_cancel")
		return
	AudioManager.play(&"reel_set")
	close()
	closed.emit(&"committed")


func cancel() -> void:
	if not _give_up:
		_give_up = true
		AudioManager.play(&"ui_cancel")
		_say("もう一度押すと、この絵柄をあきらめる（報酬や代金は戻らない）。", GameTheme.BAD)
		return
	close()
	closed.emit(&"cancelled")


func _say(text: String, color: Color) -> void:
	if _note.text != text:
		_note.text = text
		_note.add_theme_color_override("font_color", color)


func _step(d: int) -> void:
	set_mode(AutoPlacer.MODES[posmod(AutoPlacer.MODES.find(mode) + d, AutoPlacer.MODES.size())])


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or blocked.call() or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match (event as InputEventKey).physical_keycode:
		KEY_1: set_mode(AutoPlacer.EVEN)
		KEY_2: set_mode(AutoPlacer.CLUSTER)
		KEY_3: set_mode(AutoPlacer.MANUAL)
		KEY_UP: _step(-1)
		KEY_DOWN, KEY_TAB: _step(1)
		KEY_ENTER, KEY_KP_ENTER: accept()
		KEY_BACKSPACE, KEY_ESCAPE: cancel()
		_: return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or blocked.call() or not (event is InputEventJoypadButton) or not event.pressed:
		return
	match (event as InputEventJoypadButton).button_index:
		JOY_BUTTON_DPAD_UP: _step(-1)
		JOY_BUTTON_DPAD_DOWN: _step(1)
		JOY_BUTTON_A: accept()
		JOY_BUTTON_B: cancel()
		_: return
	get_viewport().set_input_as_handled()
