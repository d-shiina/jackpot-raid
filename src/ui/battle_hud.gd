class_name BattleHud
extends Control
## 戦闘の 2D 表示（敵の HP と次の行動、自分の HP・ブロック・倍率、ターン結果、勝敗）。
## SlotGame の結果を受け取って見せるだけで、ゲームの状態は変えない。

signal restart_requested
## 筐体の画面のときだけ見せるもの（刻印・魔力ゲージ・操作の説明）を出すか。
signal slot_only_changed(on: bool)
## 敵の表示が押された（その敵を狙いたい）。決めるのは SlotGame.set_target。
signal enemy_picked(index: int)

## 敵 i の頭の上が、いま画面のどこに見えるかを返す関数（見えなければ Vector2.INF）。
var plate_point: Callable

## ランの中の戦闘か。真なら、決着の表示（勝利・敗北とやり直し）は出さない（ランの画面が引き継ぐ）。
var run_mode := false

const ICONS := "res://assets/symbols/%s.png"
## 文字の色（明るい象牙色）と、その縁取り。パネルは暗い石板に金の縁。
const INK := Color(0.97, 0.94, 0.84)
const OUTLINE := Color(0.08, 0.07, 0.06)
const SLATE := Color(0.07, 0.10, 0.12, 0.80)
const GOLD := Color(0.86, 0.70, 0.36)
const ATTACK_COLOR := Color(0.86, 0.30, 0.24)
const GUARD_COLOR := Color(0.30, 0.52, 0.86)
## 戦闘ログの幅と、残しておくターン数。
## 筐体の画面で、左右の小さな表示が占める幅。
const TITLE_BOTTOM := 246.0   # 戦場で、技の名前が出る帯の下
const SIDE_PANELS := 340.0
const LOG_WIDTH := 400.0
const LOG_KEEP := 3
const SYMBOL_NAMES := {
	&"sword": "剣", &"shield": "盾", &"heart": "ハート", &"bolt": "雷", &"skull": "ドクロ",
	&"gem": "宝石", &"seven": "赤7", &"wild": "ワイルド",
}

var _enemy_name: Label
var _enemy_bar: HpBar
var _enemy_text: Label
var _intent: Label
var _intent_pill: PanelContainer
var _intent_icon: TextureRect
var _enemy_block: Label
var _block_pill: PanelContainer
var _block_text: Label
var _player_bar: HpBar
var _player_text: Label
var _status: Label
var _log_box: VBoxContainer
var _over: PanelContainer
var _over_title: Label
var _over_sub: Label
var _grade_layer: Control
var _top: Control
var _bottom: Control
var _views: Array[Dictionary] = []   # 敵ごとの表示用の写し（EnemyText.snapshot）
var _focus := 0                      # 上の大きな表示に出している敵
var _target := 0
var _single_note := ""               # 1 体だけのとき、予告に添える「受ける見込み」
var _battle_ref: Battle
var _break_bar: HpBar
var _break_holder: Control
var _break_text: Label
var _trait_pill: PanelContainer
var _trait_text: Label
var _state_row: HBoxContainer
var _plates: Array[EnemyPlate] = []
var _plate_layer: Control
var _info: EnemyInfoPanel
var _info_pin := false
var _info_hover := -1
var _fielding := false
var _log_panel: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# ---- 敵（上）: 名前、太い HP バー、その下に「次の行動」の札 ----
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.position.y = 14
	top.add_theme_constant_override("separation", 4)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top = top
	add_child(top)
	var nrow := HBoxContainer.new()
	nrow.alignment = BoxContainer.ALIGNMENT_CENTER
	nrow.add_theme_constant_override("separation", 18)
	nrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(nrow)
	_enemy_name = _label("", 34)
	_enemy_name.add_theme_font_override("font", GameTheme.serif())
	_enemy_name.add_theme_color_override("font_color", GOLD.lightened(0.25))
	nrow.add_child(_enemy_name)
	_enemy_text = _label("", 26)
	_enemy_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nrow.add_child(_enemy_text)
	var bar_holder := _bar_holder(Color(0.84, 0.26, 0.22), Vector2(600, 17))
	_enemy_bar = bar_holder.get_meta("front")
	top.add_child(bar_holder)
	# ブレイクゲージ: HP のすぐ下の細い帯
	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 10)
	brow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(brow)
	_break_text = _label("BREAK", 16)
	brow.add_child(_break_text)
	var bh := _bar_holder(Color(1.0, 0.70, 0.22), Vector2(430, 11))
	bh.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_break_bar = bh.get_meta("front")
	brow.add_child(bh)
	_break_holder = brow
	var irow := HBoxContainer.new()
	irow.alignment = BoxContainer.ALIGNMENT_CENTER
	irow.add_theme_constant_override("separation", 10)
	irow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(irow)
	_intent_pill = _pill(ATTACK_COLOR)
	irow.add_child(_intent_pill)
	var ih := HBoxContainer.new()
	ih.add_theme_constant_override("separation", 8)
	_intent_pill.add_child(ih)
	_intent_icon = _icon(&"sword", 34)
	ih.add_child(_intent_icon)
	_intent = _label("", 24)
	ih.add_child(_intent)
	var eb := _pill(GUARD_COLOR.darkened(0.25))
	irow.add_child(eb)
	_enemy_block = _label("", 22)
	eb.add_child(_enemy_block)
	_trait_pill = _pill(EnemyText.CHARGE.darkened(0.2))
	irow.add_child(_trait_pill)
	_trait_text = _label("", 20)
	_trait_pill.add_child(_trait_text)
	_state_row = HBoxContainer.new()
	_state_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_state_row.add_theme_constant_override("separation", 8)
	_state_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_state_row)
	# 上の表示にカーソルを合わせると説明を出す（押しても何も起きない。筐体の操作は通す）
	top.mouse_filter = Control.MOUSE_FILTER_PASS
	top.mouse_entered.connect(func() -> void: _hover_info(_focus, true))
	top.mouse_exited.connect(func() -> void: _hover_info(_focus, false))
	_plate_layer = Control.new()
	_plate_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_plate_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_plate_layer)
	_info = EnemyInfoPanel.new()
	_info.z_index = 20   # 魔力の輪より手前
	add_child(_info)
	# ---- 自分（左下）: 肖像と細い HP だけ。大きな板は敷かない ----
	var bottom := HBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.position = Vector2(26, -26)
	bottom.add_theme_constant_override("separation", 12)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom = bottom
	add_child(bottom)
	var pic_frame := PortraitFrame.new()
	pic_frame.custom_minimum_size = Vector2(108, 108)
	pic_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(pic_frame)
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_theme_constant_override("separation", 4)
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(bv)
	_player_text = _label("", 25)
	bv.add_child(_player_text)
	var pholder := _bar_holder(Color(0.36, 0.80, 0.60), Vector2(196, 17))
	pholder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_player_bar = pholder.get_meta("front")
	bv.add_child(pholder)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 8)
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bv.add_child(srow)
	_block_pill = _pill(GUARD_COLOR)
	srow.add_child(_block_pill)
	var bph := HBoxContainer.new()
	bph.add_theme_constant_override("separation", 4)
	_block_pill.add_child(bph)
	bph.add_child(_icon(&"shield", 22))
	_block_text = _label("", 20)
	bph.add_child(_block_text)
	_status = _label("", 18)
	_status.add_theme_color_override("font_color", GOLD.lightened(0.55))
	# 祭壇の金の線の上に来るので、小さい暗い札を敷いて読めるようにする
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.04, 0.09, 0.11, 0.86)
	plate.set_corner_radius_all(4)
	plate.content_margin_left = 8.0
	plate.content_margin_right = 8.0
	_status.add_theme_stylebox_override("normal", plate)
	srow.add_child(_status)
	# ---- 戦闘ログ（右側。ボスの顔に重ねない） ----
	var log_panel := _panel()
	log_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	log_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	log_panel.grow_vertical = Control.GROW_DIRECTION_END
	log_panel.position.x = -24
	log_panel.position.y = 330
	log_panel.custom_minimum_size = Vector2(LOG_WIDTH, 0)
	_log_panel = log_panel
	log_panel.visible = false
	add_child(log_panel)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	log_panel.add_child(lv)
	_log_box = VBoxContainer.new()
	_log_box.add_theme_constant_override("separation", 10)
	lv.add_child(_log_box)
	_add_log_entry("", PackedStringArray(["起動核を押して始めよう"]))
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
	_battle_ref = battle
	_views.clear()
	for u in battle.units:
		_views.append(EnemyText.snapshot(battle, u))
	_target = battle.target
	_single_note = ""
	if battle.units.size() == 1 and int(battle.enemy_intent().damage) > 0:
		# いまのブロックを引いたあとに受ける見込み
		var incoming: Dictionary = battle.preview_incoming()
		if int(incoming.blocked) > 0 or int(incoming.get("poison", 0)) > 0:
			_single_note = "　受ける見込み %d" % int(incoming.damage) if int(incoming.damage) > 0 else "　防ぎ切れる"
	_sync_plates()
	focus_enemy(battle.target)
	if hold_player:
		return
	_player_bar.max_value = battle.player_max_hp
	if not _player_bar.has_meta("init"):
		_init_bar(_player_bar, battle.player_hp)
	_tween_bar(_player_bar, battle.player_hp)
	_player_text.text = "HP %d / %d" % [battle.player_hp, battle.player_max_hp]
	_block_pill.visible = battle.player_block > 0
	_block_text.text = "%d" % battle.player_block
	_status.text = "攻撃力 ×%.2f" % (battle.damage_percent() / 100.0)
	if battle.player_poison > 0:
		_status.text += "　毒 %d" % battle.player_poison
	if battle.spin_penalty > 0:
		_status.text += "　次の回転 −%d" % battle.spin_penalty
	match battle.outcome:
		Battle.Outcome.WIN: _show_over("勝利", ("%d ターンで %s を倒した" % [battle.turn, "・".join(battle.units.filter(func(u: EnemyUnit) -> bool: return not u.fled).map(func(u: EnemyUnit) -> String: return u.data.display_name))]) if battle.units.any(func(u: EnemyUnit) -> bool: return not u.fled) else "敵は逃げていった")
		Battle.Outcome.LOSE: _show_over("敗北", "%d ターン目に力尽きた" % battle.turn)
		_: _over.visible = false


## 表示の切り替え。field: 3D 戦場を全画面で見せている。moving: 筐体と戦場の間を移動中か戦場にいる。
func set_battle_view(field: bool, moving: bool) -> void:
	_top.visible = field or not moving
	_plate_layer.visible = field or not moving
	_fielding = field
	hide_info()
	_bottom.visible = field or not moving
	slot_only_changed.emit(not moving)


## 戦闘ログを出すか（ふだんは隠す。デバッグ表示で見る）。
func set_log_visible(on: bool) -> void:
	_log_panel.visible = on


## 上の大きな表示に出す敵を替える。
func focus_enemy(i: int) -> void:
	_focus = clampi(i, 0, _views.size() - 1)
	_show_focus()


func _show_focus() -> void:
	var v := _views[_focus]
	_enemy_name.text = str(v.name) + ("　攻撃 +%d%%" % v.strength if int(v.strength) > 0 else "")
	var fresh: bool = not _enemy_bar.has_meta("init") or _enemy_bar.get_meta("unit", -1) != _focus or _enemy_bar.max_value != float(v.max_hp)
	_enemy_bar.max_value = v.max_hp
	_break_bar.max_value = maxi(int(v.break_max), 1)
	if fresh:
		for bar: HpBar in [_enemy_bar, _break_bar]:
			if bar.tween:
				bar.tween.kill()
		_init_bar(_enemy_bar, v.hp)
		_init_bar(_break_bar, v.break)
		_enemy_bar.set_meta("unit", _focus)
	_tween_bar(_enemy_bar, v.hp)
	_enemy_text.text = "%d / %d" % [v.hp, v.max_hp]
	_break_holder.visible = int(v.break_max) > 0
	_tween_bar(_break_bar, int(v.break_max) if v.broken else int(v.break))
	_break_text.text = "BREAK 中" if v.broken else "BREAK"
	_break_text.add_theme_color_override("font_color", Color(1.0, 0.66, 0.26) if v.broken else GameTheme.SUB)
	(_enemy_block.get_parent() as Control).visible = int(v.block) + int(v.barrier) > 0
	_enemy_block.text = "　".join(PackedStringArray((["ブロック %d" % v.block] if int(v.block) > 0 else []) + (["バリア %d" % v.barrier] if int(v.barrier) > 0 else [])))
	_intent_pill.visible = _battle_ref.outcome == Battle.Outcome.ONGOING and int(v.hp) > 0
	_set_intent(v.intent.icon, "次は" + str(v.intent.title) + ("　狙い：%s" % v.aims if v.aims != "" else "") + _single_note, v.intent.color)
	var g: Dictionary = v.gauge
	var words := PackedStringArray()
	if not g.is_empty():
		words.append("%s %d / %d" % [g.name, g.value, g.max])
	if v.stance != "":
		words.append(v.stance)
	_trait_text.text = "　".join(words)
	_trait_pill.visible = not words.is_empty()
	for c in _state_row.get_children():
		_state_row.remove_child(c)
		c.queue_free()
	for m in EnemyText.mutations(v.data):
		var mp := _pill(m.aura.darkened(0.55))
		mp.add_child(_label(m.display_name, 17))
		_state_row.add_child(mp)
	if int(v.flee) > 0:
		var fp := _pill(Color(0.62, 0.44, 0.10))
		fp.add_child(_label(EnemyText.flee(int(v.flee)), 17))
		_state_row.add_child(fp)
	for st: Dictionary in v.statuses:
		var p := _pill((st.color as Color).darkened(0.2))
		p.add_child(_label("%s %d（%d）" % [st.name, st.stacks, st.turns], 17))
		_state_row.add_child(p)
	_state_row.visible = _state_row.get_child_count() > 0
	_refresh_info()


## 敵の HP だけを、見せている攻撃の進み具合に合わせる。unit を省くと、上に出している敵。
func show_enemy_hp(value: int, unit: int = -1) -> void:
	_patch(unit, "hp", value)


func show_break(value: int, top: int, unit: int, broken: bool = false) -> void:
	_views[unit].break_max = top
	_views[unit].broken = broken
	if broken:
		_views[unit].intent = EnemyText.stopped("行動できない")
		_views[unit].stance = "ブレイク中"
		_views[unit].aims = ""
	_patch(unit, "break", value)


func show_barrier(value: int, unit: int) -> void:
	_patch(unit, "barrier", value)


func show_gauge(value: int, top: int, unit: int) -> void:
	var g: Dictionary = _views[unit].gauge
	if not g.is_empty():
		_patch(unit, "gauge", {"name": g.name, "value": value, "max": top})


func _patch(unit: int, key: String, value: Variant) -> void:
	var i := _focus if unit < 0 else unit
	if i >= _views.size():
		return
	_views[i][key] = value
	if i == _focus:
		_show_focus()
	if i < _plates.size():
		_plates[i].put(_views[i], i == _target)


## 敵が 2 体以上のとき、頭の上に小さな表示を付ける。
func _sync_plates() -> void:
	var n := _views.size() if _views.size() > 1 else 0
	while _plates.size() > n:
		_plates.pop_back().queue_free()
	while _plates.size() < n:
		var p := EnemyPlate.new()
		p.index = _plates.size()
		p.picked.connect(func(i: int) -> void: enemy_picked.emit(i))
		p.hovered.connect(_hover_info)
		_plate_layer.add_child(p)
		_plates.append(p)
		p.put(_views[p.index], p.index == _target, true)
	for i in n:
		_plates[i].put(_views[i], i == _target)


func _process(_delta: float) -> void:
	for p in _plates:
		var at := Vector2.INF
		if plate_point.is_valid() and int(p.view.get("hp", 0)) > 0:
			at = plate_point.call(p.index)
		p.visible = at != Vector2.INF and Rect2(Vector2.ZERO, size).grow(20.0).has_point(at)   # 顔の寄りなどで写っていない間は隠す
		if p.visible:
			# 左右の小さな表示（このターンの役・まとめ）と、上の大きな表示に重ねない
			var side := 8.0 if _fielding else SIDE_PANELS
			p.position = (at - Vector2(p.size.x * 0.5, p.size.y)).clamp(Vector2(side, (_top.position.y + _top.size.y + 6.0) if not _fielding else TITLE_BOTTOM), size - p.size - Vector2(side, 0))


## 敵の説明を出したままにする / しまう（E）。
func toggle_info() -> void:
	_info_pin = not _info_pin
	_refresh_info()


func info_pinned() -> bool:
	return _info_pin


func hide_info() -> void:
	_info_pin = false
	_info_hover = -1
	_refresh_info()


func _hover_info(i: int, on: bool) -> void:
	_info_hover = i if on else -1
	_refresh_info()


func _refresh_info() -> void:
	var i := _info_hover if _info_hover >= 0 else (_focus if _info_pin else -1)
	if i < 0 or i >= _views.size():
		_info.visible = false
		return
	_info.show_enemy(_views[i])
	# 右の「まとめ」の下。リールと頭上の表示を隠さない
	_info.position = Vector2(size.x - EnemyInfoPanel.WIDTH - 24.0, 300.0 if _info.size.y < size.y - 330.0 else maxf(size.y - _info.size.y - 24.0, 24.0))


## 自分の HP とブロックだけを、見せている演出の進み具合に合わせる。
func show_player(value: int, block: int) -> void:
	_tween_bar(_player_bar, value)
	_player_text.text = "HP %d / %d" % [value, int(_player_bar.max_value)]
	_block_pill.visible = block > 0
	_block_text.text = "%d" % block


## ターンの結果を数行の文にして、右側の戦闘ログへ足す。
func show_result(result: Dictionary, turn: int) -> void:
	var lines := PackedStringArray()
	var wins: Array = result.wins
	var res: Dictionary = result.get("resonance", {"verticals": [], "formations": [], "full": &""})
	var snipe: Dictionary = result.get("snipe", {})
	if wins.is_empty() and res.verticals.is_empty() and snipe.is_empty():
		lines.append("ハズレ")
	else:
		var names := PackedStringArray()
		for w: Dictionary in wins:
			names.append(SYMBOL_NAMES.get(w.symbol, String(w.symbol)))
		var head := "・".join(names)
		if wins.size() > 1:
			head += "　%dライン同時 ×%d" % [wins.size(), result.line_bonus]
		if not wins.is_empty():
			head += "　%s ×%.1f" % [result.grade_name, result.grade_percent / 100.0]
			lines.append(head)
		if not snipe.is_empty():
			lines.append("%sの狙い撃ち　PERFECT %d 本" % [SYMBOL_NAMES.get(snipe.symbol, String(snipe.symbol)), snipe.perfect])
		if res.full == &"":
			for v: Dictionary in res.verticals:
				lines.append("%s%sの共鳴" % ["PERFECT　" if v.perfect else "", SYMBOL_NAMES.get(v.symbol, String(v.symbol))])
		for f: Dictionary in res.formations:
			lines.append("%s%s" % [f.label, "　×%.2f" % (f.percent / 100.0) if f.id != &"full_board" else ""])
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
	if result.get("guard_spin", false):
		lines.insert(0, "防御回転")
	var spin: int = result.get("spins_left", -1)
	_add_log_entry("ターン %d" % turn if spin < 0 else "ターン %d　残り %d 回" % [turn, spin], lines)


## 敵の行動を戦闘ログへ足す。
func log_enemy(events: Array) -> void:
	var lines := PackedStringArray()
	for e: Dictionary in events:
		match e.type:
			&"enemy_action":
				lines.insert(0, str(e.get("label", "")))
			&"damage_player":
				if e.get("source", &"") == &"poison":
					lines.append("毒：%d ダメージ" % e.amount)
				else:
					lines.append("%d ダメージ%s" % [e.amount, "（%d ブロック）" % e.blocked if e.get("blocked", 0) > 0 else ""])
			&"enemy_block":
				lines.append("敵は守りを固めた")
			&"enemy_buff":
				lines.append("敵の攻撃力 +%d%%" % int(e.get("percent", 0)))
			&"poisoned":
				lines.append("毒を受けた（%d）" % int(e.get("amount", 0)))
			&"jammed":
				lines.append("次のターンの回転 −%d" % int(e.get("amount", 0)))
			&"enemy_charge":
				lines.append("力をためている…　次は%s" % str(e.get("next_label", "大技")))
	if not lines.is_empty():
		_add_log_entry("敵のターン", lines)


## ターン数と残りの回転の短い文（左上の「このターンの役」の下に出す）。残りの数は、祭壇の運命の欠片でも見える。
static func turn_text(turn: int, left: int, enemy_turn: bool, free: int = 0, rush: bool = false) -> String:
	var s := "TURN %d　" % turn
	if enemy_turn:
		return s + "行動中"
	if rush:
		return s + "RUSH（欠片は減らない）"
	if free > 0:
		return s + "残り %d 回（追加 %d）" % [left + free, free]
	return s + "残り %d 回" % left


## 戦闘ログを空にする（やり直したとき）。
func clear_log() -> void:
	for c in _log_box.get_children():
		_log_box.remove_child(c)
		c.queue_free()
	_add_log_entry("", PackedStringArray(["起動核を押して始めよう"]))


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
		var h := _label(head, 16)
		h.add_theme_color_override("font_color", GOLD)
		entry.add_child(h)
	for line in lines:
		var l := _label(line, 18)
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
## fb: AimFeedback.describe の結果（{} なら判定だけ）。detail: ずれをミリ秒でも出すか。
func show_grade(at: Vector2, grade: String, fb: Dictionary = {}, detail: bool = false) -> void:
	show_grade_on(_grade_layer, at, grade, fb, detail)


## 判定の色。PERFECT 白金 / GREAT 金 / GOOD 翡翠 / MISS 赤。
const GRADE_COLORS := {"PERFECT": Color(1.0, 0.97, 0.88), "GREAT": Color(1.0, 0.80, 0.30), "GOOD": Color(0.38, 0.86, 0.62), "MISS": Color(1.0, 0.42, 0.38)}


## 判定の札（名前、ずれ、狙った絵柄が止まった段）を parent に出す。練習モードも同じものを使う。
static func show_grade_on(parent: Control, at: Vector2, grade: String, fb: Dictionary, detail: bool) -> void:
	var texts := AimFeedback.texts(fb, detail)
	var color: Color = GRADE_COLORS.get(grade, Color.WHITE)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", -4)
	for row: Array in [[grade, 34, color], [texts[0], 26, color], [texts[1], 18, GameTheme.TEXT]]:
		if row[0] == "":
			continue
		var l := Label.new()
		l.text = row[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("font_size", row[1])
		l.add_theme_color_override("font_color", row[2])
		l.add_theme_color_override("font_outline_color", Color(0.07, 0.06, 0.05))
		l.add_theme_constant_override("outline_size", 10)
		box.add_child(l)
	parent.add_child(box)
	# 札の下の端を at に合わせる（行の数が変わっても、リールの窓に掛からない）
	var size := box.get_combined_minimum_size()
	box.position = at - Vector2(size.x * 0.5, size.y)
	var hold := 1.5 if detail and texts[0] != "" else 0.7   # 読む行があるときは長めに残す
	var tw := box.create_tween()
	tw.tween_property(box, "position:y", box.position.y - 14.0, hold).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(box, "modulate:a", 0.0, 0.3).set_delay(hold - 0.3)
	tw.tween_callback(box.queue_free)


func _show_over(title: String, sub: String) -> void:
	if run_mode:
		_over.visible = false
		return
	_over_title.text = title
	_over_sub.text = sub
	_over.visible = true


func _set_intent(icon: StringName, text: String, color: Color) -> void:
	var changed := _intent.text != text
	_intent.text = text
	var path := ICONS % icon
	_intent_icon.texture = load(path) if ResourceLoader.exists(path) else null
	(_intent_pill.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Color(color.darkened(0.35), 0.92)
	(_intent_pill.get_theme_stylebox("panel") as StyleBoxFlat).border_color = color.lightened(0.35)
	if changed:
		# 予告が変わったら軽く弾ませて気付かせる（位置は動かさない）
		_intent_pill.pivot_offset = _intent_pill.size * 0.5
		_intent_pill.scale = Vector2(1.18, 1.18)
		var tw := _intent_pill.create_tween().set_ignore_time_scale(true)
		tw.tween_property(_intent_pill, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## バーを動かす。手前のバーはすぐ、奥の白いバーは遅れて追いかける（減った量が見える）。
func _tween_bar(bar: HpBar, value: int) -> void:
	if is_equal_approx(bar.value, value):
		return
	if bar.tween:
		bar.tween.kill()
	bar.tween = bar.create_tween().set_ignore_time_scale(true)
	bar.tween.tween_property(bar, "value", float(value), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if value > bar.ghost:
		bar.ghost = value
	else:
		bar.tween.tween_interval(0.35)
		bar.tween.tween_property(bar, "ghost", float(value), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiSkin.plate(16))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## 角の丸い小さな札（次の行動、ブロックなど）。
func _pill(color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.darkened(0.35), 0.92)
	sb.border_color = color.lightened(0.35)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 16
	sb.content_margin_right = 18
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func _icon(symbol: StringName, size: int) -> TextureRect:
	var t := TextureRect.new()
	var path := ICONS % symbol
	if ResourceLoader.exists(path):
		t.texture = load(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 絵柄は淡い判子風で暗い札の上では沈むので、形だけを明るい色で出す
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment() { COLOR = vec4(1.0, 0.96, 0.84, texture(TEXTURE, UV).a); }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	t.material = mat
	return t


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(4, size / 5))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 金縁の太いバー。奥に「遅れて減る」白いバーを重ねる。中のバーは meta "front"。
func _bar_holder(color: Color, bar_size: Vector2) -> Control:
	var holder := PanelContainer.new()
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.03, 0.09, 0.08, 0.90)
	frame.border_color = GOLD
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(6)
	frame.set_content_margin_all(3)
	frame.shadow_color = Color(0, 0, 0, 0.35)
	frame.shadow_size = 6
	holder.add_theme_stylebox_override("panel", frame)
	holder.custom_minimum_size = bar_size
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := HpBar.new()
	bar.color = color
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bar)
	holder.set_meta("front", bar)
	return holder


func _init_bar(bar: HpBar, value: int) -> void:
	bar.set_meta("init", true)
	bar.value = value
	bar.ghost = value


## HP バーの中身。value が手前、ghost が遅れて減る奥のバー。
class HpBar extends Control:
	var color := Color.WHITE
	var tween: Tween
	var max_value := 1.0:
		set(v):
			max_value = maxf(v, 1.0)
			queue_redraw()
	var value := 0.0:
		set(v):
			value = v
			queue_redraw()
	var ghost := 0.0:
		set(v):
			ghost = v
			queue_redraw()

	func _draw() -> void:
		var g := clampf(ghost / max_value, 0.0, 1.0)
		var f := clampf(value / max_value, 0.0, 1.0)
		draw_rect(Rect2(0, 0, size.x * g, size.y), Color(1.0, 0.95, 0.80, 0.9))
		draw_rect(Rect2(0, 0, size.x * f, size.y), color)
		draw_rect(Rect2(0, 0, size.x * f, size.y * 0.35), color.lightened(0.30))


## 肖像と、金の細い枠。
class PortraitFrame extends Control:
	func _ready() -> void:
		var pic := PlayerPortrait.new()
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.show_behind_parent = true
		add_child(pic)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var g := GameTheme.GOLD
		draw_rect(r.grow(-3), g.darkened(0.25), false, 6.0)
		draw_rect(r.grow(-3), g.lightened(0.15), false, 1.6)
		draw_rect(r.grow(-7), Color(0.02, 0.05, 0.06), false, 1.6)
		for p: Vector2 in [r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]:
			var c := p.lerp(r.get_center(), 0.05)
			OrnateDraw.diamond(self, c, 10.0, Color(0.05, 0.08, 0.08))
			OrnateDraw.diamond(self, c, 8.0, g)
			OrnateDraw.diamond(self, c, 4.0, GameTheme.MANA)
