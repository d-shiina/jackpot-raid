class_name SoundTest
extends Control
## 開発用のサウンドテスト画面（scenes/sound_test.tscn）。ゲームを進めずに効果音を試聴する。
##
## ・音源一覧（分類ごと）／個別再生／連続再生／A/B 比較／音量・ピッチ／VFX との同期表示／お気に入り／採用
## ・通常スピン→大当たり→RUSH 突入、運命干渉、SECOND WIND、RUSH 連チャンの通し再生
## キー: Space 再生、S 停止、A/B それぞれ再生、Tab で A/B 交互、F お気に入り、↑↓ 選択

const FAV_FILE := "user://sound_favorites.cfg"

var _tree: Tree
var _info: RichTextLabel
var _sync: SyncView
var _ab_label: Label
var _volume_db := 0.0
var _pitch := 1.0
var _selected: StringName = &""
var _ab: Array[StringName] = [&"", &""]
var _ab_turn := 0
var _favorites: Dictionary = {}
var _seq_token := 0
var _bgm_on := false
var _items: Dictionary = {}   # 音ID → TreeItem


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_load_favorites()
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.09, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 16
	root.offset_top = 16
	root.offset_right = -16
	root.offset_bottom = -16
	root.add_theme_constant_override("separation", 16)
	add_child(root)

	# 左: 一覧
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 560
	root.add_child(left)
	UiKit.heading(left, "サウンドテスト（%d 音源）" % AudioManager.sounds.size())
	_tree = Tree.new()
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.hide_root = true
	_tree.add_theme_font_size_override("font_size", 18)
	_tree.item_selected.connect(_on_tree_selected)
	_tree.item_activated.connect(func() -> void: _play_selected())
	left.add_child(_tree)
	_build_tree()

	# 中央: 操作
	var mid := VBoxContainer.new()
	mid.custom_minimum_size.x = 560
	mid.add_theme_constant_override("separation", 8)
	root.add_child(mid)
	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.fit_content = true
	_info.custom_minimum_size = Vector2(540, 150)
	_info.add_theme_font_size_override("normal_font_size", 18)
	mid.add_child(_info)
	var g1 := GridContainer.new()
	g1.columns = 3
	mid.add_child(g1)
	UiKit.button(g1, "▶ 再生 [Space]", _play_selected)
	UiKit.button(g1, "■ 停止 [S]", _stop)
	UiKit.button(g1, "★ お気に入り [F]", _toggle_favorite)
	UiKit.button(g1, "この候補を採用", _adopt)
	UiKit.button(g1, "分類を連続再生", _play_category)
	UiKit.button(g1, "全音源を連続再生", _play_all)
	UiKit.heading(mid, "A/B 比較")
	var g2 := GridContainer.new()
	g2.columns = 3
	mid.add_child(g2)
	UiKit.button(g2, "A に設定", func() -> void: _set_ab(0))
	UiKit.button(g2, "B に設定", func() -> void: _set_ab(1))
	UiKit.button(g2, "A/B 交互 [Tab]", _play_ab_next)
	UiKit.button(g2, "A を再生 [A]", func() -> void: _play_ab(0))
	UiKit.button(g2, "B を再生 [B]", func() -> void: _play_ab(1))
	UiKit.button(g2, "A→B 続けて", _play_ab_pair)
	_ab_label = Label.new()
	_ab_label.add_theme_font_size_override("font_size", 18)
	mid.add_child(_ab_label)
	_update_ab_label()
	UiKit.heading(mid, "調整")
	UiKit.slider(mid, "音量 dB", -24.0, 6.0, 0.5, 0.0, func(v: float) -> void: _volume_db = v)
	UiKit.slider(mid, "ピッチ", 0.5, 2.0, 0.01, 1.0, func(v: float) -> void: _pitch = v)
	for bus: StringName in AudioManager.BUSES:
		UiKit.slider(mid, "バス %s" % bus, 0.0, 1.0, 0.01, AudioManager.get_bus_volume(bus),
			func(v: float) -> void: AudioManager.set_bus_volume(bus, v))

	# 右: 通し再生と VFX 同期
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	root.add_child(right)
	UiKit.heading(right, "通し再生（採用中の候補で鳴る）")
	var g3 := GridContainer.new()
	g3.columns = 2
	right.add_child(g3)
	UiKit.button(g3, "通常スピン→大当たり→RUSH突入", _demo_spin_to_rush)
	UiKit.button(g3, "通常スピン（役なし／役あり）", _demo_spins)
	UiKit.button(g3, "先告知 通常→強→プレミア", _demo_announce)
	UiKit.button(g3, "RUSH 連チャン 1→25", _demo_rush_chain)
	UiKit.button(g3, "運命干渉（スロー）→目押し成功", _demo_fate)
	UiKit.button(g3, "SECOND WIND", _demo_second_wind)
	UiKit.check(right, "BGM を流す（ダッキングの確認）", false, func(on: bool) -> void:
		_bgm_on = on
		if on:
			AudioManager.set_bgm(&"bgm_battle", 0.5)
		else:
			AudioManager.stop_bgm(0.3))
	var g4 := GridContainer.new()
	g4.columns = 4
	right.add_child(g4)
	for b: Array in [["通常戦闘", &"bgm_battle"], ["RUSH", &"bgm_rush"], ["HEAVEN'S GATE", &"bgm_heavens"], ["GOD'S DOMAIN", &"bgm_gods"]]:
		UiKit.button(g4, "BGM " + str(b[0]), func() -> void:
			_bgm_on = true
			AudioManager.set_bgm(b[1], 0.4))
	UiKit.heading(right, "VFX 同期（赤線＝演出の合図。再生位置に合わせて光る）")
	_sync = SyncView.new()
	_sync.custom_minimum_size = Vector2(600, 420)
	_sync.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_sync)

	var first := _tree.get_root().get_first_child()
	if first and first.get_first_child():
		first.get_first_child().select(0)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).keycode:
		KEY_SPACE: _play_selected()
		KEY_S: _stop()
		KEY_A: _play_ab(0)
		KEY_B: _play_ab(1)
		KEY_TAB: _play_ab_next()
		KEY_F: _toggle_favorite()
		_: return
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 一覧

func _build_tree() -> void:
	_tree.clear()
	_items.clear()
	var root := _tree.create_item()
	var cats: Dictionary = {}
	if not _favorites.is_empty():
		cats["★ お気に入り"] = _tree.create_item(root)
		(cats["★ お気に入り"] as TreeItem).set_text(0, "★ お気に入り")
	for id: StringName in AudioManager.sounds:
		var e: Dictionary = AudioManager.sounds[id]
		var cat: String = e["cat"]
		if not cats.has(cat):
			var c := _tree.create_item(root)
			c.set_text(0, cat)
			c.set_selectable(0, false)
			c.set_custom_color(0, Palette.GOLD_LIGHT)
			cats[cat] = c
		var it := _tree.create_item(cats[cat])
		it.set_metadata(0, id)
		_items[id] = it
		if _favorites.has(id):
			var f := _tree.create_item(cats["★ お気に入り"])
			f.set_metadata(0, id)
	_refresh_labels()


func _refresh_labels() -> void:
	var stack: Array[TreeItem] = [_tree.get_root()]
	while not stack.is_empty():
		var it: TreeItem = stack.pop_back()
		var c := it.get_first_child()
		while c:
			stack.append(c)
			c = c.get_next()
		var meta: Variant = it.get_metadata(0)
		if meta == null:
			continue
		var id := StringName(meta)
		var e: Dictionary = AudioManager.sounds[id]
		var g := StringName(e["group"])
		var adopted: bool = AudioManager.variant_groups.has(g) and AudioManager.choices.get(g) == id
		it.set_text(0, "%s%s  (%.2fs)%s" % ["★ " if _favorites.has(id) else "", id, float(e["length"]),
			"  ［採用］" if adopted else ""])


func _on_tree_selected() -> void:
	var it := _tree.get_selected()
	if it == null or it.get_metadata(0) == null:
		return
	_selected = StringName(it.get_metadata(0))
	var e: Dictionary = AudioManager.sounds[_selected]
	var g := StringName(e["group"])
	var cands: Array = AudioManager.groups[g]
	_info.text = "[b][color=#f9dc85]%s[/color][/b]\n%s\n長さ %.2f 秒 ／ バス %s%s\n候補グループ %s（%d 案、採用中 %s）" % [
		_selected, e["desc"], float(e["length"]), e["bus"], " ／ ループ" if bool(e["loop"]) else "",
		g, cands.size(), AudioManager.choices.get(g, "-")]
	_sync.setup(_selected, float(e["length"]), e["markers"])


# ---------------------------------------------------------------- 再生

func _play_id(id: StringName) -> void:
	if id == &"":
		return
	var e: Dictionary = AudioManager.sounds.get(id, {})
	if bool(e.get("loop", false)):
		AudioManager.stop_loop(id, 0.02)
		AudioManager.start_loop(id, _volume_db, 0.02)
		AudioManager.set_loop_pitch(id, _pitch)
		get_tree().create_timer(3.0).timeout.connect(func() -> void: AudioManager.stop_loop(id, 0.2))
	else:
		AudioManager.play(id, _volume_db, _pitch)
	if not e.is_empty():
		_sync.setup(id, float(e["length"]), e["markers"])
		_sync.start(_pitch)


func _play_selected() -> void:
	_play_id(_selected)


func _stop() -> void:
	_seq_token += 1
	AudioManager.stop_all()
	AudioManager.set_slow_motion(false, 0.05)
	_sync.stop()


func _play_list(ids: Array, gap: float) -> void:
	_seq_token += 1
	var token := _seq_token
	for id: StringName in ids:
		if token != _seq_token:
			return
		_select(id)
		_play_id(id)
		var len_s := minf(float(AudioManager.sounds[id]["length"]), 3.0) / _pitch
		await get_tree().create_timer(len_s + gap).timeout


func _play_category() -> void:
	if _selected == &"":
		return
	var cat: String = AudioManager.sounds[_selected]["cat"]
	var ids: Array = []
	for id: StringName in AudioManager.sounds:
		if AudioManager.sounds[id]["cat"] == cat:
			ids.append(id)
	_play_list(ids, 0.5)


func _play_all() -> void:
	_play_list(AudioManager.sounds.keys(), 0.4)


func _select(id: StringName) -> void:
	if _items.has(id):
		(_items[id] as TreeItem).select(0)
		_tree.scroll_to_item(_items[id])


# ---------------------------------------------------------------- A/B・お気に入り・採用

func _set_ab(slot: int) -> void:
	_ab[slot] = _selected
	_update_ab_label()


func _update_ab_label() -> void:
	_ab_label.text = "A: %s    B: %s" % [_ab[0] if _ab[0] != &"" else "（未設定）", _ab[1] if _ab[1] != &"" else "（未設定）"]


func _play_ab(slot: int) -> void:
	_ab_turn = slot
	_play_id(_ab[slot])
	_ab_label.text = "A: %s    B: %s    ← いま %s" % [_ab[0], _ab[1], "A" if slot == 0 else "B"]


func _play_ab_next() -> void:
	_play_ab(_ab_turn)
	_ab_turn = 1 - _ab_turn


func _play_ab_pair() -> void:
	if _ab[0] == &"" or _ab[1] == &"":
		return
	_play_list([_ab[0], _ab[1]], 0.8)


func _toggle_favorite() -> void:
	if _selected == &"":
		return
	if _favorites.has(_selected):
		_favorites.erase(_selected)
	else:
		_favorites[_selected] = true
	var cfg := ConfigFile.new()
	cfg.set_value("favorites", "ids", _favorites.keys().map(func(k: StringName) -> String: return String(k)))
	cfg.save(FAV_FILE)
	var keep := _selected
	_build_tree()
	_select(keep)


func _load_favorites() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FAV_FILE) == OK:
		for s: String in cfg.get_value("favorites", "ids", []):
			if AudioManager.sounds.has(StringName(s)):
				_favorites[StringName(s)] = true


func _adopt() -> void:
	if _selected == &"":
		return
	var g := StringName(AudioManager.sounds[_selected]["group"])
	if not AudioManager.variant_groups.has(g):
		return
	AudioManager.set_choice(g, _selected)
	_refresh_labels()
	_on_tree_selected()


# ---------------------------------------------------------------- 通し再生

func _wait(sec: float, token: int) -> bool:
	await get_tree().create_timer(sec).timeout
	return token == _seq_token


## ゲームと同じ呼び方（AudioManager の API）で 1 回転を鳴らす。
func _spin(token: int, win: bool, announce: StringName = &"") -> bool:
	AudioManager.play(&"lever_on")
	if announce != &"":
		AudioManager.play(announce)
	AudioManager.play(&"reel_start")
	AudioManager.start_reel_spin(1.0)
	if not await _wait(1.1, token):
		return false
	for k in 3:
		AudioManager.play(&"stop_button")
		AudioManager.play_reel_stop(k, win and k == 2)
		AudioManager.on_reel_stopped(2 - k)
		if k < 2 and not await _wait(0.45, token):
			return false
	return true


func _begin_seq() -> int:
	_seq_token += 1
	AudioManager.stop_all()
	return _seq_token


func _demo_spins() -> void:
	var t := _begin_seq()
	if not await _spin(t, false):
		return
	if not await _wait(1.0, t):
		return
	await _spin(t, true)


func _demo_spin_to_rush() -> void:
	var t := _begin_seq()
	if not await _spin(t, true):
		return
	if not await _wait(1.2, t):
		return
	if not await _spin(t, false, &"announce_strong"):
		return
	_sync.setup(AudioManager.resolve(&"jackpot_confirm"), 1.65, AudioManager.sounds[AudioManager.resolve(&"jackpot_confirm")]["markers"])
	_sync.start(1.0)
	AudioManager.play(&"jackpot_confirm")
	if not await _wait(2.4, t):
		return
	var rush := AudioManager.resolve(&"rush_enter")
	_sync.setup(rush, float(AudioManager.sounds[rush]["length"]), AudioManager.sounds[rush]["markers"])
	_sync.start(1.0)
	AudioManager.play(&"rush_enter")
	if _bgm_on and await _wait(1.5, t):
		AudioManager.set_bgm(&"bgm_rush", 0.3)


func _demo_announce() -> void:
	_play_list([AudioManager.resolve(&"announce_normal"), AudioManager.resolve(&"announce_strong"),
		AudioManager.resolve(&"announce_premium")], 0.9)


func _demo_rush_chain() -> void:
	var t := _begin_seq()
	for chain in range(1, 26):
		AudioManager.play_rush_continue(chain)
		if not await _wait(0.55, t):
			return


func _demo_fate() -> void:
	var t := _begin_seq()
	AudioManager.play(&"fate_enter")
	AudioManager.set_slow_motion(true)
	AudioManager.start_reel_spin(1.0)
	if not await _wait(0.3, t):
		return
	AudioManager.start_loop(&"heartbeat", -2.0, 0.1)
	AudioManager.start_loop(&"clock_tick", -4.0, 0.3)
	AudioManager.play(&"fate_metal_far")
	AudioManager.set_reel_speed(0.55)
	AudioManager.play(&"reel_slowdown")
	if not await _wait(2.2, t):
		return
	# 目押し成功。入力音はスロー中でもすぐ鳴る
	AudioManager.play(&"stop_button")
	AudioManager.play_reel_stop(2, true)
	AudioManager.stop_reel_spin()
	AudioManager.stop_loop(&"heartbeat", 0.05)
	AudioManager.stop_loop(&"clock_tick", 0.05)
	AudioManager.play(&"aim_perfect")
	AudioManager.play(&"aim_release")
	AudioManager.set_slow_motion(false, 0.4)


func _demo_second_wind() -> void:
	var t := _begin_seq()
	AudioManager.play(&"second_wind_fall")
	if not await _wait(2.3, t):
		return
	AudioManager.start_loop(&"heartbeat", 0.0, 0.05)
	if not await _wait(2.6, t):
		return
	AudioManager.stop_loop(&"heartbeat", 0.05)
	AudioManager.play(&"second_wind_return")


## 再生位置と演出の合図を表示する。合図の時刻を通過すると、その名前で光る。
class SyncView:
	extends Control

	var id: StringName = &""
	var length := 1.0
	var markers: Array = []
	var _start_ms := -1
	var _rate := 1.0
	var _flash := 0.0
	var _flash_text := ""
	var _ring := 0.0
	var _passed := -1

	func setup(p_id: StringName, p_length: float, p_markers: Array) -> void:
		id = p_id
		length = maxf(p_length, 0.05)
		markers = p_markers
		_start_ms = -1
		_passed = -1
		queue_redraw()

	func start(rate: float) -> void:
		_rate = rate
		_start_ms = Time.get_ticks_msec()
		_passed = -1

	func stop() -> void:
		_start_ms = -1
		queue_redraw()

	func _process(delta: float) -> void:
		_flash = maxf(0.0, _flash - delta * 2.5)
		_ring += delta
		if _start_ms >= 0:
			var t := position_sec()
			for i in markers.size():
				if i > _passed and t >= float(markers[i][0]):
					_passed = i
					_flash = 1.0
					_ring = 0.0
					_flash_text = str(markers[i][1])
			if t > length + 0.3:
				_start_ms = -1
		queue_redraw()

	func position_sec() -> float:
		return (Time.get_ticks_msec() - _start_ms) / 1000.0 * _rate if _start_ms >= 0 else 0.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.05, 0.05))
		# 光（演出の代わり）
		var center := Vector2(w * 0.5, h * 0.42)
		var gold := Color(0.98, 0.86, 0.52)
		draw_circle(center, 60.0 + 40.0 * _flash, Color(0.1, 0.55, 0.5, 0.25 + 0.6 * _flash))
		if _ring < 0.8:
			draw_arc(center, 70.0 + _ring * 260.0, 0, TAU, 64, Color(gold, 1.0 - _ring / 0.8), 4.0)
		var font := get_theme_default_font()
		if _flash_text != "" and _flash > 0.0:
			draw_string(font, center + Vector2(-200, 130), _flash_text, HORIZONTAL_ALIGNMENT_CENTER, 400, 30,
				Color(gold, _flash))
		draw_string(font, Vector2(12, 28), String(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.8, 0.9, 0.85))
		# タイムライン
		var y := h - 70.0
		var x0 := 20.0
		var x1 := w - 20.0
		draw_line(Vector2(x0, y), Vector2(x1, y), Color(0.5, 0.6, 0.55), 2.0)
		for k in int(ceil(length * 10.0)) + 1:
			var x := x0 + (x1 - x0) * (k * 0.1) / length
			if x <= x1:
				draw_line(Vector2(x, y - (8 if k % 5 == 0 else 4)), Vector2(x, y), Color(0.5, 0.6, 0.55), 1.0)
		for i in markers.size():
			var mx := x0 + (x1 - x0) * float(markers[i][0]) / length
			draw_line(Vector2(mx, y - 40), Vector2(mx, y + 6), Color(0.95, 0.3, 0.25), 2.0)
			draw_string(font, Vector2(mx + 3, y + 22 + (i % 3) * 17), "%.2f %s" % [float(markers[i][0]), markers[i][1]],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.75, 0.7))
		if _start_ms >= 0:
			var px := x0 + (x1 - x0) * clampf(position_sec() / length, 0.0, 1.0)
			draw_line(Vector2(px, y - 50), Vector2(px, y + 8), gold, 3.0)
