class_name RushFx
extends Node
## RUSH の見せ方の進行役（HUD と、出来事ごとの演出の呼び出し。結果には一切関与しない）。
## SlotGame.rush_changed（いまの状態）で HUD を合わせ、rush_event（出来事）を順に演出へ変える。
## 世界の変化（筐体の覚醒・空・羽・魔法陣など）は RushWorldFx が持つ。ここは HUD と短い文字だけ。
## レバーを引いたら文字はすぐ消す（目押しの邪魔をしない、決まり 9）。

const RANK_NAMES: PackedStringArray = ["JACKPOT RUSH", "HEAVEN'S GATE", "GOD'S DOMAIN"]
const GOLD := Color(1.0, 0.82, 0.42)
const NAVY := Color(0.09, 0.11, 0.24, 0.93)
const INK := Color(0.98, 0.96, 0.90)
const SECOND_WIND_COLOR := Color(0.66, 0.80, 0.94)

## 見せ方の調整値（結果には効かない）。
@export var banner_y: float = 0.30        # 短い文字の高さ（画面高に対する比。リールより上）
@export var pop_hold: float = 0.5
@export var result_hold: float = 2.0
@export var milestone_every: int = 5      # この連数ごとに継続演出を豪華にする

var stage: SlotStage3D
var world: RushWorldFx

var _layer: CanvasLayer
var _panel: PanelContainer
var _title: Label
var _chain: Label
var _chain_unit: Label
var _total: Label
var _attack: Label
var _rate: Label
var _stock: StockGems
var _banner: Label
var _sub: Label
var _seq: Tween
var _count: Tween
var _queue: Array[Dictionary] = []
var _snap: Dictionary = {}
var _active := false
var _shown_total := 0.0
var _shown_chain := -1
var _held := false
## 文字を保つ時間の倍率（確認用の撮影で長く出しておくためのもの）。
var hold_scale := 1.0


func setup(p_stage: SlotStage3D, p_world: RushWorldFx) -> void:
	stage = p_stage
	world = p_world
	_layer = CanvasLayer.new()
	_layer.layer = 9
	add_child(_layer)
	_build_panel()
	_banner = _make_label(84)
	_banner.visible = false
	_layer.add_child(_banner)
	_sub = _make_label(40)
	_sub.visible = false
	_layer.add_child(_sub)
	for id: StringName in [&"rush_end", &"stock_gain", &"stock_use", &"second_wind_fall", &"second_wind_return"]:
		AudioManager.get_stream(id)


## いまの RUSH の状態（SlotGame.rush_changed）。HUD を合わせる。世界の段階は出来事の演出の中で進める。
func on_changed(snap: Dictionary) -> void:
	var was_active := _active
	_snap = snap
	_active = bool(snap.get("active", false))
	if not _active:
		_panel.visible = false
		_shown_chain = -1
		_shown_total = 0.0
		if was_active:
			world.end()
		return
	# 上位 RUSH の専用の空（祝福演出の間は、演出が解放の瞬間まで出さない）
	world.domain = int(snap.get("rank", 0))
	_refresh_later.call_deferred()


## HUD の更新は 1 拍遅らせる（同じ回転で祝福演出が始まるなら、解放の瞬間まで出さないため）。
func _refresh_later() -> void:
	if _active and not _held:
		_refresh_panel()


## RUSH の出来事（SlotGame.rush_event）。ためておき、flush() でまとめて順に見せる。
func on_event(event: Dictionary) -> void:
	_queue.append(event)
	_flush_later.call_deferred()


## ためた出来事から突入と昇格を抜き出し、いちばん上のランクを返す（なければ -1）。見せるのは祝福演出。
func take_entry() -> int:
	var rank := -1
	var rest: Array[Dictionary] = []
	for e in _queue:
		if e.type == &"rush_enter":
			rank = maxi(rank, int(e.rank))
		elif e.type == &"rank_up":
			rank = maxi(rank, int(e.to))
		else:
			rest.append(e)
	_queue = rest
	return rank


## 全画面の 3D 戦闘の間は、RUSH の札を隠す。
func set_panel_shown(on: bool) -> void:
	_panel.modulate.a = 1.0 if on else 0.0


## 左の列に出ているときの、RUSH の表示の下端（画面の上から）。出ていなければ 0。
func left_bottom() -> float:
	return _panel.get_rect().end.y if _panel.visible and _panel.anchor_left == 0.0 else 0.0


## 祝福演出の間は、HUD の更新とほかの出来事を止めておく（解放の前に結果を見せないため）。
func hold(on: bool) -> void:
	_held = on
	world.hold_form = on
	if not on and _active:
		_refresh_panel()


## 祝福演出の解放の瞬間: 世界と HUD を、いまの RUSH の姿へ切り替える。
func enter_world() -> void:
	if _active and not _in_second_wind():
		_refresh_panel()
		world.domain = int(_snap.get("rank", 0))
		world.set_form(world.domain)
		world.set_stage(_want_stage(), 0.15)


func _want_stage() -> int:
	return world.stage_for(int(_snap.get("chain", 0)), int(_snap.get("rank", 0)))


func _flush_later() -> void:
	if not _queue.is_empty() and not _held:
		flush()


## ためた出来事を順に見せ、かかる秒数を返す（呼び出し側が次のレバーまでの待ちに使う）。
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


## レバーを引いた: 文字を片付ける（HUD と世界の状態は残る）。
func on_lever() -> void:
	_queue.clear()
	_kill_seq()
	_banner.visible = false
	_sub.visible = false
	world.on_lever()
	# 演出を打ち切ったぶん、世界の段階はいまの状態へ合わせておく
	if _active and not _in_second_wind():
		var want := _want_stage()
		if world.current_stage != want or world._gold < 0.99:
			world.set_stage(want, 0.3)


func reset() -> void:
	_queue.clear()
	_held = false
	_kill_seq()
	_banner.visible = false
	_sub.visible = false
	world.reset()
	on_changed({})


## デバッグ表示用。
func describe() -> String:
	return "RUSH の見た目：%s（F9 段階、F10 昇格の祝福演出、F11 継続、F12 SECOND WIND と復帰）　品質 %s（Q）" % [world.stage_name(), ["低", "中", "高"][FxSettings.vfx_quality]]


func _add_event(e: Dictionary) -> float:
	var chain := int(_snap.get("chain", 0))
	match e.type:
		&"rush_enter", &"rank_up":
			# ふつうは祝福演出（CelebrationDirector）が受け持ち、ここへは来ない。取りこぼしたときも世界と曲は合わせる
			_seq.tween_callback(func() -> void:
				enter_world()
				AudioManager.set_bgm(CelebrationDirector.RUSH_BGM.values()[clampi(int(_snap.get("rank", 0)), 0, 2)], 0.3))
			return 0.01
		&"continue_roll":
			if not bool(e.success) or chain <= 0:
				return 0.0
			var want := world.stage_for(chain, int(_snap.get("rank", 0)))
			var up := want > world.current_stage
			var milestone := up or (milestone_every > 0 and chain % milestone_every == 0)
			var d2 := 1.0 if milestone else 0.4
			_seq.tween_callback(func() -> void:
				if up:
					world.set_stage(want, 0.8)
				world.play_continue(chain, milestone))
			_seq.tween_interval(d2)
			return d2
		&"stock_consume":
			_seq.tween_callback(func() -> void: world.play_continue(chain, false, 3))
			_step("ストック使用", "残り %d" % int(e.stock), GOLD, 60, 0.7, &"stock_use")
			return 0.7
		&"stock_gain":
			if int(e.amount) <= 0:
				return 0.0
			_step("ストック ＋%d" % int(e.amount), "", GOLD, 56, pop_hold, &"stock_gain")
			return pop_hold
		&"second_wind_start":
			_seq.tween_callback(func() -> void: world.play_fade())
			_seq.tween_interval(1.0)
			_step("SECOND WIND", "残り %d 回" % int(e.spins), SECOND_WIND_COLOR, 72, 1.0, &"hum")
			return 2.0
		&"second_wind_spin":
			if bool(e.success) or bool(e.last):
				return 0.0
			_step("残り %d 回" % int(e.left), "", SECOND_WIND_COLOR, 56, pop_hold, &"count")
			return pop_hold
		&"second_wind_return":
			_seq.tween_callback(func() -> void: world.play_revive(world.stage_for(chain, int(_snap.get("rank", 0)))))
			_seq.tween_interval(0.8)
			return 0.8
		&"rush_end":
			if int(e.chain) <= 0:
				return 0.0
			_step("RUSH 終了", "%d 連　TOTAL %d" % [int(e.chain), int(e.total_damage)], INK, 76, result_hold, &"rush_end")
			return result_hold
		&"heaven_door":
			_step("天国の扉", "設定が最高に達した", GOLD, 76, 1.2, &"bell")
			return 1.2
	return 0.0


## 短い文字 1 つぶんを列へ足す（出す → 保つ → 消す）。リールより上に出す。
func _step(text: String, sub: String, color: Color, size: int, hold: float, sound: StringName) -> void:
	_seq.tween_callback(func() -> void:
		_show(_banner, text, color, size, 0.0)
		_sub.visible = sub != ""
		if sub != "":
			_show(_sub, sub, INK, 40, size * 0.78)
		AudioManager.play(sound, -3.0))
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
	l.scale = Vector2.ONE * (1.6 if l == _banner else 1.0)
	l.visible = true


func _kill_seq() -> void:
	if _seq:
		_seq.kill()
		_seq = null


func _in_second_wind() -> bool:
	return int(_snap.get("second_wind_left", 0)) > 0 and String(_snap.get("rush_name", "")) == "SECOND WIND"


func _rank_name(rank: int) -> String:
	return RANK_NAMES[clampi(rank, 0, RANK_NAMES.size() - 1)]


## HUD の中身を、いまの状態（成立した結果）に合わせる。
func _refresh_panel() -> void:
	var snap := _snap
	var wind := _in_second_wind()
	var color := SECOND_WIND_COLOR if wind else GOLD
	_panel.visible = true
	_title.text = String(snap.rush_name)
	_title.add_theme_color_override("font_color", color.lightened(0.25))
	var chain := int(snap.chain)
	if wind:
		_chain.text = "残り %d" % int(snap.second_wind_left)
		_chain_unit.text = "回"
	elif chain <= 0:
		_chain.text = "START"
		_chain_unit.text = ""
	else:
		_chain.text = "%d" % chain
		_chain_unit.text = "連"
	_chain.add_theme_font_size_override("font_size", 44 if (wind or chain <= 0) else 72)
	if chain != _shown_chain and chain > 0 and not wind:
		# 連が増えた瞬間に数字を弾ませる
		_chain.pivot_offset = _chain.size * 0.5
		_chain.scale = Vector2.ONE * 1.35
		_chain.create_tween().set_ignore_time_scale(true).tween_property(_chain, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_shown_chain = chain
	# 合計は数え上げる
	var target := float(int(snap.total_damage))
	if _count:
		_count.kill()
	if target < _shown_total:
		_shown_total = target
	_count = create_tween().set_ignore_time_scale(true)
	_count.tween_method(func(v: float) -> void:
		_shown_total = v
		_total.text = "TOTAL %d" % int(round(v)), _shown_total, target, 0.45)
	_attack.text = "×%.1f" % (int(snap.attack_percent) / 100.0)
	_rate.text = "継続 --" if wind else "継続 %d%%" % (int(snap.continue_bp) / 100)
	_stock.total = int(snap.stock_max)
	_stock.left = int(snap.stock)
	_stock.color = color
	_stock.custom_minimum_size = Vector2(22.0 * _stock.total, 22.0)
	_stock.queue_redraw()
	var sb: StyleBoxFlat = _panel.get_theme_stylebox("panel")
	sb.border_color = color


## 左なら「このターンの役」の下（右には敵が立つ）。協力のときは左に仲間の一覧があるので、右の「まとめ」の下に出す。
func set_panel_side(left: bool) -> void:
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT if left else Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_END if left else Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = 28.0 if left else -328.0
	_panel.offset_right = 328.0 if left else -28.0
	_panel.offset_top = 312.0 if left else 412.0


func _build_panel() -> void:
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = NAVY
	sb.border_color = GOLD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.custom_minimum_size = Vector2(300, 0)
	set_panel_side(true)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_layer.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(box)
	_title = _panel_label(28)
	box.add_child(_title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	_chain = _panel_label(72)
	row.add_child(_chain)
	_chain_unit = _panel_label(38)
	_chain_unit.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(_chain_unit)
	box.add_child(Divider.new())
	_total = _panel_label(30)
	box.add_child(_total)
	_attack = _panel_label(24)
	_attack.add_theme_color_override("font_color", GOLD.lightened(0.2))
	box.add_child(_attack)
	box.add_child(Divider.new())
	var small := HBoxContainer.new()
	small.alignment = BoxContainer.ALIGNMENT_CENTER
	small.add_theme_constant_override("separation", 14)
	box.add_child(small)
	_rate = _panel_label(22)
	small.add_child(_rate)
	_stock = StockGems.new()
	_stock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	small.add_child(_stock)


func _panel_label(size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.10, 0.8))
	l.add_theme_constant_override("outline_size", 5)
	return l


func _make_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0.10, 0.05, 0.02, 0.95))
	l.add_theme_constant_override("outline_size", 12)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## ストックの数（ひし形）。
class StockGems extends Control:
	var total := 5
	var left := 0
	var color := Color.WHITE

	func _draw() -> void:
		for i in total:
			var c := Vector2(11.0 + 22.0 * i, size.y * 0.5)
			var pts := PackedVector2Array([c + Vector2(0, -9), c + Vector2(8, 0), c + Vector2(0, 9), c + Vector2(-8, 0)])
			if i < left:
				draw_colored_polygon(pts, color.lightened(0.2))
			pts.append(pts[0])
			draw_polyline(pts, Color(1, 1, 1, 0.8) if i < left else Color(1, 1, 1, 0.3), 2.0, true)


## 細い金の線と、中央のひし形の飾り。
class Divider extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(0, 18)

	func _draw() -> void:
		var y := size.y * 0.5
		var c := Vector2(size.x * 0.5, y)
		var col := Color(1.0, 0.82, 0.42, 0.85)
		draw_line(Vector2(8, y), Vector2(c.x - 14, y), col, 1.5, true)
		draw_line(Vector2(c.x + 14, y), Vector2(size.x - 8, y), col, 1.5, true)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(7, 0), c + Vector2(0, 6), c + Vector2(-7, 0)]), Color(0.45, 0.95, 0.90))
