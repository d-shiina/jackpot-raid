extends Node
## 通常のゲーム画面: 3D スロット筐体で戦う1戦ぶん。
## SPACE レバーオン / J・K・L 停止 / R やり直し / F1 デバッグ表示 / F2 演出テストへ / F3 次ゲーム大当たり（デバッグ）
## デバッグ表示中: 1〜9・0 でカメラ状態の切り替え / F6 敵の攻撃演出 / F7 完全防御の演出 / F8 一部防御の演出
## PERFECT 魔法陣: F5 でプレビュー画面へ / デバッグ表示中の Shift+1〜7 で、実際の回転を自動で打って再生

const FX_TEST_SCENE := "res://scenes/fx_test_3d.tscn"
const PREVIEW_SCENE := "res://scenes/celebration_preview.tscn"
const SIGIL_PREVIEW_SCENE := "res://scenes/perfect_sigil_preview.tscn"
const SIGIL := preload("res://scenes/fx/perfect_sigil.tscn")
const RULES := preload("res://data/game_rules.tres")
const RUSH_RULES := preload("res://data/rush_rules.tres")
const LOTTERY := preload("res://data/bonus_lottery.tres")
const ANNOUNCE := preload("res://data/announce_config.tres")

@onready var stage: SlotStage3D = $SlotStage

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

var game: SlotGame
var rng: RngService
var hud: BattleHud
var win_fx: WinFx
var barrier: BarrierOverlay
var equip_vfx: EquipVfx
var attack_fx: AttackFx3D
## 1 戦だけのモードとデバッグ（F1 → E）のリール編集。ラン中の改造は RunOverlay が持つ。
var reel_editor: ReelEditScreen
var time_director: TimeDirector
var fate: FateFx
var rush_fx: RushFx
var rush_world: RushWorldFx
var celebration: CelebrationDirector
## 絵柄マーキング（docs/SYMBOL_MARKING.md）。指定の状態と、筐体の下の一覧。見た目だけで、ロジックには渡さない。
var marking := SymbolMarking.new()
var marking_bar: MarkingBar
## 魔力ゲージと運命解放（docs/FATE_RELEASE.md）。
var gauge_hud: FateGaugeHud
var release_fx: ReleaseFx
## この回転で「狙え！」と示された絵柄（公開済みの情報。ずれの向きを出すのに使う）。
var _prompted: StringName = &""
var sigil: PerfectSigil
var sigil_demo: SigilDemo
var _circle_known := false         # 魔法陣を進めてよいかを、判定の側が別に決めているか
var _circle_perfect := false
var _after_sigil: Callable         # 魔法陣の解放まで待たせている、結果の表示
var _on_release: Callable          # 祝福演出の解放の瞬間にすること
var _on_celebrated: Callable       # 祝福演出が終わったらすること
## ランの進行（ロジック側。docs/RUN_SYSTEM.md）と、その画面。
var run: RunState
var run_overlay: RunOverlay
var pause_menu: PauseMenu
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
var _pending_sync := false
var _demo_attack := -1
var _intro_playing := false
## 敵ターンの演出の通し番号。やり直しや二重呼び出しで古い演出が進行を進めないようにする。
var _enemy_token := 0

var _debug: DebugPanel
var _flag_label: Label
var _notice: Label
var _relic_line: Button
var relic_list: RelicList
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
	game.enemy_turn_resolved.connect(_on_enemy_turn_resolved)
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
		rush_fx.on_changed(snap)
		_update_turn_ui())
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
	_setup_marking()
	_setup_release(layer)
	var hint := Label.new()
	hint.text = "SPACE：レバー　J / K / L：停止　← → ↑：刻印　R：やり直し　F1：デバッグ"
	hint.add_theme_font_size_override("font_size", 20)
	hint.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88, 0.9))
	hint.add_theme_color_override("font_outline_color", Color(0.2, 0.14, 0.1, 0.9))
	hint.add_theme_constant_override("outline_size", 6)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.position += Vector2(-20, -14)
	layer.add_child(hint)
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
	barrier = BarrierOverlay.new()
	layer.add_child(barrier)
	equip_vfx = EquipVfx.new()
	stage.add_child(equip_vfx)
	equip_vfx.setup(stage.cabinet)
	attack_fx = AttackFx3D.new()
	stage.add_child(attack_fx)
	attack_fx.target = stage.boss_position + Vector3(0.0, 2.6, 0.0)
	# 演出用の時間制御（敵・背景・粒を個別に遅くする。リールと入力には触れない）
	time_director = TimeDirector.new()
	add_child(time_director)
	time_director.register(TimeDirector.WORLD, stage.boss)
	time_director.register(TimeDirector.WORLD, stage.backdrop)
	time_director.register(TimeDirector.VFX, equip_vfx)
	rush_world = RushWorldFx.new()
	stage.add_child(rush_world)
	rush_world.setup(stage, equip_vfx, time_director)
	time_director.register(TimeDirector.WORLD, rush_world)
	rush_fx = RushFx.new()
	add_child(rush_fx)
	rush_fx.setup(stage, rush_world)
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
	relic_list = RelicList.new()
	top.add_child(relic_list)
	pause_menu = PauseMenu.new()
	pause_menu.show_new_run = run_enabled
	top.add_child(pause_menu)
	pause_menu.closed.connect(func() -> void:
		stage.cabinet.input_enabled = true
		if run_overlay:
			run_overlay.input_blocked = false)
	pause_menu.new_run_requested.connect(_new_run)
	hud.sync(game.battle)
	if run_enabled:
		hint.text = "SPACE：レバー　Shift+SPACE：防御回転　J / K / L：停止　← → ↑：刻印　F：運命解放　T：ターンを終える　Esc：メニュー"
		hud.run_mode = true
		run_overlay = RunOverlay.new()
		run_overlay.marking = marking
		layer.add_child(run_overlay)
		run_overlay.new_run_requested.connect(_new_run)
		run_overlay.continue_requested.connect(_load_run)
		run_overlay.collection_changed.connect(_save_collection)
		run_overlay.relics_requested.connect(toggle_relic_list)
		run = RunState.new()
		run.changed.connect(_on_run_changed)
		var saved := _read_save()
		run.collection = _load_collection()
		run.start(seed_value, game)
		run.offer_starting_equipment()
		run_overlay.bind(run, game)
		if show_title:
			run_overlay.show_title(not saved.is_empty())
			if not saved.is_empty():
				# 「はじめから」を選ぶまで、前のセーブを上書きしない
				_save_hold = true
		_update_turn_ui()
	elif play_intro:
		_play_intro()


func _process(_delta: float) -> void:
	gauge_hud.usable = game.can_release_fate() and _can_operate()
	if _flag_label.visible:
		var snap := game.rush.hud_snapshot()
		var rush_text := "%s　継続率 %d%%　連 %d　ストック %d/%d　累計 %d　攻撃 ×%.1f　SW %s" % [snap.rush_name, snap.continue_bp / 100, snap.chain, snap.stock, snap.stock_max, snap.total_damage, snap.attack_percent / 100.0, "可" if snap.second_wind_available else "済"] if snap.active else "RUSH なし"
		_flag_label.text = "内部状態　ボーナス：%s　設定 %d　%s　シード：%d　（F3：次ゲームで赤7成立）　カメラ：%s（1〜0 で切替、F6 敵の攻撃、F7 完全防御、F8 一部防御）" % [
				String(game.bonus_flag) if game.bonus_flag != &"" else "なし", snap.setting, rush_text, rng.seed_value, BattleCameraController.state_name(stage.battle_camera.state)]
		_flag_label.text += "\n装備の見た目：%s（U 強化、I 系統、O 覚醒、P 攻撃の見た目、E リール編集）" % equip_vfx.describe()
		_flag_label.text += "\n%s" % rush_fx.describe()
		_flag_label.text += "\n%s（G 魔力を最大に、Y 予告、H 運命干渉→成功、N 失敗・元へ戻す、M 神域干渉）　PERFECT 魔法陣（Shift+1〜7、F5 プレビュー）　時間：世界 ×%.2f" % [fate.describe(), time_director.get_scale(TimeDirector.WORLD)]


## レバーを引いてよいか。キーボードもマウスも、筐体の pull_lever がここを通る。
## 引けないときの入力は捨てる（ためておかない）。長押しのキーリピートは筐体側で無視している。
func _can_pull_lever() -> bool:
	var ok := game.can_play() and _can_operate()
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
	if event.is_action_pressed(&"toggle_debug"):
		_debug.visible = not _debug.visible
		_flag_label.visible = _debug.visible
	elif event.is_action_pressed(&"toggle_fx_test"):
		AudioManager.stop_reel_spin()
		get_tree().change_scene_to_file(FX_TEST_SCENE)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R and run != null:
			# ランの途中でのやり直しは、デバッグ表示中だけ（うっかり押してランを失わないように）
			if _debug.visible:
				_new_run()
		elif event.physical_keycode == KEY_R:
			_restart()
		elif _intro_playing and (event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_ESCAPE):
			_skip_intro()
		elif event.physical_keycode == KEY_ESCAPE:
			# 設定とメニュー。リールが回っている間は開かない（目押しを邪魔しない）
			if stage.cabinet.machine.state == SlotMachine.State.IDLE and not reel_editor.visible:
				stage.cabinet.input_enabled = false
				if run_overlay:
					run_overlay.input_blocked = true
				pause_menu.open()
		elif event.physical_keycode == KEY_T:
			# 回転権を残してターンを終える（RUSH 中・演出中・メニュー中はできない）
			if _can_pull_lever() and stage.cabinet.machine.state == SlotMachine.State.IDLE:
				game.set_guard_spin(false)
				game.pass_turn()
		elif event.physical_keycode == KEY_F4:
			# 祝福演出のプレビュー（戦闘の外の自動セーブから「つづきから」で戻れる）
			AudioManager.stop_reel_spin()
			get_tree().change_scene_to_file(PREVIEW_SCENE)
		elif event.physical_keycode == KEY_F5:
			AudioManager.stop_reel_spin()
			get_tree().change_scene_to_file(SIGIL_PREVIEW_SCENE)
		elif event.physical_keycode == KEY_F3:
			game.force_jackpot = true
		elif _debug.visible:
			_debug_key(event.physical_keycode)


## デバッグ表示中だけ効く、演出の確認用のキー。結果には関与しない。
func _debug_key(code: Key) -> void:
	var states := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
	var index := states.find(code)
	if index >= 0 and index < SigilDemo.CASES.size() and Input.is_key_pressed(KEY_SHIFT):
		sigil_demo.play(index + 1)
	elif index >= 0:
		stage.battle_camera.go(index as BattleCameraController.State)
	elif code == KEY_F6:
		_play_enemy_turn([{"type": &"damage_player", "amount": 12, "blocked": 0, "self": false}], false)
	elif code == KEY_F7:
		_play_enemy_turn([{"type": &"damage_player", "amount": 0, "blocked": 12, "self": false}], false)
	elif code == KEY_F8:
		_play_enemy_turn([{"type": &"damage_player", "amount": 5, "blocked": 7, "self": false}], false)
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
		# 祝福演出を順に: 通常 → BAR → 赤7 → 虹7 → RUSH → 上位 → 最上位（くわしい調整は F4 のプレビュー画面）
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
		stage.battle_camera.show_then_return(BattleCameraController.State.PLAYER_ATTACK, 0.8)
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


## 戦闘開始の登場演出。フィールド全体と敵の全身を見せてから、操作の構図へ移る。
## 演出中はレバーを引けない。Enter か Esc で飛ばせる（飛ばす操作とレバーは別）。
func _play_intro() -> void:
	var cam := stage.battle_camera
	_intro_playing = true
	cam.go(BattleCameraController.State.BATTLE_INTRO, 0.0)
	stage.boss.play_intro(cam.config.intro_time * 0.75)
	_seq = create_tween().set_ignore_time_scale(true)
	_seq.tween_interval(cam.config.intro_time)
	_seq.tween_callback(func() -> void: cam.go(BattleCameraController.State.PLAYER_SPIN, 0.9))
	_seq.tween_interval(0.9)
	_seq.tween_callback(func() -> void:
		_intro_playing = false
		_update_turn_ui())
	_update_turn_ui()


func _skip_intro() -> void:
	if not _intro_playing:
		return
	if _seq:
		_seq.kill()
		_seq = null
	_intro_playing = false
	stage.boss.reset_pose()
	stage.battle_camera.go(BattleCameraController.State.PLAYER_SPIN, 0.0)
	_update_turn_ui()


## ターン数・残りスピンの表示と、操作できない間の減光を、いまの進行状態に合わせる。
func _update_turn_ui() -> void:
	var enemy_turn := game.phase in [SlotGame.Phase.ENEMY_PREPARING, SlotGame.Phase.ENEMY_ATTACK, SlotGame.Phase.ENEMY_RESOLVING, SlotGame.Phase.TURN_END]
	hud.set_spins(game.battle.turn, game.spins_left, game.rules.spins_per_turn, enemy_turn, game.free_spins, game.rush_spin_available())
	var over := game.battle.outcome != Battle.Outcome.ONGOING
	stage.cabinet.controls_dim = 1.0 if (enemy_turn or over or _intro_playing) else 0.0


func _on_phase_changed(phase: SlotGame.Phase) -> void:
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
	if save_path == "" or _save_hold or run == null or _in_battle:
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
	hud.visible = run.screen == RunState.Screen.BATTLE
	if run.screen == RunState.Screen.BATTLE and not _in_battle:
		_begin_run_battle()


## マップで戦闘のマスを選んだ。敵を差し替えて戦闘を始める（HP・レリックは RunState が渡す）。
func _begin_run_battle() -> void:
	_in_battle = true
	_enemy_token += 1
	if _seq:
		_seq.kill()
		_seq = null
	if _run_seq:
		_run_seq.kill()
		_run_seq = null
	_pending_sync = false
	_cancel_celebration()
	fate.reset()
	time_director.reset()
	rush_fx.reset()
	release_fx.reset()
	run.begin_battle(game)
	AudioManager.set_bgm(&"bgm_battle", 1.0)
	var enemy: EnemyData = run.current_enemy()
	if enemy != null:
		stage.boss.set_look(enemy.tint, enemy.scale, enemy.glow)
	stage.boss.reset_pose()
	hud.clear_log()
	stage.cabinet.line_overlay.clear()
	for v in stage.cabinet.reel_views:
		v.clear_highlights()
	hud.sync(game.battle)
	_refresh_relic_line()
	if play_intro:
		_play_intro()
	else:
		stage.battle_camera.go(BattleCameraController.State.PLAYER_SPIN, 0.0)
	_update_turn_ui()


## 戦闘中に、持っているレリックの名前を左下に出す。押すか Tab で、効果の一覧（RelicList）が開く。
func _refresh_relic_line() -> void:
	if _relic_line == null:
		_relic_line = Button.new()
		UiSkin.style_button(_relic_line, 12)
		_relic_line.add_theme_font_size_override("font_size", 18)
		_relic_line.focus_mode = Control.FOCUS_NONE
		_relic_line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_relic_line.position = Vector2(30, -296)
		_relic_line.pressed.connect(toggle_relic_list)
		hud.add_child(_relic_line)
	var names := PackedStringArray()
	for rl: Dictionary in run.relics():
		names.append(str(rl.get("label", "")))
	var shown := "・".join(names)
	if shown.length() > 30:
		shown = shown.left(29) + "…"
	_relic_line.visible = not names.is_empty()
	_relic_line.text = "レリック %d：%s　（Tab で効果）" % [names.size(), shown]


## レリックの一覧を開閉する（Tab、戦闘中の札、マップの札から）。設定メニューが開いている間は開かない。
func toggle_relic_list() -> void:
	if run == null or relic_list == null or pause_menu.visible:
		return
	relic_list.toggle(run.relics())


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var code := (event as InputEventKey).physical_keycode
	if code == KEY_TAB and run != null and not pause_menu.visible:
		toggle_relic_list()
		get_viewport().set_input_as_handled()
	elif code == KEY_ESCAPE and relic_list != null and relic_list.is_open():
		relic_list.close()
		get_viewport().set_input_as_handled()


## 戦闘の決着を見せ終わった。少し余韻を置いてから、結果を RunState へ渡す（報酬か、ランの終わりの画面になる）。
func _finish_run_battle(won: bool) -> void:
	if _run_seq and _run_seq.is_valid():
		return
	if won:
		_show_notice("%s を撃破！" % game.battle.enemy_name, Color(1.0, 0.88, 0.45), 1.8)
	else:
		_show_notice("力尽きた…", Color(1.0, 0.5, 0.45), 1.6)
	_run_seq = create_tween().set_ignore_time_scale(true)
	_run_seq.tween_interval(1.0 if FxSettings.skip_long_fx else (2.2 if won else 1.8))
	_run_seq.tween_callback(func() -> void:
		_in_battle = false
		fate.reset()
		time_director.reset()
		rush_fx.reset()   # RUSH 中に決着しても、報酬の画面に RUSH の表示を残さない
		run.finish_battle(game)
		_update_turn_ui())


## 新しいランを最初から。
func _new_run(bring: StringName = &"") -> void:
	if stage.cabinet.machine.state != SlotMachine.State.IDLE:
		return
	_in_battle = false
	_save_hold = false
	if _run_seq:
		_run_seq.kill()
		_run_seq = null
	marking.clear()
	_restart()
	stage.boss.set_look(Color.WHITE, 1.0, Color(0, 0, 0, 0))
	run.start(0, game, bring)
	# 持ち込みなしの見返り: 装備の 3 択から始める（7B.2 B）
	if bring == &"":
		run.offer_starting_equipment()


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
	_sync_marking()


## ---- 絵柄マーキング ----

func _setup_marking() -> void:
	var cab := stage.cabinet
	marking.follow_machine(cab.machine)
	marking.changed.connect(func() -> void: cab.apply_marking(marking))
	marking_bar = MarkingBar.new()
	marking_bar.setup(marking, cab.marking_config, cab.symbol_atlas, cab.symbol_set)
	marking_bar.mode_source = _marking_mode
	marking_bar.info_source = func(symbol: StringName) -> Dictionary:
		return SymbolMarkInfo.describe(game, cab.symbol_set, symbol, SymbolMarkInfo.sources_of(run))
	hud.add_child(marking_bar)
	_sync_marking()


## リール構成に合わせて一覧を並べ直し、無くなった絵柄の指定を外す。
func _sync_marking() -> void:
	var strips := stage.cabinet.machine.config.strips
	marking.retain_existing(strips)
	marking_bar.set_symbols(SymbolMarkInfo.available(strips, stage.cabinet.symbol_set, RULES.blank_symbol))


## 一覧を見せるか・変更できるか。変更はリールが止まっていて、操作の構図のときだけ。
func _marking_mode() -> MarkingBar.Mode:
	if not stage.battle_camera.is_player_view() or _intro_playing or game.battle.outcome != Battle.Outcome.ONGOING:
		return MarkingBar.Mode.HIDDEN
	if marking.locked or not stage.cabinet.input_enabled or pause_menu.visible or (run != null and not _in_battle):
		return MarkingBar.Mode.LOCKED
	return MarkingBar.Mode.EDITABLE


## ---- 目押しガイド・魔力ゲージ・運命解放 ----

func _setup_release(layer: CanvasLayer) -> void:
	gauge_hud = FateGaugeHud.new()
	hud.add_child(gauge_hud)
	gauge_hud.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
	gauge_hud.position += Vector2(-6, -44)
	gauge_hud.release_pressed.connect(release_fate)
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


## 照準の帯は、実際の判定幅から作る。魔力の条件が &"target" なら狙った絵柄の前後 ±500mk。
## それ以外は、画面の判定が「止まる絵柄がまだ来ていない」側だけ PERFECT になるので、帯も手前（上）側だけ。
func _sync_guide() -> void:
	var guide := stage.cabinet.aim_guide
	guide.visible = FxSettings.aim_guide
	var w: int = game.rules.aim_window_mk[0]
	guide.build(stage.cabinet.reel_views, w, w if game.gauge.rules.perfect_basis == &"target" else 0)


## マーキングした絵柄を、狙いの申告としてロジックへ渡す（魔力の条件が &"target" のときだけ使われる）。
func _sync_aim_target() -> void:
	var marks := marking.symbols_for(0)
	game.aim_target = marks[0] if not marks.is_empty() else &""
	gauge_hud.needs_mark = game.aim_target == &"" and game.gauge.rules.perfect_basis == &"target"


## 1 リール止めた直後の判定。マーキングか「狙え！」で狙いが分かるときは、早い・遅いも出す。
func _on_reel_aimed(info: Dictionary) -> void:
	var reel: int = info.reel
	var marks := marking.symbols_for(reel)
	var target: StringName = marks[0] if not marks.is_empty() else _prompted
	var fb := AimFeedback.describe(info, stage.cabinet.machine.config.strips[reel], target, game.rules)
	fb["mana_hit"] = info.mana_perfect and game.gauge.rules.perfect_basis == &"target"
	var at := stage.camera.unproject_position(stage.cabinet.cell_position(reel, -1)) + Vector2(0, -70)
	hud.show_grade(at, info.grade_name, fb, FxSettings.aim_detail)
	# 魔法陣は、魔力が貯まる条件とそろえて進める（このあとの reel_graded で使う）
	_circle_known = info.has("circle_perfect")
	_circle_perfect = bool(info.get("circle_perfect", false))


func _on_lever_pulled(_t: int, _lock: int) -> void:
	# 目押しが始まる。順番に見せていた演出は打ち切り、カメラはすぐ操作の構図へ。
	if _seq:
		_seq.kill()
		_seq = null
	if _pending_sync:
		_pending_sync = false
		hud.sync(game.battle)
	stage.battle_camera.on_lever()
	celebration.on_lever()
	sigil.begin_spin()
	win_fx.on_lever()
	rush_fx.on_lever()


func _restart() -> void:
	if stage.cabinet.machine.state != SlotMachine.State.IDLE:
		return
	_enemy_token += 1
	_intro_playing = false
	_cancel_celebration()
	fate.reset()
	time_director.reset()
	rush_fx.reset()
	release_fx.reset()
	game.start_run()   # やり直し = 新しいラン（設定・フラグ・RUSH を初期化）
	if _seq:
		_seq.kill()
	_pending_sync = false
	stage.boss.reset_pose()
	stage.battle_camera.go(BattleCameraController.State.PLAYER_SPIN)
	hud.clear_log()
	stage.cabinet.line_overlay.clear()
	for v in stage.cabinet.reel_views:
		v.clear_highlights()
	hud.sync(game.battle)
	_update_turn_ui()
	AudioManager.set_bgm(&"bgm_battle", 1.0)


func _on_reel_graded(reel: int, _slip: int, grade: String) -> void:
	win_fx.on_grade(reel, grade)
	sigil.on_stop(_circle_perfect if _circle_known else grade == "PERFECT")
	_circle_known = false


## 2 本止まった時点で、大当たり絵柄が有効ライン上に 2 つ並んでいればテンパイ演出（見せ方だけ）。
func _check_reach(_reel: int, _info: Dictionary) -> void:
	var cab := stage.cabinet
	var stopped: Array[int] = []
	for r in cab.machine.reels.size():
		if cab.machine.reels[r].state != ReelModel.State.RUNNING:
			stopped.append(r)
	if stopped.size() != 2:
		return
	for line: Payline in cab.config.paylines:
		var hit := true
		for r in stopped:
			var target: int = cab.last_stop_info[r].get("target_index", -1)
			if target < 0 or cab.config.strips[r].symbol_at(target - line.rows[r]) != RULES.jackpot_symbol:
				hit = false
		if hit:
			# 運命干渉を出すかどうかはロジック側の演出抽選（fate_intervention）が決める
			win_fx.set_reach(true)
			return


## 告知・予告の合図（ロジック側の演出抽選の結果）。見せるだけで、結果には関与しない。
func _on_announce_cue(c: Dictionary) -> void:
	var kind: StringName = c.get("kind", &"")
	if kind == &"omen":
		var tiers := {&"oddity": FateFx.Cue.ODD, &"weak": FateFx.Cue.WEAK, &"strong": FateFx.Cue.STRONG, &"hot": FateFx.Cue.HOT}
		fate.play_cue(tiers.get(c.get("tier", &"weak"), FateFx.Cue.WEAK))
	elif kind == &"confirm":
		if ANNOUNCE.premium_cues.has(c.get("cue", &"")):
			fate.play_cue(FateFx.Cue.PREMIUM)
		else:
			# 確定告知: 告知ランプ（筐体の宝石）が強く光り、文字で知らせる
			stage.cabinet.flash_gems(2.2)
			AudioManager.play(&"announce_strong")
		_show_notice("ボーナス確定！", Color(1.0, 0.86, 0.42), 1.6)
	elif kind == &"foresight":
		stage.cabinet.flash_gems(1.2)
		_show_notice("未来視", Color(0.62, 0.92, 1.0), 0.9)


## 「狙え！」: 告知済みのフラグを持ち越している回転のレバーオン。
func _on_aim_prompt(info: Dictionary) -> void:
	var names := {&"seven": "赤7", &"rainbow_seven": "虹7", &"bar": "BAR"}
	var symbol: StringName = info.get("symbol", &"seven")
	_prompted = symbol
	_show_notice("%s を狙え！" % names.get(symbol, String(symbol)), Color(1.0, 0.45, 0.38), 1.4)
	stage.cabinet.flash_gems(1.0)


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
	_prompted = &""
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
	var cab := stage.cabinet
	var wins: Array = result.wins
	if not wins.is_empty():
		var lines := []
		for w: Dictionary in wins:
			lines.append(w.line)
			var payline: Payline = cab.config.paylines[w.line]
			for r in cab.reel_views.size():
				cab.reel_views[r].set_symbol_glow(cab.strip_index_at(r, payline.rows[r]), 1.0)
		stage.director.play_lines(lines)
		cab.flash_gems(1.0)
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


## 結果の見せ方: 数字・敵の被弾・攻撃・HUD。
func _show_outcome(result: Dictionary) -> void:
	# ALL PERFECT の文字が出ている間は、当たりの見出しを重ねない（ダメージの数字は出す）
	win_fx.on_result(result, not sigil.is_active())
	var dealt := _dealt(result)
	if dealt > 0:
		stage.boss.play_hit(clampf(dealt / 40.0, 0.2, 1.0))
		# 攻撃の見た目は、成立役と筐体の系統で変える（ダメージは変えない）
		attack_fx.play(result.wins[0].symbol, equip_vfx.element, clampf(dealt / 40.0, 0.0, 1.0))
	hud.show_result(result, result.get("turn", game.battle.turn))
	hud.sync(game.battle)


func _dealt(result: Dictionary) -> int:
	var dealt := 0
	for e: Dictionary in result.player_events:
		if e.type == &"damage_enemy":
			dealt += int(e.amount)
	return dealt


## 見せ終わりの処理: カメラ、RUSH の残りの出来事、勝利、次のレバーまでの待ち。
func _finish_outcome(result: Dictionary, tier: WinFx.Tier) -> void:
	var cam := stage.battle_camera
	# 攻撃の規模でカメラを変える。通常の当たりは固定のまま。
	var lead := 0.0
	if tier == WinFx.Tier.BIG and _dealt(result) > 0:
		cam.go(BattleCameraController.State.PLAYER_ATTACK)
		lead = cam.config.transition_time + cam.config.attack_hold
	# RUSH の出来事（ストック・継続・復活・終了など）の文字。見せ終わるまで次のレバーを待たせる
	lead = maxf(lead, rush_fx.flush())
	if game.battle.outcome == Battle.Outcome.WIN:
		stage.boss.play_down()
		AudioManager.stop_bgm(0.4)
		AudioManager.play(&"boss_defeat")
		cam.go(BattleCameraController.State.VICTORY, 0.8)
		game.finish_player_presentation()
		return
	# 見せ終わったら進行役へ知らせる。ハズレはすぐ、当たりは演出の長さぶん待つ（その間レバーは引けない）。
	if lead <= 0.0:
		lead = 0.0 if (result.wins.is_empty() or tier == WinFx.Tier.JACKPOT) else 0.30
	if lead <= 0.0:
		game.finish_player_presentation()
		return
	var back_to_spin := cam.state != BattleCameraController.State.PLAYER_SPIN
	_seq = create_tween().set_ignore_time_scale(true)
	_seq.tween_interval(lead)
	if back_to_spin and (game.spins_left > 0 or game.free_spins > 0 or game.rush_spin_available()):
		# カメラが操作の構図へ戻り切ってからレバーを引けるようにする（戻る途中は筐体の位置がずれて見えるため）
		_seq.tween_callback(func() -> void: cam.go(BattleCameraController.State.PLAYER_SPIN))
		_seq.tween_interval(cam.config.transition_time)
	_seq.tween_callback(game.finish_player_presentation)


## 残りスピンを使い切って敵が行動した（結果は確定済み）。見せ終わったら finish_enemy_turn() で次のターンへ。
func _on_enemy_turn_resolved(events: Array) -> void:
	hud.log_enemy(events)
	# プレイヤー側の HP 表示は、攻撃が届く瞬間まで待たせる
	hud.sync(game.battle, true)
	_pending_sync = true
	_play_enemy_turn(events, game.battle.outcome == Battle.Outcome.LOSE, true)


## 敵ターンの見せ方。敵を中心にした構図へ移り（準備）、攻撃か防御の動き、被弾・防御、待機への復帰、
## カメラの戻りまでを順に見せる。from_game が真なら、各段階を進行役へ知らせ、最後に次のターンへ進める。
## 進み方は秒数の決め打ちではなく、番人の動きの完了（action_finished）で決まる。
func _play_enemy_turn(events: Array, lost: bool, from_game: bool = false) -> void:
	_enemy_token += 1
	var token := _enemy_token
	var cam := stage.battle_camera
	cam.go(BattleCameraController.State.ENEMY_ATTACK)
	# 攻撃（多段は合計）。毒のダメージは攻撃の動きにしない
	var attack: Dictionary = {}
	var poison := 0
	for e: Dictionary in events:
		if e.type == &"enemy_action" and str(e.get("label", "")) != "":
			# どの行動か（技の名前）を短く出す
			_show_notice(str(e.label), Color(1.0, 0.62, 0.50), 1.3)
		if e.type == &"damage_player":
			if e.get("source", &"") == &"poison":
				poison += int(e.amount)
			elif attack.is_empty():
				attack = {"type": &"damage_player", "amount": int(e.amount), "blocked": int(e.get("blocked", 0))}
			else:
				attack.amount += int(e.amount)
				attack.blocked += int(e.get("blocked", 0))
	var impact := func() -> void:
		if token != _enemy_token:
			return
		if from_game:
			game.begin_enemy_resolving()
		if not attack.is_empty():
			if attack.amount > 0:
				stage.flash.flash(Color(0.9, 0.25, 0.2), 0.3, 0.35)
				stage.camera.shake(clampf(0.3 + attack.amount / 30.0, 0.3, 0.9), 0.3)
				AudioManager.play(&"impact")
				if attack.blocked > 0:
					barrier.play(&"partial")
			elif attack.blocked > 0:
				barrier.play(&"perfect")
				AudioManager.play(&"glow")
				AudioManager.play(&"perfect")
		if poison > 0:
			stage.flash.flash(Color(0.55, 0.35, 0.80), FxSettings.flash_amount(0.22), 0.4)
		if _pending_sync:
			_pending_sync = false
			hud.sync(game.battle)
	var finished := func() -> void:
		if token != _enemy_token:
			return
		# 番人が待機へ戻った。カメラを戻し、戻り切ってから次のターンへ。
		var back := 0.9 if lost else cam.config.transition_time
		if lost:
			AudioManager.stop_bgm(1.2)
		cam.go(BattleCameraController.State.DEFEAT if lost else BattleCameraController.State.PLAYER_SPIN, back)
		_seq = create_tween().set_ignore_time_scale(true)
		_seq.tween_interval(back)
		_seq.tween_callback(func() -> void:
			if token == _enemy_token and from_game:
				game.finish_enemy_turn())
	stage.boss.action_finished.connect(finished, CONNECT_ONE_SHOT)
	# 準備: カメラが敵へ向くのを待ってから動き出す
	_seq = create_tween().set_ignore_time_scale(true)
	_seq.tween_interval(cam.config.transition_time)
	_seq.tween_callback(func() -> void:
		if token != _enemy_token:
			return
		if from_game:
			game.begin_enemy_attack()
		if attack.is_empty():
			stage.boss.play_guard()
			AudioManager.play(&"glow", -4.0)
			impact.call()
		else:
			stage.boss.play_attack(&"heavy" if int(attack.amount) + int(attack.blocked) >= 14 else &"attack", impact))
