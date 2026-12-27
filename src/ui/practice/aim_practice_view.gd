class_name AimPracticeView
extends Control
## 練習モードの表示。左に記録、右に設定。数えるのは AimStats で、ここは見せるだけ。

const WIDTH := 540.0
const GRADES := ["PERFECT", "GREAT", "GOOD", "MISS"]
const MODES := ["3 本続けて", "左だけ", "中だけ", "右だけ"]

var practice: AimPractice

var _options: VBoxContainer
var _tabs: Array[Button] = []
var _help: Label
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
	box.add_child(GameTheme.label("直近 %d 回（上が LATE、下が EARLY）" % AimStats.RECENT, &"note", GameTheme.SUB))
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
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	box.add_child(tabs)
	for i in 2:
		var b := UiKit.button(tabs, ["練習", "検証（補助の比較）"][i], func() -> void:
			AimPractice.open_lab = i == 1
			rebuild_options())
		UiSkin.style_button(b, 10)
		_tabs.append(b)
	UiKit.option(box, "止めるリール", MODES, 0, func(i: int) -> void: practice.set_single(i - 1))
	UiKit.check(box, "次の回転を自動で始める", practice.auto_spin, func(on: bool) -> void: practice.auto_spin = on)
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
	_help = GameTheme.label("SPACE：回す　J / K / L：止める　1〜4：速さ\n← → ↑：刻印を選ぶ（右下の刻印盤はクリックでも）", &"note", GameTheme.SUB)
	box.add_child(_help)
	rebuild_options()


## 設定の並びを作り直す（キーで変えたときに、つまみの位置を合わせる）。
func rebuild_options() -> void:
	for c in _options.get_children():
		_options.remove_child(c)
		c.queue_free()
	for i in 2:
		_tabs[i].disabled = (i == 1) == AimPractice.open_lab
	_help.visible = not AimPractice.open_lab
	if AimPractice.open_lab:
		_lab_options(_options)
	else:
		UiKit.heading(_options, "目押しの設定（本番と共通）")
		PauseMenu.aim_options(_options, true)
	refresh()


## 検証のページ: 比較用の組み合わせと、細かい調整。すべてその場で変わる。目で追う光の濃さと長さは保存しない（決まったら data/aim_assist.tres へ写す）。
func _lab_options(box: Node) -> void:
	var cfg := AimAssist.config
	var keep := practice.game.rules.aim_window_choices
	var presets: Array = FxSettings.AIM_PRESET_NAMES.duplicate()
	presets.append("そのほか")
	UiKit.option(box, "組み合わせ", presets, posmod(FxSettings.aim_preset(), presets.size()), func(i: int) -> void:
		if i < FxSettings.AIM_PRESET_NAMES.size():
			FxSettings.apply_aim_preset(i)
		rebuild_options.call_deferred())
	var again := func() -> void: rebuild_options.call_deferred()
	var row := _pair(box)
	UiKit.option(row, "PERFECT の幅", Array(keep).map(func(w: int) -> String: return "%.1f 倍" % (w / 100.0)), keep.find(FxSettings.aim_window_percent), func(i: int) -> void:
		FxSettings.aim_window_percent = keep[i]
		again.call())
	UiKit.check(row, "連続で広げる", FxSettings.aim_chain, func(on: bool) -> void:
		FxSettings.aim_chain = on
		again.call())
	row = _pair(box)
	UiKit.option(row, "予兆音", FxSettings.AIM_CUE_NAMES, FxSettings.aim_cue, func(i: int) -> void:
		FxSettings.aim_cue = i
		again.call())
	var leads := [100, 150, 200, 250]
	UiKit.option(row, "C は", leads.map(func(v: int) -> String: return "%dms 前" % v), leads.find(FxSettings.aim_cue_lead_ms), func(i: int) -> void: FxSettings.aim_cue_lead_ms = leads[i])
	UiKit.slider(box, "予兆音の音量", 0.0, 1.0, 0.05, FxSettings.aim_cue_volume, func(v: float) -> void: FxSettings.aim_cue_volume = v)
	row = _pair(box)
	UiKit.check(row, "目で追う光", FxSettings.aim_visual, func(on: bool) -> void:
		FxSettings.aim_visual = on
		again.call())
	UiKit.check(row, "判定ラインの照準", FxSettings.aim_guide, func(on: bool) -> void: FxSettings.aim_guide = on)
	for item: Array in [["残像の濃さ", &"trail_strength", 0.0], ["残像の長さ", &"trail_length", 0.05], ["近づく光", &"close_glow", 0.0], ["ほかの絵柄", &"other_brightness", 0.3]]:
		UiKit.slider(box, item[0], item[2], 1.0, 0.05, cfg.get(item[1]), func(v: float) -> void:
			cfg.set(item[1], v)
			practice.aim_assist.apply())
	row = _pair(box)
	UiKit.option(row, "速さ", SlotConfig.SPEED_MODES.map(func(v: float) -> String: return "%d コマ/秒" % v), FxSettings.reel_speed_mode, func(i: int) -> void: FxSettings.reel_speed_mode = i)
	var slows := [100, 70, 50, 30]
	UiKit.option(row, "回転", ["通常", "70%", "50%", "30%"], slows.find(practice.slow_percent), func(i: int) -> void: practice.set_slow(slows[i]))
	UiKit.slider(box, "入力の補正", -FxSettings.OFFSET_LIMIT, FxSettings.OFFSET_LIMIT, FxSettings.OFFSET_STEP, FxSettings.input_offset_ms, func(v: float) -> void: FxSettings.input_offset_ms = int(v))
	UiSkin.style_button(UiKit.button(box, "結果をコピー（表計算に貼れる）", practice.export_stats), 10)
	for o: Node in box.find_children("*", "OptionButton", true, false):   # 2 つ並べる行は、見出しの幅を詰める
		if o.get_parent().get_parent() != box:
			(o.get_parent().get_child(0) as Label).custom_minimum_size.x = 0


func _pair(box: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	return row


func refresh() -> void:
	if practice == null or _head == null:
		return
	var s := practice.stats()
	var n := s.count()
	_head.text = "%s %d コマ/秒　判定 %s　補正 %dms　%d 回" % [SlotConfig.SPEED_NAMES[FxSettings.reel_speed_mode], SlotConfig.SPEED_MODES[FxSettings.reel_speed_mode],
		("現行" if FxSettings.aim_window_percent == 100 else "%.1f 倍" % (FxSettings.aim_window_percent / 100.0)) + ("＋連続" if FxSettings.aim_chain else ""), FxSettings.input_offset_ms, n]
	var g := AimStats.grades(s.records)
	for i in 4:
		_rates[i].text = "%s　%d 回" % [_percent(g[i], n), g[i]]
		_bars[i].size.x = 220.0 * g[i] / maxi(n, 1)
	var mean := AimStats.mean_abs_usec(s.records)
	var sd := AimStats.sd_usec(s.records)
	var all := AimStats.all_perfect(s.records)
	_error.text = "平均のずれ　%s　ばらつき　%s\nALL PERFECT　%s（%d / %d 回転）" % ["%.1fms" % (mean / 1000.0) if mean >= 0 else "—", "%.1fms" % (sd / 1000.0) if sd >= 0 else "—", _percent(all[0], all[1]), all[0], all[1]]
	var el := AimStats.early_late(s.records)
	var t := AimStats.tendency_usec(s.records) / 1000.0
	var miss := AimStats.missed_sides(s.records)
	_trend.text = "傾向　%s　　外した向き　EARLY %s・LATE %s" % [_trend_text(t, el[0] + el[1]), _percent(miss[0], n), _percent(miss[1], n)]
	var laps := AimStats.mean_of(s.records, "laps")
	var op := AimStats.mean_of(s.records, "spin_usec")
	_streak.text = "連続 PERFECT　いま %d　最高 %d\n1 本を止めるまで　%s　　1 回転の操作　%s" % [s.streak, practice.best_streak(), "%.1f 周" % laps if laps >= 0.0 else "—", "%.1f 秒" % (op / 1e6) if op >= 0.0 else "—"]
	# 同じ停止を、もう一方の幅で評価したら
	var widths := PackedStringArray()
	for w in practice.game.rules.aim_window_choices:
		widths.append("%.1f 倍 %s" % [w / 100.0, _percent(AimStats.grades_with(s.records, AimPractice.RULES, w)[0], n)])
	_compare.text = "同じ停止を別の幅で数えた PERFECT\n　" + "　".join(widths)
	if AimPractice.open_lab:
		var by := PackedStringArray(["組み合わせごと（± はばらつき）"])
		for i in FxSettings.AIM_PRESET_NAMES.size():
			var pb := practice.stats_of_preset(i)
			var pc := pb.count() if pb != null else 0
			if pc == 0:
				by.append("　%s　まだ" % FxSettings.AIM_PRESET_NAMES[i])
				continue
			var pa := AimStats.all_perfect(pb.records)
			by.append("　%s　PERFECT %s　ALL %s　±%.0fms（%d 回）" % [FxSettings.AIM_PRESET_NAMES[i], _percent(AimStats.grades(pb.records)[0], pc), _percent(pa[0], pa[1]), AimStats.sd_usec(pb.records) / 1000.0, pc])
		_table.text = "\n".join(by)
	else:
		_table.text = _speed_table()
	var to := s.suggested_offset_ms(FxSettings.input_offset_ms)
	_suggest.disabled = to == FxSettings.input_offset_ms
	_suggest.text = "記録から：補正を %+dms にする" % to if not _suggest.disabled else "補正の提案　なし（刻印を %d 回狙うと出る）" % AimStats.SUGGEST_MIN if n < AimStats.SUGGEST_MIN else "補正の提案　いまのままでよい"
	_strip.queue_redraw()


func _speed_table() -> String:
	var rows := PackedStringArray(["速さごと（この判定の幅と補正での、今回の記録）"])
	for mode in SlotConfig.SPEED_MODES.size():
		var b := practice.stats_of(mode)
		var c := b.count() if b != null else 0
		if c == 0:
			rows.append("　%d コマ/秒　まだ" % SlotConfig.SPEED_MODES[mode])
			continue
		var bg := AimStats.grades(b.records)
		rows.append("　%d コマ/秒　PERFECT %s　GOOD以上 %s（%d 回）" % [SlotConfig.SPEED_MODES[mode], _percent(bg[0], c), _percent(c - bg[3], c), c])
	return "\n".join(rows)


func _percent(v: int, n: int) -> String:
	return "%d%%" % roundi(v * 100.0 / n) if n > 0 else "—"


func _trend_text(ms: float, n: int) -> String:
	if n == 0:
		return "—"
	if absf(ms) < 3.0:
		return "かたよりなし"
	return "%.0fms %s" % [absf(ms), "LATE" if ms > 0.0 else "EARLY"]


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
