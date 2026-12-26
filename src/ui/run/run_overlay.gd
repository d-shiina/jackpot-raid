class_name RunOverlay
extends Control
## ランの画面（マップ・報酬・ショップ・休憩・イベント・リール改造の対象選び・ランの終わり）。
## RunState（ロジック側、docs/RUN_SYSTEM.md）の screen を見て中身を切り替え、changed シグナルで読み直すだけ。
## 選択はすべて RunState の関数へ渡す。ここでは結果を決めない。
## マウスのほか、数字キー 1〜9 で上から順に選べる。Enter は「先へ進む・出る」、Esc は「取り消し・戻る」（何も開いていなければ設定メニュー）。

## ランが終わったあと、新しいランを始めたい。
signal new_run_requested(bring: StringName)
## 出発の準備で装備を制作した（永続の所持品が変わった。保存してほしい）。
signal collection_changed
## 装備の組み合わせで新しく覚醒した（演出の合図。info = { type, label, texts }）。
signal awakened(info: Dictionary)
## タイトルで「つづきから」を選んだ。
signal continue_requested
## レリックの札が押された（効果の一覧を開く）
signal bestiary_requested
signal relics_requested
## タイトルで「オンラインで遊ぶ」を選んだ。
signal online_requested
## タイトルで「設定」を選んだ。
signal settings_requested
signal practice_requested
signal escape_requested
## オンライン: マップで行きたいマスを選んだ（全員の票がそろうと go が呼ばれる）。
signal voted(node: int)
## マップに書き込んだ（オンラインでは仲間へ送る）。
signal sketched(op: Dictionary)
## 書き込みが一段落した（保存してほしい）。
signal sketch_done
## オンライン: 冒険の記録を見終わった。
signal online_left

const GOLD := UiSkin.GOLD
const GOLD_LIGHT := UiSkin.GOLD_LIGHT
const INK := UiSkin.INK
const INK_DIM := UiSkin.INK_DIM
const GOOD := UiSkin.GOOD
const BAD := UiSkin.BAD
const SCREEN_TITLES := ["道を選ぶ", "", "古代の宝物庫", "遺跡の行商人", "焚き火の野営地", "遺跡の出来事", "踏破", "力尽きた", "目押しの試練", "古代機関の工房"]

## RunState（型はロジック側のクラス。読み取りと選択の受け渡しだけに使う）。
var run: RunState
var game: SlotGame
## 次に始めるランの人数（自分を含む。2 人以上なら仲間はコンピューター）。
var party_size := 1
## 新しいランで使う主人公（CharacterKit.id）。
var character_id: StringName = CharacterKit.DEFAULT
var character_screen: CharacterSelectScreen
## タイトルの画面（起動直後と、ランをやめたあと）。
var title_screen: TitleScreen
## 隠しキャラの登場シーン。流している間だけある。
var entrance: SecretEntrance

var _title: Label
var _stats: Label
var _relics: HFlowContainer
var _body: VBoxContainer
var _message: Label
var _footer: HBoxContainer
var _rule: Control
var _map: RunMap3D
var _shop: ShopView3D
var _diorama: Diorama3D
var _camp: CampScreen
## 目押しの試練の画面。
var trial_screen: TrialScreen
const EncounterStrip := preload("res://src/ui/run/encounter_strip.gd")
var _strip: EncounterStrip
## 幕の主を倒したあとの大宝物庫（D-092）。報酬の画面にいる間だけある。
var _hall: TreasureHall3D
## リールカスタマイズの画面（src/ui/reelcustom/）。改造の対象選びと「いまのリール」。
var reel_screen: ReelEditScreen
## 手に入れた絵柄の置き方を 1 回で決める窓。
var place_dialog: AutoPlaceDialog
var _place_by_hand := false
## 絵柄マーキング（試し打ちへ写す。main_3d が渡す）。
var marking: SymbolMarking
var _panel: PanelContainer
var _map_hud: Control
var _hud_area: Label
var _hud_depth: Label
var _omen: BossOmen
var _hud_stats: Label
var _hud_hint: Label
var _hud_relics: HFlowContainer
## マップの道具のボタン { &"all" / &"pen" / &"eraser": Button }
var _map_tools: Dictionary = {}
var _hud_help: Label
## マップで歩く演出を省く（自動テスト用）。
var map_instant := false
const AREA_NAMES := ["天廊遺跡", "歯車の深層", "封印の間"]
## 数字キーで押せるボタン（上から順）。
var _hotkeys: Array[Button] = []
var _enter_button: Button
## 報酬の 3 択を開いている報酬の番号（-1 なら一覧）。
var _open_reward := -1
var _last_screen := -1
## 真の間はキー入力を受けない（設定メニューが上に出ているとき）。
var input_blocked := false
## オンラインのランか（マップで選ぶと、進まずに票を入れる）。
var online := false
var _going := false
## タイトルを出しているか（起動直後だけ）。
var _title_shown := false
var _can_continue := false
## マップから「リールを見る」を開いているか。
var _viewing_reels := false
## 「装備」を開いているか（マップ・ショップから）。
var _viewing_equipment := false
## 出発の準備（制作と持ち込み）を開いている。
var _prep := false
var _catalog: EquipmentCatalog


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_map = RunMap3D.new()
	_map.visible = false
	_map.picked.connect(_choose_node)
	_map.selection_changed.connect(_on_map_selection)
	_map.sketched.connect(func(op: Dictionary) -> void: sketched.emit(op))
	_map.sketch_done.connect(func() -> void: sketch_done.emit())
	_map.tool_changed.connect(_refresh_map_tools)
	add_child(_map)
	_build_map_hud()
	_shop = ShopView3D.new()
	_shop.visible = false
	_shop.buy_requested.connect(_buy)
	_shop.leave_requested.connect(_leave_shop)
	_shop.equipment_requested.connect(func() -> void:
		_viewing_equipment = true
		AudioManager.play(&"ui_open")
		refresh())
	add_child(_shop)
	_diorama = Diorama3D.new()
	_diorama.visible = false
	add_child(_diorama)
	_camp = CampScreen.new()
	_camp.visible = false
	_camp.blocked = func() -> bool: return input_blocked
	_camp.action_chosen.connect(_rest)
	_camp.leave_requested.connect(func() -> void:
		_message.text = ""
		run.leave())
	add_child(_camp)
	trial_screen = TrialScreen.new()
	trial_screen.visible = false
	trial_screen.blocked = func() -> bool: return input_blocked
	trial_screen.spinning.connect(func(on: bool) -> void: _diorama.hold(on))
	trial_screen.leave_requested.connect(func() -> void: run.leave())
	trial_screen.settings_requested.connect(func() -> void: settings_requested.emit())
	add_child(trial_screen)
	character_screen = CharacterSelectScreen.new()
	character_screen.chosen.connect(_on_character_chosen)
	character_screen.canceled.connect(func() -> void: show_title(_can_continue))
	title_screen = TitleScreen.new()
	title_screen.start_requested.connect(_start_new)
	title_screen.continue_requested.connect(func() -> void:
		_title_shown = false
		continue_requested.emit())
	title_screen.party_changed.connect(func(n: int) -> void: party_size = n)
	title_screen.online_requested.connect(func() -> void: online_requested.emit())
	title_screen.bestiary_requested.connect(func() -> void: bestiary_requested.emit())
	title_screen.settings_requested.connect(func() -> void: settings_requested.emit())
	title_screen.practice_requested.connect(func() -> void: practice_requested.emit())
	title_screen.escape_requested.connect(func() -> void: escape_requested.emit())
	title_screen.secret_entered.connect(_on_secret)
	reel_screen = ReelEditScreen.new()
	reel_screen.blocked = func() -> bool: return input_blocked
	reel_screen.closed.connect(_on_reel_screen_closed)
	add_child(reel_screen)
	place_dialog = AutoPlaceDialog.new()
	place_dialog.blocked = func() -> bool: return input_blocked
	place_dialog.closed.connect(_on_place_dialog_closed)
	add_child(place_dialog)
	var panel := PanelContainer.new()
	_panel = panel
	panel.add_theme_stylebox_override("panel", UiSkin.panel())
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 130
	panel.offset_top = 56
	panel.offset_right = -130
	panel.offset_bottom = -56
	add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	panel.add_child(root)
	# 上段: 画面名・幕・HP・ゴールド・レリック
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 24)
	root.add_child(head)
	_title = _label("", 40, GOLD_LIGHT)
	head.add_child(_title)
	_stats = _label("", 26, INK)
	_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_stats)
	_relics = HFlowContainer.new()
	_relics.add_theme_constant_override("h_separation", 8)
	_relics.add_theme_constant_override("v_separation", 6)
	root.add_child(_relics)
	_rule = UiSkin.rule()
	root.add_child(_rule)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 12)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_body)
	_message = _label("", 24, GOOD)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_message)
	root.add_child(UiSkin.glyph_strip(0.38))
	_footer = HBoxContainer.new()
	_footer.alignment = BoxContainer.ALIGNMENT_END
	_footer.add_theme_constant_override("separation", 14)
	root.add_child(_footer)
	add_child(title_screen)
	add_child(character_screen)   # 主人公の選択は、どの画面よりも前


## パスワードが合った: 隠しキャラを選べるようにして、次からも残す。
func _on_secret() -> void:
	PlayerCharacter3D.secret_open = true
	character_id = &"sakai"   # 「はじめから」で、最初に出る
	if run != null and run.collection != null:
		run.collection.secret = true
		collection_changed.emit()
	if entrance != null:
		return
	entrance = SecretEntrance.new()
	add_child(entrance)
	entrance.finished.connect(_on_entrance_done)


## 登場シーンが終わった（または飛ばした）。タイトルへ戻して、選べることを伝える。
func _on_entrance_done() -> void:
	entrance.queue_free()
	entrance.visible = false
	entrance = null
	title_screen.reveal_secret(_can_continue, "隠しキャラ「坂井孝信」が仲間になった。「%s」で選べる" % ("はじめから" if _can_continue else "はじめる"))


func bind(p_run: RunState, p_game: SlotGame) -> void:
	if run != null and run.changed.is_connected(refresh):
		run.changed.disconnect(refresh)
	run = p_run
	game = p_game
	if run.collection != null and run.collection.secret:
		PlayerCharacter3D.secret_open = true
	party_size = run.party_size
	run.changed.connect(refresh)
	refresh()


## いまの RunState を読み直して描き直す。
func refresh() -> void:
	if run == null or not is_inside_tree():
		return
	_drop_strip()
	var screen: int = run.screen
	if _hall != null and (screen != RunState.Screen.REWARD or _title_shown or _prep):
		_hall.queue_free()
		_hall = null
	visible = screen != RunState.Screen.BATTLE
	if screen != RunState.Screen.TRIAL or _title_shown or _prep:
		trial_screen.close()
	if not visible:
		_last_screen = screen
		if reel_screen.visible:
			reel_screen.close()
		place_dialog.close()
		return
	if screen != _last_screen:
		_open_reward = -1
		if _last_screen == RunState.Screen.BATTLE or _last_screen == -1 or screen == RunState.Screen.BATTLE:
			_message.text = ""
		_last_screen = screen
		AudioManager.play({RunState.Screen.RUN_WON: &"run_won", RunState.Screen.RUN_LOST: &"run_lost"}.get(screen, &"ui_open"))
	_clear(_body)
	_clear(_footer)
	_hotkeys.clear()
	_enter_button = null
	_map.visible = false
	_map_hud.visible = false
	_shop.visible = false
	var camp_on: bool = screen == RunState.Screen.REST and not _title_shown and not _prep and run.pending_reel_edit().is_empty()
	if _camp.visible and not camp_on:
		_camp.hide_camp()
	_camp.visible = camp_on
	_panel.visible = true
	_scene(&"")
	if _title_shown:
		_panel.visible = false
		title_screen.open(_can_continue, party_size)
		return
	title_screen.release()
	if _prep:
		_title.text = "出発の準備"
		_scene(&"bench")
		_build_prep()
		return
	_stats.text = "第 %d 幕　　HP %d / %d　　ゴールド %d" % [run.act, run.hp, run.max_hp, run.gold]
	_refresh_relics()
	var edit: Dictionary = run.pending_reel_edit()
	if not edit.is_empty() and screen != RunState.Screen.RUN_WON and screen != RunState.Screen.RUN_LOST:
		_show_reel_screen(edit)
		return
	if _viewing_equipment and (screen == RunState.Screen.MAP or screen == RunState.Screen.SHOP):
		_title.text = "スロット筐体の整備台"
		_scene(&"bench")
		_build_equipment()
		return
	_viewing_equipment = false
	if _viewing_reels and screen == RunState.Screen.MAP:
		_show_reel_screen({"op": &"view"})
		return
	_viewing_reels = false
	_place_by_hand = false
	place_dialog.close()
	if reel_screen.visible:
		reel_screen.close()
	_title.text = SCREEN_TITLES[screen]
	_scene({RunState.Screen.REWARD: &"vault", RunState.Screen.REST: &"camp", RunState.Screen.EVENT: &"altar",
		RunState.Screen.WORKSHOP: &"forge", RunState.Screen.TRIAL: &"gate",
		RunState.Screen.RUN_WON: &"gate", RunState.Screen.RUN_LOST: &"gate"}.get(screen, &""))
	match screen:
		RunState.Screen.MAP: _build_map()
		RunState.Screen.REWARD: _build_reward()
		RunState.Screen.SHOP: _build_shop()
		RunState.Screen.REST: _build_rest()
		RunState.Screen.EVENT: _build_event()
		RunState.Screen.TRIAL:
			_panel.visible = false
			trial_screen.open(run, game)
		RunState.Screen.WORKSHOP: _build_workshop()
		RunState.Screen.RUN_WON: _build_end(true)
		RunState.Screen.RUN_LOST: _build_end(false)


## 情景（左側の立体の小景）を出して、石板を右半分へ寄せる。空なら情景なしで石板を中央に。
func _scene(theme: StringName) -> void:
	var on := theme != &""
	_diorama.visible = on
	if on:
		_diorama.show_theme(theme, theme in [&"vault", &"altar", &"gate"])
	_panel.anchor_left = 0.47 if on else 0.0
	_panel.offset_left = 0.0 if on else 130.0
	_panel.offset_right = -36.0 if on else -130.0
	_panel.offset_top = 36.0 if on else 56.0
	_panel.offset_bottom = -36.0 if on else -56.0


## 数字キーの n 番目（0 始まり）を押す。押せたら true。テストからも使う。
func press_hotkey(n: int) -> bool:
	if _skip_hall_fx():
		return true
	if not visible or n < 0 or n >= _hotkeys.size() or _hotkeys[n].disabled:
		return false
	_hotkeys[n].pressed.emit()
	return true


## 「先へ進む・出る」を押す。
func press_enter() -> bool:
	if visible and _title_shown:
		return title_screen.activate()
	if visible and _map != null and _map.visible:
		return _map.confirm()
	if _skip_hall_fx():
		return true
	if not visible or _enter_button == null or _enter_button.disabled:
		return false
	_enter_button.pressed.emit()
	return true


## Esc: いま開いているものを 1 つ閉じる。閉じるものがなければ false（呼んだ側が設定メニューを開く）。
## 編集・図鑑などの画面は、それぞれが先に受け取る。店・野営地・報酬は、閉じると戻れないので Esc では出ない。
func press_cancel() -> bool:
	if _title_shown:
		return false
	if _prep:
		_prep = false
		AudioManager.play(&"ui_cancel")
		_start_new()
	elif _viewing_equipment:
		_viewing_equipment = false
		AudioManager.play(&"ui_cancel")
		refresh()
	elif _map.visible:
		if _map.tool != RunMap3D.Tool.HAND:
			_map.set_tool(_map.tool)
		elif _map.is_overview():
			_map.toggle_overview()
		else:
			return false
	elif _strip != null and _open_reward >= 0:
		AudioManager.play(&"ui_cancel")
		_show_choices(-1)
	else:
		return false
	return true


## 「メニュー」のボタンを出してよい画面か（タイトル・主人公の選択・石板・手前の窓の間は隠す）。
func shows_menu_button() -> bool:
	return not (_title_shown or character_screen.visible or _panel.visible or reel_screen.codex.visible or reel_screen.trial.visible
			or (_hall != null and _hall.busy))


## クリック: 宝物庫の演出を飛ばす（部品の無い所のクリックは、この画面そのものに届く）。
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not input_blocked and _skip_hall_fx():
		accept_event()


## ゲームパッド: 十字キー左右で行き先、A で決定（マップ）。ほかの画面では A が「先へ進む」。
func _unhandled_input(event: InputEvent) -> void:
	if input_blocked or not visible or character_screen.visible or not (event is InputEventJoypadButton) or not event.pressed:
		return
	var button: JoyButton = (event as InputEventJoypadButton).button_index
	if _title_shown:
		if title_screen.press_pad(button):
			get_viewport().set_input_as_handled()
		return
	if _map.visible and (button == JOY_BUTTON_DPAD_LEFT or button == JOY_BUTTON_DPAD_RIGHT):
		_map.move_selection(-1 if button == JOY_BUTTON_DPAD_LEFT else 1)
		get_viewport().set_input_as_handled()
	elif _map.visible and button == JOY_BUTTON_Y:
		_map.toggle_overview()
		get_viewport().set_input_as_handled()
	elif _shop.visible and button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
		_shop.move_selection({JOY_BUTTON_DPAD_LEFT: -1, JOY_BUTTON_DPAD_RIGHT: 1}.get(button, 0), {JOY_BUTTON_DPAD_UP: -1, JOY_BUTTON_DPAD_DOWN: 1}.get(button, 0))
		get_viewport().set_input_as_handled()
	elif _shop.visible and button == JOY_BUTTON_A:
		_shop.buy_selected()
		get_viewport().set_input_as_handled()
	elif _shop.visible and button == JOY_BUTTON_B:
		_leave_shop()
		get_viewport().set_input_as_handled()
	elif _camp.visible and button == JOY_BUTTON_B:
		run.leave()
		get_viewport().set_input_as_handled()
	elif button == JOY_BUTTON_A and not _camp.visible and _strip == null and press_enter():
		get_viewport().set_input_as_handled()


## いま押せる数字キーの数。
func hotkey_count() -> int:
	return _hotkeys.size()


func _unhandled_key_input(event: InputEvent) -> void:
	if input_blocked or not visible or character_screen.visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var code: Key = (event as InputEventKey).physical_keycode
	var handled := false
	if _title_shown and title_screen.press_key(code):
		handled = true
	elif code == KEY_ESCAPE:
		if not press_cancel():
			settings_requested.emit()
		handled = true
	elif code in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and _skip_hall_fx():
		handled = true
	elif code >= KEY_1 and code <= KEY_9:
		handled = press_hotkey(code - KEY_1)
	elif (code == KEY_ENTER or code == KEY_KP_ENTER) and not _camp.visible and _strip == null:
		handled = press_enter()
	elif _shop.visible and code in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		_shop.move_selection({KEY_LEFT: -1, KEY_RIGHT: 1}.get(code, 0), {KEY_UP: -1, KEY_DOWN: 1}.get(code, 0))
		handled = true
	elif _shop.visible and code == KEY_B:
		_shop.buy_selected()
		handled = true
	elif _map.visible and (code == KEY_LEFT or code == KEY_RIGHT or code == KEY_A or code == KEY_D):
		_map.move_selection(-1 if (code == KEY_LEFT or code == KEY_A) else 1)
		handled = true
	elif _map.visible and _press_map_key(code):
		handled = true
	elif code == KEY_B and (_map.visible or _title_shown):
		bestiary_requested.emit()
		handled = true
	if handled:
		get_viewport().set_input_as_handled()


# ---- タイトル ----

## 起動直後のタイトル。「はじめる」でマップへ。
func show_title(can_continue: bool = false) -> void:
	_title_shown = true
	_can_continue = can_continue
	refresh()


# ---- 出発の準備（制作と持ち込み） ----

func _catalog_or_load() -> EquipmentCatalog:
	if _catalog == null:
		_catalog = EquipmentCatalog.load_default()
	return _catalog


## 制作した装備か素材を持っているときだけ、準備の画面を出す。
func _has_prep() -> bool:
	if run == null or run.collection == null:
		return false
	for k in run.collection.owned:
		if int(run.collection.owned[k]) > 0:
			return true
	for k in run.collection.materials:
		if int(run.collection.materials[k]) > 0:
			return true
	return false


## 新しいラン: 主人公を選ぶ →（制作した装備があれば）出発の準備 → マップ。
func _start_new() -> void:
	_title_shown = false
	title_screen.visible = false
	_message.text = ""
	visible = true
	# ランの終わりの記録はあとから足した画面なので、残すと選択画面の手前に重なり、クリックも奪う
	_drop_strip()
	_enter_button = null
	character_screen.move_to_front()
	character_screen.collection = run.collection if run != null else null
	character_screen.open(character_id)


func _drop_strip() -> void:
	if _strip != null:
		remove_child(_strip)
		_strip.queue_free()
		_strip = null


func _on_character_chosen(id: StringName) -> void:
	collection_changed.emit()   # 選んだ武器と心得を残す
	character_id = id
	_footer.alignment = BoxContainer.ALIGNMENT_END
	if _has_prep():
		_prep = true
		_message.text = ""
		refresh()
	else:
		new_run_requested.emit(&"")


func _depart(bring: StringName) -> void:
	_prep = false
	_message.text = ""
	AudioManager.play(&"ui_select")
	new_run_requested.emit(bring)


func _craft(id: StringName) -> void:
	var r: Dictionary = run.collection.craft(_catalog_or_load().get_item(id))
	if r.get("ok", false):
		AudioManager.play(&"equip_upgrade")
		_say("制作しました。持ち込めます。", true)
		collection_changed.emit()
	else:
		_say(String(r.get("error", "制作できません")), false)
	refresh()


func _build_prep() -> void:
	var col: Collection = run.collection
	var cat := _catalog_or_load()
	var names: Dictionary = run.equipment_rules.material_names
	_stats.text = "踏破 %d / 挑戦 %d" % [col.clears, col.runs]
	_clear(_relics)
	_relics.visible = true
	for m in col.materials:
		if int(col.materials[m]) <= 0:
			continue
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UiSkin.card(true, 9))
		chip.add_child(_label("%s ×%d" % [names.get(m, String(m)), int(col.materials[m])], 20, GOLD_LIGHT))
		_relics.add_child(chip)
	var intro := _label("制作した装備を 1 つだけ持ち込めます。持ち込まないなら、レア以上の装備を 3 つから 1 つ選んで始められます。", 22, INK_DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(intro)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	list.add_child(_label("持っている装備", 22, GOLD_LIGHT))
	var any := false
	for id: StringName in cat.ids:
		var n: int = int(col.owned.get(id, 0))
		if n <= 0 or not cat.open_to(id, character_id):
			continue
		any = true
		var d: Dictionary = cat.describe(id)
		list.add_child(_card("%s　×%d" % [d.label, n], _item_text(d), "持ち込む", true, _depart.bind(id), true))
	if not any:
		list.add_child(_label("　まだありません。ボスの素材で制作できます。", 20, INK_DIM))
	list.add_child(_label("制作（設計図と素材が要る。どちらもボスが落とす）", 22, GOLD_LIGHT))
	var unknown := 0
	for id: StringName in cat.ids:
		var e: EquipmentData = cat.get_item(id)
		if e.recipe.is_empty() or not cat.open_to(id, character_id):
			continue
		if not col.blueprints.has(id):
			unknown += 1
			continue
		var need := ""
		for m in e.recipe:
			need += "%s %d / %d　" % [names.get(m, String(m)), int(col.materials.get(m, 0)), int(e.recipe[m])]
		var d: Dictionary = cat.describe(id)
		list.add_child(_card(String(d.label), "%s\n必要な素材：%s" % [_item_text(d), need], "制作", col.can_craft(e), _craft.bind(id), false))
	if unknown > 0:
		list.add_child(_label("　まだ設計図のない装備：%d 種" % unknown, 20, INK_DIM))
	_footer_button("持ち込まずに出発", _depart.bind(&""))


# ---- マップ ----

func _build_map() -> void:
	# 立体マップを画面いっぱいに出し、石板は隠す
	_panel.visible = false
	_map.visible = true
	_map_hud.visible = true
	_map.instant = map_instant
	_map.vote_only = online
	_map.sketch = run.sketch
	_map.act = run.act
	_map.seat = run.seat
	if not run.sketch.changed.is_connected(_map.ink.queue_redraw):
		run.sketch.changed.connect(_map.ink.queue_redraw)
	var order: Array[int] = []
	for n: Dictionary in run.next_nodes():
		order.append(int(n.id))
	_map.show_map(run.map_nodes(), order)
	# 数字キー用（画面には出さない）
	for i in order.size():
		var b := Button.new()
		b.visible = false
		b.pressed.connect(_map.go_index.bind(i))
		_body.add_child(b)
		_hotkeys.append(b)
	_hud_area.text = "第 %d 幕　%s" % [run.act, AREA_NAMES[clampi(run.act - 1, 0, AREA_NAMES.size() - 1)]]
	_hud_depth.get_parent().visible = run.depth > 0
	_hud_depth.text = "深度 %d" % run.depth
	_omen.show_omen(run.boss_omen())
	_hud_stats.text = "♥ %d / %d　　◎ %d" % [run.hp, run.max_hp, run.gold]
	_clear(_hud_relics)
	for rl: Dictionary in run.relics():
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UiSkin.plate(8))
		chip.add_child(_label(str(rl.get("label", "")), 18, GOLD_LIGHT))
		_relic_chip(chip)
		_hud_relics.add_child(chip)
	if not run.relics().is_empty():
		_hud_relics.add_child(_label("　Tab / クリックで効果", 16, INK_DIM))
	_on_map_selection(_map.selected_id())
	_refresh_map_tools()


## いまの道具と見え方に、ボタンと説明を合わせる。
func _refresh_map_tools() -> void:
	if _map_tools.is_empty():
		return
	var on := {&"all": _map.is_overview(), &"pen": _map.tool == RunMap3D.Tool.PEN, &"eraser": _map.tool == RunMap3D.Tool.ERASER}
	for k: StringName in _map_tools:
		(_map_tools[k] as Button).modulate = Color(1.35, 1.25, 0.95) if on[k] else Color.WHITE
		(_map_tools[k] as Button).add_theme_color_override("font_color", GameTheme.HILITE if on[k] else INK)
	match _map.tool:
		RunMap3D.Tool.PEN: _hud_help.text = "ドラッグで線を引く　　もう一度 P で終わる（進む部屋を選べるようになる）"
		RunMap3D.Tool.ERASER: _hud_help.text = "なぞった自分の線を消す　　もう一度 E で終わる"
		_: _hud_help.text = "ホイール・ドラッグ・W / S で見る場所を動かす　　右ドラッグで線を引く"


## 押している間、見る場所を動かす（W / S・上下の矢印・右スティック）。
func _process(delta: float) -> void:
	if not visible or input_blocked or not _map.visible or get_window().gui_get_focus_owner() is LineEdit:
		return
	var d := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if d.length() < 0.25:
		d = Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		d.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		d.y += 1.0
	if d != Vector2.ZERO:
		_map.scroll_by(d * RunMap3D.KEY_SPEED * delta)


## マップの道具のキー。使ったら true。
func _press_map_key(code: Key) -> bool:
	match code:
		KEY_M: _map.toggle_overview()
		KEY_C: _map.follow_player()
		KEY_P: _map.set_tool(RunMap3D.Tool.PEN)
		KEY_E: _map.set_tool(RunMap3D.Tool.ERASER)
		KEY_Z: _map.undo_sketch()
		_: return false
	return true


## オンライン: 仲間の票をマップの部屋の上に出す。{ 席: { node, name } }
func show_votes(all: Dictionary) -> void:
	_map.votes = all


func _on_map_selection(id: int) -> void:
	if _hud_hint == null:
		return
	var idx := _map.order_ids.find(id)
	_hud_hint.text = "" if idx < 0 else "%d　%s　　クリック / Enter で%s" % [idx + 1, _map.describe(id), "票を入れる（みんなの票で決まる）" if online else "進む"]


## マップの上に重ねる小さな HUD（左上: 幕とエリア、右上: HP とゴールド、小さなボタン）。
func _build_map_hud() -> void:
	_map_hud = Control.new()
	_map_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_hud.visible = false
	add_child(_map_hud)
	var left := VBoxContainer.new()
	left.position = Vector2(28, 22)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_constant_override("separation", 8)
	_map_hud.add_child(left)
	var area := PanelContainer.new()
	area.add_theme_stylebox_override("panel", UiSkin.plate(16))
	area.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hud_area = _label("", 38, GOLD_LIGHT)
	area.add_child(_hud_area)
	left.add_child(area)
	var deep := PanelContainer.new()
	deep.add_theme_stylebox_override("panel", UiSkin.plate(10))
	deep.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hud_depth = _label("", 24, GameTheme.MANA)
	deep.add_child(_hud_depth)
	left.add_child(deep)
	_hud_relics = HFlowContainer.new()
	_hud_relics.custom_minimum_size.x = 520
	_hud_relics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_hud_relics)
	var right := VBoxContainer.new()
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.position = Vector2(-28, 22)
	right.alignment = BoxContainer.ALIGNMENT_BEGIN
	right.add_theme_constant_override("separation", 8)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_hud.add_child(right)
	var stats := PanelContainer.new()
	stats.add_theme_stylebox_override("panel", UiSkin.plate(16))
	stats.size_flags_horizontal = Control.SIZE_SHRINK_END
	_hud_stats = _label("", 34, INK)
	stats.add_child(_hud_stats)
	right.add_child(stats)
	var icons := HBoxContainer.new()
	icons.alignment = BoxContainer.ALIGNMENT_END
	icons.add_theme_constant_override("separation", 8)
	right.add_child(icons)
	for def: Array in [["▤", "リールを見る", func() -> void:
			_viewing_reels = true
			AudioManager.play(&"ui_open")
			refresh()], ["⚙", "装備", func() -> void:
			_viewing_equipment = true
			AudioManager.play(&"ui_open")
			refresh()], ["図鑑", "敵の図鑑（B）", func() -> void: bestiary_requested.emit()]]:
		var b := _button(def[0], def[2])
		b.custom_minimum_size = Vector2(60, 60)
		b.add_theme_font_size_override("font_size", 30)
		b.tooltip_text = def[1]
		icons.add_child(b)
	_omen = BossOmen.new()
	right.add_child(_omen)
	var hint_box := PanelContainer.new()
	hint_box.add_theme_stylebox_override("panel", UiSkin.plate(12))
	hint_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	hint_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint_box.position.y = 26
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_hint = _label("", 24, INK)
	hint_box.add_child(_hud_hint)
	_map_hud.add_child(hint_box)
	# 下の中央: 見る場所と書き込みの道具
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -20.0
	bottom.add_theme_constant_override("separation", 8)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_hud.add_child(bottom)
	var help_box := PanelContainer.new()
	help_box.add_theme_stylebox_override("panel", UiSkin.plate(8))
	help_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	help_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_help = _label("", 18, INK)
	help_box.add_child(_hud_help)
	bottom.add_child(help_box)
	var tools := HBoxContainer.new()
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	tools.add_theme_constant_override("separation", 8)
	bottom.add_child(tools)
	for def: Array in [[&"all", "全体を見る M", _map.toggle_overview], [&"", "いまの場所 C", _map.follow_player],
			[&"pen", "ペン P", _map.set_tool.bind(RunMap3D.Tool.PEN)], [&"eraser", "消しゴム E", _map.set_tool.bind(RunMap3D.Tool.ERASER)],
			[&"", "1つ戻す Z", _map.undo_sketch], [&"", "全部消す", _map.clear_sketch]]:
		var b := _button(def[1], def[2])
		b.custom_minimum_size = Vector2(130, 46)
		b.add_theme_font_size_override("font_size", 20)
		tools.add_child(b)
		if def[0] != &"":
			_map_tools[def[0]] = b


## オンラインのランを始める（タイトルを片付ける）。
func begin_online() -> void:
	online = true
	_title_shown = false
	_prep = false
	_footer.alignment = BoxContainer.ALIGNMENT_END


## オンラインのランが終わった。タイトルへ戻る。
func end_online(can_continue: bool) -> void:
	online = false
	_viewing_reels = false
	_viewing_equipment = false
	if reel_screen.visible:
		reel_screen.close()
	show_title(can_continue)


## オンライン: 全員の行き先が決まった。マップを見ていれば歩いて、ほかを開いていれば閉じて進む。
func go(id: int) -> void:
	_going = true
	if _map.visible and _map.order_ids.has(id):
		_map.vote_only = false
		_map.travel_to(id)
		return
	_viewing_equipment = false
	if _viewing_reels:
		_viewing_reels = false
		reel_screen.close()
	_choose_node(id)


## 行き先の短い名前（「2　戦闘」など。番号はマップの数字キー）。
func node_text(id: int) -> String:
	var i := _map.order_ids.find(id)
	return "ほかの道" if i < 0 else "%d　%s" % [i + 1, _map.describe(id)]


func _choose_node(id: int) -> void:
	if online and not _going:
		AudioManager.play(&"ui_select")
		voted.emit(id)
		return
	_going = false
	var r: Dictionary = run.choose_node(id)
	if not r.get("ok", false):
		_say(str(r.get("error", "そこへは進めません")), false)
		return
	_message.text = ""
	AudioManager.play(&"map_move")


# ---- 報酬 ----

func _encounter(subtitle: String) -> void:
	_panel.visible = false
	_strip = EncounterStrip.new()
	add_child(_strip)
	_strip.start(_title.text, "第 %d 幕　　%s" % [run.act, subtitle], run.hp, run.max_hp, run.gold)
	if _message.text != "":
		_strip.status.text = _message.text
		_strip.status.visible = true


func _skip_rewards() -> void:
	_message.text = ""
	run.skip_rewards()


func _show_choices(index: int) -> void:
	_open_reward = index
	refresh()


func _build_reward() -> void:
	var list: Array = run.rewards()
	if _in_treasure_hall():
		_build_treasure_hall(list)
		return
	# 残りが「その場で効く強化」だけなら、一覧を挟まずに順に開く（賭けに勝つと 3 回続く）
	var rest: Array = range(list.size()).filter(func(i: int) -> bool: return not list[i].get("taken", false) and not (list[i].get("choices", []) as Array).is_empty())
	var direct := not rest.is_empty() and (list.size() == 1 or list.all(func(r: Dictionary) -> bool: return r.kind == &"boost"))
	var index: int = rest[0] if direct else _open_reward
	if index >= 0 and index < list.size() and not list[index].get("taken", false):
		var rw: Dictionary = list[index]
		var choices: Array = rw.get("choices", [])
		_encounter("ひとつ選んで受け取る")
		var left_now := list.filter(func(r: Dictionary) -> bool: return not r.get("taken", false)).size()
		if direct and left_now == list.size():
			_battle_haul()
		_strip.line(str(rw.label), &"title", GameTheme.HILITE)
		for c in choices.size():
			_hotkeys.append(_strip.choice(_with_picture(choices[c]), str(rw.kind), c + 1, true, _take.bind(index, c), choices.size()))
		_enter_button = _strip.finish(("受け取らずに進む" if left_now == 1 else "残りを受け取らずに進む") if direct else "一覧へ戻る",
				_skip_rewards if direct else _show_choices.bind(-1), "← →　選択　　　Enter　決定")
		return
	var left := 0
	for rw: Dictionary in list:
		if not rw.get("taken", false):
			left += 1
	_encounter("未受取　%d 件" % left if left else "すべて受け取りました")
	_battle_haul()
	for i in list.size():
		var rw: Dictionary = list[i]
		var choices: Array = rw.get("choices", [])
		var cb := _show_choices.bind(i) if choices.size() > 1 else _take.bind(i, 0 if choices.size() == 1 else -1)
		var data: Dictionary = rw.duplicate()
		if choices.size() == 1:
			data.merge(choices[0], true)
		_hotkeys.append(_strip.choice(data, str(rw.kind), i + 1, not rw.get("taken", false), cb, list.size()))
	_enter_button = _strip.finish("先へ進む" if not left else "残りを置いて進む", _skip_rewards,
			"← →　選択　　　Enter　決定" if left else "")


## 幕の主を倒したあとの報酬か。
func _in_treasure_hall() -> bool:
	return run.current_id >= 0 and run.map.node(run.current_id).get("type", &"") == &"boss" and not run.rewards().is_empty()


## 大宝物庫: 報酬 1 つにつき宝箱 1 つ。箱を開けると、中身の選択肢が出る（中身と受け取り方はほかの報酬と同じ）。
func _build_treasure_hall(list: Array) -> void:
	_title.text = "大宝物庫"
	_scene(&"")
	_panel.visible = false
	var fresh := _hall == null
	if fresh:
		_hall = TreasureHall3D.new()
		add_child(_hall)
		move_child(_hall, _diorama.get_index() + 1)
		_hall.setup(list, run.act)
		_hall.intro_finished.connect(refresh)
		_hall.opened.connect(_show_choices)
		if not map_instant and not FxSettings.skip_long_fx:
			_hall.play_intro()
	_hall.visible = true
	for i in list.size():
		if list[i].get("taken", false):
			_hall.set_taken(i)
	if _hall.busy:
		return
	if _open_reward >= 0 and _open_reward < list.size() and not list[_open_reward].get("taken", false):
		_build_chest_choices(list[_open_reward])
		return
	if not fresh:
		_hall.focus(-1, map_instant)
	var left := list.filter(func(rw: Dictionary) -> bool: return not rw.get("taken", false)).size()
	_encounter("宝箱　残り %d" % left if left else "すべて受け取りました")
	_battle_haul()
	var spots: Array[Button] = []
	for i in list.size():
		var spot := ChestSpot.make(_hall, i, str(list[i].kind), not list[i].get("taken", false))
		spot.pressed.connect(_open_chest.bind(i))
		_strip.add_child(spot)
		_hotkeys.append(spot)
		if not spot.disabled:
			spots.append(spot)
	_enter_button = _strip.finish("残りを置いて進む" if left else "先へ進む", _skip_rewards, "← →　選択　　　Enter　開ける" if left else "")
	for k in spots.size():
		spots[k].focus_neighbor_left = spots[k].get_path_to(spots[maxi(k - 1, 0)])
		spots[k].focus_neighbor_right = spots[k].get_path_to(spots[mini(k + 1, spots.size() - 1)])
		spots[k].focus_neighbor_bottom = spots[k].get_path_to(_enter_button)
	if not spots.is_empty():
		_enter_button.focus_neighbor_top = _enter_button.get_path_to(spots[0])
		GameTheme.focus_later(spots[0])


func _build_chest_choices(rw: Dictionary) -> void:
	_hall.focus(_open_reward, map_instant)
	var choices: Array = rw.get("choices", [])
	_encounter("ひとつ選んで受け取る" if choices.size() > 1 else "受け取る")
	_strip.line(str(rw.label), &"title", GameTheme.HILITE)
	if choices.is_empty():
		_hotkeys.append(_strip.choice(rw, str(rw.kind), 1, true, _take.bind(_open_reward, -1), 1))
	for c in choices.size():
		_hotkeys.append(_strip.choice(_with_picture(choices[c]), str(rw.kind), c + 1, true, _take.bind(_open_reward, c), choices.size()))
	_enter_button = _strip.finish("ほかの箱を見る", _show_choices.bind(-1), "← →　選択　　　Enter　決定")


## 宝箱を開ける。開く演出の間は選択肢を消し、終わると _show_choices が呼ばれる。
func _open_chest(i: int) -> void:
	_message.text = ""
	_drop_strip()
	_hotkeys.clear()
	_enter_button = null
	_hall.open(i, map_instant or FxSettings.skip_long_fx)


## 扉や宝箱の演出の途中なら、終わりまで飛ばす。
func _skip_hall_fx() -> bool:
	return visible and _hall != null and _hall.visible and _hall.skip()


## 絵柄に関わる品へ、その絵柄の画像を添える。
func _with_picture(c: Dictionary) -> Dictionary:
	var d := c.duplicate()
	var id := StringName(str(c.get("role", "")))
	if StringName(str(c.get("kind", ""))) == &"evolve" or StringName(str(c.get("op", ""))) in [&"add", &"convert", &"evolve"]:
		id = StringName(str(c.get("arg", "")))
	if id != &"" and game != null and game.catalog.has_symbol(id):
		d["symbol"] = game.catalog.get_symbol(id).texture
	return d


## 勝った音を鳴らした戦闘（同じ画面を作り直しても 1 回だけ）。
var _paid_wager := {}


## いまの戦闘で手に入った、受け取りの要らないもの（素材・設計図）と、撃破の格付け、賭けの結果。
func _battle_haul() -> void:
	var b: Dictionary = run.last_battle
	if b.has("wager"):
		var card: String = WagerPanel.NAMES.get(b.wager.kind, "")
		if b.wager.won:
			_strip.line("賭け札「%s」に勝った　　強化を %d 回選べる" % [card, 1 + run.rules.wager_win_boosts], &"title", GameTheme.HILITE)
			if _paid_wager != b:
				_paid_wager = b
				AudioManager.play(&"win_rare")
		else:
			_strip.line("賭け札「%s」に負けた　　この戦いの強化はなし" % card, &"heading", GameTheme.BAD)
	var kills := PackedStringArray()
	for k: Dictionary in b.get("overkills", []):
		kills.append("%s　%s　%d%%" % [k.label, k.name, k.percent])
	if not kills.is_empty():
		_strip.line("　／　".join(kills), &"heading", Color(1.0, 0.80, 0.36))
	if int(b.get("gold", 0)) > 0:
		_strip.line("＋ %d ゴールド" % int(b.gold), &"heading", GameTheme.HILITE)
	_lasting_haul(b)
	if int(b.get("fled", 0)) > 0:
		_strip.line("逃げた敵の報酬は手に入らない", &"body", GameTheme.SUB)


## その戦いで手に入れた、ランのあとも残るもの（素材・設計図・武器と心得）。
func _lasting_haul(b: Dictionary) -> void:
	var got := PackedStringArray()
	for m: Dictionary in b.get("materials", []):
		got.append("%s ×%d" % [m.label, m.count])
	if str(b.get("blueprint_label", "")) != "":
		got.append("設計図「%s」" % b.blueprint_label)
	var gear: Array = b.get("gear", [])
	if not gear.is_empty():
		_strip.line("解放　「%s」　次のランから、主人公を選ぶ画面で付けられる" % "」「".join(PackedStringArray(gear)), &"heading", GameTheme.HILITE)
	if not got.is_empty():
		_strip.line("手に入れた素材　" + "・".join(got), &"body", GameTheme.GOOD)


func _take(index: int, choice: int) -> void:
	var list: Array = run.rewards()
	var kind: StringName = list[index].get("kind", &"") if index < list.size() else &""
	var r: Dictionary = run.take_reward(index, choice)
	_open_reward = -1
	if r.has("awakening"):
		awakened.emit(r.awakening)
	if not r.get("ok", false):
		_say(str(r.get("error", "受け取れません")), false)
	else:
		AudioManager.play({&"gold": &"gold_gain", &"relic": &"relic_gain", &"relic_choice": &"relic_gain", &"boost": &"equip_upgrade"}.get(kind, &"ui_select"))
	refresh()


# ---- ショップ ----

func _build_shop() -> void:
	# 行商人の画面を画面いっぱいに出し、石板は隠す
	_panel.visible = false
	_shop.visible = true
	_shop.show_shop(run)
	# 数字キー用（画面には出さない）: n 番目の商品を買う
	for i in mini(run.shop_items().size(), 9):
		var b := Button.new()
		b.visible = false
		b.pressed.connect(_buy.bind(i))
		_body.add_child(b)
		_hotkeys.append(b)
	var out := Button.new()
	out.visible = false
	out.pressed.connect(_leave_shop)
	_body.add_child(out)
	_enter_button = out


func _leave_shop() -> void:
	_message.text = ""
	if map_instant:
		run.leave()
		return
	_shop.react_leave()
	input_blocked = true
	await get_tree().create_timer(0.45).timeout
	input_blocked = false
	if run.screen == RunState.Screen.SHOP:
		run.leave()


func _buy(index: int) -> void:
	var r: Dictionary = run.buy(index)
	_shop.select(index)
	if not r.get("ok", false):
		AudioManager.play(&"ui_cancel")
		_shop.react_buy(index, false, str(r.get("error", "")))
	else:
		AudioManager.play(&"shop_buy")
		_shop.react_buy(index, true)
	refresh()


# ---- 休憩 ----

func _build_rest() -> void:
	# 野営地の画面を画面いっぱいに出す（石板は使わない）
	_panel.visible = false
	_scene(&"")
	_camp.show_camp(run)
	# 数字キー用（画面には出さない）
	for opt: Dictionary in run.rest_options():
		var b := Button.new()
		b.visible = false
		b.disabled = not opt.get("enabled", true)
		b.pressed.connect(_rest.bind(opt.kind))
		_body.add_child(b)
		_hotkeys.append(b)
	var out := Button.new()
	out.visible = false
	out.pressed.connect(func() -> void:
		_message.text = ""
		run.leave())
	_body.add_child(out)
	_enter_button = out


func _rest(kind: StringName) -> void:
	if input_blocked:
		return
	if not map_instant:
		# 確定の合図（光が枠線を走る）を見せてから進む
		_camp.flash(kind)
		AudioManager.play(&"rest_heal" if kind == &"heal" else &"equip_upgrade")
		input_blocked = true
		await get_tree().create_timer(0.45).timeout
		input_blocked = false
		if run.screen != RunState.Screen.REST:
			return
	var r: Dictionary = run.rest(kind)
	if not r.get("ok", false):
		AudioManager.play(&"ui_cancel")
		refresh()


# ---- イベント ----

func _build_event() -> void:
	var ev: Dictionary = run.event_view()
	_encounter("道すがらの出会い")
	_strip.line(str(ev.get("title", "")), &"title", GameTheme.HILITE)
	_strip.line(str(ev.get("text", "")), &"body", GameTheme.TEXT)
	var result := str(ev.get("result_text", ""))
	var opts: Array = ev.get("options", [])
	if result != "":
		_strip.line(result, &"heading", GameTheme.GOOD)
	if result != "" or opts.is_empty():
		_enter_button = _strip.finish("先へ進む", func() -> void:
			_message.text = ""
			run.leave(), "")
		return
	for i in opts.size():
		var o: Dictionary = opts[i]
		_hotkeys.append(_strip.choice(o, "event", i + 1, o.get("enabled", true), _event.bind(i), opts.size()))
	_strip.finish("", Callable(), "← →　選択　　　Enter　決定")


func _event(index: int) -> void:
	var r: Dictionary = run.choose_event(index)
	if not r.get("ok", false):
		_say(str(r.get("error", "選べません")), false)
	else:
		AudioManager.play(&"ui_select")
		if str(r.get("result_text", "")) == "" and not r.has("next") and run.screen == RunState.Screen.EVENT and run.pending_reel_edit().is_empty():
			run.leave()
			return
	refresh()


# ---- 工房 ----

func _build_workshop() -> void:
	_diorama.show_theme(&"forge", true)
	_encounter("リールの改造を 1 つ、代金なしで")
	_strip.line("炉の火はまだ生きている。どう手を入れる？", &"body", GameTheme.TEXT)
	var opts: Array[Dictionary] = run.workshop_options()
	for i in opts.size():
		var o := opts[i]
		_hotkeys.append(_strip.choice(o, "workshop", i + 1, o.enabled, _workshop.bind(o.kind), opts.size()))
	_strip.finish("", Callable(), "← →　選択　　　Enter　決定")


func _workshop(kind: StringName) -> void:
	var r: Dictionary = run.workshop(kind)
	if r.ok:
		AudioManager.play(&"ui_select")
	else:
		_say(str(r.error), false)
		refresh()


# ---- ランの終わり ----

func _build_end(won: bool) -> void:
	_encounter("冒険の記録")
	var big := _strip.line("すべての幕を踏破した" if won else "第 %d 幕で力尽きた" % run.act,
			&"title", GameTheme.HILITE if won else GameTheme.BAD)
	big.add_theme_font_size_override("font_size", 60)
	var st: Dictionary = run.stats
	_strip.line("戦闘 %d 回　　強敵 %d 体　　ボス %d 体　　被ダメージ %d　　レリック %d 個" % [
		st.get("battles", 0), st.get("elites", 0), st.get("bosses", 0), st.get("taken", 0), run.relic_ids.size()], &"body", GameTheme.TEXT)
	if run.depth > 0 or run.opened_depth > 0:
		_strip.line("深度 %d を踏破" % run.depth if won else "深度 %d" % run.depth, &"heading", GameTheme.HILITE if won else GameTheme.SUB)
	if run.opened_depth > 0:
		_strip.line("深度 %d が開いた　　主人公を選ぶ画面で選べる" % run.opened_depth, &"heading", GameTheme.MANA)
	_strip.record([["総回転数", st.get("spins", 0)], ["総ダメージ", st.get("dealt", 0)],
		["最大の一撃", st.get("max_hit", 0)], ["RUSH 最大連チャン", st.get("max_chain", 0)], ["獲得ゴールド", st.get("gold_earned", 0)]])
	if won:
		_lasting_haul(run.last_battle)
	_enter_button = _strip.finish("部屋を出てタイトルへ" if online else "新しいランを始める", func() -> void:
		_message.text = ""
		if online:
			online_left.emit()
		else:
			_can_continue = false   # 終わったランのセーブは、もう無い
			_start_new(), "")


# ---- リールカスタマイズ ----

func _show_reel_screen(offer: Dictionary) -> void:
	_panel.visible = false
	if _hall != null:
		_hall.visible = false
	# 絵柄を足すときは、まず自動の置き方を選ぶ窓。手動を選んだときだけリールの画面を開く
	if StringName(offer.get("op", &"")) == &"add" and not _place_by_hand:
		_scene(&"forge")
		_panel.visible = false
		if place_dialog.open(game, offer, run):
			return
	if not reel_screen.open(game, offer, run, marking, &"manual" if _place_by_hand else &"best"):
		_say("いまはリールを改造できない", false)


func _on_place_dialog_closed(result: StringName) -> void:
	match result:
		&"manual":
			_place_by_hand = true
			refresh()
		&"cancelled":
			_say("絵柄を置かずに進みました。", false)
			run.cancel_reel_edit()
		_:
			_say("リールに絵柄を入れました。", true)
			refresh()


func _on_reel_screen_closed(result: StringName) -> void:
	_viewing_reels = false
	_place_by_hand = false
	match result:
		&"committed":
			_say("リールを改造しました。", true)
			refresh()
		&"cancelled":
			_say("改造をやめました。", false)
			run.cancel_reel_edit()
		_:
			refresh()


## 位置を直接指定して施す（自動テスト用。画面からは ReelEditSession を通す）。
func _apply_edit(op: StringName, reel: int, index: int) -> void:
	var target := {"reel": reel, "index": index}
	if op == &"add":
		target = {"reel": reel, "at": index + 1}
	var r: Dictionary = run.apply_reel_edit(game, target)
	if r.get("ok", false):
		AudioManager.play(&"reel_edit")
		_say("リールを改造しました。", true)
	else:
		var text := str(r.get("error", "改造できません"))
		var problems: PackedStringArray = r.get("problems", PackedStringArray())
		if not problems.is_empty():
			text += "　" + "、".join(problems)
		_say(text, false)
	refresh()


# ---- 装備 ----

func _equipment_button(text: String = "装備") -> Button:
	return _button(text, func() -> void:
		_viewing_equipment = true
		AudioManager.play(&"ui_open")
		refresh())


## 装備の画面: 部位ごとの装備と強化値、セット効果、手持ち。付け替え・外す・分解と、ショップでは部位強化。
func _build_equipment() -> void:
	var view: Dictionary = run.equipment_view()
	var slot_names := {&"cabinet": "筐体", &"core_board": "魔導基板", &"lever": "起動核",
		&"button_left": "左ボタン", &"button_center": "中ボタン", &"button_right": "右ボタン"}
	var can_change: bool = view.get("can_change", false)
	var can_upgrade: bool = view.get("can_buy_upgrade", false)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	var items: Array = view.get("items", [])
	var aw: Dictionary = view.get("awakening", {})
	if aw.get("type", &"none") != &"none":
		var aw_label := _label("覚醒「%s」　%s" % [aw.get("label", ""), "　".join(PackedStringArray(aw.get("texts", [])))], 22, UiSkin.TURQUOISE)
		aw_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(aw_label)
	list.add_child(_label("付けている装備", 22, INK_DIM))
	var empty_buttons: Array[StringName] = []
	for sl: Dictionary in view.get("slots", []):
		var slot: StringName = sl.slot
		var has: bool = int(sl.item) >= 0
		if not has and String(slot).begins_with("button"):
			empty_buttons.append(slot)
		var title := "%s：%s" % [slot_names.get(slot, String(slot)), sl.label if has else "（なし）"]
		if int(sl.upgrade) > 0:
			title += "　+%d" % int(sl.upgrade)
		var desc := ""
		if has and int(sl.item) < items.size():
			desc = _item_text(items[int(sl.item)])
		var cost: int = int(sl.get("upgrade_cost", -1))
		if can_upgrade and cost >= 0:
			list.add_child(_card(title, desc, "強化 %d ゴールド" % cost, run.gold >= cost, _upgrade_slot.bind(slot), false))
		elif has and can_change and slot != &"cabinet":
			list.add_child(_card(title, desc, "外す", true, _unequip.bind(slot), false))
		else:
			list.add_child(_card(title, desc, "強化はショップか休憩所で" if cost >= 0 else "―", false, func() -> void: pass, false))
	for st: Dictionary in view.get("sets", []):
		var lines := PackedStringArray()
		var counts: Array = st.get("counts", [])
		var texts: Array = st.get("texts", [])
		for i in mini(counts.size(), texts.size()):
			lines.append("%s %d 部位：%s" % ["◆" if int(st.count) >= int(counts[i]) else "◇", int(counts[i]), texts[i]])
		var set_label := _label("%s（%d 部位）　%s" % [st.label, int(st.count), "　".join(lines)], 20, GOLD_LIGHT)
		set_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(set_label)
	var spare := 0
	for it: Dictionary in items:
		if it.get("equipped", false):
			continue
		if spare == 0:
			list.add_child(_label("手持ち", 22, INK_DIM))
		spare += 1
		var kind: StringName = it.get("slot_kind", &"")
		var target: StringName = kind
		if kind == &"button":
			target = empty_buttons[0] if not empty_buttons.is_empty() else &"button_left"
		var card := _card(str(it.label), _item_text(it), "付ける（%s）" % slot_names.get(target, String(target)), can_change, _equip.bind(int(it.index), target), false)
		list.add_child(card)
		if kind == &"button" and can_change:
			# ボタンは 3 か所から選べる
			var row: HBoxContainer = card.get_child(0)
			for b: StringName in [&"button_center", &"button_right"]:
				if b != target:
					var alt := _button(slot_names[b], _equip.bind(int(it.index), b))
					alt.custom_minimum_size.x = 120
					alt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					row.add_child(alt)
		if can_change and it.get("origin", &"") == &"run":
			var del := _button("分解", _discard.bind(int(it.index)))
			del.custom_minimum_size.x = 100
			del.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			(card.get_child(0) as HBoxContainer).add_child(del)
	if can_upgrade and not items.is_empty():
		# 鍛冶屋: 装備のシリーズを変える（ラン内だけ）
		var cost: int = int(view.get("series_change_cost", 0))
		list.add_child(_label("鍛冶屋：シリーズを変える（%d ゴールド）" % cost, 22, INK_DIM))
		for it: Dictionary in items:
			var card := _card(str(it.label), "いまのシリーズ：%s" % (it.set_label if str(it.get("set_label", "")) != "" else "なし"), "", false, func() -> void: pass, false)
			var row: HBoxContainer = card.get_child(0)
			row.get_child(row.get_child_count() - 1).queue_free()
			for sr: Dictionary in view.get("series", []):
				if sr.id == it.get("set_id", &""):
					continue
				var sb := _button(str(sr.label), _change_series.bind(int(it.index), sr.id))
				sb.disabled = run.gold < cost
				sb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				row.add_child(sb)
			list.add_child(card)
	_footer_button("戻る", func() -> void:
		_viewing_equipment = false
		refresh())


func _item_text(it: Dictionary) -> String:
	var rar := {&"common": "コモン", &"uncommon": "アンコモン", &"cursed": "呪い", &"rare": "レア", &"epic": "エピック", &"legendary": "レジェンダリー"}
	var text := "[%s]" % rar.get(it.get("rarity", &"common"), String(it.get("rarity", "")))
	if str(it.get("set_label", "")) != "":
		text += "［%s］" % it.set_label
	return text + "　" + str(it.get("description", ""))


func _equip(index: int, slot: StringName) -> void:
	_result(run.equip(index, slot), "装備しました。", &"equip_upgrade")


func _unequip(slot: StringName) -> void:
	_result(run.unequip(slot), "外しました。", &"ui_select")


func _discard(index: int) -> void:
	_result(run.discard_equipment(index), "分解しました。", &"ui_select")


func _upgrade_slot(slot: StringName) -> void:
	_result(run.buy_upgrade(slot), "部位を強化しました。", &"equip_upgrade")


func _change_series(index: int, set_id: StringName) -> void:
	_result(run.change_series(index, set_id), "シリーズを変えました。", &"equip_upgrade")


func _result(r: Dictionary, ok_text: String, sound: StringName) -> void:
	if r.get("ok", false):
		AudioManager.play(sound)
		var aw: Dictionary = r.get("awakening", {})
		if not aw.is_empty():
			# 新しく覚醒した
			AudioManager.play(&"announce_strong")
			ok_text += "　筐体が覚醒した：「%s」" % aw.get("label", "")
			awakened.emit(aw)
		_say(ok_text, true)
	else:
		_say(str(r.get("error", "できません")), false)
	refresh()


# ---- 部品 ----

func _refresh_relics() -> void:
	_clear(_relics)
	var list: Array = run.relics()
	_relics.visible = not list.is_empty()
	if list.is_empty():
		return
	_relics.add_child(_label("レリック", 20, INK_DIM))
	for rl: Dictionary in list:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UiSkin.card(true, 9))
		chip.add_child(_label(str(rl.get("label", "")), 20, GOLD_LIGHT))
		_relic_chip(chip)
		_relics.add_child(chip)
	_relics.add_child(_label("　Tab / クリックで効果", 16, INK_DIM))


## レリックの札を押せるようにする（押すと効果の一覧が開く）。
func _relic_chip(chip: Control) -> void:
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			relics_requested.emit()
			chip.accept_event())


func _say(text: String, good: bool) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", GOOD if good else BAD)
	if _strip != null:
		_strip.status.text = text
		_strip.status.visible = true
	if not good:
		AudioManager.play(&"ui_cancel")


func _card(title: String, description: String, button_text: String, enabled: bool, on_press: Callable, hotkey: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiSkin.card(enabled))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	texts.add_child(_label(title, 26, INK if enabled else INK_DIM))
	if description != "":
		var d := _label(description, 20, INK_DIM)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texts.add_child(d)
	var b := _button(button_text, on_press)
	b.disabled = not enabled
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)
	if hotkey:
		_hotkeys.append(b)
	return card


func _footer_button(text: String, on_press: Callable) -> Button:
	var b := _button(text + "（Enter）", on_press)
	_footer.add_child(b)
	_enter_button = b
	return b


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(190, 52)
	b.add_theme_font_size_override("font_size", 24)
	_style_button(b)
	b.pressed.connect(on_press)
	return b


func _style_button(b: Button) -> void:
	UiSkin.style_button(b)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _box(bg: Color, border: Color, width: int, radius: int, margin: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
