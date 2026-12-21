class_name BattleHud
extends Control
## 戦闘の 2D 表示（敵の HP と次の行動、自分の HP・ブロック・倍率、ターン結果、勝敗）。
## SlotGame の結果を受け取って見せるだけで、ゲームの状態は変えない。

signal restart_requested

const PORTRAIT := "res://assets/art/portraits/player_01.png"
const INK := Color(0.23, 0.18, 0.14)
const IVORY := Color(0.97, 0.94, 0.86, 0.92)
const GOLD := Color(0.72, 0.58, 0.30)
## 戦闘ログの幅と、残しておくターン数。
const LOG_WIDTH := 440.0
const LOG_KEEP := 3
const SYMBOL_NAMES := {
	&"sword": "剣", &"shield": "盾", &"heart": "ハート", &"bolt": "雷", &"skull": "ドクロ",
	&"gem": "宝石", &"seven": "赤7", &"wild": "ワイルド",
}

var _enemy_name: Label
var _enemy_bar: ProgressBar
var _enemy_text: Label
var _intent: Label
var _player_bar: ProgressBar
var _player_text: Label
var _status: Label
var _log_box: VBoxContainer
var _over: PanelContainer
var _over_title: Label
var _over_sub: Label
var _grade_layer: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# ---- 敵（上） ----
	var top := _panel()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.position.y = 18
	add_child(top)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	top.add_child(tv)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	tv.add_child(row)
	_enemy_name = _label("", 26)
	row.add_child(_enemy_name)
	_enemy_bar = _bar(Color(0.80, 0.33, 0.27), 560)
	row.add_child(_enemy_bar)
	_enemy_text = _label("", 22)
	_enemy_text.custom_minimum_size.x = 110
	row.add_child(_enemy_text)
	_intent = _label("", 20)
	_intent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(_intent)
	# ---- 自分（左下） ----
	var bottom := _panel()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.position = Vector2(24, -24)
	add_child(bottom)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 14)
	bottom.add_child(bh)
	if ResourceLoader.exists(PORTRAIT):
		var pic := TextureRect.new()
		pic.texture = load(PORTRAIT)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(120, 120)
		bh.add_child(pic)
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_theme_constant_override("separation", 6)
	bh.add_child(bv)
	_player_text = _label("", 24)
	bv.add_child(_player_text)
	_player_bar = _bar(Color(0.45, 0.78, 0.68), 300)
	bv.add_child(_player_bar)
	_status = _label("", 20)
	bv.add_child(_status)
	# ---- 戦闘ログ（右側。ボスの顔に重ねない） ----
	var log_panel := _panel()
	# 右上に置く。右の中段はレバーの玉が来るので空けておく。
	log_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	log_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	log_panel.grow_vertical = Control.GROW_DIRECTION_END
	log_panel.position.x = -24
	log_panel.position.y = 24
	log_panel.custom_minimum_size = Vector2(LOG_WIDTH, 0)
	add_child(log_panel)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	log_panel.add_child(lv)
	var log_title := _label("戦闘ログ", 20)
	log_title.add_theme_color_override("font_color", GOLD.darkened(0.25))
	lv.add_child(log_title)
	_log_box = VBoxContainer.new()
	_log_box.add_theme_constant_override("separation", 10)
	lv.add_child(_log_box)
	_add_log_entry("", PackedStringArray(["レバーを引いて始めよう"]))
	_grade_layer = Control.new()
	_grade_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_grade_layer)
	# ---- 勝敗 ----
	_over = _panel()
	_over.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_over.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_over.grow_vertical = Control.GROW_DIRECTION_BOTH
	_over.mouse_filter = Control.MOUSE_FILTER_STOP
	_over.visible = false
	add_child(_over)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 14)
	_over.add_child(ov)
	_over_title = _label("", 64)
	_over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov.add_child(_over_title)
	_over_sub = _label("", 24)
	_over_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov.add_child(_over_sub)
	var again := Button.new()
	again.text = "もう一度（R）"
	again.add_theme_font_size_override("font_size", 28)
	again.focus_mode = Control.FOCUS_NONE
	again.pressed.connect(func() -> void: restart_requested.emit())
	ov.add_child(again)


## 戦闘の状態をそのまま表示へ反映する。
## hold_player が真なら、プレイヤー側（HP・状態）の表示は更新しない（敵の攻撃が届く瞬間まで待たせるとき）。
func sync(battle: Battle, hold_player: bool = false) -> void:
	var r := battle.rules
	_enemy_name.text = r.enemy_name
	_enemy_bar.max_value = r.enemy_max_hp
	_tween_bar(_enemy_bar, battle.enemy_hp)
	_enemy_text.text = "%d / %d" % [battle.enemy_hp, r.enemy_max_hp]
	var intent := battle.enemy_intent()
	var guard := "　ブロック %d" % battle.enemy_block if battle.enemy_block > 0 else ""
	match intent.kind:
		&"attack": _intent.text = "次の行動：攻撃 %d%s" % [intent.value, guard]
		&"guard": _intent.text = "次の行動：守りを固める（ブロック %d）%s" % [intent.value, guard]
		_: _intent.text = guard
	if hold_player:
		return
	_player_bar.max_value = r.player_max_hp
	_tween_bar(_player_bar, battle.player_hp)
	_player_text.text = "HP %d / %d" % [battle.player_hp, r.player_max_hp]
	var parts := PackedStringArray()
	if battle.player_block > 0:
		parts.append("ブロック %d" % battle.player_block)
	parts.append("与ダメージ %d%%" % battle.damage_percent())
	_status.text = "　".join(parts)
	match battle.outcome:
		Battle.Outcome.WIN: _show_over("勝利", "%d ターンで %s を倒した" % [battle.turn, r.enemy_name])
		Battle.Outcome.LOSE: _show_over("敗北", "%d ターン目に力尽きた" % battle.turn)
		_: _over.visible = false


## ターンの結果を数行の文にして、右側の戦闘ログへ足す。
func show_result(result: Dictionary, turn: int) -> void:
	var lines := PackedStringArray()
	var wins: Array = result.wins
	if wins.is_empty():
		lines.append("ハズレ")
	else:
		var names := PackedStringArray()
		for w: Dictionary in wins:
			names.append(SYMBOL_NAMES.get(w.symbol, String(w.symbol)))
		var head := "・".join(names)
		if wins.size() > 1:
			head += "　%dライン同時 ×%d" % [wins.size(), result.line_bonus]
		head += "　%s ×%.1f" % [result.grade_name, result.grade_percent / 100.0]
		lines.append(head)
		var detail := PackedStringArray()
		var dmg := 0
		var block := 0
		var heal := 0
		var gem := 0
		var self_dmg := 0
		for e: Dictionary in result.player_events:
			match e.type:
				&"damage_enemy": dmg += e.amount
				&"block": block += e.amount
				&"heal": heal += e.amount
				&"gem": gem += e.amount
				&"damage_player": self_dmg += e.amount
		if dmg > 0: detail.append("%d ダメージ" % dmg)
		if block > 0: detail.append("ブロック +%d" % block)
		if heal > 0: detail.append("回復 +%d" % heal)
		if gem > 0: detail.append("倍率 +%d段階" % gem)
		if self_dmg > 0: detail.append("反動 %d" % self_dmg)
		if not detail.is_empty():
			lines.append("　".join(detail))
	if result.jackpot:
		lines.insert(0, "★ 大当たり ★")
	for e: Dictionary in result.enemy_events:
		match e.type:
			&"damage_player":
				lines.append("敵の攻撃：%d ダメージ%s" % [e.amount, "（%d ブロック）" % e.blocked if e.blocked > 0 else ""])
			&"enemy_block":
				lines.append("敵は守りを固めた")
	_add_log_entry("ターン %d" % turn, lines)


## 戦闘ログを空にする（やり直したとき）。
func clear_log() -> void:
	for c in _log_box.get_children():
		_log_box.remove_child(c)
		c.queue_free()
	_add_log_entry("", PackedStringArray(["レバーを引いて始めよう"]))


func _add_log_entry(head: String, lines: PackedStringArray) -> void:
	# 最初の案内は、最初の結果が出たら消す
	for c in _log_box.get_children():
		if c.has_meta("hint"):
			_log_box.remove_child(c)
			c.queue_free()
	var entry := VBoxContainer.new()
	entry.add_theme_constant_override("separation", 2)
	if head == "":
		entry.set_meta("hint", true)
	else:
		var h := _label(head, 18)
		h.add_theme_color_override("font_color", GOLD.darkened(0.25))
		entry.add_child(h)
	for line in lines:
		var l := _label(line, 20)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = LOG_WIDTH - 28.0
		entry.add_child(l)
	_log_box.add_child(entry)
	while _log_box.get_child_count() > LOG_KEEP:
		var old := _log_box.get_child(0)
		_log_box.remove_child(old)
		old.queue_free()
	# 古いターンは薄くする
	var n := _log_box.get_child_count()
	for i in n:
		(_log_box.get_child(i) as Control).modulate.a = 1.0 if i == n - 1 else 0.55


## リールの上に目押しの評価を出す。at は画面座標。
func show_grade(at: Vector2, grade: String) -> void:
	var colors := {"PERFECT": Color(1.0, 0.85, 0.30), "GREAT": Color(0.55, 0.95, 0.85), "GOOD": Color(0.95, 0.95, 0.90), "MISS": Color(0.75, 0.70, 0.75)}
	var l := _label(grade, 34)
	l.add_theme_color_override("font_color", colors.get(grade, Color.WHITE))
	l.add_theme_color_override("font_outline_color", Color(0.20, 0.14, 0.10))
	l.add_theme_constant_override("outline_size", 10)
	_grade_layer.add_child(l)
	l.position = at - l.get_minimum_size() * 0.5
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 46.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.3).set_delay(0.6)
	tw.tween_callback(l.queue_free)


func _show_over(title: String, sub: String) -> void:
	_over_title.text = title
	_over_sub.text = sub
	_over.visible = true


func _tween_bar(bar: ProgressBar, value: int) -> void:
	if is_equal_approx(bar.value, value):
		return
	var tw := bar.create_tween()
	tw.tween_property(bar, "value", float(value), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = IVORY
	sb.border_color = GOLD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(14)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _bar(color: Color, width: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(width, 22)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.30, 0.25, 0.20, 0.55)
	bg.set_corner_radius_all(8)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(8)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b
