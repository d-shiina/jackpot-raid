class_name ReelEditScreen
extends Control
## リールカスタマイズの画面。左に「手に入れた絵柄とおすすめ」、中央に 3 本のリール、右に「変更前後の比較」、下に操作。
## 計算はすべて src/core/reelcustom と src/core/synergy。ここは並べて見せ、選ばれた場所を ReelEditSession に渡すだけ。
## 「変更を確定」を押すまで、本物のリールは変わらない。仕様: docs/REEL_CUSTOMIZATION.md

## result: &"committed" / &"cancelled" / &"back"（見るだけの表示を閉じた）
signal closed(result: StringName)

const KOMA := [44.0, 74.0, 104.0, 140.0]
const OP_TEXT := {
	&"add": ["絵柄を追加", "入れる場所を選ぶ"], &"remove": ["コマを取り除く", "取り除くコマを選ぶ"], &"upgrade": ["コマを強化", "強化するコマを選ぶ"],
	&"enchant": ["刻印を付ける", "刻印を付けるコマを選ぶ"], &"convert": ["絵柄を変える", "変えるコマを選ぶ"], &"duplicate": ["コマを複製", "複製するコマを選ぶ（すぐ上に入る）"],
	&"align": ["整列", "同じ絵柄を集めるコマを選ぶ"], &"transplant": ["移植", "移すコマを選ぶ → 別のリールの入れる場所を選ぶ"],
	&"engrave": ["共鳴刻印", "3 つ並んだ絵柄の、まん中を選ぶ"], &"gild": ["黄金化", "黄金にするコマを選ぶ"],
	&"evolve": ["進化", "進化させるコマを選ぶ（近い同じ絵柄もいっしょに変わる）"],
	&"arrange": ["リール調整", "コマをドラッグして入れ替える。自動の並べ替えもできる"],
	&"free": ["自由編集（デバッグ）", "絵柄を選んで置く。コマのドラッグで交換"], &"view": ["いまのリール", "並びと、発動中のシナジー"],
}
const MODES: Array[StringName] = [&"best", &"cluster", &"even", &"manual"]
const MODE_NAMES := {&"best": "おすすめ", &"cluster": "集中", &"even": "均等", &"manual": "手動"}
const MODE_NOTES := {&"best": "シナジー・成立率・相性から 3 か所", &"cluster": "同じ絵柄が続く場所", &"even": "出現の間隔がそろう場所", &"manual": "リールの好きな場所を選ぶ"}
const HINT_EDIT := "← →　リール　　↑ ↓　場所　　1〜3　候補　　Enter　配置・確定　　Z / Y　戻す・やり直す　　C　図鑑　　T　試し打ち　　ホイール　送る　　Ctrl＋ホイール　拡大縮小　　Esc　やめる"
const HINT_VIEW := "↑ ↓ / ホイール　送る　　Ctrl＋ホイール　拡大縮小　　C　図鑑　　T　試し打ち　　Esc　戻る"
const HINT_ARRANGE := "ドラッグ　入れ替え　　E　均等にならす　　R　続けて並べる　　Z / Y　戻す・やり直す　　Enter　確定　　T　試し打ち　　ホイール　送る　　Esc　やめる"
const PALETTE: Array[StringName] = [&"sword", &"bolt", &"shield", &"heart", &"gem", &"skull", &"wild"]

var game: SlotGame
var run: RunState
var session: ReelEditSession
var marking: SymbolMarking
## 真を返す間はキーを受けない（設定メニューが上に出ているとき）。
var blocked: Callable = func() -> bool: return false

var views: Array[ReelStripView] = []
var burst: SynergyBurst
var codex: SynergyCodex
var trial: TrialPanel
var mode: StringName = &"best"
var suggestions: Array[Dictionary] = []

var _service := HitRateService.new()
var _advisor: PlacementAdvisor
var _offer: Dictionary = {}
var _hover: Dictionary = {}
var _pinned: Dictionary = {}
## 移植で抜いたコマ { from_reel, from_index }（まだ入れる場所を選んでいない）。
var _origin: Dictionary = {}
var _placed: Dictionary = {}      # 下書きに置いた内容（比較の表示用）
var _placed_list: Array[Dictionary] = []
var _placed_from: ReelBuild          # 直前に施す前の下書き
var _marked := false
var _goal: StringName = &""
var _zoom := 2
var _give_up := false
var _shown_key := ""
var _was_outside := false
var _state: Dictionary = {}

var _title: Label
var _sub: Label
var _gold: StatDisplay
var _ops: StatDisplay
var _left: VBoxContainer
var _symbol_box: OrnamentPanel
var _related: VBoxContainer
var _tabs: HBoxContainer
var _cards: VBoxContainer
var _right: RichTextLabel
var _note: Label
var _buttons: Dictionary = {}
var _headers: Array[Label] = []
var _legend: ReelLegend
var _diorama: Diorama3D
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_diorama = Diorama3D.new()
	add_child(_diorama)
	var dim := ColorRect.new()
	dim.color = Color(GameTheme.BG, 0.90)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_top()
	_build_left()
	_build_center()
	_build_right()
	_build_bottom()
	burst = SynergyBurst.new()
	add_child(burst)
	codex = SynergyCodex.new()
	codex.goal_chosen.connect(_set_goal)
	add_child(codex)
	trial = TrialPanel.new()
	add_child(trial)


# ---------------------------------------------------------------- 開く・閉じる

## offer: RunState.pending_reel_edit()。{ op: &"view" } なら見るだけ、{ op: &"free" } なら自由編集（デバッグ）。
func open(p_game: SlotGame, offer: Dictionary, p_run: RunState = null, p_marking: SymbolMarking = null, start_mode: StringName = &"best") -> bool:
	if visible and session != null and offer == _offer and p_game == game:
		return true
	close()
	game = p_game
	run = p_run
	marking = p_marking
	_offer = offer.duplicate()
	_was_outside = game.outside_battle
	if not is_viewing():
		if offer.op == &"free":
			game.outside_battle = true
		session = ReelEditSession.open(game, _offer, run)
		if session == null:
			game.outside_battle = _was_outside
			return false
		session.changed.connect(_on_draft_changed)
	mode = start_mode
	_goal = &""
	_give_up = false
	_placed_list.clear()
	_zoom = 2
	visible = true
	_diorama.show_theme(&"forge")
	_diorama.visible = true
	_note.text = ""
	_on_draft_changed()
	for v in views:
		v.set_zoom(KOMA[_zoom])
		v.scroll_to(3, true)
	# 成立しているシナジーがあれば、それが見える位置から始める
	for r in 3:
		for id: StringName in _state.reels[r]:
			views[r].scroll_to(_state.reels[r][id].cells[1], true)
			break
	_refresh_top()
	return true


func close() -> void:
	burst.stop()
	codex.visible = false
	trial.close()
	_advisor = null
	if session != null:
		session.close()
		if session.is_free():
			game.outside_battle = _was_outside
		session = null
	_service.finish()
	visible = false
	_diorama.visible = false


func _exit_tree() -> void:
	if session != null:
		session.close()
	_service.finish()


func is_viewing() -> bool:
	return StringName(_offer.get("op", &"view")) == &"view"


func build() -> ReelBuild:
	return session.draft() if session != null else game.build


# ---------------------------------------------------------------- 組み立て

func _build_top() -> void:
	var left := VBoxContainer.new()
	left.position = Vector2(36, 18)
	left.add_theme_constant_override("separation", -2)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)
	_title = GameTheme.label("リールカスタマイズ", &"title", GameTheme.HILITE)
	left.add_child(_title)
	_sub = GameTheme.label("", &"note", GameTheme.TEXT)
	left.add_child(_sub)
	var right := HBoxContainer.new()
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.position = Vector2(-32, 24)
	right.add_theme_constant_override("separation", 12)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(right)
	_ops = StatDisplay.make_stat("reel", GameTheme.MANA)
	right.add_child(_ops)
	_gold = StatDisplay.make_stat("coin", GameTheme.HILITE)
	right.add_child(_gold)


func _build_left() -> void:
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", 12)
	add_child(_left)
	_left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_left.offset_left = 32
	_left.offset_right = 32 + 384
	_left.offset_top = 112
	_left.offset_bottom = -112
	_symbol_box = OrnamentPanel.make(&"chip", Vector2(18, 14))
	_left.add_child(_symbol_box)
	_related = VBoxContainer.new()
	_related.add_theme_constant_override("separation", 5)
	_left.add_child(_related)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	_left.add_child(_tabs)
	_cards = VBoxContainer.new()
	_cards.add_theme_constant_override("separation", 8)
	_left.add_child(_cards)


func _build_center() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 440
	row.offset_right = -440
	row.offset_top = 104
	row.offset_bottom = -148
	for r in 3:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 4)
		row.add_child(col)
		var h := GameTheme.label("", &"body", GameTheme.HILITE)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(h)
		_headers.append(h)
		var v := ReelStripView.new()
		v.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.target_hovered.connect(_on_hover.bind(r))
		v.target_pressed.connect(_on_pressed.bind(r))
		v.cell_swapped.connect(_on_swapped.bind(r))
		v.zoom_requested.connect(_change_zoom)
		col.add_child(v)
		views.append(v)
	_legend = ReelLegend.new()
	add_child(_legend)
	_legend.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_legend.offset_left = 440
	_legend.offset_right = -440
	_legend.offset_top = -142
	_legend.offset_bottom = -110


func _build_right() -> void:
	var panel := OrnamentPanel.make(&"chip", Vector2(18, 12))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -32 - 384
	panel.offset_right = -32
	panel.offset_top = 112
	panel.offset_bottom = -112
	_right = RichTextLabel.new()
	_right.bbcode_enabled = true
	_right.add_theme_font_override("normal_font", GameTheme.sans())
	_right.add_theme_font_override("bold_font", GameTheme.sans(true))
	_right.add_theme_font_size_override("normal_font_size", GameTheme.SIZE_NOTE)
	_right.add_theme_font_size_override("bold_font_size", GameTheme.SIZE_NOTE)
	_right.add_theme_color_override("default_color", GameTheme.TEXT)
	_right.add_theme_constant_override("line_separation", 1)
	_right.add_theme_constant_override("table_h_separation", 10)
	_right.add_theme_constant_override("table_v_separation", 1)
	panel.add_child(_right)


func _build_bottom() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 32
	bar.offset_right = -32
	bar.offset_top = -92
	bar.offset_bottom = -32
	bar.add_theme_constant_override("separation", 14)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	_button(bar, &"undo", "元に戻す", undo)
	_button(bar, &"redo", "やり直す", redo)
	_button(bar, &"codex", "シナジー図鑑", open_codex)
	_button(bar, &"trial", "試し打ち", open_trial)
	_note = GameTheme.label("", &"note", GameTheme.SUB)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.size_flags_vertical = Control.SIZE_FILL
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bar.add_child(_note)
	_button(bar, &"cancel", "キャンセル", cancel)
	_button(bar, &"confirm", "変更を確定", confirm, true)
	_hint = GameTheme.label("", &"note", GameTheme.SUB)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -29
	_hint.offset_bottom = -4


func _button(bar: Control, id: StringName, text: String, cb: Callable, primary: bool = false) -> void:
	var b := FantasyButton.make(text, cb, primary)
	b.custom_minimum_size = Vector2(150, 56)
	bar.add_child(b)
	b.focus_mode = Control.FOCUS_NONE   # 矢印キーは場所選びに使う
	_buttons[id] = b


# ---------------------------------------------------------------- 下書きが変わったとき

func _on_draft_changed() -> void:
	_origin = {}
	_hover = {}
	_pinned = {}
	suggestions = []
	_give_up = false
	_state = SynergyDetector.detect(build().role_strips(), game.synergies, game.rules.wild_symbol)
	while session != null and _placed_list.size() > session.editor.history.size():
		_placed_list.pop_back()
	_placed = _placed_list.back() if not _placed_list.is_empty() else {}
	for r in 3:
		var list: Array[Dictionary] = []
		for i in build().length(r):
			var c := build().cell_visual(r, i)
			var def := build().catalog.get_symbol(c.symbol_id)
			list.append({"texture": SymbolThumb.of(def.texture), "name": def.display_name, "upgrade": c.upgrade_level,
				"enchant": c.enchantment_id != &"", "locked": c.is_locked, "seal": c.seal > 0, "golden": c.golden, "stage": c.stage, "path": c.path, "glow": c.glow})
		views[r].set_cells(list)
		views[r].marks = {}
		views[r].target = -1
		views[r].fresh = -1
		views[r].can_swap = session != null and (session.is_free() or session.is_arranging())
		_headers[r].text = "%s　%d コマ" % [ReelBuildEditor.REEL_NAMES[r], build().length(r)]
	_start_scan()
	_refresh_goal()
	_refresh_top()
	_refresh_left()
	_refresh_links()
	_refresh_right()


func _start_scan() -> void:
	_advisor = null
	_marked = false
	if session == null or not session.can_place() or session.is_arranging():
		return
	_advisor = PlacementAdvisor.new(session, _service)
	if session.is_free():
		_advisor.op = _free_op()
		_advisor.arg = _offer.get("free_arg", &"bolt")
	elif _advisor.op == &"transplant":
		if _origin.is_empty():
			_advisor.op = &"take"
		else:
			_advisor.origin = _origin
			_advisor.arg = build().cell_at(_origin.from_reel, _origin.from_index).symbol_id
	_advisor.begin_scan()


func _free_op() -> StringName:
	return _offer.get("free_op", &"add")


func _op() -> StringName:
	return _advisor.op if _advisor != null else (_placed.get("op", &"") if not _placed.is_empty() else StringName(_offer.get("op", &"")))


func _process(delta: float) -> void:
	if not visible:
		return
	_service.poll()
	if _advisor != null:
		# 1 フレームに 4ms ほどだけ調べる。コマ落ちしている環境では、そのぶん多めに進める
		var batch := clampi(int(delta * 360.0), 6, 63)
		if _advisor.step_scan(batch) and not _marked:
			_marked = true
			_apply_marks()
		if _marked and suggestions.is_empty() and _advisor.simulate(false, batch):
			_on_simulated()
	_refresh_buttons()


func _apply_marks() -> void:
	var slots := _advisor.op in PlacementAdvisor.SLOT_OPS
	for v in views:
		v.slots = slots
		v.marks = {}
		v.ghost_kind = {&"add": &"add", &"transplant": &"add", &"remove": &"remove", &"take": &"remove", &"convert": &"replace"}.get(_advisor.op, &"mark")
		var def := build().catalog.get_symbol(_advisor.arg)
		v.ghost = SymbolThumb.of(def.texture) if def != null else null
	for c in _advisor.candidates:
		views[c.reel].marks[c.slot] = {"status": c.status, "status2": c.status2}
	_refresh_right()


func _on_simulated() -> void:
	suggestions = _advisor.suggest(mode if mode != &"manual" else &"best")
	_refresh_cards()
	if mode != &"manual" and not suggestions.is_empty() and _hover.is_empty() and _pinned.is_empty():
		pin(0)
	_refresh_right()


# ---------------------------------------------------------------- 選ぶ・置く

func focus_candidate() -> Dictionary:
	return _hover if not _hover.is_empty() else _pinned


func _on_hover(slot: int, reel: int) -> void:
	_hover = _advisor.find(reel, slot) if slot >= 0 and _advisor != null else {}
	if not _hover.is_empty():
		for r in 3:
			if r != reel:
				views[r].set_target(-1)
	else:
		_show_pinned()
	_refresh_links()
	_refresh_right()


func _show_pinned() -> void:
	for r in 3:
		views[r].set_target(_pinned.slot if not _pinned.is_empty() and _pinned.reel == r else -1)


func set_mode(m: StringName) -> void:
	mode = m
	AudioManager.play(&"ui_select")
	_pinned = {}
	_hover = {}
	_show_pinned()
	if _advisor != null and _advisor.ready:
		_on_simulated()
	_refresh_left()
	_refresh_links()
	_refresh_right()


## 候補 index を仮に置いて見せる（まだ配置しない）。
func pin(index: int) -> void:
	if index < 0 or index >= suggestions.size():
		return
	_pin(suggestions[index])


func _pin(c: Dictionary) -> void:
	_pinned = c
	_hover = {}
	views[c.reel].scroll_to(c.slot)
	_show_pinned()
	_refresh_cards()
	_refresh_links()
	_refresh_right()


func _on_pressed(slot: int, reel: int) -> void:
	if _advisor == null:
		return
	place(_advisor.find(reel, slot))


## 下書きに置く（まだ確定しない。元に戻せる）。
func place(c: Dictionary) -> bool:
	if c.is_empty() or session == null or _advisor == null:
		return false
	if not c.ok:
		AudioManager.play(&"ui_cancel")
		_say(c.error, GameTheme.BAD)
		return false
	if _advisor.op == &"take":
		_origin = {"from_reel": c.reel, "from_index": c.slot}
		AudioManager.play(&"ui_select")
		_say("%sを抜いた。別のリールの、入れる場所を選ぶ（「元に戻す」で選び直せる）。" % _advisor.place_text(c), GameTheme.TEXT)
		_restart_pick()
		return true
	# 試算がまだなら、その候補だけ先に済ませる（1 件 20ms ほど）
	if (c.sim as Array).is_empty():
		_advisor.simulate_one(c)
	c["changes"] = _advisor.changes_of(c)
	c["op"] = _advisor.op
	c["arg"] = _advisor.arg
	c["place"] = _advisor.place_text(c)
	c["base_state"] = _advisor.base_state()
	var o := _advisor.op
	_placed_list.append(c)
	_placed_from = build().copy()
	var r := session.place(c.target, o, _advisor.arg)
	if not r.ok:
		_placed_list.pop_back()
		_say(r.error, GameTheme.BAD)
		return false
	AudioManager.play(&"reel_set")
	_say("%sに配置した。「変更を確定」を押すまで元に戻せる。" % c.place if o in PlacementAdvisor.SLOT_OPS else "%sに施した。「変更を確定」を押すまで元に戻せる。" % c.place, GameTheme.TEXT)
	var v := views[c.reel]
	var at := _new_index(c)
	if at >= 0:
		v.set_fresh(at)
	_celebrate(c)
	return true


## 移植で、抜くコマを決めた・取り消したあとに、場所選びをやり直す。
func _restart_pick() -> void:
	_hover = {}
	_pinned = {}
	suggestions = []
	for v in views:
		v.marks = {}
		v.set_target(-1)
	_start_scan()
	_refresh_left()
	_refresh_links()
	_refresh_right()


func _cell_id(from: ReelBuild, c: Dictionary) -> int:
	return from.cell_at(c.reel, c.slot).instance_id


## 操作のあと、注目のコマの番号（取り除いたときは -1）。
func _new_index(c: Dictionary) -> int:
	match c.op:
		&"remove": return -1
		&"duplicate": return c.slot + 1
		&"align": return build().find(_cell_id(_placed_from, c)).y
	return c.slot


## 新しく成立した・重なったシナジーの演出。
func _celebrate(c: Dictionary) -> void:
	var items: Array[Dictionary] = []
	for id: StringName in c.diff.gained + c.diff.raised:
		var s := game.synergies.get_synergy(id)
		for r in 3:
			var found: Dictionary = c.state.reels[r].get(id, {})
			if found.is_empty() or r != c.reel:
				continue
			var v := views[r]
			v.scroll_to(found.cells[1])
			items.append({"radius": v.icon_size() * 0.52, "color": s.color, "name": s.display_name, "effect": s.effect_text(c.state.stacks[id]),
				"raised": c.diff.raised.has(id), "points": func() -> Array: return Array(found.cells).map(func(i: int) -> Vector2: return burst.get_global_transform_with_canvas().affine_inverse() * v.cell_point(i))})
	if not items.is_empty():
		burst.play(items)


func undo() -> void:
	burst.stop()
	if not _origin.is_empty():
		_origin = {}
		AudioManager.play(&"ui_cancel")
		_say("抜くコマを選び直す。", GameTheme.TEXT)
		_restart_pick()
		return
	if session != null and session.undo():
		AudioManager.play(&"ui_cancel")
		_say("元に戻した。", GameTheme.TEXT)


func redo() -> void:
	burst.stop()
	if session == null or not session.can_redo():
		return
	if session.is_arranging():
		session.redo()
		AudioManager.play(&"reel_set")
		return
	var h: Dictionary = session._redo.back()
	# 比較の表示を作り直すため、同じ場所の候補を評価してから進める
	var a := PlacementAdvisor.new(session, _service)
	a.op = h.op
	a.arg = StringName(h.get("symbol", h.get("enchant", &"")))
	if h.op == &"transplant":
		a.origin = {"from_reel": h.from_reel, "from_index": h.from_index}
		a.arg = build().cell_at(h.from_reel, h.from_index).symbol_id
	a.begin_scan()
	var c := a.evaluate(a.target_of(h.reel, h.at if h.op in PlacementAdvisor.SLOT_OPS else h.index))
	if c.ok:
		a.simulate_one(c)
		c.merge({"changes": a.changes_of(c), "op": a.op, "arg": a.arg, "place": a.place_text(c), "base_state": a.base_state()}, true)
	_placed_list.append(c)
	if session.redo():
		AudioManager.play(&"reel_set")
		_say("やり直した。", GameTheme.TEXT)
	else:
		_placed_list.pop_back()


func _on_swapped(from: int, to: int, reel: int) -> void:
	if session == null or not (session.is_free() or session.is_arranging()):
		return
	var r := session.place({"reel": reel, "index": from, "reel_b": reel, "index_b": to}, &"swap")
	AudioManager.play(&"reel_set" if r.ok else &"ui_cancel")
	_say("%d番と%d番を交換した。" % [from + 1, to + 1] if r.ok else r.error, GameTheme.TEXT if r.ok else GameTheme.BAD)


func confirm() -> void:
	if session == null:
		return
	burst.stop()
	var r := session.commit()
	if not r.ok:
		AudioManager.play(&"ui_cancel")
		_say(r.error, GameTheme.BAD)
		return
	AudioManager.play(&"reel_edit")
	_finish(&"committed")


func cancel() -> void:
	burst.stop()
	if is_viewing():
		_finish(&"back")
		return
	# 改造の品は、やめると報酬・代金ごと失われる（RunState の取り決め）。押し間違いを防ぐ
	if run != null and not session.is_free() and not _give_up:
		_give_up = true
		AudioManager.play(&"ui_cancel")
		_say("もう一度押すと、この改造をあきらめる（報酬や代金は戻らない）。", GameTheme.BAD)
		return
	_finish(&"cancelled")


func _finish(result: StringName) -> void:
	close()
	closed.emit(result)


func open_codex() -> void:
	AudioManager.play(&"ui_open")
	codex.open(SynergyProgress.list(build().role_strips(), game.synergies, _state), build().catalog, _goal, StringName(_offer.get("arg", &"")) if _offer.get("op") == &"add" else &"")


func open_trial() -> void:
	burst.stop()
	AudioManager.play(&"ui_open")
	trial.open(TrialPlay.create(game, build(), randi()), marking, _placed)


func _set_goal(id: StringName) -> void:
	_goal = id
	_refresh_goal()
	if id == &"":
		return
	var s := game.synergies.get_synergy(id)
	var places := SynergyProgress.goal_places(build().role_strips(), s)
	if places.is_empty():
		_say("「%s」は、もう 3 本すべてで成立している。" % s.display_name, GameTheme.TEXT)
		return
	_say("目標「%s」：緑の輪の場所に、輪の中の絵柄を入れると%s。" % [s.display_name, "成立する" if places[0].completes else "近づく"], GameTheme.MANA)
	# いまの絵柄で成立させられる場所があれば、そこを見せる
	for p in places:
		if _advisor != null and _advisor.op == &"add" and p.symbol == build().catalog.role_of(_advisor.arg):
			var c := _advisor.find(p.reel, p.at)
			if not c.is_empty() and c.ok:
				_pin(c)
				return
	views[places[0].reel].scroll_to(places[0].at)


func _refresh_goal() -> void:
	for v in views:
		v.goal_slots = {}
	if _goal == &"":
		_show_sight()
		return
	for p in SynergyProgress.goal_places(build().role_strips(), game.synergies.get_synergy(_goal)):
		views[p.reel].goal_slots[p.at] = SymbolThumb.of(build().catalog.get_symbol(p.symbol).texture)
		if views[p.reel].marks.is_empty():
			views[p.reel].slots = true


## 賢者の瞳: 同じ絵柄が 2 つ並ぶ場所に、共鳴を完成させる絵柄を輪で出す。
func _show_sight() -> void:
	if not game.battle_mods.resonance_sight:
		return
	for r in 3:
		var strip := build().role_strips()[r]
		var n := strip.length()
		for i in n:
			var role: StringName = strip.symbols[i]
			if role != strip.symbols[(i + 1) % n] or role == game.rules.blank_symbol or role == game.rules.wild_symbol or game.rules.is_bonus(role) \
					or int(build().role_counts(r).get(role, 0)) >= game.build_rules.max_same_symbol:
				continue
			if ResonanceJudge.vertical_at(strip, i, game.rules, game.resonance_rules) == &"" and ResonanceJudge.vertical_at(strip, i + 1, game.rules, game.resonance_rules) == &"":
				views[r].goal_slots[(i + 1) % n] = SymbolThumb.of(build().catalog.get_symbol(role).texture)
		if views[r].marks.is_empty():
			views[r].slots = true


# ---------------------------------------------------------------- 表示

func _say(text: String, color: Color) -> void:
	_note.text = text
	_note.add_theme_color_override("font_color", color)


func _refresh_top() -> void:
	var o: Array = OP_TEXT.get(StringName(_offer.get("op", &"view")), ["", ""])
	_sub.text = "%s　—　%s" % [_offer.get("label", o[0]), o[1]] if _offer.has("label") else "%s　—　%s" % o
	_gold.visible = run != null
	if run != null:
		_gold.set_text(str(run.gold))
	_legend.visible = session != null and not session.is_arranging()
	_hint.text = HINT_VIEW if session == null else (HINT_ARRANGE if session.is_arranging() else HINT_EDIT)
	if session != null and not session.can_place() and not session.is_arranging():
		_sub.text = "配置済み。試し打ちで確かめて、よければ「変更を確定」"
	_ops.visible = session != null
	if session != null:
		_ops.set_text("残り ∞" if session.remaining() < 0 else "残り %d 回" % session.remaining())


func _refresh_buttons() -> void:
	var editing := session != null
	for id: StringName in [&"undo", &"redo", &"confirm"]:
		(_buttons[id] as Control).visible = editing
	(_buttons[&"cancel"] as Button).text = "キャンセル" if editing else "戻る"
	if not editing:
		return
	(_buttons[&"undo"] as Button).disabled = not session.can_undo() and _origin.is_empty()
	(_buttons[&"redo"] as Button).disabled = not session.can_redo()
	var st: StringName = session.check_state() if session.is_changed() else &"none"
	(_buttons[&"confirm"] as Button).disabled = st != &"ok"
	(_buttons[&"confirm"] as Button).text = "検査中…" if st == &"checking" else "変更を確定"
	if session.is_arranging() and session.is_changed():
		var cost := session.arrange_cost()
		var short: bool = run != null and cost > run.gold
		if cost > 0 and st != &"checking":
			(_buttons[&"confirm"] as Button).text = "確定　%d ゴールド" % cost
		if short:
			(_buttons[&"confirm"] as Button).disabled = true
			_say("ゴールドが足りない。隣り合わせとシナジーを増やす代金は %d ゴールド。" % cost, GameTheme.BAD)
	if st == &"bad":
		_say("この配列は使えない：%s" % session.problems()[0], GameTheme.BAD)


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _refresh_left() -> void:
	_clear(_symbol_box)
	_clear(_related)
	_clear(_tabs)
	var op: StringName = _offer.get("op", &"view")
	var arg: StringName = _offer.get("free_arg", &"bolt") if op == &"free" else StringName(_offer.get("arg", &""))
	if not _origin.is_empty():
		arg = build().cell_at(_origin.from_reel, _origin.from_index).symbol_id
	var def := build().catalog.get_symbol(arg) if op in [&"add", &"convert", &"evolve", &"free"] or not _origin.is_empty() else null
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_symbol_box.add_child(row)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 0)
	if def != null:
		var tile := SymbolTile.make(arg, SymbolThumb.of(def.texture), 104.0)
		row.add_child(tile)
		texts.add_child(GameTheme.label(def.display_name, &"heading", GameTheme.HILITE))
		var role := build().catalog.role_of(arg)
		var text := SymbolMarkInfo.effect_text(game, role)
		if def.description != "":
			text = def.description + "\n" + text
		texts.add_child(_wrap(text, &"note"))
		if session != null and session.can_place() and op in [&"add", &"free"]:
			texts.add_child(_wrap("リールへドラッグしても置ける", &"note", GameTheme.SUB))
	else:
		var medal := IconMedal.new()
		medal.icon_name = "reel" if op == &"view" else "train"
		medal.custom_minimum_size = Vector2(84, 84)
		row.add_child(medal)
		texts.add_child(GameTheme.label(OP_TEXT.get(op, ["", ""])[0], &"body", GameTheme.HILITE))
		var ench: EnchantData = build().catalog.enchants.get(arg)
		texts.add_child(_wrap("%s：%s" % [ench.display_name, ench.description] if ench != null else
			("効果 +%d%%（1 コマにつき %d 段まで）" % [game.build_rules.upgrade_power_percent, game.build_rules.max_upgrade] if op == &"upgrade" else String(_offer.get("description", OP_TEXT.get(op, ["", ""])[1]))), &"note"))
	row.add_child(texts)
	if op == &"free":
		_related.add_child(_palette())
	# 関連シナジー（図鑑の並び: あと 1 枚を先に）
	_related.add_child(GameTheme.label("関連シナジー" if def != null else "シナジーの進み具合", &"note", GameTheme.GOLD))
	var shown := 0
	for r: Dictionary in SynergyProgress.list(build().role_strips(), game.synergies, _state):
		var s: SynergyData = r.data
		if def != null and not s.pattern.has(build().catalog.role_of(arg)):
			continue
		_related.add_child(SynergyRow.make(r, build().catalog, s.id == _goal, _set_goal.bind(s.id if s.id != _goal else &"")))
		shown += 1
		if shown >= (9 if session == null else (4 if def != null else 1)):   # コマを選ぶ操作は候補の文が長い
			break
	if shown == 0:
		_related.add_child(_wrap("この絵柄のシナジーはない。目押しと役の成立率で選ぶ。", &"note", GameTheme.SUB))
	_tabs.visible = session != null
	_cards.visible = session != null
	if session != null and session.is_arranging():
		_tabs.visible = false
		_arrange_buttons()
		return
	for m in MODES:
		var b := FantasyButton.make(MODE_NAMES[m], set_mode.bind(m), m == mode)
		_tabs.add_child(b)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 46)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 19)
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			var sb := b.get_theme_stylebox(st) as StyleBoxTexture
			sb.content_margin_left = 4
			sb.content_margin_right = 4
	_refresh_cards()


## 整備所: 自動の並べ替え。1 手ずつの入れ替えとして入るので、「元に戻す」で途中まで戻せる。
func _arrange_buttons() -> void:
	_clear(_cards)
	_cards.add_child(GameTheme.label("自動の並べ替え", &"note", GameTheme.GOLD))
	for m: StringName in [AutoPlacer.EVEN, AutoPlacer.CLUSTER]:
		var b := FantasyButton.make({&"even": "均等にならす", &"cluster": "続けて並べる"}[m], arrange.bind(m))
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = not session.can_place()
		b.custom_minimum_size = Vector2(0, 52)
		_cards.add_child(b)
		_cards.add_child(_wrap({&"even": "同じ絵柄の間隔をそろえる。どこで押しても揃いやすい", &"cluster": "同じ絵柄を隣へ集める。縦の 3 つ揃いを狙う"}[m], &"note", GameTheme.SUB))
	_cards.add_child(_wrap("ボーナス絵柄と共鳴刻印のコマは動かさず、いまある縦役とシナジーは減らさない。", &"note", GameTheme.SUB))
	_cards.add_child(_wrap("入れ替えは無料。同じ絵柄の隣り合わせか、シナジーが増えるときだけ、1 つにつき %d ゴールド。" % game.build_rules.workshop_bond_price, &"note", GameTheme.TEXT))


func arrange(m: StringName) -> void:
	if session == null or not session.is_arranging():
		return
	var n := session.auto_arrange(m)
	AudioManager.play(&"reel_set" if n > 0 else &"ui_cancel")
	_say("%d 回の入れ替えで並べ直した。「元に戻す」で 1 回ずつ戻せる。" % n if n > 0 else ("手持ちのゴールドでは、これ以上つなげられない（1 つ %d ゴールド）。" % game.build_rules.workshop_bond_price if m == AutoPlacer.CLUSTER and session.run != null and session.run.gold - session.arrange_cost() < game.build_rules.workshop_bond_price else "これ以上よくなる入れ替えは見つからない。"), GameTheme.TEXT)


func _palette() -> Control:
	var flow := HFlowContainer.new()
	for sym in PALETTE:
		var t := SymbolTile.make(sym, SymbolThumb.of(build().catalog.get_symbol(sym).texture), 44.0)
		t.pressed.connect(func() -> void:
			_offer["free_op"] = &"add"
			_offer["free_arg"] = sym
			_on_draft_changed())
		flow.add_child(t)
	var rm := FantasyButton.make("取り除く", func() -> void:
		_offer["free_op"] = &"remove"
		_on_draft_changed())
	flow.add_child(rm)
	rm.focus_mode = Control.FOCUS_NONE
	return flow


func _refresh_cards() -> void:
	_clear(_cards)
	if session == null:
		return
	if not session.can_place():
		if not _placed.is_empty():
			_cards.add_child(PlacementCard.make(0, _placed.place, _placed.reasons, _placed.status, _placed.status2, false))
		_cards.add_child(_wrap("別の場所にするなら「元に戻す」。", &"note", GameTheme.SUB))
		return
	_cards.add_child(_wrap(MODE_NOTES[mode], &"note", GameTheme.SUB))
	if mode == &"manual":
		return
	if suggestions.is_empty():
		_cards.add_child(_wrap("候補を調べています…", &"note", GameTheme.SUB))
		return
	for i in suggestions.size():
		var c := suggestions[i]
		var on: bool = not _pinned.is_empty() and _pinned.reel == c.reel and _pinned.slot == c.slot
		var card := PlacementCard.make(i + 1, _advisor.place_text(c), c.reasons, c.status, c.status2, on)
		card.pressed.connect(func() -> void:
			if on:
				place(c)
			else:
				AudioManager.play(&"ui_select")
				pin(i))
		_cards.add_child(card)


func _wrap(text: String, kind: StringName, color: Color = GameTheme.TEXT) -> Label:
	var l := GameTheme.label(text, kind, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 120
	return l


## シナジーの線。候補を見ている間は、成立後の姿（新しい線・消える線）を重ねる。
func _refresh_links() -> void:
	var c := focus_candidate()
	for r in 3:
		var out: Array[Dictionary] = []
		var now: Dictionary = _state.reels[r]
		if not c.is_empty() and c.ok and c.reel == r:
			var after: Dictionary = c.state.reels[r]
			for id: StringName in after:
				var kind: StringName = &"active"
				if c.diff.gained.has(id):
					kind = &"new"
				elif c.diff.raised.has(id) and not now.has(id):
					kind = &"boost"
				out.append(_link(id, _to_current(after[id].cells, c), kind))
			for id: StringName in now:
				if not after.has(id):
					out.append(_link(id, Array(now[id].cells), &"lost"))
			_resonance_links(out, r, c)
		else:
			_resonance_links(out, r, {})
			for id: StringName in now:
				var fresh_one: bool = not _placed.is_empty() and _placed.reel == r and (_placed.diff.gained.has(id) or _placed.diff.raised.has(id))
				out.append(_link(id, Array(now[id].cells), &"new" if fresh_one else &"active"))
		_assign_lanes(out)
		views[r].links = out


## 縦役の線。シナジーと同じ描き方で、名前は「剣の共鳴」。候補を見ている間は、成立後の姿と、失われるものを重ねる。
func _resonance_links(out: Array[Dictionary], reel: int, c: Dictionary) -> void:
	var strips := build().role_strips()
	var now := ResonanceReport.spots([strips[reel]] as Array[ReelStrip], game.rules, game.resonance_rules)[0]
	if c.is_empty():
		var placed: Array = _placed.resonance.diff.gained if not _placed.is_empty() and _placed.get("reel", -1) == reel and _placed.has("resonance") else []
		for x in ResonanceReport.runs(now, strips[reel].length()):
			out.append(_resonance_link(x.symbol, x.cells, &"new" if placed.has(x.symbol) else &"active"))
		return
	var after: Dictionary = c.resonance.spots1
	for x in ResonanceReport.runs(after, (c.build as ReelBuild).length(reel)):
		var kind: StringName = &"new" if c.resonance.diff.gained.has(x.symbol) else (&"boost" if c.resonance.diff.raised.has(x.symbol) else &"active")
		out.append(_resonance_link(x.symbol, _to_current(PackedInt32Array(x.cells), c), kind))
	for x in ResonanceReport.runs(now, strips[reel].length()):
		if c.resonance.diff.lost.has(x.symbol):
			out.append(_resonance_link(x.symbol, x.cells, &"lost"))


func _resonance_link(symbol: StringName, link_cells: Array, kind: StringName) -> Dictionary:
	var win: WinLineConfig = preload("res://data/win_line.tres")
	return {"cells": link_cells, "color": win.color_of(symbol).lerp(GameTheme.HILITE, 0.25), "name": build().catalog.get_symbol(symbol).display_name + "の共鳴", "kind": kind}


func _link(id: StringName, link_cells: Array, kind: StringName) -> Dictionary:
	var s := game.synergies.get_synergy(id)
	return {"cells": link_cells, "color": s.color, "name": s.display_name, "kind": kind}


## 施したあとの番号 → いまの番号（仮配置のコマは -1）。コマの個体で突き合わせる。
func _to_current(after: PackedInt32Array, c: Dictionary) -> Array:
	var o: StringName = _advisor.op if _advisor != null else &""
	var n := build().length(c.reel)
	var out := []
	for j in after:
		var at := build().find((c.build as ReelBuild).cell_at(c.reel, j).instance_id)
		out.append(at.y if at.x == c.reel else (-1 if o in PlacementAdvisor.SLOT_OPS else c.slot))
	if o == &"align" and out.any(func(x: int) -> bool: return posmod(x - out[0] + 2, n) > 4):
		return [c.slot]   # 離れたコマが集まる。長い線は引かず、集まる場所だけを示す
	return out


## 同じコマを通る線は、横にずらして重ならないようにする。
func _assign_lanes(list: Array[Dictionary]) -> void:
	for i in list.size():
		var used := {}
		for j in i:
			if list[j].cells.any(func(x: int) -> bool: return list[i].cells.has(x)):
				used[list[j].lane] = true
		var lane := 0
		while used.has(lane):
			lane += 1
		list[i]["lane"] = lane


func _refresh_right() -> void:
	if session != null and session.is_arranging():
		_right.text = ReelCompareText.make_arranged(session.before, build(), game, build().catalog, load("res://data/placement_rules.tres"))
		return
	var c := focus_candidate()
	if c.is_empty():
		c = _placed
	elif c.ok and _advisor != null:
		c["changes"] = _advisor.changes_of(c)
		c["place"] = _advisor.place_text(c)
		c["base_state"] = _advisor.base_state()
	_right.text = ReelCompareText.make(c, _state, game, build().catalog, load("res://data/placement_rules.tres"), build().role_strips())


# ---------------------------------------------------------------- 入力

func _change_zoom(step: int) -> void:
	_zoom = clampi(_zoom + step, 0, KOMA.size() - 1)
	for v in views:
		v.set_zoom(KOMA[_zoom] if _zoom > 0 else v.fit_height())


## 矢印キー: 選ぶ場所を動かす。
func move_cursor(dx: int, dy: int) -> void:
	if _advisor == null or not _marked:
		if dy != 0:
			for v in views:
				v.scroll_by(dy)
		return
	var c := focus_candidate()
	var reel: int = c.get("reel", 1)
	var slot: int = c.get("slot", 0)
	if not c.is_empty():
		var n := build().length(reel)
		var to := clampi(reel + dx, 0, 2)
		if to != reel:
			slot = slot % build().length(to)
			reel = to
		else:
			slot = posmod(slot + dy, n)
	var next := _advisor.find(reel, slot)
	if not next.is_empty():
		_pin(next)


func press_accept() -> void:
	var c := focus_candidate()
	if _advisor != null and not c.is_empty():
		place(c)
	elif session != null and session.is_changed() and not _buttons[&"confirm"].disabled:
		confirm()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or codex.visible or trial.visible or blocked.call() or not (event is InputEventKey) or not event.pressed:
		return
	var code: Key = (event as InputEventKey).physical_keycode
	var arrows := {KEY_LEFT: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0), KEY_UP: Vector2i(0, 1), KEY_DOWN: Vector2i(0, -1)}
	if arrows.has(code):
		move_cursor(arrows[code].x, arrows[code].y)
	elif event.echo:
		return
	else:
		match code:
			KEY_1, KEY_2, KEY_3: pin(code - KEY_1)
			KEY_ENTER, KEY_KP_ENTER: press_accept()
			KEY_Z:
				if event.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y: redo()
			KEY_E: arrange(AutoPlacer.EVEN)
			KEY_R: arrange(AutoPlacer.CLUSTER)
			KEY_C: open_codex()
			KEY_T: open_trial()
			KEY_TAB: set_mode(MODES[(MODES.find(mode) + 1) % MODES.size()])
			KEY_MINUS, KEY_KP_SUBTRACT: _change_zoom(-1)
			KEY_EQUAL, KEY_SEMICOLON, KEY_KP_ADD: _change_zoom(1)
			KEY_BACKSPACE, KEY_ESCAPE:
				if _origin.is_empty():
					cancel()
				else:
					undo()   # 抜くコマを選び直す
			_: return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or codex.visible or trial.visible or blocked.call() or not (event is InputEventJoypadButton) or not event.pressed:
		return
	match (event as InputEventJoypadButton).button_index:
		JOY_BUTTON_DPAD_LEFT: move_cursor(-1, 0)
		JOY_BUTTON_DPAD_RIGHT: move_cursor(1, 0)
		JOY_BUTTON_DPAD_UP: move_cursor(0, 1)
		JOY_BUTTON_DPAD_DOWN: move_cursor(0, -1)
		JOY_BUTTON_A: press_accept()
		JOY_BUTTON_B:
			if session != null and (session.can_undo() or not _origin.is_empty()):
				undo()
			else:
				cancel()
		JOY_BUTTON_X: open_trial()
		JOY_BUTTON_Y: open_codex()
		JOY_BUTTON_RIGHT_SHOULDER: set_mode(MODES[(MODES.find(mode) + 1) % MODES.size()])
		JOY_BUTTON_LEFT_SHOULDER: pin((maxi(suggestions.find(_pinned), -1) + 1) % maxi(suggestions.size(), 1))
		_: return
	get_viewport().set_input_as_handled()
