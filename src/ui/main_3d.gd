extends Node
## 通常のゲーム画面: 3D スロット筐体で戦う1戦ぶん。
## SPACE レバーオン / J・K・L 停止 / R やり直し / F1 デバッグ表示 / F2 演出テストへ / F3 次ゲーム大当たり（デバッグ）/ F7 デバッグルーム
## F1〜F7 は開発用の起動だけで効く（正式版では無効）
## Enter・右クリック: 3D 戦闘の早送り（レバーとは別の操作）
## デバッグ表示中: 1〜4 でカメラ状態の切り替え / F6 3D 戦場と筐体の行き来
## PERFECT 魔法陣: F5 でプレビュー画面へ / デバッグ表示中の Shift+1〜7 で、実際の回転を自動で打って再生

const FX_TEST_SCENE := "res://scenes/fx_test_3d.tscn"
const PREVIEW_SCENE := "res://scenes/celebration_preview.tscn"
const SIGIL_PREVIEW_SCENE := "res://scenes/perfect_sigil_preview.tscn"
const SIGIL := preload("res://scenes/fx/perfect_sigil.tscn")
const PRACTICE_SCENE := "res://scenes/aim_practice.tscn"
const ESCAPE_SCENE := "res://scenes/escape_room.tscn"
const DEBUG_ROOM_SCENE := "res://scenes/debug_room.tscn"
const RULES := preload("res://data/game_rules.tres")
const RUSH_RULES := preload("res://data/rush_rules.tres")
const LOTTERY := preload("res://data/bonus_lottery.tres")
const ANNOUNCE := preload("res://data/announce_config.tres")

@onready var stage: SlotStage3D = $SlotStage

## 役の一覧の上端（レリックの札の下）。
const ROLE_LIST_TOP := 352.0

## 乱数の種。0 なら起動のたびに変わる。
@export var seed_value: int = 0
## 戦闘開始の登場演出を見せるか（入力の自動テストでは切る）。
@export var play_intro: bool = true
## ラン（マップ → 戦闘 → 報酬 …）として遊ぶか。偽なら従来どおり 1 戦だけ（入力・進行の自動テスト用）。
@export var run_enabled: bool = true
## 起動直後にタイトルを出すか。
@export var show_title: bool = true
## ランの途中経過の保存先（戦闘の外で自動保存。空なら保存しない）。
@export var save_path: String = "user://run_save.dat"

var reel_lab: ReelLabPanel
var game: SlotGame
var rng: RngService
var hud: BattleHud
var win_fx: WinFx
var barrier: Barrier3D
var equip_vfx: EquipVfx
var attack_fx: AttackFx3D
## 1 戦だけのモードとデバッグ（F1 → E）のリール編集。ラン中の改造は RunOverlay が持つ。
var reel_editor: ReelEditScreen
var time_director: TimeDirector
var fate: FateFx
var rush_fx: RushFx
var monitor_fx: MonitorRoleFx
var aim_callout: AimCallout
var aim_assist: AimAssist
## 全画面の 3D 戦闘（液晶への突入・攻撃・敵の行動・復帰）の進行役。
var presenter: BattlePresenter
var rush_world: RushWorldFx
var celebration: CelebrationDirector
## 共鳴（縦役）と複合役の演出。
var resonance_fx: ResonanceFx
## 絵柄マーキング（docs/SYMBOL_MARKING.md）。指定の状態と、筐体の下の一覧。見た目だけで、ロジックには渡さない。
var marking := SymbolMarking.new()
var marking_bar: MarkingBar
## 魔力ゲージと運命解放（docs/FATE_RELEASE.md）。
var gauge_hud: FateGaugeHud
var ultimate_hud: UltimateHud
var wager_panel: WagerPanel
var awaken_hud: AwakenHud
var art_hud: ArtHud
var release_fx: ReleaseFx
## この回転で「狙え！」と示された絵柄（公開済みの情報。ずれの向きを出すのに使う）。
var sigil: PerfectSigil
var sigil_demo: SigilDemo
var _after_sigil: Callable         # 魔法陣の解放まで待たせている、結果の表示
var _on_release: Callable          # 祝福演出の解放の瞬間にすること
var _on_celebrated: Callable       # 祝福演出が終わったらすること
## ランの進行（ロジック側。docs/RUN_SYSTEM.md）と、その画面。
var run: RunState
var run_overlay: RunOverlay
var pause_menu: PauseMenu
## 設定とメニューを開くボタン（左上の見出しの右）。Esc でも、ほかに閉じるものがなければ開く。
var menu_button: Button
## オンライン協力（部屋・投票・ターンの同期）。ランとして遊ぶときだけ作る。
var online: OnlineRun
## ランの中で戦闘の最中か（マップや報酬の画面ではレバーを引けない）。
var _in_battle := false
## 真の間はセーブを書かない（タイトルで「つづきから」を選べる間、前のセーブを守る）。
var _save_hold := false
var _run_seq: Tween
var _demo_stage := 0
var _demo_tier := -1
var _demo_pattern := 0
var _demo_wind := false

## 敵ターンなどの「順番に見せる」演出。レバーを引いたら打ち切る（入力を待たせない）。
var _seq: Tween
var _demo_attack := -1
var _intro_playing := false
## 3D 戦闘から戻ったあと、レバーのキーがいちど離されるまで待つ（連打・押しっぱなしの持ち越しを防ぐ）。
var _need_release := false
var _hint: Label

## 欠片に最後に伝えた数。-1 は新しい戦闘（装填から見せる）。
var _shard_count := -1

var _debug: DebugPanel
var _flag_label: Label
var _notice: Label
var _relic_line: Button
var relic_list: RelicList
## 役の一覧（そろえたときの効果）。左の列に出しておく小さな表と、Y で開くくわしい表。
var role_list: RoleListPanel
var role_sheet: RoleSheet
var _roles_dirty := false
## 敵の図鑑。
var bestiary: BestiaryScreen
var _notice_tween: Tween


func _ready() -> void:
	rng = RngService.new(seed_value)
	game = SlotGame.new(stage.cabinet.machine, RULES, rng, RUSH_RULES, LOTTERY, ANNOUNCE)
	stage.cabinet.game_slip = game.provide_slip
	# 表示があるので、演出を見せ終わってから次へ進める（レバーは PLAYER_READY のときだけ）
	game.auto_advance = false
	game.debug_enabled = OS.is_debug_build()   # 予告・時間干渉のデバッグ指定（本番ビルドでは無効）
	stage.cabinet.lever_gate = _can_pull_lever
	game.turn_resolved.connect(_on_turn_resolved)
	AudioManager.set_bgm.call_deferred(&"bgm_battle", 1.5)
	game.enemy_turn_resolved.connect(func(events: Array) -> void: hud.log_enemy(events))
	game.phase_changed.connect(_on_phase_changed)
	game.reel_aimed.connect(_on_reel_aimed)
	game.reel_graded.connect(_on_reel_graded)
	game.announce_cue.connect(_on_announce_cue)
	game.aim_prompt.connect(_on_aim_prompt)
	game.fate_intervention.connect(func(_info: Dictionary) -> void: fate.begin_intervention())
	game.divine_intervention.connect(func(_info: Dictionary) -> void: fate.play_divine())
	game.fate_reversal.connect(_on_fate_reversal)
	game.rush_event.connect(func(e: Dictionary) -> void: rush_fx.on_event(e))
	game.rush_changed.connect(func(snap: Dictionary) -> void:
		rush_fx.set_panel_side(game.party == null)
		rush_fx.on_changed(snap)
		_update_turn_ui())
	monitor_fx = MonitorRoleFx.new()
	add_child(monitor_fx)
	monitor_fx.setup(stage)
	win_fx = WinFx.new()
	add_child(win_fx)
	win_fx.setup(stage)
	stage.cabinet.machine.lever_pulled.connect(_on_lever_pulled)
	stage.cabinet.machine.reel_stop_accepted.connect(_check_reach)

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	hud = BattleHud.new()
	layer.add_child(hud)
	hud.restart_requested.connect(_restart)
	hud.enemy_picked.connect(_pick_target)
	_setup_marking()
	_setup_release(layer)
	var hint := Label.new()
	hint.text = "SPACE：起動核　J / K / L：停止　← → ↑：刻印　A / D：狙う敵　E：敵の情報　R：やり直し" + ("　F1：デバッグ" if game.debug_enabled else "")
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88, 0.9))
	hint.add_theme_color_override("font_outline_color", Color(0.2, 0.14, 0.1, 0.9))
	hint.add_theme_constant_override("outline_size", 6)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.position += Vector2(-20, -8)
	layer.add_child(hint)
	_hint = hint
	_debug = DebugPanel.new()
	_debug.cabinet = stage.cabinet
	_debug.position = Vector2(20, 130)
	_debug.visible = false
	layer.add_child(_debug)
	_flag_label = Label.new()
	_flag_label.add_theme_font_size_override("font_size", 18)
	_flag_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_flag_label.add_theme_constant_override("outline_size", 5)
	_flag_label.position = Vector2(20, 100)
	_flag_label.visible = false
	layer.add_child(_flag_label)
	barrier = Barrier3D.new()
	stage.field.add_child(barrier)
	equip_vfx = EquipVfx.new()
	stage.add_child(equip_vfx)
	equip_vfx.setup(stage.cabinet)
	attack_fx = AttackFx3D.new()
	stage.field.add_child(attack_fx)
	presenter = BattlePresenter.new()
	add_child(presenter)
	presenter.setup(game, stage, hud, barrier, attack_fx)
	presenter.element_source = func() -> StringName: return equip_vfx.element
	hud.slot_only_changed.connect(func(on: bool) -> void:
		gauge_hud.visible = on
		ultimate_hud.shown = on
		art_hud.apply(game.character_snapshot(), on, game.spins_left + game.free_spins <= 1 and not game.rush_spin_available())
		_hint.visible = on
		if rush_fx:
			rush_fx.set_panel_shown(on))
	# 演出用の時間制御（敵・背景・粒を個別に遅くする。リールと入力には触れない）
	time_director = TimeDirector.new()
	add_child(time_director)
	for e in stage.field.enemies:
		time_director.register(TimeDirector.WORLD, e)
	time_director.register(TimeDirector.WORLD, stage.backdrop)
	time_director.register(TimeDirector.WORLD, stage.field)
	time_director.register(TimeDirector.VFX, equip_vfx)
	rush_world = RushWorldFx.new()
	stage.add_child(rush_world)
	rush_world.setup(stage, equip_vfx, time_director)
	time_director.register(TimeDirector.WORLD, rush_world)
	rush_fx = RushFx.new()
	add_child(rush_fx)
	rush_fx.setup(stage, rush_world)
	resonance_fx = ResonanceFx.new()
	add_child(resonance_fx)
	resonance_fx.setup(stage)
	game.resonance_ready.connect(resonance_fx.on_ready_cue)
	celebration = CelebrationDirector.new()
	add_child(celebration)
	celebration.setup(stage, rush_world, time_director)
	celebration.released.connect(_run_release)
	celebration.finished.connect(_run_celebrated)
	fate = FateFx.new()
	add_child(fate)
	fate.setup(stage, time_director, equip_vfx, attack_fx, layer)
	# PERFECT 魔法陣（docs/PERFECT_SIGIL.md）。判定を聞くだけで、停止の入力も結果も変えない
	sigil = SIGIL.instantiate()
	stage.add_child(sigil)
	sigil.setup(stage, time_director)
	sigil.is_busy = func() -> bool: return fate.active or fate.divine
	sigil.struck.connect(func() -> void:
		if not sigil.expect_celebration:
			_run_after_sigil())
	sigil.handed_off.connect(_run_after_sigil)
	# 魔力は、魔法陣が解放した瞬間にその中心からゲージへ飛ぶ
	release_fx.is_waiting = sigil.holds_result
	sigil.released.connect(release_fx.burst_from)
	sigil_demo = SigilDemo.new()
	sigil_demo.setup(self)
	add_child(sigil_demo)
	reel_editor = ReelEditScreen.new()
	layer.add_child(reel_editor)
	reel_editor.closed.connect(func(_r: StringName) -> void: stage.cabinet.input_enabled = true)
	game.reel_build_changed.connect(_on_reel_build_changed)
	PauseMenu.load_settings()
	var top := CanvasLayer.new()
	top.layer = 20
	add_child(top)
	if run_enabled:
		online = OnlineRun.new()
		add_child(online)
		online.setup(self, top)
	relic_list = RelicList.new()
	top.add_child(relic_list)
	role_sheet = RoleSheet.new()
	role_sheet.setup(stage.cabinet.symbol_atlas, stage.cabinet.symbol_set)
	top.add_child(role_sheet)
	bestiary = BestiaryScreen.new()
	top.add_child(bestiary)
	bestiary.closed.connect(func() -> void: run_overlay.input_blocked = false)
	pause_menu = PauseMenu.new()
	pause_menu.show_new_run = run_enabled
	top.add_child(pause_menu)
	pause_menu.closed.connect(func() -> void:
		stage.cabinet.input_enabled = true
		if run_overlay:
			run_overlay.input_blocked = false)
	pause_menu.new_run_requested.connect(_new_run)
	pause_menu.practice_requested.connect(open_practice)
	hud.sync(game.battle)
	_build_menu_button(layer)
	if run_enabled:
		hint.text = "SPACE：起動核　Shift+SPACE：防御回転　J / K / L：停止　← → ↑（Z X S）：刻印　F：運命解放　V：必殺技　B：賭け札　T：ターンを終える　Enter：早送り　Esc：取り消し・メニュー"
		hud.run_mode = true
		run_overlay = RunOverlay.new()
		run_overlay.marking = marking
		layer.add_child(run_overlay)
		layer.move_child(menu_button, -1)   # マップや野営地の画面でも手前に出す
		run_overlay.new_run_requested.connect(_new_run)
		run_overlay.continue_requested.connect(_load_run)
		run_overlay.collection_changed.connect(_save_collection)
		run_overlay.awaken_started.connect(_on_equipment_awakened)
		run_overlay.relics_requested.connect(toggle_relic_list)
		run_overlay.bestiary_requested.connect(open_bestiary)
		run_overlay.online_requested.connect(online.open_lobby)
		run_overlay.settings_requested.connect(open_menu)
		run_overlay.practice_requested.connect(open_practice)
		run_overlay.escape_requested.connect(open_escape)
		run_overlay.voted.connect(online.vote)
		run_overlay.sketched.connect(func(op: Dictionary) -> void:
			if _online():
				online.session.send_sketch(op))
		run_overlay.sketch_done.connect(_save_run)
		run_overlay.online_left.connect(online.quit)
		run = RunState.new()
		run.changed.connect(_on_run_changed)
		var saved := _read_save()
		run.collection = _load_collection()
		run.start(seed_value, game)
		run_overlay.bind(run, game)
		if show_title:
			run_overlay.show_title(not saved.is_empty())
			if not saved.is_empty():
				# 「はじめから」を選ぶまで、前のセーブを上書きしない
				_save_hold = true
		_update_turn_ui()
	elif play_intro:
		_play_intro()
	else:
		_update_turn_ui()


func _process(_delta: float) -> void:
	_sync_menu_button()
	_place_role_list()
	if _need_release and not presenter.active and not Input.is_action_pressed(&"lever_on"):
		_need_release = false
	# 協力: 自分のスピンが終わり、仲間の様子も見せ終わったら戦闘へ
	if game.phase == SlotGame.Phase.PARTY_WAIT and not presenter.active and not pause_menu.visible and presenter.party.panel.all_ready():
		game.finish_party_wait()
	ultimate_hud.usable = _can_operate() and not presenter.active and (game.can_use_ultimate() or game.stock.pending != null)
	ultimate_hud.mana = game.gauge.mana
	_sync_wager()
	gauge_hud.usable = game.can_release_fate() and _can_operate()
	presenter.party.panel.can_aid = _can_aid()
	if _flag_label.visible:
		var snap := game.rush.hud_snapshot()
		var rush_text := "%s　継続率 %d%%　連 %d　ストック %d/%d　累計 %d　攻撃 ×%.1f　SW %s" % [snap.rush_name, snap.continue_bp / 100, snap.chain, snap.stock, snap.stock_max, snap.total_damage, snap.attack_percent / 100.0, "可" if snap.second_wind_available else "済"] if snap.active else "RUSH なし"
		_flag_label.text = "内部状態　ボーナス：%s　設定 %d　%s　シード：%d　（F3：次ゲームで紅の環成立）　カメラ：%s（1〜4 で切替、F6 戦場と行き来）" % [
				String(game.bonus_flag) if game.bonus_flag != &"" else "なし", snap.setting, rush_text, rng.seed_value, BattleCameraController.state_name(stage.battle_camera.state)]
		_flag_label.text += "\n装備の見た目：%s（U 強化、I 系統、O 覚醒、P 攻撃の見た目、E リール編集）" % equip_vfx.describe()
		_flag_label.text += "\n%s" % rush_fx.describe()
		_flag_label.text += "\n%s（G 魔力を最大に、Y 予告、H 運命干渉→成功、N 失敗・元へ戻す、M 神域干渉）　PERFECT 魔法陣（Shift+1〜7、F5 プレビュー）　時間：世界 ×%.2f" % [fate.describe(), time_director.get_scale(TimeDirector.WORLD)]


## レバーを引いてよいか。キーボードもマウスも、筐体の pull_lever がここを通る。
## 引けないときの入力は捨てる（ためておかない）。長押しのキーリピートは筐体側で無視している。
func _can_pull_lever() -> bool:
	var ok := game.can_play() and _can_operate() and not presenter.active and not _need_release
	if ok:
		# Shift を押しながら引くと防御回転（ブロックを得るかわりに攻撃が弱まる。docs/RUN_SYSTEM.md 5 章）
		game.set_guard_spin(Input.is_key_pressed(KEY_SHIFT))
	return ok


## 自分の番の操作（レバー・運命解放）を受け付けてよい画面か。
func _can_operate() -> bool:
	return not _intro_playing and (run == null or _in_battle) and not pause_menu.visible and stage.cabinet.input_enabled


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"fate_release") and not event.is_echo():
		release_fate()
		return
	if event.is_action_pressed(&"ultimate") and not event.is_echo():
		toggle_ultimate()
		return
	# デバッグの操作（F1〜F7）は開発用の起動だけ。正式版では何も起きない
	if event.is_action_pressed(&"toggle_debug") and game.debug_enabled:
		_debug.visible = not _debug.visible
		hud.set_log_visible(_debug.visible)
		_flag_label.visible = _debug.visible
	elif event.is_action_pressed(&"toggle_fx_test") and game.debug_enabled:
		AudioManager.stop_reel_spin()
		get_tree().change_scene_to_file(FX_TEST_SCENE)
	elif event is InputEventKey and event.pressed and not event.echo:
		var waiting := game.phase == SlotGame.Phase.PARTY_WAIT and not presenter.active
		if waiting and (event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_KP_ENTER):
			presenter.party.panel.finish_now()   # 仲間（コンピューター）を待たずに進む（結果は変わらない）
		elif _online() and _in_battle and not _debug.visible and event.physical_keycode >= KEY_1 and event.physical_keycode < KEY_1 + OnlineRun.EMOTES.size():
			online.session.emote(event.physical_keycode - KEY_1)
		elif waiting and (event.physical_keycode == KEY_A or event.physical_keycode == KEY_D):
			presenter.party.panel.cycle_watch(1 if event.physical_keycode == KEY_D else -1)
		elif (event.physical_keycode == KEY_A or event.physical_keycode == KEY_D) and not presenter.active:
			_cycle_target(1 if event.physical_keycode == KEY_D else -1)
		elif event.physical_keycode == KEY_C and not presenter.active:
			_cycle_aid()
		elif event.physical_keycode == KEY_B and _can_wager():
			_pick_wager(wager_panel.next_kind())
		elif event.physical_keycode == KEY_E and not _debug.visible and not presenter.active:
			hud.toggle_info()
		elif event.physical_keycode == KEY_R and run != null:
			# ランの途中でのやり直しは、デバッグ表示中だけ（うっかり押してランを失わないように）
			if _debug.visible:
				_new_run()
		elif event.physical_keycode == KEY_R:
			_restart()
		elif _run_seq and _run_seq.is_running() and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
			_run_seq.custom_step(10.0)   # 決着の余韻を飛ばして、結果へ
		elif _intro_playing and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
			_skip_intro()
		elif presenter.active and (event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_KP_ENTER):
			presenter.skip()
		elif event.physical_keycode == KEY_ESCAPE:
			_cancel_in_battle()
		elif event.physical_keycode == KEY_T:
			# 回転権を残してターンを終える（RUSH 中・演出中・メニュー中はできない）
			if _can_pull_lever() and stage.cabinet.machine.state == SlotMachine.State.IDLE:
				game.set_guard_spin(false)
				game.pass_turn()
		elif event.physical_keycode == KEY_F4 and game.debug_enabled:
			# 祝福演出のプレビュー（戦闘の外の自動セーブから「つづきから」で戻れる）
			AudioManager.stop_reel_spin()
			get_tree().change_scene_to_file(PREVIEW_SCENE)
		elif event.physical_keycode == KEY_F5 and game.debug_enabled:
			AudioManager.stop_reel_spin()
			get_tree().change_scene_to_file(SIGIL_PREVIEW_SCENE)
		elif event.physical_keycode == KEY_F3 and game.debug_enabled:
			game.force_jackpot = true
		elif event.physical_keycode == KEY_F8 and game.debug_enabled and not get_parent() is DebugRoom:
			_toggle_reel_lab()
		elif event.physical_keycode == KEY_F7 and game.debug_enabled and not get_parent() is DebugRoom:
			AudioManager.stop_reel_spin()
			get_tree().change_scene_to_file(DEBUG_ROOM_SCENE)
		elif _debug.visible:
			_debug_key(event.physical_keycode)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _can_aid() and presenter.party.panel.row_at(event.position) >= 0:
		var row := presenter.party.panel.row_at(event.position)
		_set_aid(-1 if presenter.party.panel.aided(row) else game.party.allies[row].game.battle.order())
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and presenter.active:
		if _intro_playing:
			_skip_intro()
		else:
			presenter.skip()


## ---- 賭け札 ----

func _can_wager() -> bool:
	return run != null and _in_battle and _can_operate() and not presenter.active and run.wager_open()


func _pick_wager(kind: StringName) -> void:
	if not _can_wager() or not run.set_wager(kind):
		return
	AudioManager.play(&"ui_select" if kind != &"" else &"ui_cancel")
	_sync_wager()


func _sync_wager() -> void:
	if run == null or not _in_battle or not ultimate_hud.shown or _intro_playing or game.battle.outcome != Battle.Outcome.ONGOING:
		wager_panel.visible = false
		return
	wager_panel.show_view(run.wager_view(), run.wager_options())


## 狙う敵を、画面の並び（左から右）の順に替える。倒れた敵は飛ばす。
func _cycle_target(step: int) -> void:
	var n := game.battle.units.size()
	for k in range(1, n):
		if _pick_target(posmod(game.battle.target + step * k, n)):
			return


## 支援を渡す相手を替えられるか。回転中でもよい（リールには触れない）。行動を送ったあとは替えられない。
func _can_aid() -> bool:
	return game.party != null and not presenter.active and not pause_menu.visible and not game.battle.fallen and game.battle.outcome == Battle.Outcome.ONGOING and game.party.can_change_aid() \
		and game.phase in [SlotGame.Phase.PLAYER_READY, SlotGame.Phase.SPINNING, SlotGame.Phase.REEL_STOPPING, SlotGame.Phase.SPIN_RESULT, SlotGame.Phase.PARTY_WAIT]


## 自分 → 仲間 1 → 仲間 2 … の順に替える。倒れた人は飛ばす。
func _cycle_aid() -> void:
	if not _can_aid():
		return
	var ring: Array[int] = [-1]
	for a in game.party.allies:
		if a.standing():
			ring.append(a.game.battle.order())
	_set_aid(ring[(ring.find(game.battle.aid) + 1) % ring.size()])


func _set_aid(to: int) -> void:
	game.battle.aid = to
	AudioManager.play(&"mark_select" if to >= 0 else &"mark_clear")
	presenter.party.panel.queue_redraw()


## 敵 i を狙う。貯めた攻撃はターンの終わりにこの敵へ向かう。リールの回転中・演出中は替えられない。
func _pick_target(i: int) -> bool:
	if not _can_operate() or i == game.battle.target or not game.set_target(i):
		return false
	AudioManager.play(&"mark_select")
	hud.sync(game.battle)
	presenter.sync()
	_refresh_role_list()
	return true


## デバッグ表示中だけ効く、演出の確認用のキー。結果には関与しない。
## 刻印の見せ方と速さの比較（開発用）。
func _toggle_reel_lab() -> void:
	if reel_lab == null:
		var layer := CanvasLayer.new()
		layer.layer = 30
		add_child(layer)
		reel_lab = ReelLabPanel.new()
		layer.add_child(reel_lab)
		reel_lab.setup(stage.cabinet, RULES)
	reel_lab.toggle()


func _debug_key(code: Key) -> void:
	var states := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
	var index := states.find(code)
	if index >= 0 and index < SigilDemo.CASES.size() and Input.is_key_pressed(KEY_SHIFT):
		sigil_demo.play(index + 1)
	elif index >= 0 and index < BattleCameraController.State.BATTLEFIELD and not presenter.active:
		stage.battle_camera.go(index as BattleCameraController.State)
	elif code == KEY_F6:
		# 液晶への突入と復帰だけを見る（戦闘の状態は変えない）
		if presenter.director.in_field():
			presenter.director.leave()
		elif not presenter.active and game.phase == SlotGame.Phase.PLAYER_READY:
			presenter.director.dive()
	elif code == KEY_U:
		# 強化 +0 → +1 → +2 → +3
		equip_vfx.set_level((equip_vfx.level + 1) % 4)
	elif code == KEY_I:
		var ids := equip_vfx.element_ids()
		equip_vfx.set_element(ids[(ids.find(equip_vfx.element) + 1) % ids.size()])
	elif code == KEY_O:
		# なし → エンチャント覚醒 → 真覚醒
		equip_vfx.set_awaken(((equip_vfx.awaken + 1) % 3) as EquipVfx.Awaken)
	elif code == KEY_E:
		open_reel_editor()
	elif code == KEY_C:
		# プレイヤーキャラクターの見た目: 探索者 → 魔法使い
		PlayerCharacter3D.cycle(get_tree())
	elif code == KEY_Y:
		# 予告: なし → 違和感 → 弱 → 強 → 激熱 → プレミア
		var next := (fate.cue + 1) % FateFx.Cue.size()
		fate.end_cue()
		fate.play_cue(next as FateFx.Cue)
	elif code == KEY_H:
		# 運命干渉: 開始 → もう一度で成功の決着
		if not fate.begin_intervention():
			fate.resolve_intervention(true)
	elif code == KEY_N:
		# 運命干渉の失敗の決着、または全部を元へ戻す
		if fate.active:
			fate.resolve_intervention(false)
		else:
			fate.reset()
			time_director.reset()
	elif code == KEY_M:
		fate.play_divine()
	elif code == KEY_F9:
		# RUSH の見た目の段階: 通常 → STAGE 1 → … → STAGE 5
		_demo_stage = (_demo_stage + 1) % 6
		_demo_wind = false
		rush_world.set_stage(_demo_stage, 0.8)
	elif code == KEY_F10:
		# 祝福演出を順に: 通常 → BAR → 紅の環 → 虹の環 → RUSH → 上位 → 最上位（くわしい調整は F4 のプレビュー画面）
		if game.phase == SlotGame.Phase.PLAYER_READY:
			_demo_tier = (_demo_tier + 1) % CelebrationScore.TIERS.size()
			celebration.play(CelebrationScore.TIERS[_demo_tier])
	elif code == KEY_F11:
		# 継続演出: 水晶 → 羽ばたき → 雷 → 無音からの再始動 → 節目
		if _demo_pattern == 4:
			rush_world.play_continue(10, true)
		else:
			rush_world.play_continue(3, false, _demo_pattern)
		_demo_pattern = (_demo_pattern + 1) % 5
	elif code == KEY_F12:
		# SECOND WIND（魔力が消える）→ もう一度で復帰
		_demo_wind = not _demo_wind
		if _demo_wind:
			rush_world.play_fade()
		else:
			rush_world.play_revive(maxi(_demo_stage, 1))
	elif code == KEY_G:
		# 魔力を最大にする（発動の確認用。結果の計算は通常どおり）
		game.debug_fill_mana()
	elif code == KEY_Q:
		FxSettings.vfx_quality = (FxSettings.vfx_quality + 1) % 3
	elif code == KEY_P:
		# 攻撃の見た目だけを試す（剣 → 雷 → 盾 → ハートの順に切り替わる）
		var symbols: Array[StringName] = [&"sword", &"bolt", &"shield", &"heart"]
		_demo_attack = (_demo_attack + 1) % symbols.size()
		attack_fx.play(symbols[_demo_attack], equip_vfx.element, 0.8)
	if code in [KEY_U, KEY_I, KEY_O]:
		demo_reel_upgrade()


## リール編集画面を自由編集で開く（デバッグ用。回転中は開けない）。
func open_reel_editor() -> bool:
	if stage.cabinet.machine.state != SlotMachine.State.IDLE or reel_editor.visible:
		return false
	stage.cabinet.input_enabled = false
	if not reel_editor.open(game, {"op": &"free", "source": &"debug"}, null, marking):
		stage.cabinet.input_enabled = true
		return false
	return true


## 確認用: いまの強化値と系統の色を、リールの石板へ 1 つおきに掛ける（絵柄ごとの強化データは未実装のため）。
func demo_reel_upgrade() -> void:
	var lv := 3 if equip_vfx.awaken != EquipVfx.Awaken.NONE else equip_vfx.level
	for view in stage.cabinet.reel_views:
		for i in view.strip.length():
			view.set_symbol_upgrade(i, lv if i % 2 == 0 else 0, equip_vfx.tint())


## 戦闘開始の登場演出。3D の戦場に敵が降りてきてから、上部液晶を抜けて筐体の画面へ引く。
## 演出中はレバーを引けない。Enter・Esc・右クリックで飛ばせる（飛ばす操作とレバーは別）。
func _play_intro() -> void:
	_intro_playing = true
	_need_release = true
	presenter.play_intro(func() -> void:
		_intro_playing = false
		_update_turn_ui(), run_enabled and _in_battle and run.rare_encounter)
	_update_turn_ui()


func _skip_intro() -> void:
	if not _intro_playing:
		return
	_intro_playing = false
	presenter.reset()
	_update_turn_ui()


## ターン数・残りスピンの表示と、操作できない間の減光を、いまの進行状態に合わせる。
func _update_turn_ui() -> void:
	var enemy_turn := game.phase in [SlotGame.Phase.SLOT_TO_BATTLE, SlotGame.Phase.PLAYER_BATTLE, SlotGame.Phase.ENEMY_PREPARING, SlotGame.Phase.ENEMY_ATTACK,
		SlotGame.Phase.ENEMY_RESOLVING, SlotGame.Phase.BATTLE_TO_SLOT, SlotGame.Phase.TURN_END, SlotGame.Phase.PARTY_WAIT]
	stage.stock_panel.footer = BattleHud.turn_text(game.battle.turn, game.spins_left, enemy_turn, game.free_spins, game.rush_spin_available())
	stage.cabinet.set_blood_heart(game.battle.play.has("heart_strike"))
	_sync_combo_guide()
	awaken_hud.apply(game.battle, ultimate_hud.shown)
	_refresh_role_list()
	_sync_shards()
	_on_character_changed(game.character_snapshot())
	var over := game.battle.outcome != Battle.Outcome.ONGOING
	stage.cabinet.controls_dim = 1.0 if (enemy_turn or over or _intro_playing) else 0.0


## 残りの回転で完成させられる組み合わせの案内。「このターンの役」の空いた札と、刻印の一覧の印で見せる（計算は TurnRules.guide）。
func _sync_combo_guide() -> void:
	var show_it := game.battle.outcome == Battle.Outcome.ONGOING and not game.rush_spin_available() \
		and game.phase in [SlotGame.Phase.PLAYER_READY, SlotGame.Phase.SPINNING, SlotGame.Phase.REEL_STOPPING, SlotGame.Phase.SPIN_RESULT]
	var left := game.spins_left + game.free_spins + (1 if game.phase in [SlotGame.Phase.SPINNING, SlotGame.Phase.REEL_STOPPING] else 0)
	var list: Array[Dictionary] = []
	if show_it:
		list = game.stock.guide(left)
	stage.stock_panel.set_guide(list)
	if marking_bar != null:
		marking_bar.set_hints(stage.stock_panel.hinted_roles())


## ---- 役の一覧 ----

## 次の回転でそろえたときの数字へ直す印を付ける。続けて呼ばれても、計算（約 5ms）は 1 コマに 1 回だけ。
func _refresh_role_list() -> void:
	_roles_dirty = true


## 計算するのは自分の番の間だけで、回転中は動かさない。
func _update_role_list() -> void:
	if not _roles_dirty or game.phase != SlotGame.Phase.PLAYER_READY or game.battle.outcome != Battle.Outcome.ONGOING or (run != null and not _in_battle):
		return
	_roles_dirty = false
	role_list.show_rows(RoleTable.lines(game))
	if role_sheet != null and role_sheet.is_open():
		role_sheet.show_table(game)


## 左の列の空いている所に置く。RUSH の表示や仲間の列があればその下、入りきらなければ見出しだけにする。
func _place_role_list() -> void:
	_update_role_list()
	role_list.visible = ultimate_hud.shown and not _intro_playing and not role_list.is_empty() \
		and (run == null or _in_battle) and game.battle.outcome == Battle.Outcome.ONGOING
	if not role_list.visible:
		return
	var y := maxf(ROLE_LIST_TOP, stage.stock_panel.position.y + stage.stock_panel.size.y + 8.0)
	y = maxf(y, rush_fx.left_bottom() + 8.0)
	y = maxf(y, presenter.party.panel.column_bottom())
	var limit := hud.size.y - PlayerPanel.RISE
	for c: Control in [ultimate_hud, awaken_hud, art_hud]:
		if c.visible:
			limit = minf(limit, c.position.y)
	role_list.position.y = y
	role_list.fit(limit - 6.0 - y)


## くわしい表を開閉する（Y か、左の一覧を押す）。リールの回転中と演出の間は開かない。
func toggle_role_sheet() -> void:
	if role_sheet.is_open():
		role_sheet.close()
	elif (run == null or _in_battle) and _can_operate() and not presenter.active and not relic_list.is_open() and not reel_editor.visible \
			and stage.cabinet.machine.state == SlotMachine.State.IDLE and game.battle.outcome == Battle.Outcome.ONGOING:
		AudioManager.play(&"ui_open")
		role_sheet.show_table(game)
		role_sheet.open()


## 運命の欠片を、残りの回転数に合わせる。数えるのは SlotGame だけで、ここは写すだけ。
## 減ったら 1 個砕け、増えたら組み上がる。ターンの始まりは左から装填する。受け付けなかった入力では数が変わらないので、何も起きない。
func _sync_shards() -> void:
	var count := game.spins_left + game.free_spins
	var why := FateShardRack3D.Why.SYNC
	if _shard_count < 0 or game.phase == SlotGame.Phase.TURN_START:
		why = FateShardRack3D.Why.TURN
	elif count == _shard_count - 1:
		why = FateShardRack3D.Why.SPEND
	elif count > _shard_count:
		why = FateShardRack3D.Why.GAIN
	_shard_count = count
	stage.cabinet.show_spins(count, why)


func _on_phase_changed(phase: SlotGame.Phase) -> void:
	if phase == SlotGame.Phase.SLOT_TO_BATTLE:
		_need_release = true
	_update_turn_ui()
	if run != null and _in_battle and (phase == SlotGame.Phase.VICTORY or phase == SlotGame.Phase.DEFEAT):
		_finish_run_battle(phase == SlotGame.Phase.VICTORY)


## ---- ラン（マップ → 戦闘 → 報酬 → …）----

## ランをまたいで残る所持品（素材・図鑑・クリア回数）。セーブと同じ場所に collection.dat として置く。
func _collection_path() -> String:
	return "" if save_path == "" else save_path + ".collection"


func _load_collection() -> Collection:
	var path := _collection_path()
	if path != "" and FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		var v: Variant = f.get_var() if f != null else null
		if v is Dictionary:
			var c := Collection.from_dict(v)
			if c != null:
				return c
	return Collection.new()


func _save_collection() -> void:
	var path := _collection_path()
	if path == "" or run == null or run.collection == null:
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_var(run.collection.to_dict())


## セーブを読む。無い・壊れている・版が違うなら {}。
func _read_save() -> Dictionary:
	if save_path == "" or not FileAccess.file_exists(save_path):
		return {}
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return {}
	var v: Variant = f.get_var()
	if not (v is Dictionary) or int((v as Dictionary).get("version", 0)) != 1 or not (v as Dictionary).has("map"):
		return {}
	return v


## ランの途中経過を保存する（戦闘の外だけ。戦闘中に閉じたら、その戦闘の前から）。ランが終わったら消す。
func _save_run() -> void:
	if save_path == "" or _save_hold or run == null or _in_battle or run.shared:
		return
	if run.screen == RunState.Screen.RUN_WON or run.screen == RunState.Screen.RUN_LOST:
		if FileAccess.file_exists(save_path):
			DirAccess.remove_absolute(save_path)
		return
	if run.screen == RunState.Screen.BATTLE:
		return
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f != null:
		var d := run.to_dict()
		d["marking"] = marking.to_dict()   # 見た目の設定。無くても読める（古いセーブは未指定になる）
		f.store_var(d)


## つづきから: セーブからランを戻す。戻せたら true。
func _load_run() -> bool:
	var d := _read_save()
	_save_hold = false
	if d.is_empty() or stage.cabinet.machine.state != SlotMachine.State.IDLE:
		return false
	var loaded := RunState.from_dict(d, game)
	if loaded == null:
		return false
	loaded.collection = run.collection
	run.changed.disconnect(_on_run_changed)
	run = loaded
	run.changed.connect(_on_run_changed)
	_in_battle = false
	_use_character(run.character_id)
	marking.load_dict(d.get("marking", {}))
	_sync_marking()
	run_overlay.bind(run, game)
	_on_run_changed()
	return true


func _on_run_changed() -> void:
	stage.cabinet.apply_equipment(run.loadout)
	_save_run()
	if not _in_battle:
		_save_collection()
	# ランの画面が出ている間は、戦闘の HUD を隠す（重なって読みにくくなるため）
	hud.visible = run.screen == RunState.Screen.BATTLE and (_in_battle or not _online())
	if _online():
		online.on_screen(run.screen)
	if run.screen == RunState.Screen.BATTLE and not _in_battle:
		if _online():
			online.before_battle()   # 全員の戦い方がそろったら begin_online_battle が呼ばれる
		else:
			_begin_run_battle()


## ---- オンライン協力（進行は OnlineRun。ここはゲーム本体の側の切り替えだけ）----

func _online() -> bool:
	return online != null and online.active()


func is_in_battle() -> bool:
	return _in_battle


## 全員同じ種で、オンラインのランを始める。1 人用のセーブには触れない。
func start_online_run(seed_run: int, seat: int, depth: int = 0) -> void:
	_save_hold = true
	_in_battle = false
	marking.reset()
	game.party = null
	_restart()
	run.shared = true
	run.seat = seat
	run.party_size = 1   # コンピューターの仲間は入れない
	_use_character((load(PlayerCharacter3D.ROSTER[PlayerCharacter3D.selected]) as CharacterData).id)
	run_overlay.begin_online()
	run.depth = depth
	run.start(seed_run, game)


func begin_online_battle() -> void:
	hud.visible = true
	_begin_run_battle()


## 部屋から出た: 途中のランは捨てて、タイトルへ戻る。
func leave_online_run() -> void:
	_in_battle = false
	if _run_seq:
		_run_seq.kill()
		_run_seq = null
	if pause_menu.visible:
		pause_menu.close()
	run.shared = false
	run.seat = 0
	marking.reset()
	_restart()
	_use_character(run_overlay.character_id)
	run.depth = 0
	run.start(seed_value, game)
	var saved := _read_save()
	run_overlay.end_online(not saved.is_empty())
	_save_hold = not saved.is_empty()




## マップで戦闘のマスを選んだ。敵を差し替えて戦闘を始める（HP・レリックは RunState が渡す）。
func _begin_run_battle() -> void:
	_in_battle = true
	if _seq:
		_seq.kill()
		_seq = null
	if _run_seq:
		_run_seq.kill()
		_run_seq = null
	_cancel_celebration()
	fate.reset()
	time_director.reset()
	rush_fx.reset()
	release_fx.reset()
	run.begin_battle(game)
	resonance_fx.begin_battle()
	_shard_count = -1
	AudioManager.set_bgm(&"bgm_battle", 1.0)
	hud.clear_log()
	stage.cabinet.line_overlay.clear()
	for v in stage.cabinet.reel_views:
		v.clear_highlights()
	hud.sync(game.battle)
	_refresh_relic_line()
	presenter.reset()
	if play_intro:
		_play_intro()
	_update_turn_ui()


## 戦闘中に、持っているレリックの数を左上（このターンの役の下）に出す。押すか Tab で、効果の一覧（RelicList）が開く。
func _refresh_relic_line() -> void:
	if _relic_line == null:
		_relic_line = Button.new()
		UiSkin.style_button(_relic_line, 12)
		_relic_line.add_theme_font_size_override("font_size", 18)
		_relic_line.focus_mode = Control.FOCUS_NONE
		_relic_line.position = Vector2(28, 306)
		_relic_line.pressed.connect(toggle_relic_list)
		hud.add_child(_relic_line)
	var names := PackedStringArray()
	for rl: Dictionary in run.relics():
		names.append(str(rl.get("label", "")))
	_relic_line.visible = not names.is_empty()
	_relic_line.text = "レリック %d 個（Tab で効果）" % names.size()
	_relic_line.tooltip_text = "・".join(names)


## レリックの一覧を開閉する（Tab、戦闘中の札、マップの札から）。設定メニューが開いている間は開かない。
func toggle_relic_list() -> void:
	if run == null or relic_list == null or pause_menu.visible:
		return
	relic_list.toggle(run.relics(), run.loadout.growth_view())


func _build_menu_button(parent: Node) -> void:
	menu_button = UiKit.button(parent, "メニュー", _on_menu_button)
	menu_button.position = Vector2(424, 24)
	menu_button.custom_minimum_size = Vector2(124, 48)
	UiSkin.style_button(menu_button)


## リールが回っている間は押せない（目押しを邪魔しない）。戦場の演出中や、別の窓が手前にある間は隠す。
func _sync_menu_button() -> void:
	var on_run := run_overlay != null and run_overlay.visible
	menu_button.visible = not pause_menu.visible and (run_overlay.shows_menu_button() if on_run else _hint.visible and not _intro_playing and not reel_editor.visible)
	menu_button.disabled = stage.cabinet.machine.state != SlotMachine.State.IDLE


func _on_menu_button() -> void:
	AudioManager.play(&"ui_open")
	open_menu()


## 戦闘中の Esc: 出したままの敵の説明をしまう。なければ、必殺技の予約を取り消す。それもなければ設定メニュー（回転中は開かない）。
func _cancel_in_battle() -> void:
	if run_overlay != null and run_overlay.visible:
		return
	if hud.info_pinned():
		hud.hide_info()
	elif game.stock.pending != null and game.can_play():
		toggle_ultimate()
	elif run != null and run.wager != &"" and _can_wager():
		_pick_wager(&"")
	elif stage.cabinet.machine.state == SlotMachine.State.IDLE and not reel_editor.visible:
		open_menu()


## 設定とメニュー（「メニュー」のボタン、Esc、タイトルの「設定」）。
func open_menu() -> void:
	stage.cabinet.input_enabled = false
	if run_overlay:
		run_overlay.input_blocked = true
	pause_menu.online = _online()
	pause_menu.show_practice = run_enabled and not _in_battle and not _online()
	# タイトルでは、捨てるランがまだない
	pause_menu.show_new_run = run_enabled and not (run_overlay != null and run_overlay.title_screen.visible)
	pause_menu.open()


## 目押しの練習へ移る（タイトルと、戦闘の外の設定メニューから）。ランは自動セーブから「つづきから」で戻れる。
func open_practice() -> void:
	AudioManager.stop_reel_spin()
	get_tree().change_scene_to_file(PRACTICE_SCENE)


## 隠し脱出ゲームへ移る（タイトルのメニュー）。
func open_escape() -> void:
	AudioManager.stop_reel_spin()
	AudioManager.play(&"altar_awaken")
	get_tree().change_scene_to_file.call_deferred(ESCAPE_SCENE)   # キー入力の処理が終わってから移る


## 敵の図鑑を開く（タイトルとマップから。B）。
func open_bestiary() -> void:
	if run == null or pause_menu.visible or relic_list.is_open():
		return
	run_overlay.input_blocked = true
	AudioManager.play(&"ui_open")
	bestiary.open(run.all_enemies(), run.collection, run.equipment_rules)


func _input(event: InputEvent) -> void:
	if bestiary != null and bestiary.is_open() or online != null and online.lobby.visible:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var code := (event as InputEventKey).physical_keycode
	if code == KEY_TAB and run != null and not pause_menu.visible:
		role_sheet.close()
		toggle_relic_list()
		get_viewport().set_input_as_handled()
	elif code == KEY_Y and not _debug.visible:   # デバッグ表示中の Y は予告の確認
		toggle_role_sheet()
	elif code == KEY_ESCAPE and role_sheet != null and role_sheet.is_open():
		role_sheet.close()
		get_viewport().set_input_as_handled()
	elif code == KEY_ESCAPE and relic_list != null and relic_list.is_open():
		relic_list.close()
		get_viewport().set_input_as_handled()


## 戦闘の決着を見せ終わった。少し余韻を置いてから、結果を RunState へ渡す（報酬か、ランの終わりの画面になる）。
func _finish_run_battle(won: bool) -> void:
	if _run_seq and _run_seq.is_valid():
		return
	if won:
		if game.battle.units.all(func(u: EnemyUnit) -> bool: return u.fled):
			_show_notice("敵は逃げていった", Color(0.80, 0.90, 0.92), 1.8)
		else:
			_show_notice("%s を撃破！" % (game.battle.enemy_name if game.battle.units.size() == 1 else "敵の群れ"), Color(1.0, 0.88, 0.45), 1.8)
	else:
		_show_notice("力尽きた…", Color(1.0, 0.5, 0.45), 1.6)
	_run_seq = create_tween().set_ignore_time_scale(true)
	_run_seq.tween_interval(stage.BATTLE_CONFIG.victory_hold if won else (1.0 if FxSettings.skip_long_fx else stage.BATTLE_CONFIG.defeat_hold))
	_run_seq.tween_callback(func() -> void:
		_in_battle = false
		fate.reset()
		time_director.reset()
		presenter.reset()
		rush_fx.reset()   # RUSH 中に決着しても、報酬の画面に RUSH の表示を残さない
		run.finish_battle(game)
		_update_turn_ui())


## このランの主人公を決める（性能は RunState、見た目は PlayerCharacter3D）。
func _use_character(id: StringName) -> void:
	run.character_id = id
	run_overlay.character_id = id
	for i in PlayerCharacter3D.ROSTER.size():
		if (load(PlayerCharacter3D.ROSTER[i]) as CharacterData).id == id:
			PlayerCharacter3D.show_as(get_tree(), i)


## 新しいランを最初から。
func _new_run() -> void:
	if stage.cabinet.machine.state != SlotMachine.State.IDLE:
		return
	if _online():
		online.quit()
		return
	_in_battle = false
	_save_hold = false
	if _run_seq:
		_run_seq.kill()
		_run_seq = null
	marking.reset()
	_restart()
	run.party_size = run_overlay.party_size
	_use_character(run_overlay.character_id)
	run.depth = run_overlay.character_screen.depth
	run.start(0, game)


## リール構成が変わった（改造の確定・ラン開始）。リールの石板を作り直し、強化・エンチャントの光を付け直す。
func _on_reel_build_changed(build: ReelBuild) -> void:
	var cab := stage.cabinet
	if cab.reel_views.is_empty():
		return
	cab.config = cab.machine.config
	var elements := {&"fire": Color(1.0, 0.5, 0.25), &"ice": Color(0.55, 0.85, 1.0), &"thunder": Color(1.0, 0.9, 0.4),
		&"blood": Color(0.95, 0.25, 0.3), &"light": Color(1.0, 0.95, 0.75), &"time": Color(0.7, 0.6, 1.0)}
	for r in mini(cab.reel_views.size(), build.reel_count()):
		var view := cab.reel_views[r]
		view.strip = cab.config.strips[r]
		view.rebuild_strip()
		view.clear_highlights()
		for i in build.length(r):
			var v := build.cell_visual(r, i)
			var lv: int = int(v.upgrade_level) + (1 if v.enchantment_id != &"" else 0)
			if lv > 0:
				view.set_symbol_upgrade(i, lv, elements.get(v.element, Color(0.55, 0.9, 1.0)))
			if v.stage > 0:   # 進化した絵柄: 系譜の色で光る（2 段目ほど強い）
				lv = maxi(lv, 1 + int(v.stage))
				view.set_symbol_upgrade(i, lv, v.glow, v.stage)
			if v.golden:
				view.set_symbol_upgrade(i, maxi(lv, 2), Color(1.0, 0.80, 0.28), v.stage)
			elif v.seal > 0:
				view.set_symbol_upgrade(i, maxi(lv, 2), Color(0.70, 0.45, 1.0), v.stage)
	_sync_marking()


## ---- 絵柄マーキング ----

## 真覚醒の瞬間、祭壇へ寄って揺らす。待たせない（起動核を押せば、すぐ操作の構図へ戻る）。
func _on_altar_awakening(_series: StringName) -> void:
	stage.camera.shake(0.45, 0.7)
	if stage.battle_camera.is_player_view() and not _intro_playing and game.machine.state == SlotMachine.State.IDLE:
		stage.battle_camera.show_then_return(BattleCameraController.State.AWAKENING, 0.7)


## 幕を越えて装備の段が開いた: 祭壇へ寄る。光と音は祭壇が付け替えの差から自分で出すが、段だけ上がって見た目の合図が無いときは共鳴を出す。
func _on_equipment_awakened(info: Dictionary) -> void:
	var engine := stage.cabinet.engine
	stage.battle_camera.show_then_return(BattleCameraController.State.AWAKENING, float(AwakenShow.TIME.get(int(info.stage), 2.0)) - 0.4)
	if not engine.has_pending_show():
		engine.play_resonance(engine.SLOTS, AwakenShow.ink_of(info))


func _setup_marking() -> void:
	stage.cabinet.engine.awakening_started.connect(_on_altar_awakening)
	var cab := stage.cabinet
	marking.follow_machine(cab.machine)
	marking.changed.connect(func() -> void: cab.apply_marking(marking, RULES))
	marking_bar = MarkingBar.new()
	marking_bar.setup(marking, cab.marking_config, cab.symbol_atlas, cab.symbol_set)
	marking_bar.mode_source = _marking_mode
	marking_bar.info_source = func(symbol: StringName) -> Dictionary:
		return SymbolMarkInfo.describe(game, cab.symbol_set, symbol, SymbolMarkInfo.sources_of(run))
	marking_bar.board_point = stage.marking_point
	hud.add_child(marking_bar)
	aim_assist = AimAssist.new()
	cab.add_child(aim_assist)
	aim_assist.setup(cab, func(reel: int) -> Array[StringName]: return marking.glow_for(reel, RULES))
	aim_callout = AimCallout.new()
	hud.get_parent().add_child(aim_callout)
	aim_callout.setup(cab)
	_sync_marking()


## リール構成に合わせて一覧を並べ直し、無くなった絵柄の指定を外す。
func _sync_marking() -> void:
	var strips := stage.cabinet.machine.config.strips
	marking.retain_existing(strips)
	marking_bar.set_symbols(SymbolMarkInfo.available(strips, stage.cabinet.symbol_set, RULES.blank_symbol))


## 一覧を見せるか・変更できるか。操作の構図なら、リールの回転中も変更できる。
func _marking_mode() -> MarkingBar.Mode:
	if not stage.battle_camera.is_player_view() or _intro_playing or game.battle.outcome != Battle.Outcome.ONGOING:
		return MarkingBar.Mode.HIDDEN
	if not stage.cabinet.input_enabled or pause_menu.visible or (run != null and not _in_battle):
		return MarkingBar.Mode.LOCKED
	return MarkingBar.Mode.EDITABLE


## ---- 目押しガイド・魔力ゲージ・運命解放 ----

func _setup_release(layer: CanvasLayer) -> void:
	gauge_hud = FateGaugeHud.new()
	hud.add_child(gauge_hud)
	var dial := stage.cabinet.engine.mana_dial
	gauge_hud.face = dial.face
	gauge_hud.dial_point = func() -> Vector2: return stage.camera.unproject_position(dial.center())
	gauge_hud.release_pressed.connect(release_fate)
	ultimate_hud = UltimateHud.new()
	hud.add_child(ultimate_hud)
	_stack_left(ultimate_hud, PlayerPanel.RISE + 4.0)
	ultimate_hud.pressed.connect(toggle_ultimate)
	wager_panel = WagerPanel.new()
	hud.add_child(wager_panel)
	wager_panel.position = Vector2(342, 92)   # 「このターンの役」と、敵の HP の間。リールの左上
	wager_panel.picked.connect(_pick_wager)
	awaken_hud = AwakenHud.new()
	hud.add_child(awaken_hud)
	_stack_left(awaken_hud, PlayerPanel.RISE + UltimateHud.SIZE.y + ArtHud.SIZE.y + 10.0)
	art_hud = ArtHud.new()
	art_hud.atlas = stage.cabinet.symbol_atlas
	art_hud.symbol_set = stage.cabinet.symbol_set
	hud.add_child(art_hud)
	_stack_left(art_hud, PlayerPanel.RISE + UltimateHud.SIZE.y + 6.0)
	role_list = RoleListPanel.new()
	role_list.atlas = stage.cabinet.symbol_atlas
	role_list.symbol_set = stage.cabinet.symbol_set
	role_list.position = Vector2(28.0, ROLE_LIST_TOP)
	hud.add_child(role_list)
	role_list.pressed.connect(toggle_role_sheet)
	game.character_changed.connect(_on_character_changed)
	game.ability_triggered.connect(_on_ability)
	game.cell_eaten.connect(_on_cell_eaten)
	release_fx = ReleaseFx.new()
	add_child(release_fx)
	var fx_root := Control.new()
	fx_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fx_root)
	release_fx.setup(stage, gauge_hud, fx_root)
	game.mana_changed.connect(release_fx.on_changed)
	game.mana_gained.connect(release_fx.on_gained)
	game.release_started.connect(func(snap: Dictionary) -> void:
		release_fx.on_started(snap)
		_refresh_role_list()   # 解放中の回転は、通常役が強くなる
		_show_notice("運命解放", GameTheme.HILITE, 1.2))
	game.release_ended.connect(release_fx.on_ended)
	gauge_hud.apply(game.gauge.snapshot())
	marking.changed.connect(_sync_aim_target)
	FxSettings.changed.connect(_sync_guide)
	_sync_aim_target()
	_sync_guide()


## 運命解放を発動する（F・ゲームパッド・ゲージのクリック）。自分のターンのレバーオン前だけ。
func release_fate() -> bool:
	return _can_operate() and game.release_fate()


## 必殺技を予約する。予約してあれば取り消す（V・ゲームパッドの L ボタン・札のクリック）。放つのは戦闘の最後。
func toggle_ultimate() -> bool:
	if not _can_operate() or presenter.active:
		return false
	if game.cancel_ultimate():
		AudioManager.play(&"mark_clear")
		gauge_hud.absorb()   # 戻った魔力は、待たずに見せる
		return true
	if not game.use_ultimate():
		return false
	AudioManager.play(&"battle_charge", -4.0)
	stage.camera.shake(0.12, 0.2)
	return true


func _on_character_changed(s: Dictionary) -> void:
	var kit := game.hero.kit if game.hero != null else null
	if kit != null and kit.ultimate != null:
		ultimate_hud.style = kit.ultimate.style
		for path in PlayerCharacter3D.ROSTER:
			var d: CharacterData = load(path)
			if d.id == kit.id:
				ultimate_hud.color = d.color
	ultimate_hud.mana = game.gauge.mana
	ultimate_hud.apply(s)
	art_hud.color = ultimate_hud.color
	art_hud.apply(s, ultimate_hud.shown, game.spins_left + game.free_spins <= 1 and not game.rush_spin_available())


## 左下の自分の状態の上に、札を積む。rise は画面の下端から札の下端まで。右側は敵が立つ場所なので使わない。
func _stack_left(c: Control, rise: float) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_KEEP_SIZE)
	c.position += Vector2(24, -rise)


## 固有能力が働いた。札の粒と、得た魔力で見せる。
## 暴食の顎がリールのコマを食べた（ターンの始め。リールは止まっている）。
func _on_cell_eaten(info: Dictionary) -> void:
	var what: String = SpinAction.NAMES.get(game.catalog.role_of(info.symbol), String(info.symbol))
	_show_notice("顎が「%s」を 1 コマ食べた" % what, Color(0.80, 0.62, 1.0), 1.1)
	AudioManager.play(&"reel_edit", -3.0)


func _on_ability(info: Dictionary) -> void:
	ultimate_hud.trigger(info)
	release_fx.on_ability(info)


## 照準の帯は、実際の PERFECT の幅から作る（中心の前後で対称）。狙いが決まっていないあいだは、狭いほうの幅。
func _sync_guide() -> void:
	game.aim_offset_usec = FxSettings.input_offset_ms * 1000
	game.aim_window_percent = FxSettings.aim_window_percent
	game.aim_chain = FxSettings.aim_chain
	var guide := stage.cabinet.aim_guide
	guide.visible = FxSettings.aim_guide
	var free := game.aim_target == &""
	var w: int = game.rules.aim_windows(free, game.aim_percent_now())[0]
	guide.build(stage.cabinet.reel_views, w, w)


## マーキングした絵柄を、狙いの申告としてロジックへ渡す（目押しの評価と魔力の基準になる）。
func _sync_aim_target() -> void:
	var had := game.aim_target != &""
	game.aim_target = marking.basis
	gauge_hud.needs_mark = game.aim_target == &""
	if had != (game.aim_target != &""):   # 帯の幅が変わるのは刻印の有無だけ。回転中の替えで作り直さない
		_sync_guide()


## 1 リール止めた直後の判定。狙い（マーキング）が決まっているときは、早い・遅いも出す。
func _on_reel_aimed(info: Dictionary) -> void:
	var reel: int = info.reel
	var fb := AimFeedback.describe(info)
	var at := stage.camera.unproject_position(stage.cabinet.window_top(reel)) + Vector2(0, -26)
	hud.show_grade(at, info.grade_name, fb, FxSettings.aim_detail)
	if info.manual:
		PauseMenu.aim_book.add(info)
	if game.aim_chain:   # 次のリールの幅が変わる
		_sync_guide()


func _on_lever_pulled(_t: int, _lock: int) -> void:
	monitor_fx.finish()
	role_sheet.close()
	# 目押しが始まる。順番に見せていた演出は打ち切り、カメラはすぐ操作の構図へ。
	if _seq:
		_seq.kill()
		_seq = null
	stage.battle_camera.on_lever()
	celebration.on_lever()
	resonance_fx.on_lever()
	sigil.begin_spin()
	win_fx.on_lever()
	aim_assist.reach = false
	if game.aim_chain:
		_sync_guide()
	rush_fx.on_lever()
	presenter.reactions.on_lever()


func _restart() -> void:
	if stage.cabinet.machine.state != SlotMachine.State.IDLE:
		return
	_intro_playing = false
	_cancel_celebration()
	fate.reset()
	time_director.reset()
	rush_fx.reset()
	release_fx.reset()
	game.start_run()   # やり直し = 新しいラン（設定・フラグ・RUSH を初期化）
	if _seq:
		_seq.kill()
	presenter.reset()
	hud.clear_log()
	stage.cabinet.line_overlay.clear()
	for v in stage.cabinet.reel_views:
		v.clear_highlights()
	hud.sync(game.battle)
	_shard_count = -1
	_update_turn_ui()
	AudioManager.set_bgm(&"bgm_battle", 1.0)


func _on_reel_graded(reel: int, _slip: int, grade: String) -> void:
	win_fx.on_grade(reel, grade)
	sigil.on_stop(grade == "PERFECT")
	if grade == "PERFECT":
		stage.cabinet.perfect(reel)


## 2 本止まった時点で、大当たり絵柄が有効ライン上に 2 つ並んでいればテンパイ演出（見せ方だけ）。
func _check_reach(_reel: int, _info: Dictionary) -> void:
	var cab := stage.cabinet
	var stopped: Array[int] = []
	for r in cab.machine.reels.size():
		if cab.machine.reels[r].state != ReelModel.State.RUNNING:
			stopped.append(r)
	if stopped.size() != 2:
		return
	if game.battle.play.has("heart_strike"):   # 血族: ハートが 2 つ並んだら、牙がどこまで削るかを敵の HP に見せる
		for line: Payline in cab.config.paylines:
			if stopped.all(func(r: int) -> bool:
					var at: int = cab.last_stop_info[r].get("target_index", -1)
					return at >= 0 and cab.config.strips[r].symbol_at(at - line.rows[r]) == &"heart"):
				hud.show_tease(int(RoleTable.line(game, &"heart").bite))
				break
	# 虹 7 と赤 7 の両方がテンパイなら、虹 7 の演出を出す
	for symbol: StringName in [RainbowSevenFx.CONFIG.symbol, RULES.jackpot_symbol]:
		for line: Payline in cab.config.paylines:
			var hit := true
			for r in stopped:
				var target: int = cab.last_stop_info[r].get("target_index", -1)
				if target < 0 or cab.config.strips[r].symbol_at(target - line.rows[r]) != symbol:
					hit = false
			if hit:
				# 運命干渉を出すかどうかはロジック側の演出抽選（fate_intervention）が決める
				win_fx.set_reach(true, symbol == RainbowSevenFx.CONFIG.symbol)
				aim_assist.reach = true
				presenter.reactions.on_reach()
				return


## 告知・予告の合図（ロジック側の演出抽選の結果）。見せるだけで、結果には関与しない。
func _on_announce_cue(c: Dictionary) -> void:
	var kind: StringName = c.get("kind", &"")
	presenter.reactions.on_announce(c)
	if kind == &"omen":
		var tiers := {&"oddity": FateFx.Cue.ODD, &"weak": FateFx.Cue.WEAK, &"strong": FateFx.Cue.STRONG, &"hot": FateFx.Cue.HOT}
		fate.play_cue(tiers.get(c.get("tier", &"weak"), FateFx.Cue.WEAK))
	elif kind == &"confirm":
		if ANNOUNCE.premium_cues.has(c.get("cue", &"")):
			fate.play_cue(FateFx.Cue.PREMIUM)
		else:
			# 確定告知: 告知ランプ（筐体の宝石）が強く光り、文字で知らせる
			stage.cabinet.flash_gems(2.2)
			if c.get("timing", &"") in [&"lever", &"reel_start"]:
				_play_sakibare()
			else:
				AudioManager.play(&"announce_strong")
		_show_notice("ボーナス確定！", Color(1.0, 0.86, 0.42), 1.6)
	elif kind == &"foresight":
		stage.cabinet.flash_gems(1.2)
		_show_notice("未来視", Color(0.62, 0.92, 1.0), 0.9)


## 先バレ: 回し始めの確定告知だけの音。鳴ったら必ずボーナスが成立している（ほかの場面では鳴らさない）。
## 起動の音と重ならないよう、BGM を消して一拍おいてから鳴らす。BGM は鳴り終わると自動で戻る。
func _play_sakibare() -> void:
	AudioManager.duck_bgm(-60.0, 0.03)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_interval(ANNOUNCE.sakibare_delay)
	tw.tween_callback(func() -> void: AudioManager.play(&"sakibare"))


## 「狙え！」: 告知済みのフラグを持ち越している回転のレバーオン。
func _on_aim_prompt(info: Dictionary) -> void:
	var symbol: StringName = info.get("symbol", &"seven")
	presenter.reactions.on_aim()
	aim_callout.play(symbol, stage.cabinet.symbol_set.index_of(symbol))
	var look := AimCallout.CONFIG
	stage.flash.flash(Color(1.0, 0.80, 0.50), FxSettings.flash_amount(look.flash), 0.3)
	stage.camera.shake(look.shake, 0.3)
	stage.cabinet.flash_gems(2.2)
	AudioManager.play(&"announce_strong", 2.0)
	AudioManager.play(&"impact", -4.0)
	if FxSettings.auto_mark:
		marking.show_target(symbol)   # 絵柄の名前を出したあと。全リールが止まると元の刻印へ戻る


## 運命逆転（ゲーム効果で許された復活。結果はロジック側で確定済み）。
func _on_fate_reversal(_info: Dictionary) -> void:
	for v in stage.cabinet.reel_views:
		v.clear_highlights()
	stage.flash.flash(Color(0.75, 0.95, 1.0), FxSettings.flash_amount(0.45), 0.4)
	AudioManager.play(&"release")
	_show_notice("FATE REVERSAL", Color(0.70, 0.95, 1.0), 1.4)


## 画面上部の短い告知文字（リール窓には重ねない）。
func _show_notice(text: String, color: Color, hold: float) -> void:
	if _notice == null:
		_notice = Label.new()
		_notice.add_theme_font_size_override("font_size", 44)
		_notice.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.03))
		_notice.add_theme_constant_override("outline_size", 12)
		_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_notice.position.y = 96
		_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.get_parent().add_child(_notice)
	_notice.text = text
	_notice.add_theme_color_override("font_color", color)
	_notice.modulate.a = 1.0
	_notice.visible = true
	if _notice_tween:
		_notice_tween.kill()
	_notice_tween = create_tween().set_ignore_time_scale(true)
	_notice_tween.tween_interval(hold)
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.3)


## ここから下は見せ方だけ。ゲームの状態は SlotGame がすでに確定させている。
func _on_turn_resolved(result: Dictionary) -> void:
	var tier := win_fx.tier_of(result)
	var cel := _celebration_for(result, rush_fx.take_entry(), tier)
	if not sigil.holds_result():
		_present_result(result, tier, cel)
		return
	# 3 リールとも PERFECT: 魔法陣の解放が敵へ届くまで、結果の表示を待たせる（結果はもう確定している）
	sigil.expect_celebration = not cel.is_empty() and cel[0] != &"normal"
	win_fx.set_reach(false)
	fate.reset()
	time_director.reset()
	rush_fx.hold(true)
	_after_sigil = func() -> void:
		# 祝福演出が続くときは、その解放の瞬間まで RUSH の表示を出さない
		if not sigil.expect_celebration:
			rush_fx.hold(false)
		_present_result(result, tier, cel)


func _run_after_sigil() -> void:
	if _after_sigil.is_valid():
		var action := _after_sigil
		_after_sigil = Callable()
		action.call()


func _present_result(result: Dictionary, tier: WinFx.Tier, cel: Array[StringName]) -> void:
	if not ResonanceFx.is_full(result):
		_present_board(result, tier, cel)
		return
	# FULL BOARD: 全画面の演出が爆発した瞬間から、いつもの結果の表示へつなぐ
	win_fx.set_reach(false)
	fate.reset()
	time_director.reset()
	rush_fx.hold(true)
	resonance_fx.play_full(result, _portrait(), func() -> void:
		rush_fx.hold(false)
		_present_board(result, tier, cel))


func _portrait() -> Texture2D:
	return (load(PlayerCharacter3D.ROSTER[PlayerCharacter3D.selected]) as CharacterData).portrait


func _present_board(result: Dictionary, tier: WinFx.Tier, cel: Array[StringName]) -> void:
	var cab := stage.cabinet
	var wins: Array = result.wins
	if not wins.is_empty():
		stage.director.play_win(wins)
		cab.flash_gems(1.0)
	resonance_fx.on_result(result)
	if cel.is_empty() or cel[0] == &"normal":
		if fate.active:
			fate.resolve_intervention(false)
		else:
			fate.end_cue()
		if not cel.is_empty():
			celebration.play(&"normal")
		_show_outcome(result)
		_finish_outcome(result, tier)
		return
	# 大当たり・RUSH 突入・昇格: 予感から静止まではダメージも HUD も動かさず、解放の瞬間にまとめて見せる
	win_fx.set_reach(false)
	fate.reset()
	time_director.reset()
	rush_fx.hold(true)
	_on_release = func() -> void:
		rush_fx.enter_world()
		_show_outcome(result)
	_on_celebrated = func() -> void:
		rush_fx.hold(false)
		_finish_outcome(result, tier)
	celebration.play(cel[0], cel[1])


## 結果に合う祝福演出 [段階, 予感〜解放を受け持つ段階]。entry は突入・昇格した RUSH のランク（なければ -1）。
## 大当たりから RUSH へ入るときも 1 本の演出にする（当たりの音で溜めて解放し、RUSH のファンファーレへつなぐ）。
func _celebration_for(result: Dictionary, entry: int, tier: WinFx.Tier) -> Array[StringName]:
	var bonus: StringName = {&"bar": &"bar", &"seven": &"seven", &"rainbow_seven": &"rainbow"}.get(result.bonus, &"")
	match entry:
		0: return [&"rush", bonus]
		1: return [&"upper", bonus]
		2: return [&"top", &""]        # 最上位は最初から最後まで専用の音だけで作る
	if bonus != &"":
		return [bonus, &""]
	if tier == WinFx.Tier.HIT:
		return [&"normal", &""]
	return []


func _run_release() -> void:
	if _on_release.is_valid():
		var action := _on_release
		_on_release = Callable()
		action.call()


func _run_celebrated() -> void:
	if _on_celebrated.is_valid():
		var action := _on_celebrated
		_on_celebrated = Callable()
		action.call()


## 祝福演出を途中でやめる（やり直し・次の戦闘）。結果はすでに確定しているので、見せ方だけを捨てる。
func _cancel_celebration() -> void:
	_on_release = Callable()
	_on_celebrated = Callable()
	_after_sigil = Callable()
	sigil_demo.stop()
	sigil.clear()
	celebration.stop()
	resonance_fx.clear()


## 結果の見せ方: 数字・敵の被弾・攻撃・HUD。
func _show_outcome(result: Dictionary) -> void:
	# 大当たりの祝福演出と FULL BOARD は、画面全体を使うので重ねない
	var full: StringName = result.get("resonance", {}).get("full", &"")
	if full == &"" and win_fx.tier_of(result) in [WinFx.Tier.HIT, WinFx.Tier.BIG]:
		monitor_fx.play(result.wins, win_fx.tier_of(result) == WinFx.Tier.BIG)
	# ALL PERFECT の文字が出ている間は、当たりの見出しを重ねない（ダメージの数字は出す）
	win_fx.on_result(result, not sigil.is_active() and not ResonanceFx.has_title(result))
	var dealt := _dealt(result)
	if result.get("stocked", false):
		# 通常の回転: まだ戦闘には反映していない。札にして貯め、ターンの終わりに 3D の戦場で見せる
		presenter.on_spin_stocked(result)
	elif dealt > 0:
		# RUSH の回転: 筐体の画面のまま、上部液晶の中で戦う
		stage.lcd.pulse(0.5)
		stage.boss.play_hit(clampf(dealt / 40.0, 0.2, 1.0))
		# 攻撃の見た目は、成立役と筐体の系統で変える（ダメージは変えない）
		attack_fx.plain_tint = Color(1.0, 0.92, 0.62)
		attack_fx.gain = 2.2
		attack_fx.play(_lead_role(result), equip_vfx.element, clampf(dealt / 40.0, 0.0, 1.0))
		presenter.finishers.flash_in_slot(result.player_events)
		presenter.finishers.rush_combo(result.action.skills if result.has("action") else [])
	presenter.reactions.on_outcome(result, win_fx.tier_of(result))
	hud.show_result(result, result.get("turn", game.battle.turn))
	hud.sync(game.battle)
	presenter.sync()


## 攻撃の見た目に使う役。横・斜めの役が無くても、縦役や狙い撃ちだけでダメージが出ることがある。
func _lead_role(result: Dictionary) -> StringName:
	if not (result.wins as Array).is_empty():
		return result.wins[0].symbol
	return (result.action as SpinAction).lead_role() if result.has("action") else &"sword"


func _dealt(result: Dictionary) -> int:
	var dealt := 0
	for e: Dictionary in result.player_events:
		if e.type == &"damage_enemy":
			dealt += int(e.amount)
	return dealt


## 見せ終わりの処理: カメラ、RUSH の残りの出来事、勝利、次のレバーまでの待ち。
func _finish_outcome(result: Dictionary, tier: WinFx.Tier) -> void:
	# RUSH の出来事（ストック・継続・復活・終了など）の文字。見せ終わるまで次のレバーを待たせる
	var lead := rush_fx.flush()
	if game.battle.outcome == Battle.Outcome.WIN:
		# RUSH の回転で倒した。液晶へ飛び込んで、敵が崩れるところを全画面で見せる
		presenter.play_finish(game.finish_player_presentation, game.rush.state.total_damage if result.get("rush_spin", false) else 0, game.rush.state.max_rank if result.get("rush_spin", false) else 0)
		return
	for e: Dictionary in result.get("rush_events", []):
		if e.type == &"rush_end" and int(e.chain) > 0 and not game.defers_rush:
			# RUSH の終わり: 「RUSH 終了」の文字のあと、全画面の締めの一撃を見せて筐体へ戻る
			_seq = create_tween().set_ignore_time_scale(true)
			_seq.tween_interval(maxf(lead, 0.01))
			_seq.tween_callback(presenter.play_rush_end.bind(int(e.total_damage), int(e.max_rank), game.finish_player_presentation))
			return
	# 見せ終わったら進行役へ知らせる。ハズレはすぐ、当たりは演出の長さぶん待つ（その間レバーは引けない）。
	# ターンの最後の回転は、札に入ったのを見届けてから戦闘へ移る
	if lead <= 0.0 and tier != WinFx.Tier.JACKPOT and not result.wins.is_empty():
		lead = 0.55 if tier == WinFx.Tier.BIG else 0.30
	lead = maxf(lead, resonance_fx.lead())
	if not (result.get("snipe", {}) as Dictionary).is_empty():
		lead = maxf(lead, 0.35)
	if not (result.get("stars", {}) as Dictionary).is_empty():
		lead = maxf(lead, 0.45)
		_show_notice("逆さの星座", Color(0.62, 0.86, 1.0), 0.7)
		AudioManager.play(&"set_resonance", -8.0)
	if lead <= 0.0:
		game.finish_player_presentation()
		return
	_seq = create_tween().set_ignore_time_scale(true)
	_seq.tween_interval(lead)
	_seq.tween_callback(game.finish_player_presentation)
