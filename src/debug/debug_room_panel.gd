class_name DebugRoomPanel
extends Control
## デバッグルームの操作の画面。左に 4 つのタブ（スロット・戦闘・演出・検証）、右下に状態の表示。
## 指定の中身は DebugRoom が行う。キーボードのフォーカスは取らない（SPACE・J・K・L はそのままゲームへ届く）。

const WIDTH := 570.0
const TIER_NAMES := {&"normal": "雑魚", &"elite": "エリート", &"boss": "ボス"}
const NONE := "なし"
const STATUS_NAMES := {&"poison": "毒", &"burn": "燃焼", &"bleed": "出血", &"vulnerable": "脆弱", &"attack_down": "攻撃力低下", &"defense_down": "防御力低下", &"stun": "スタン", &"regen": "再生"}
const OMENS: Array[Array] = [["違和感", &"omen", &"oddity"], ["弱い予告", &"omen", &"weak"], ["強い予告", &"omen", &"strong"], ["激熱", &"omen", &"hot"],
	["運命干渉（時間停止）", &"fate", &"time_stop"], ["運命干渉（超減速）", &"fate", &"super_slow"], ["神域干渉", &"divine", &"on"]]

var room: DebugRoom

var _enemies: Array[EnemyData] = []
var _slots: Array[Dictionary] = []       # 編成の 3 枠 { enemy, mutation } の選択番号
var _target := 0
var _roles: Array[int] = [1, 2, 5]
var _grade := 0
var _status := 0
var _shot_sliders: Array[HSlider] = []
var _shot := &"WIDE"
var _loading := false
var _message: Label
var _state: Label
var _log: Label
var _monitor: PanelContainer
var _tabs: TabContainer
var _seed: LineEdit
var _shot_text: LineEdit


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_enemies()
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _style(0.93))
	box.anchor_bottom = 1.0
	box.offset_right = WIDTH
	add_child(box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	box.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	UiKit.heading(top, "デバッグルーム（開発用）")
	(top.get_child(0) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(top, "隠す F8", func() -> void: visible = false)
	_button(top, "ゲームへ F7", room.leave)
	_message = _label(col, "", 17, Color(1.0, 0.86, 0.5))
	_message.custom_minimum_size.y = 26
	room.message.connect(func(t: String) -> void: _message.text = t)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_focus_mode = Control.FOCUS_NONE
	col.add_child(_tabs)
	_build_battle(_page("戦闘"))
	_build_slot(_page("スロット"))
	_build_look(_page("演出"))
	_build_check(_page("検証"))
	_monitor = PanelContainer.new()
	_monitor.add_theme_stylebox_override("panel", _style(0.80))
	_monitor.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_monitor.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_monitor.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_monitor.offset_right = -16
	_monitor.offset_bottom = -16
	_monitor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_monitor)
	_state = _label(_monitor, "", 16, Color(0.86, 0.95, 0.92))


func show_tab(i: int) -> void:
	_tabs.current_tab = i


func _load_enemies() -> void:
	for f in DirAccess.get_files_at("res://data/enemies"):
		f = f.trim_suffix(".remap")
		if f.ends_with(".tres"):
			_enemies.append(load("res://data/enemies/" + f))
	var order := [&"normal", &"elite", &"boss"]
	_enemies.sort_custom(func(a: EnemyData, b: EnemyData) -> bool:
		var ka := [a.trait_id == &"", order.find(a.tier), String(a.id)]
		return ka < [b.trait_id == &"", order.find(b.tier), String(b.id)])


# ---------------------------------------------------------------- 戦闘

func _build_battle(p: VBoxContainer) -> void:
	UiKit.heading(p, "敵の編成")
	var names := [NONE]
	for e in _enemies:
		names.append("%s（%s%s）" % [e.display_name, TIER_NAMES.get(e.tier, String(e.tier)), "・レア" if e.rare else ""])
	var marks := [NONE]
	for m in EnemyMutations.TABLE.entries:
		marks.append(m.display_name)
	var first := _enemies.find_custom(func(e: EnemyData) -> bool: return e.id == room.lineup[0].id) + 1
	for i in 3:
		_slots.append({"enemy": first if i == 0 else 0, "mutation": 0})
		var row := HBoxContainer.new()
		p.add_child(row)
		_drop(row, "%d 体目" % (i + 1), names, _slots[i].enemy, func(k: int) -> void: _slots[i].enemy = k, 230)
		_drop(row, "", marks, 0, func(k: int) -> void: _slots[i].mutation = k, 110)
	_drop(p, "人数", ["1 人", "2 人（仲間 1）", "3 人（仲間 2）", "4 人（仲間 3）"], 0, func(k: int) -> void: room.party_size = k + 1)
	var go := HBoxContainer.new()
	p.add_child(go)
	UiKit.button(go, "この編成で始める", func() -> void: _start(false))
	UiKit.button(go, "登場演出から始める", func() -> void: _start(true))

	UiKit.heading(p, "3 回分の役を決めて戦闘へ")
	var roles := [NONE]
	for r in SpinAction.ROLES:
		roles.append(SpinAction.NAMES[r])
	var line := HBoxContainer.new()
	p.add_child(line)
	for i in 3:
		_drop(line, "", roles, _roles[i], func(k: int) -> void: _roles[i] = k, 100)
	_drop(p, "目押し", ["PERFECT", "GREAT", "GOOD", "MISS"], 0, func(k: int) -> void: _grade = k)
	UiKit.button(p, "この 3 つで戦闘へ", func() -> void:
		var list: Array[StringName] = []
		for k in _roles:
			list.append(&"" if k == 0 else SpinAction.ROLES[k - 1])
		room.play_roles(list, _grade))

	UiKit.heading(p, "状態を変える")
	_drop(p, "対象の敵", ["1 体目", "2 体目", "3 体目"], 0, func(k: int) -> void: _target = k)
	_buttons(p, [["敵 HP 100%", func() -> void: room.set_enemy_hp(_target, 100)], ["50%", func() -> void: room.set_enemy_hp(_target, 50)],
		["1", func() -> void: room.set_enemy_hp(_target, 0)]])
	_buttons(p, [["自分 HP 100%", func() -> void: room.set_player_hp(100)], ["30%", func() -> void: room.set_player_hp(30)],
		["1", func() -> void: room.set_player_hp(0)]])
	_buttons(p, [["ブレイク", func() -> void: room.break_enemy(_target)], ["部位を壊す", func() -> void: room.break_part(_target)],
		["次の段階へ", func() -> void: room.next_phase(_target)]])
	var st := []
	for id in StatusSet.IDS:
		st.append(STATUS_NAMES.get(id, String(id)))
	_drop(p, "状態異常", st, 0, func(k: int) -> void: _status = k)
	_buttons(p, [["敵に付ける", func() -> void: room.add_status(false, _target, StatusSet.IDS[_status])],
		["自分に付ける", func() -> void: room.add_status(true, 0, StatusSet.IDS[_status])]])


func _start(intro: bool) -> void:
	var list: Array[Dictionary] = []
	for s in _slots:
		if s.enemy > 0:
			var marks: Array[StringName] = []
			if s.mutation > 0:
				marks.append(EnemyMutations.TABLE.entries[s.mutation - 1].id)
			list.append({"id": _enemies[s.enemy - 1].id, "mutations": marks})
	if not list.is_empty():
		room.lineup = list
	room.start_battle(intro)


# ---------------------------------------------------------------- スロット

func _build_slot(p: VBoxContainer) -> void:
	UiKit.heading(p, "役を決めて 1 回転（自動で止める）")
	var grid := GridContainer.new()
	grid.columns = 5
	p.add_child(grid)
	for r in SpinAction.ROLES:
		UiKit.button(grid, SpinAction.NAMES[r], func() -> void: room.spin_role(r))
	UiKit.heading(p, "次のレバーで起こすこと（自分で止める）")
	_drop(p, "内部成立", [NONE, "紺の三角", "紅の環", "虹の環"], 0, func(k: int) -> void: room.set_flag(&"" if k == 0 else DebugRoom.BONUS_ROLES[k - 1]))
	var omens := [NONE]
	for o in OMENS:
		omens.append(o[0])
	_drop(p, "予告", omens, 0, func(k: int) -> void:
		for o in OMENS:
			room.set_omen(o[1], &"")
		if k > 0:
			room.set_omen(OMENS[k - 1][1], OMENS[k - 1][2]))
	_label(p, "運命干渉は 2 つ目を止めたときに同じ絵柄がそろいかけていると出ます。", 15, Color(0.75, 0.8, 0.8))
	UiKit.heading(p, "RUSH と魔力")
	var ranks := []
	for i in room.game.rush_rules.rank_names.size():
		ranks.append([room.game.rush_rules.rank_names[i], func() -> void: room.start_rush(i)])
	_buttons(p, ranks)
	_buttons(p, [["魔力を最大にする", room.game.debug_fill_mana], ["運命解放", func() -> void: room.main.release_fate()]])
	UiKit.heading(p, "筐体の部品（効果と見た目）")
	var titles := {&"cabinet": "筐体", &"core_board": "基板", &"lever": "起動核", &"button_left": "左のボタン", &"button_center": "中のボタン", &"button_right": "右のボタン"}
	for slot in room.loadout.rules.slots:
		var ids: Array[StringName] = [&""]
		var items := [NONE]
		for id in room.loadout.catalog.ids:
			var e := room.loadout.catalog.get_item(id)
			if e.slot_kind == room.loadout.rules.slot_kind_of(slot):
				ids.append(id)
				items.append(e.display_name)
		_drop(p, titles.get(slot, String(slot)), items, 0, func(k: int) -> void: room.equip(slot, ids[k]))
	_drop(p, "覚醒の段", ["第 1 幕", "第 2 幕", "第 3 幕"], 2, room.set_stage)
	UiKit.button(p, "覚醒の演出", func() -> void: room.stage.cabinet.engine.play_awakening())
	UiKit.heading(p, "目押しの確認")
	UiKit.button(p, "目押しの検証モード（補助・幅・記録の比較）", func() -> void:
		AimPractice.open_lab = true
		_scene("aim_practice"))
	UiKit.slider(p, "リール速度 ×", 0.25, 2.0, 0.05, 1.0, func(v: float) -> void: room.stage.cabinet.machine.speed_scale = v)
	_drop(p, "滑り", ["通常", "1 コマ", "2 コマ", "3 コマ", "4 コマ"], 0, func(k: int) -> void: room.stage.cabinet.forced_slip = k if k > 0 else -1)


# ---------------------------------------------------------------- 演出

func _build_look(p: VBoxContainer) -> void:
	UiKit.heading(p, "移り変わり")
	_buttons(p, [["筐体 → 戦場", func() -> void: room.play_transition(true)], ["戦場 → 筐体", func() -> void: room.play_transition(false)]])
	UiKit.heading(p, "技の再生（本番と同じ流れ）")
	_buttons(p, [["剣 3 連", func() -> void: room.play_roles([&"sword", &"sword", &"sword"])], ["雷", func() -> void: room.play_roles([&"bolt"])],
		["ドクロ", func() -> void: room.play_roles([&"skull"])]])
	_buttons(p, [["紺の三角 必殺", func() -> void: room.play_roles([&"bar"])], ["紅の環 必殺", func() -> void: room.play_roles([&"seven"])],
		["虹の環 必殺", func() -> void: room.play_roles([&"rainbow_seven"])]])
	UiKit.slider(p, "戦闘の速さ ×", 0.05, 2.0, 0.05, 1.0, room.set_battle_speed)
	UiKit.heading(p, "カメラの構図")
	var shots: Array = room.stage.BATTLE_CONFIG.shots.keys()
	_drop(p, "構図", shots.map(func(k: Variant) -> String: return String(k)), shots.find(_shot), func(k: int) -> void: _pick_shot(shots[k]))
	var labels := ["位置 左右", "位置 高さ", "位置 奥行", "注視 左右", "注視 高さ", "注視 奥行", "画角"]
	for i in 7:
		_shot_sliders.append(UiKit.slider(p, labels[i], 15.0 if i == 6 else -14.0, 90.0 if i == 6 else 14.0, 0.05, 0.0, func(_v: float) -> void: _edit_shot()))
	_shot_text = LineEdit.new()
	_shot_text.editable = false
	_shot_text.focus_mode = Control.FOCUS_NONE
	p.add_child(_shot_text)
	_buttons(p, [["この構図を見る", func() -> void: _pick_shot(_shot)], ["値をコピー", func() -> void: DisplayServer.clipboard_set(_shot_text.text)],
		["筐体へ戻る", room.end_view]])
	_load_shot()
	UiKit.heading(p, "エフェクト単体")
	var grid := GridContainer.new()
	grid.columns = 3
	p.add_child(grid)
	for id: StringName in DebugRoom.VFX:
		UiKit.button(grid, DebugRoom.VFX[id], func() -> void: room.play_vfx(id))
	UiKit.heading(p, "効果音単体")
	var sounds: Array = AudioManager.groups.keys()
	sounds.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
	if not sounds.is_empty():
		var pick := [0]
		_drop(p, "音", sounds.map(func(k: Variant) -> String: return String(k)), 0, func(k: int) -> void: pick[0] = k)
		UiKit.button(p, "鳴らす", func() -> void: AudioManager.play(StringName(sounds[pick[0]])))
	UiKit.heading(p, "ほかの確認画面（ゲームへ戻ってから F7 でここに戻れます）")
	_buttons(p, [["大当たり", func() -> void: _scene("celebration_preview")], ["魔法陣", func() -> void: _scene("perfect_sigil_preview")],
		["音", func() -> void: _scene("sound_test")]])


func _scene(name_: String) -> void:
	AudioManager.stop_reel_spin()
	get_tree().change_scene_to_file("res://scenes/%s.tscn" % name_)


func _pick_shot(shot: StringName) -> void:
	_shot = shot
	_load_shot()
	room.view_shot(shot)


func _load_shot() -> void:
	var s := room.stage.BATTLE_CONFIG.shot(_shot)
	var values := [s.pos.x, s.pos.y, s.pos.z, s.target.x, s.target.y, s.target.z, s.fov]
	_loading = true
	for i in 7:
		_shot_sliders[i].value = values[i]
	_loading = false
	_write_shot()


func _edit_shot() -> void:
	if _loading or _shot_sliders.size() < 7:
		return
	var v := _shot_sliders
	room.edit_shot(_shot, Vector3(v[0].value, v[1].value, v[2].value), Vector3(v[3].value, v[4].value, v[5].value), v[6].value)
	_write_shot()


func _write_shot() -> void:
	var s := room.stage.BATTLE_CONFIG.shot(_shot)
	_shot_text.text = "&\"%s\": {\"pos\": Vector3%s, \"target\": Vector3%s, \"fov\": %.1f}," % [_shot, s.pos, s.target, s.fov]


# ---------------------------------------------------------------- 検証

func _build_check(p: VBoxContainer) -> void:
	UiKit.heading(p, "乱数の種（同じ番号なら同じ結果）")
	var row := HBoxContainer.new()
	p.add_child(row)
	_seed = LineEdit.new()
	_seed.text = "1"
	_seed.custom_minimum_size = Vector2(200, 40)
	_seed.text_submitted.connect(func(_t: String) -> void: _apply_seed())
	row.add_child(_seed)
	UiKit.button(row, "この番号で始め直す", _apply_seed)
	UiKit.check(p, "右下の状態表示", true, func(on: bool) -> void: _monitor.visible = on)
	UiKit.heading(p, "直近のターンの出来事（処理した順）")
	_log = _label(p, "", 14, Color(0.86, 0.9, 0.9))
	_log.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_log.custom_minimum_size.x = WIDTH - 90.0


func _apply_seed() -> void:
	_seed.release_focus()
	room.set_seed(int(_seed.text))


func _process(_delta: float) -> void:
	if not visible or room == null or room.game == null:
		return
	if _log.is_visible_in_tree():
		_log.text = "\n".join(room.log_lines) if not room.log_lines.is_empty() else "まだ戦闘をしていません"
	if not _monitor.visible:
		return
	var g := room.game
	var i := room.inputs()
	var yes := func(b: bool) -> String: return "○" if b else "×"
	var lines := PackedStringArray()
	lines.append("FPS %d　描画 %.1f ms　シード %d" % [Engine.get_frames_per_second(), 1000.0 * Performance.get_monitor(Performance.TIME_PROCESS), g.rng.seed_value])
	lines.append("段階 %s　画面 %s" % [SlotGame.Phase.find_key(g.phase), BattleCameraDirector.View.find_key(room.presenter.director.view)])
	lines.append("入力　レバー%s　停止%s%s%s　狙う敵%s　早送り%s" % [yes.call(i.lever), yes.call(i.stops[0]), yes.call(i.stops[1]), yes.call(i.stops[2]), yes.call(i.target), yes.call(i.skip)])
	var snap := g.rush.hud_snapshot()
	lines.append("ターン %d　残り %d＋%d　内部成立 %s　%s" % [g.battle.turn, g.spins_left, g.free_spins,
		SpinAction.NAMES.get(g.bonus_flag, NONE), "%s %d連 ストック%d" % [snap.rush_name, snap.chain, snap.stock] if snap.active else "RUSH なし"])
	var got := PackedStringArray()
	for a in g.stock.actions:
		got.append(SpinAction.NAMES.get(a.wins[0].symbol, "?") if not a.wins.is_empty() else "役なし")
	lines.append("貯めた役　%s" % ("・".join(got) if not got.is_empty() else NONE))
	for u in g.battle.units:
		lines.append("敵%d %s　HP %d/%d　ブレイク %d/%d%s　次 %s" % [u.index + 1, u.data.display_name, u.hp, u.max_hp, u.break_value, u.break_max,
			"（ブレイク中）" if u.broken > 0 else "", u.plan.default_label() if u.plan != null and u.alive() else NONE])
	_state.text = "\n".join(lines)


# ---------------------------------------------------------------- 部品

func _page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	scroll.add_child(v)
	return v


func _drop(parent: Node, text: String, items: Array, selected: int, action: Callable, width: float = 300.0) -> OptionButton:
	var o := UiKit.option(parent, text, items, selected, action)
	o.custom_minimum_size.x = width
	o.clip_text = true
	var label := o.get_parent().get_child(0) as Label
	label.custom_minimum_size.x = 110
	label.visible = text != ""
	return o


func _buttons(parent: Node, list: Array) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	for b: Array in list:
		UiKit.button(row, b[0], b[1])


func _button(parent: Node, text: String, action: Callable) -> void:
	UiKit.button(parent, text, action).size_flags_horizontal = Control.SIZE_SHRINK_END


func _label(parent: Node, text: String, size_: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _style(alpha: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.04, 0.07, 0.07, alpha)
	s.border_color = Palette.GOLD_DARK
	s.set_border_width_all(1)
	s.set_content_margin_all(14)
	return s
