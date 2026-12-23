class_name AimPracticeView
extends Control
## 練習モードの表示。左に記録、右に設定。数えるのは AimStats で、ここは見せるだけ。

const WIDTH := 540.0
const GRADES := ["PERFECT", "GREAT", "GOOD", "MISS"]
const MODES := ["3 本続けて", "左だけ", "中だけ", "右だけ"]

var practice: AimPractice

var _options: VBoxContainer
var _head: Label
var _rates: Array[Label] = []
var _bars: Array[ColorRect] = []
var _error: Label
var _trend: Label
var _streak: Label
var _strip: Control
var _table: Label
var _compare: Label
var _suggest: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_stats()
	_build_options()


func _panel(right: bool) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiSkin.panel(26))
	p.custom_minimum_size.x = WIDTH
	add_child(p)
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT if right else Control.PRESET_TOP_LEFT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END
	p.position += Vector2(-20 if right else 20, 20)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	p.add_child(box)
	return box


func _build_stats() -> void:
	var box := _panel(false)
	box.add_child(GameTheme.label("目押しの練習", &"heading", GameTheme.HILITE))
	_head = GameTheme.label("", &"note", GameTheme.SUB)
	box.add_child(_head)
	for i in 4:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var color: Color = BattleHud.GRADE_COLORS[GRADES[i]]
		var l := GameTheme.label(GRADES[i], &"note", color)
		l.custom_minimum_size.x = 104
		row.add_child(l)
		var track := ColorRect.new()
		track.color = Color(GameTheme.BG, 0.9)
		track.custom_minimum_size = Vector2(220, 12)
		track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(track)
		var bar := ColorRect.new()
		bar.color = color
		bar.size = Vector2(0, 12)
		track.add_child(bar)
		_bars.append(bar)
		var rate := GameTheme.label("", &"note", GameTheme.TEXT)
		row.add_child(rate)
		_rates.append(rate)
		box.add_child(row)
	_error = _line(box)
	_trend = _line(box)
	_streak = _line(box)
	box.add_child(GameTheme.label("直近 %d 回（上が遅い、下が早い）" % AimStats.RECENT, &"note", GameTheme.SUB))
	_strip = Control.new()
	_strip.custom_minimum_size = Vector2(0, 96)
	_strip.draw.connect(_draw_strip)
	box.add_child(_strip)
	_compare = _line(box)
	_table = _line(box)


func _line(box: Node) -> Label:
	var l := GameTheme.label("", &"note", GameTheme.TEXT)
	box.add_child(l)
	return l


func _build_options() -> void:
	var box := _panel(true)
	UiKit.heading(box, "練習のしかた")
	UiKit.option(box, "止めるリール", MODES, 0, func(i: int) -> void: practice.set_single(i - 1))
	UiKit.check(box, "次の回転を自動で始める", practice.auto_spin, func(on: bool) -> void: practice.auto_spin = on)
	UiKit.heading(box, "目押しの設定（本番と共通）")
	_options = VBoxContainer.new()
	_options.add_theme_constant_override("separation", 8)
	box.add_child(_options)
	_suggest = UiKit.button(box, "", practice.apply_suggestion)
	UiSkin.style_button(_suggest, 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	UiSkin.style_button(UiKit.button(row, "記録を消す（R）", practice.clear_stats), 10)
	UiSkin.style_button(UiKit.button(row, "戻る（Esc）", practice.leave), 10)
	box.add_child(GameTheme.label("SPACE：回す　J / K / L：止める　1〜4：速さ\n← → ↑：刻印を選ぶ（右下の刻印盤はクリックでも）", &"note", GameTheme.SUB))
	rebuild_options()


## 設定の並びを作り直す（キーで変えたときに、つまみの位置を合わせる）。
func rebuild_options() -> void:
	for c in _options.get_children():
		_options.remove_child(c)
		c.queue_free()
	PauseMenu.aim_options(_options, true)


func refresh() -> void:
	if practice == null or _head == null:
		return
	var s := practice.stats()
	var n := s.count()
	_head.text = "%s %d コマ/秒　判定 %s　補正 %dms　%d 回" % [SlotConfig.SPEED_NAMES[FxSettings.reel_speed_mode], SlotConfig.SPEED_MODES[FxSettings.reel_speed_mode],
		"緩和案" if FxSettings.aim_relaxed else "現行", FxSettings.input_offset_ms, n]
	var g := AimStats.grades(s.records)
	for i in 4:
		_rates[i].text = "%s　%d 回" % [_percent(g[i], n), g[i]]
		_bars[i].size.x = 220.0 * g[i] / maxi(n, 1)
	var mean := AimStats.mean_abs_usec(s.records)
	_error.text = "平均のずれ　%s" % ("%.1fms" % (mean / 1000.0) if mean >= 0 else "—")
	var el := AimStats.early_late(s.records)
	var t := AimStats.tendency_usec(s.records) / 1000.0
	_trend.text = "傾向　%s（早い %d 回・遅い %d 回）" % [_trend_text(t, el[0] + el[1]), el[0], el[1]]
	_streak.text = "連続 PERFECT　いま %d　最高 %d" % [s.streak, practice.best_streak()]
	# 同じ停止を、もう一方の幅で評価したら
	var other := AimStats.grades_with(s.records, AimPractice.RULES, not FxSettings.aim_relaxed)
	_compare.text = "同じ停止を%sで数えると　PERFECT %s　GOOD以上 %s" % ["現行の幅" if FxSettings.aim_relaxed else "緩和案", _percent(other[0], n), _percent(n - other[3], n)]
	var rows := PackedStringArray(["速さごと（この判定の幅と補正での、今回の記録）"])
	for mode in SlotConfig.SPEED_MODES.size():
		var b := practice.stats_of(mode)
		var c := b.count() if b != null else 0
		if c == 0:
			rows.append("　%d コマ/秒　まだ" % SlotConfig.SPEED_MODES[mode])
			continue
		var bg := AimStats.grades(b.records)
		rows.append("　%d コマ/秒　PERFECT %s　GOOD以上 %s（%d 回）" % [SlotConfig.SPEED_MODES[mode], _percent(bg[0], c), _percent(c - bg[3], c), c])
	_table.text = "\n".join(rows)
	var to := s.suggested_offset_ms(FxSettings.input_offset_ms)
	_suggest.disabled = to == FxSettings.input_offset_ms
	_suggest.text = "記録から：補正を %+dms にする" % to if not _suggest.disabled else "補正の提案　なし（刻印を %d 回狙うと出る）" % AimStats.SUGGEST_MIN if n < AimStats.SUGGEST_MIN else "補正の提案　いまのままでよい"
	_strip.queue_redraw()


func _percent(v: int, n: int) -> String:
	return "%d%%" % roundi(v * 100.0 / n) if n > 0 else "—"


func _trend_text(ms: float, n: int) -> String:
	if n == 0:
		return "—"
	if absf(ms) < 3.0:
		return "かたよりなし"
	return "%.0fms %s" % [absf(ms), "遅い" if ms > 0.0 else "早い"]


## 直近の停止を左から並べる。棒の長さと向きがずれ、色が評価。刻印なし・遠い停止は点だけ。
func _draw_strip() -> void:
	var w := _strip.size.x / AimStats.RECENT
	var mid := _strip.size.y * 0.5
	_strip.draw_line(Vector2(0, mid), Vector2(_strip.size.x, mid), Color(GameTheme.GOLD, 0.5), 1.0)
	var list := practice.stats().recent()
	for i in list.size():
		var r := list[i]
		var color: Color = BattleHud.GRADE_COLORS[GRADES[clampi(int(r.grade), 0, 3)]]
		var x := i * w + w * 0.5
		if r.known:
			# 中央からの長さは 100ms でいっぱい
			var y := clampf(-r.late_usec / 100000.0, -1.0, 1.0) * (mid - 4.0)
			_strip.draw_line(Vector2(x, mid), Vector2(x, mid + y), Color(color, 0.8), w * 0.4)
			_strip.draw_circle(Vector2(x, mid + y), w * 0.28, color)
		else:
			_strip.draw_circle(Vector2(x, mid), w * 0.2, Color(color, 0.7))
