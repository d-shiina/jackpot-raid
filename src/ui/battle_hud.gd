class_name BattleHud
extends Control
## 戦闘の 2D 表示（敵の HP と次の行動、自分の HP・ブロック・倍率、ターン結果、勝敗）。
## SlotGame の結果を受け取って見せるだけで、ゲームの状態は変えない。

signal restart_requested
## 筐体の画面のときだけ見せるもの（刻印・魔力ゲージ・操作の説明）を出すか。
signal slot_only_changed(on: bool)

## ランの中の戦闘か。真なら、決着の表示（勝利・敗北とやり直し）は出さない（ランの画面が引き継ぐ）。
var run_mode := false

const PORTRAIT := "res://assets/art/portraits/player_01.png"
const ICONS := "res://assets/art/symbols/%s.png"
## 文字の色（明るい象牙色）と、その縁取り。パネルは暗い石板に金の縁。
const INK := Color(0.97, 0.94, 0.84)
const OUTLINE := Color(0.08, 0.07, 0.06)
const SLATE := Color(0.07, 0.10, 0.12, 0.80)
const GOLD := Color(0.86, 0.70, 0.36)
const ATTACK_COLOR := Color(0.86, 0.30, 0.24)
const GUARD_COLOR := Color(0.30, 0.52, 0.86)
const CHARGE_COLOR := Color(0.88, 0.62, 0.22)
const POISON_COLOR := Color(0.52, 0.36, 0.72)
## 戦闘ログの幅と、残しておくターン数。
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
var _turn_label: Label
var _spin_text: Label
var _spin_gems: SpinGems
var _spin_panel: PanelContainer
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
	top.visible = false   # 筐体の画面では上部液晶に出る。全画面の戦闘のときだけ見せる
	_top = top
	add_child(top)
	_enemy_name = _label("", 30)
	_enemy_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enemy_name.add_theme_color_override("font_color", GOLD.lightened(0.25))
	top.add_child(_enemy_name)
	var bar_holder := _bar_holder(Color(0.84, 0.26, 0.22), Vector2(720, 30))
	_enemy_bar = bar_holder.get_meta("front")
	top.add_child(bar_holder)
	_enemy_text = _label("", 20)
	_enemy_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_enemy_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enemy_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar_holder.add_child(_enemy_text)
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
	# ---- 自分（左下） ----
	var bottom := _panel()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.position = Vector2(24, -24)
	_bottom = bottom
	add_child(bottom)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 14)
	bottom.add_child(bh)
	if ResourceLoader.exists(PORTRAIT):
		var pic := TextureRect.new()
		pic.texture = load(PORTRAIT)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(112, 112)
		bh.add_child(pic)
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_theme_constant_override("separation", 6)
	bh.add_child(bv)
	var pholder := _bar_holder(Color(0.36, 0.80, 0.60), Vector2(320, 30))
	_player_bar = pholder.get_meta("front")
	bv.add_child(pholder)
	_player_text = _label("", 20)
	_player_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_player_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_player_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pholder.add_child(_player_text)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 10)
	bv.add_child(srow)
	_block_pill = _pill(GUARD_COLOR)
	srow.add_child(_block_pill)
	var bph := HBoxContainer.new()
	bph.add_theme_constant_override("separation", 6)
	_block_pill.add_child(bph)
	bph.add_child(_icon(&"shield", 26))
	_block_text = _label("", 22)
	bph.add_child(_block_text)
	_status = _label("", 20)
	_status.add_theme_color_override("font_color", GOLD.lightened(0.2))
	srow.add_child(_status)
	# ---- ターン数と残りスピン（自分のパネルの上。運命機関の宝石が 1 回ごとに消える） ----
	_spin_panel = _panel()
	_spin_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_spin_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_spin_panel.position = Vector2(24, -178)
	add_child(_spin_panel)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 16)
	_spin_panel.add_child(sh)
	_turn_label = _label("TURN 1", 26)
	_turn_label.add_theme_color_override("font_color", GOLD.lightened(0.25))
	sh.add_child(_turn_label)
	_spin_gems = SpinGems.new()
	_spin_gems.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.add_child(_spin_gems)
	_spin_text = _label("残り 3 回", 24)
	_spin_text.custom_minimum_size.x = 130
	sh.add_child(_spin_text)
	# ---- 戦闘ログ（右側。ボスの顔に重ねない） ----
	var log_panel := _panel()
	# 右上に置く。右の中段はレバーの玉が来るので空けておく。
	log_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	log_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	log_panel.grow_vertical = Control.GROW_DIRECTION_END
	log_panel.position.x = -24
	log_panel.position.y = 24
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
	_enemy_name.text = battle.enemy_name
	if battle.enemy_strength_percent > 0:
		_enemy_name.text += "　攻撃 +%d%%" % battle.enemy_strength_percent
	_enemy_bar.max_value = battle.enemy_max_hp
	if not _enemy_bar.has_meta("init"):
		_init_bar(_enemy_bar, battle.enemy_hp)
	_tween_bar(_enemy_bar, battle.enemy_hp)
	_enemy_text.text = "%d / %d" % [battle.enemy_hp, battle.enemy_max_hp]
	var intent := battle.enemy_intent()
	(_enemy_block.get_parent() as Control).visible = battle.enemy_block > 0
	_enemy_block.text = "ブロック %d" % battle.enemy_block
	_intent_pill.visible = battle.outcome == Battle.Outcome.ONGOING
	# 次の行動の予告と、いまのブロックを引いたあとに受ける見込み
	var incoming: Dictionary = battle.preview_incoming()
	var take := ""
	if int(incoming.blocked) > 0 or int(incoming.get("poison", 0)) > 0:
		take = "　受ける見込み %d" % int(incoming.damage) if int(incoming.damage) > 0 else "　防ぎ切れる"
	match intent.kind:
		&"attack": _set_intent(&"sword", "次は%s　%d%s" % [intent.label, intent.damage, take], ATTACK_COLOR)
		&"multi_attack": _set_intent(&"sword", "次は%s　%d × %d 回%s" % [intent.label, intent.damage, intent.hits, take], ATTACK_COLOR)
		&"charge": _set_intent(&"bolt", "力をためている　次は%s" % (intent.next_label if intent.next_label != "" else "大技"), CHARGE_COLOR)
		&"guard": _set_intent(&"shield", "次は%s　+%d" % [intent.label, intent.value], GUARD_COLOR)
		&"buff": _set_intent(&"gem", "次は%s　攻撃 +%d%%" % [intent.label, intent.value], CHARGE_COLOR)
		&"poison": _set_intent(&"skull", "次は%s　毒 %d" % [intent.label, intent.value], POISON_COLOR)
		&"jam": _set_intent(&"skull", "次は%s　回転 −%d" % [intent.label, intent.value], POISON_COLOR)
		_: _set_intent(&"blank", "次は%s" % intent.label, GUARD_COLOR)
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
		Battle.Outcome.WIN: _show_over("勝利", "%d ターンで %s を倒した" % [battle.turn, battle.enemy_name])
		Battle.Outcome.LOSE: _show_over("敗北", "%d ターン目に力尽きた" % battle.turn)
		_: _over.visible = false


## 表示の切り替え。field: 3D 戦場を全画面で見せている。moving: 筐体と戦場の間を移動中か戦場にいる。
func set_battle_view(field: bool, moving: bool) -> void:
	_top.visible = field
	_bottom.visible = field or not moving
	_spin_panel.visible = not moving
	slot_only_changed.emit(not moving)


## 戦闘ログを出すか（ふだんは隠す。デバッグ表示で見る）。
func set_log_visible(on: bool) -> void:
	_log_panel.visible = on


## 敵の HP だけを、見せている攻撃の進み具合に合わせる。
func show_enemy_hp(value: int) -> void:
	_tween_bar(_enemy_bar, value)
	_enemy_text.text = "%d / %d" % [value, int(_enemy_bar.max_value)]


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


## ターン数と残りスピン（宝石）の表示。enemy_turn が真なら「敵のターン」。free は追加スピンの残り。
func set_spins(turn: int, left: int, total: int, enemy_turn: bool, free: int = 0, rush: bool = false) -> void:
	_turn_label.text = "TURN %d" % turn
	var changed := _spin_gems.left != left or _spin_gems.total != total
	_spin_gems.total = total
	_spin_gems.left = left
	_spin_gems.last_one = left == 1 and not enemy_turn
	_spin_gems.queue_redraw()
	if enemy_turn:
		_spin_text.text = "行動中"
		_spin_text.add_theme_color_override("font_color", GOLD.lightened(0.3))
	elif rush:
		_spin_text.text = "RUSH 中（消費なし）"
		_spin_text.add_theme_color_override("font_color", GOLD.lightened(0.3))
	elif free > 0:
		_spin_text.text = "追加 %d 回" % free
		_spin_text.add_theme_color_override("font_color", GOLD.lightened(0.3))
	else:
		_spin_text.text = "残り %d 回" % left
		_spin_text.add_theme_color_override("font_color", GOLD.lightened(0.3) if left == 1 else INK)
	if changed and left == 1 and not enemy_turn:
		# 最後の 1 回になったら弾ませて知らせる
		_spin_panel.pivot_offset = _spin_panel.size * 0.5
		_spin_panel.scale = Vector2(1.2, 1.2)
		var tw := _spin_panel.create_tween().set_ignore_time_scale(true)
		tw.tween_property(_spin_panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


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
	_show_aim_note(at + Vector2(0, 32), fb, detail)
	var colors := {"PERFECT": Color(1.0, 0.85, 0.30), "GREAT": GameTheme.MANA, "GOOD": Color(0.95, 0.95, 0.90), "MISS": Color(0.68, 0.68, 0.68)}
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


## 判定の下に、早かったか遅かったかを出す。狙った絵柄が分かるときだけ（分からないときは何も出さない）。
func _show_aim_note(at: Vector2, fb: Dictionary, detail: bool) -> void:
	if fb.is_empty() or not fb.known:
		return
	var parts := PackedStringArray()
	if fb.get("mana_hit", false):
		parts.append("◆")   # 刻印した絵柄に合った（魔力の条件を満たした）
	if fb.direction != &"":
		parts.append("EARLY" if fb.direction == &"early" else "LATE")
	elif fb.slipped:
		parts.append("すべり %dコマ" % fb.slip)   # 入力は合っていた。リール制御で滑って評価が下がった
	if detail:
		parts.append("%dms" % roundi(absi(int(fb.error_usec)) / 1000.0))
	if parts.is_empty():
		return
	var l := _label("  ".join(parts), 22)
	# 早い = 橙、遅い = 青。色だけに頼らず文字でも分かる
	var color := Color(1.0, 0.74, 0.42) if fb.direction == &"early" else (Color(0.58, 0.78, 1.0) if fb.direction == &"late" else GameTheme.SUB)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.10, 0.12))
	l.add_theme_constant_override("outline_size", 8)
	_grade_layer.add_child(l)
	l.position = at - l.get_minimum_size() * 0.5
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 46.0, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.3).set_delay(0.9)
	tw.tween_callback(l.queue_free)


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


func _icon(symbol: StringName, size: int) -> TextureRect:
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
	frame.set_content_margin_all(4)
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


## 残りスピンの宝石。残っているぶんは光るひし形、使ったぶんは枠だけ。最後の 1 個は金色で明滅する。
class SpinGems extends Control:
	var total := 3
	var left := 3
	var last_one := false
	var _t := 0.0

	func _ready() -> void:
		custom_minimum_size = Vector2(38.0 * 3 + 8, 40)

	func _process(delta: float) -> void:
		_t += delta
		if last_one:
			queue_redraw()

	func _draw() -> void:
		for i in total:
			var c := Vector2(22.0 + 38.0 * i, size.y * 0.5)
			var r := 15.0
			var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.8, 0), c + Vector2(0, r), c + Vector2(-r * 0.8, 0)])
			var frame := pts.duplicate()
			frame.append(pts[0])
			if i < left:
				var col := Color(0.35, 0.92, 0.86)
				if last_one:
					col = Color(1.0, 0.80, 0.30).lerp(Color(1.0, 0.95, 0.7), 0.5 + 0.5 * sin(_t * 7.0))
				draw_colored_polygon(pts, col)
				# 上半分のハイライト（宝石のカット）
				draw_colored_polygon(PackedVector2Array([pts[0], pts[1], c, pts[3]]), col.lightened(0.45))
				draw_polyline(frame, Color(0.08, 0.07, 0.06), 2.5, true)
			else:
				draw_colored_polygon(pts, Color(0.05, 0.06, 0.07, 0.6))
				draw_polyline(frame, Color(0.86, 0.70, 0.36, 0.7), 2.0, true)
