class_name RushFx
extends Node
## RUSH の見せ方（HUD と演出。結果には一切関与しない）。
## SlotGame.rush_changed（いまの状態）で HUD と周囲の色を合わせ、rush_event（出来事）で文字と音を出す。
## 周囲の色・枠は状態から決めるので、文字の演出を途中で打ち切っても見た目がずれない。
## レバーを引いたら文字はすぐ消す（目押しの邪魔をしない、決まり 9）。

## ランクごとの色（0 JACKPOT RUSH / 1 HEAVEN'S GATE / 2 GOD'S DOMAIN）。
const RANK_COLORS: Array[Color] = [Color(1.0, 0.42, 0.22), Color(1.0, 0.88, 0.50), Color(0.75, 0.60, 1.0)]
const SECOND_WIND_COLOR := Color(0.62, 0.78, 0.92)
const PANEL_BG := Color(0.07, 0.08, 0.11, 0.90)
const INK := Color(0.96, 0.94, 0.88)

## 見せ方の調整値（結果には効かない）。
@export var banner_y: float = 0.34        # 文字の高さ（画面高に対する比）
@export var enter_delay: float = 0.9      # 突入の文字を出すまでの間（当たりの文字と重ねない）
@export var enter_hold: float = 1.4
@export var pop_hold: float = 0.45
@export var result_hold: float = 2.0

var stage: SlotStage3D
var equip: EquipVfx

var _layer: CanvasLayer
var _panel: PanelContainer
var _title: Label
var _chain: Label
var _rate: Label
var _total: Label
var _attack: Label
var _wind: Label
var _stock: StockGems
var _frame: Frame
var _banner: Label
var _sub: Label
var _seq: Tween
var _queue: Array[Dictionary] = []
var _snap: Dictionary = {}
var _active := false
var _hue := 0.0
var _pulse := 0.0
## 文字を保つ時間の倍率（確認用の撮影で長く出しておくためのもの）。
var hold_scale := 1.0


func setup(p_stage: SlotStage3D, p_equip: EquipVfx) -> void:
	stage = p_stage
	equip = p_equip
	_layer = CanvasLayer.new()
	_layer.layer = 9
	add_child(_layer)
	_frame = Frame.new()
	_layer.add_child(_frame)
	_build_panel()
	_banner = _make_label(104)
	_banner.visible = false
	_layer.add_child(_banner)
	_sub = _make_label(44)
	_sub.visible = false
	_layer.add_child(_sub)
	for id: StringName in [&"win_big", &"perfect", &"bell", &"release", &"glow"]:
		AudioManager.get_stream(id)


func _process(delta: float) -> void:
	if not _active:
		return
	_pulse = fmod(_pulse + delta * 2.2, TAU)
	var color := _mode_color()
	if int(_snap.get("rank", 0)) >= 2 and not _in_second_wind():
		_hue = fmod(_hue + delta * 0.35, 1.0)
		color = Color.from_hsv(_hue, 0.5, 1.0)
		_title.add_theme_color_override("font_color", color)
	_frame.color = color
	_frame.amount = FxSettings.flash_amount(0.55 + 0.25 * sin(_pulse)) if FxSettings.reduce_flashing else 0.55 + 0.25 * sin(_pulse)
	_frame.queue_redraw()


## いまの RUSH の状態（SlotGame.rush_changed）。HUD と周囲の色を合わせる。
func on_changed(snap: Dictionary) -> void:
	var was_active := _active
	_snap = snap
	_active = bool(snap.get("active", false))
	_panel.visible = _active
	if not _active:
		_frame.amount = 0.0
		_frame.queue_redraw()
		if was_active:
			stage.backdrop.tint = Color.WHITE
			equip.set_boost(0.0)
			AudioManager.restore_bgm(0.6)
		return
	var color := _mode_color()
	var wind := _in_second_wind()
	_title.text = String(snap.rush_name)
	_title.add_theme_color_override("font_color", color.lightened(0.15))
	_chain.text = "%d 連" % int(snap.chain) if int(snap.chain) > 0 else "突入"
	_rate.text = "継続率 --" if wind else "継続率 %d%%" % (int(snap.continue_bp) / 100)
	_total.text = "合計 %d" % int(snap.total_damage)
	_attack.text = "攻撃 ×%.1f" % (int(snap.attack_percent) / 100.0)
	_wind.visible = wind
	_wind.text = "引き戻し　残り %d 回" % int(snap.second_wind_left)
	_stock.total = int(snap.stock_max)
	_stock.left = int(snap.stock)
	_stock.color = color
	_stock.custom_minimum_size = Vector2(26.0 * _stock.total, 26.0)
	_stock.queue_redraw()
	var sb: StyleBoxFlat = _panel.get_theme_stylebox("panel")
	sb.border_color = color
	apply_ambient()


## 周囲の色・筐体の光・BGM を、いまの状態に合わせる（ほかの演出が色を戻したあとにも呼ぶ）。
func apply_ambient() -> void:
	if not _active:
		return
	var color := _mode_color()
	var wind := _in_second_wind()
	# 周囲: SECOND WIND は光を落として静かに、RUSH 中はランクの色で明るく
	if wind:
		stage.backdrop.tint = Color(0.55, 0.60, 0.72)
		equip.set_boost(0.0)
		AudioManager.duck_bgm(-18.0, 0.4)
	else:
		stage.backdrop.tint = Color.WHITE.lerp(color, 0.40)
		equip.set_boost(0.6 + 0.3 * int(_snap.rank), color)
		AudioManager.restore_bgm(0.4)


## RUSH の出来事（SlotGame.rush_event）。ためておき、flush() でまとめて順に見せる。
func on_event(event: Dictionary) -> void:
	_queue.append(event)
	_flush_later.call_deferred()


func _flush_later() -> void:
	if not _queue.is_empty():
		flush()


## ためた出来事を順に見せ、かかる秒数を返す（呼び出し側が次へ進むまでの待ちに使う）。
func flush() -> float:
	if _queue.is_empty():
		return 0.0
	var events := _queue.duplicate()
	_queue.clear()
	_kill_seq()
	_seq = create_tween().set_ignore_time_scale(true)
	var total := 0.0
	for e: Dictionary in events:
		total += _add_event(e)
	if total <= 0.0:
		_seq.kill()
		_seq = null
	return total


## レバーを引いた: 文字を片付ける（HUD と周囲の色は残る）。
func on_lever() -> void:
	_queue.clear()
	_kill_seq()
	_banner.visible = false
	_sub.visible = false


func reset() -> void:
	on_lever()
	on_changed({})


## デバッグ表示用。
func describe() -> String:
	return "RUSH 表示：%s" % (String(_snap.get("rush_name", "")) if _active else "なし")


func _add_event(e: Dictionary) -> float:
	var rank_color := RANK_COLORS[clampi(int(e.get("rank", e.get("to", _snap.get("rank", 0)))), 0, RANK_COLORS.size() - 1)]
	match e.type:
		&"rush_enter":
			_seq.tween_interval(enter_delay)
			_step(_rank_name(int(e.rank)), "突入！　攻撃力アップ・敵は動けない", rank_color, 104, enter_hold, &"win_big", 0.55)
			return enter_delay + enter_hold
		&"rank_up":
			_step(_rank_name(int(e.to)), "昇格！", rank_color, 104, enter_hold, &"bell", 0.6)
			return enter_hold
		&"continue_roll":
			if not bool(e.success):
				return 0.0
			_step("継続！", "%d 連" % int(_snap.get("chain", 0)), rank_color, 76, pop_hold, &"perfect", 0.0)
			return pop_hold
		&"stock_consume":
			_step("復活！", "ストックを 1 つ使って継続　残り %d" % int(e.stock), rank_color, 84, 0.9, &"release", 0.35)
			return 0.9
		&"stock_gain":
			if int(e.amount) <= 0:
				return 0.0
			_step("ストック ＋%d" % int(e.amount), "", Color(1.0, 0.9, 0.5), 64, pop_hold, &"glow", 0.0)
			return pop_hold
		&"second_wind_start":
			_step("SECOND WIND", "まだ終わらない…　残り %d 回で引き戻せ" % int(e.spins), SECOND_WIND_COLOR, 88, 1.3, &"hum", 0.0)
			return 1.3
		&"second_wind_spin":
			if bool(e.success) or bool(e.last):
				return 0.0
			_step("残り %d 回" % int(e.left), "", SECOND_WIND_COLOR, 60, pop_hold, &"count", 0.0)
			return pop_hold
		&"second_wind_return":
			_step("復帰！", _rank_name(int(e.rank)), rank_color, 104, 1.2, &"win_big", 0.6)
			return 1.2
		&"rush_end":
			if int(e.chain) <= 0:
				return 0.0
			_step("RUSH 終了", "%d 連　合計 %d ダメージ" % [int(e.chain), int(e.total_damage)], INK, 80, result_hold, &"bell", 0.0)
			return result_hold
		&"heaven_door":
			_step("天国の扉", "設定が最高に達した", RANK_COLORS[1], 84, 1.2, &"bell", 0.5)
			return 1.2
	return 0.0


## 文字 1 つぶんを列へ足す（出す → 保つ → 消す）。
func _step(text: String, sub: String, color: Color, size: int, hold: float, sound: StringName, flash: float) -> void:
	_seq.tween_callback(func() -> void:
		_show(_banner, text, color, size, 0.0)
		_sub.visible = sub != ""
		if sub != "":
			_show(_sub, sub, INK, 44, size * 0.75)
		AudioManager.play(sound, -3.0)
		if flash > 0.0:
			stage.flash.flash(color, FxSettings.flash_amount(flash), 0.4))
	_seq.tween_property(_banner, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_seq.tween_interval(maxf(hold - 0.26, 0.05) * hold_scale)
	_seq.tween_property(_banner, "modulate:a", 0.0, 0.12)
	_seq.parallel().tween_property(_sub, "modulate:a", 0.0, 0.12)
	_seq.tween_callback(func() -> void:
		_banner.visible = false
		_sub.visible = false)


func _show(l: Label, text: String, color: Color, size: int, offset_y: float) -> void:
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color.lightened(0.1))
	var view := get_viewport().get_visible_rect().size
	var min_size := l.get_minimum_size()
	l.size = min_size
	l.pivot_offset = min_size * 0.5
	l.position = Vector2(view.x * 0.5, view.y * banner_y + offset_y) - min_size * 0.5
	l.modulate.a = 1.0
	l.scale = Vector2.ONE * (1.8 if l == _banner else 1.0)
	l.visible = true


func _kill_seq() -> void:
	if _seq:
		_seq.kill()
		_seq = null


func _in_second_wind() -> bool:
	return int(_snap.get("second_wind_left", 0)) > 0 and String(_snap.get("rush_name", "")) == "SECOND WIND"


func _mode_color() -> Color:
	if _in_second_wind():
		return SECOND_WIND_COLOR
	return RANK_COLORS[clampi(int(_snap.get("rank", 0)), 0, RANK_COLORS.size() - 1)]


func _rank_name(rank: int) -> String:
	return ["JACKPOT RUSH", "HEAVEN'S GATE", "GOD'S DOMAIN"][clampi(rank, 0, 2)]


func _build_panel() -> void:
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = RANK_COLORS[0]
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 12
	sb.content_margin_bottom = 14
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_panel.position = Vector2(24, -190)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_layer.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_panel.add_child(box)
	_title = _panel_label(34)
	box.add_child(_title)
	_chain = _panel_label(64)
	box.add_child(_chain)
	_rate = _panel_label(28)
	box.add_child(_rate)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var stock_label := _panel_label(22)
	stock_label.text = "ストック"
	row.add_child(stock_label)
	_stock = StockGems.new()
	row.add_child(_stock)
	_total = _panel_label(28)
	box.add_child(_total)
	_attack = _panel_label(24)
	box.add_child(_attack)
	_wind = _panel_label(26)
	_wind.add_theme_color_override("font_color", SECOND_WIND_COLOR.lightened(0.2))
	_wind.visible = false
	box.add_child(_wind)


func _panel_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 4)
	return l


func _make_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0.10, 0.05, 0.02, 0.95))
	l.add_theme_constant_override("outline_size", 14)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## ストックの数（ひし形）。
class StockGems extends Control:
	var total := 5
	var left := 0
	var color := Color.WHITE

	func _draw() -> void:
		for i in total:
			var c := Vector2(13.0 + 26.0 * i, size.y * 0.5)
			var pts := PackedVector2Array([c + Vector2(0, -10), c + Vector2(9, 0), c + Vector2(0, 10), c + Vector2(-9, 0)])
			if i < left:
				draw_colored_polygon(pts, color.lightened(0.2))
			pts.append(pts[0])
			draw_polyline(pts, Color(1, 1, 1, 0.75) if i < left else Color(1, 1, 1, 0.3), 2.0, true)


## 画面のふちの光（内側へ向かって消える。リールの上には掛からない）。
class Frame extends Control:
	var color := Color.WHITE
	var amount := 0.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if amount <= 0.002:
			return
		var s := get_viewport_rect().size
		var w := s.y * 0.17
		var c0 := Color(color.r, color.g, color.b, 0.85 * amount)
		var c1 := Color(color.r, color.g, color.b, 0.0)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, w), Vector2(0, w)]), PackedColorArray([c0, c0, c1, c1]))
		draw_polygon(PackedVector2Array([Vector2(0, s.y), Vector2(s.x, s.y), Vector2(s.x, s.y - w), Vector2(0, s.y - w)]), PackedColorArray([c0, c0, c1, c1]))
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(0, s.y), Vector2(w, s.y), Vector2(w, 0)]), PackedColorArray([c0, c0, c1, c1]))
		draw_polygon(PackedVector2Array([Vector2(s.x, 0), Vector2(s.x, s.y), Vector2(s.x - w, s.y), Vector2(s.x - w, 0)]), PackedColorArray([c0, c0, c1, c1]))
