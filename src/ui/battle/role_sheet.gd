class_name RoleSheet
extends Control
## 役のくわしい表（Y か、左の「役の一覧」を押して開く）。1 ライン・ALL PERFECT・縦・9 マスの効果と、同時にそろえたときの倍率。
## 見た目だけで、数字は RoleTable のもの。レバーを引くと閉じる。

const COLUMNS: Array[String] = ["役", "横・斜めに 3 つ", "刻印して全部 PERFECT", "縦に 3 つ（共鳴）", "9 マス全部"]
const WIDTHS: Array[float] = [310.0, 260.0, 300.0, 340.0, 270.0]
const ROW := 46.0

var atlas: SymbolAtlas
var symbol_set: SymbolSet

var _panel: OrnamentPanel
var _rows: VBoxContainer
var _notes: VBoxContainer


func setup(p_atlas: SymbolAtlas, p_set: SymbolSet) -> void:
	atlas = p_atlas
	symbol_set = p_set


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(GameTheme.BG, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = OrnamentPanel.make(&"panel", Vector2(36, 24), true)
	center.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	col.add_child(head)
	head.add_child(GameTheme.label("役の一覧", &"title", GameTheme.HILITE))
	var sub := GameTheme.label("次の回転でそろえたときの数字。レリック・装備・宝石・敵の弱点を含む", &"note", GameTheme.SUB)
	sub.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(sub)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 2)
	col.add_child(_rows)
	_notes = VBoxContainer.new()
	_notes.add_theme_constant_override("separation", 2)
	col.add_child(_notes)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 20)
	col.add_child(foot)
	var hint := GameTheme.label("Y / Esc / 外側をクリックで閉じる", &"note", GameTheme.SUB)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(hint)
	var b := FantasyButton.make("閉じる", close)
	b.focus_mode = Control.FOCUS_NONE
	foot.add_child(b)


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	_panel.appear()


func close() -> void:
	visible = false


func show_table(game: SlotGame) -> void:
	for box: Control in [_rows, _notes]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var head := Line.new()
	for i in COLUMNS.size():
		head.cells.append([COLUMNS[i], GameTheme.GOLD, 18])
	_rows.add_child(head)
	for s in RoleTable.roles(game):
		var row := RoleTable.line(game, s)
		var best := RoleTable.line(game, s, game.rules.aim_effect(0) + game.battle_mods.perfect_effect_add if not game.rules.is_bonus(s) else 100, true)
		var l := Line.new()
		l.sheet = self
		l.symbol = s
		l.cells = [[SpinAction.NAMES[s], GameTheme.TEXT, 22],
			[RoleTable.text(row), RoleListPanel.value_color(row) if not row.sealed else GameTheme.BAD, 24],
			[RoleTable.text(best), GameTheme.TEXT if best.value > row.value else GameTheme.SUB, 22],
			[RoleTable.resonance_text(game, s), GameTheme.TEXT, 20], [RoleTable.full_text(game, s), GameTheme.TEXT, 20]]
		_rows.add_child(l)
	var cfg := game.machine.config
	var multi := PackedStringArray()
	for n in range(2, cfg.multi_line_bonus.size() + 1):
		multi.append("%d ライン ×%d" % [n, cfg.line_bonus(n)])
	_note("同時にそろうと", "　".join(multi))
	var forms := PackedStringArray()
	for f in game.resonance_rules.formations:
		if not f.full:
			forms.append("%s +%d%%" % [f.description, f.percent - 100])
	_note("同じ絵柄の形で上乗せ", "　".join(forms))
	var extra := PackedStringArray(["雷は盤面に見えている数だけ強くなる",
		"ドクロは自分も %d 受ける" % maxi(game.rules.skull_self_damage + game.battle.skull_self_add, 0), "ワイルドは通常の絵柄の代わりになる"])
	_note("そのほか", "　".join(extra))
	_note("", "紺の三角・紅の環・虹の環 は、内部で当たっているときだけそろう。紅の環 で RUSH、虹の環 で上位 RUSH に入る。強化・進化したコマがあると、さらに強くなる")


func _note(title: String, body: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	if title != "":
		h.add_child(GameTheme.label(title, &"note", GameTheme.GOLD))
	h.add_child(GameTheme.label(body, &"note", GameTheme.TEXT))
	_notes.add_child(h)


func _gui_input(event: InputEvent) -> void:
	# 表の外側をクリックしたら閉じる
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _panel.get_global_rect().has_point((event as InputEventMouseButton).global_position):
			close()
			accept_event()


## 表の 1 行。symbol が無ければ見出し。
class Line extends Control:
	var sheet: RoleSheet
	var symbol: StringName = &""
	var cells := []   # [文, 色, 大きさ]

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var w := 0.0
		for x in WIDTHS:
			w += x
		custom_minimum_size = Vector2(w, ROW if symbol != &"" else 30.0)

	func _draw() -> void:
		var sans := GameTheme.sans(true)
		var x := 0.0
		draw_line(Vector2(0, size.y), size, Color(GameTheme.GOLD, 0.22 if symbol != &"" else 0.6), 1.0)
		for i in cells.size():
			var at := x + 6.0
			if i == 0 and symbol != &"":
				for k in 3:
					StockPanel.draw_symbol(self, sheet.atlas, sheet.symbol_set, symbol, Rect2(at + k * 42.0, (size.y - 38.0) * 0.5, 38.0, 38.0))
				at += 138.0
			var c: Array = cells[i]
			draw_string(sans, Vector2(at, size.y * 0.5 + c[2] * 0.36), c[0], HORIZONTAL_ALIGNMENT_LEFT, -1, OrnateDraw.fit(sans, c[0], c[2], x + WIDTHS[i] - at - 8.0), c[1])
			x += WIDTHS[i]
