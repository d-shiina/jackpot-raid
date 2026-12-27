class_name DebugRoom
extends Node
## 戦闘デバッグルーム（開発用）。本物のゲーム画面を 1 戦だけのモードで動かし、敵・役・状態・演出を好きに指定して試す。
## 正式版（リリース書き出し）では開けない。使い方は docs/DEBUG_ROOM.md。操作の画面は DebugRoomPanel。
## ここは「指定する」だけで、計算と演出は本番と同じ道を通る。ランのセーブと所持品には触れない。

signal message(text: String)

const MAIN_SCENE := "res://scenes/main_3d.tscn"
const BONUS_ROLES: Array[StringName] = [&"bar", &"seven", &"rainbow_seven"]
const FIND_STEP := 1000          # 押す時刻を探す刻み（マイクロ秒）
const STOP_GAP := 0.35           # 自動で止めるときの間隔（秒）

var main: Node
var game: SlotGame
var stage: SlotStage3D
var presenter: BattlePresenter
var panel: DebugRoomPanel
## いま組んでいる編成と人数。
var lineup: Array[Dictionary] = [{"id": &"gear_rat", "mutations": []}]
var party_size := 1
var loadout: Loadout
## 直近のターンの出来事（実行した順）。
var log_lines: PackedStringArray = PackedStringArray()
## 戦場の構図を調べている間は真（操作は受け付けない）。
var viewing := false

var _auto_role: StringName = &""
var _auto_reel := 0
var _auto_wait := 0.0
var _auto_at := -1
var _speed_was := 1.0


## 開発用の起動でだけ使える。
static func available() -> bool:
	return OS.is_debug_build()


func _ready() -> void:
	if not available():
		get_tree().change_scene_to_file.call_deferred(MAIN_SCENE)
		return
	main = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	game = main.game
	stage = main.stage
	presenter = main.presenter
	loadout = Loadout.new()
	loadout.clear()
	set_stage(2)
	_speed_was = stage.BATTLE_CONFIG.speed
	game.player_battle_resolved.connect(func(plan: Dictionary) -> void: _log_turn(plan))
	game.enemy_turn_resolved.connect(func(events: Array) -> void: _log_events("敵の番", events))
	game.rush_event.connect(func(e: Dictionary) -> void: _log_events("RUSH", [e]))
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	panel = DebugRoomPanel.new()
	panel.room = self
	layer.add_child(panel)
	start_battle()


func _exit_tree() -> void:
	if presenter != null and presenter.director != null:
		presenter.director.config.speed = _speed_was


func leave() -> void:
	AudioManager.stop_reel_spin()
	get_tree().change_scene_to_file(MAIN_SCENE)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F7:
			leave()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_F8:
			panel.visible = not panel.visible
			get_viewport().set_input_as_handled()


## ---- 戦闘 ----

## いまの編成と人数で、戦闘を始め直す。intro は登場演出から見る。
func start_battle(intro: bool = false) -> void:
	_auto_role = &""
	end_view()
	main._restart()
	if stage.cabinet.machine.state != SlotMachine.State.IDLE:
		_say("リールが止まってから、もう一度押してください")
		return
	game.party = Party.create(game, party_size)
	loadout.hero = game.hero.kit.id if game.hero.kit != null else &""
	game.awaken_styles = loadout.awaken_styles()
	game.set_equipment_effects(loadout.active_effects())
	var pack := EnemyLineup.make(lineup)
	game.start_battle(pack.list[0], pack)
	presenter.reset()
	refresh()
	log_lines.clear()
	if intro:
		main._intro_playing = true
		presenter.play_intro(func() -> void:
			main._intro_playing = false
			main._update_turn_ui(), pack.list[0].rare)
	_say("戦闘を始めました（シード %d）" % game.rng.seed_value)


## 乱数の種を決めて、同じ条件で始め直す。
func set_seed(value: int) -> void:
	game.rng.reseed(maxi(value, 1))
	start_battle()


## 計算の状態を直接変えたあと、表示を合わせる。
func refresh() -> void:
	presenter.sync()
	main.hud.sync(game.battle)
	main._update_turn_ui()


## 自分の番で、リールも演出も止まっているか（状態を変えてよいか）。
func ready_to_edit() -> bool:
	var ok := game.phase == SlotGame.Phase.PLAYER_READY and not presenter.active and not viewing \
		and stage.cabinet.machine.state == SlotMachine.State.IDLE
	if not ok:
		_say("自分の番で、演出が終わってから使えます")
	return ok


func unit(i: int) -> EnemyUnit:
	return game.battle.units[clampi(i, 0, game.battle.units.size() - 1)]


func set_enemy_hp(i: int, percent: int) -> bool:
	if not ready_to_edit():
		return false
	var u := unit(i)
	if not u.alive():
		_say("倒れた敵は変えられません")
		return false
	u.hp = maxi(u.max_hp * percent / 100, 1)
	refresh()
	return true


func set_player_hp(percent: int) -> bool:
	if not ready_to_edit():
		return false
	game.battle.player_hp = maxi(game.battle.player_max_hp * percent / 100, 1)
	refresh()
	return true


## 第 2 形態へ。HP が条件より多ければ、そこまで下げる。
func next_phase(i: int) -> bool:
	if not ready_to_edit():
		return false
	var u := unit(i)
	if u.data.phase_hp_percent <= 0 or u.phase > 0 or not u.alive():
		_say("%s に、まだ移っていない別の段階はありません" % u.data.display_name)
		return false
	u.hp = mini(u.hp, maxi(u.max_hp * u.data.phase_hp_percent / 100, 1))
	var events: Array[Dictionary] = []
	EnemyTraits._enter_phase(u, events)
	game.battle._plan_all()
	_log_events("デバッグ", events)
	refresh()
	return true


## まだ残っている部位を 1 つ壊す（運命の番人の盾・オルディアの核）。
func break_part(i: int) -> bool:
	if not ready_to_edit():
		return false
	var u := unit(i)
	for k in u.part_hp.size():
		if u.part_hp[k] > 0 and u.alive():
			var events: Array[Dictionary] = []
			EnemyTraits._hit_part(game.battle, u, k, u.part_hp[k], &"", events)
			game.battle._plan_all()
			_log_events("デバッグ", events)
			refresh()
			return true
	_say("%s に、壊せる部位はありません" % u.data.display_name)
	return false


func break_enemy(i: int) -> bool:
	if not ready_to_edit():
		return false
	var u := unit(i)
	if u.break_max <= 0 or u.broken > 0 or u.break_immune > 0 or not u.alive():
		_say("いまはブレイクできません（ブレイク中か、復帰直後の耐性中です）")
		return false
	var events: Array[Dictionary] = []
	game.battle.add_break(u.break_max * 100, events, u)
	_log_events("デバッグ", events)
	refresh()
	return u.broken > 0


func add_status(on_player: bool, i: int, id: StringName, stacks: int = 2, turns: int = 3) -> bool:
	if not ready_to_edit():
		return false
	if on_player:
		game.battle.player_status.add(id, stacks, turns)
	else:
		var events: Array[Dictionary] = []
		game.battle.add_enemy_status(unit(i), id, stacks, turns, events)
		_log_events("デバッグ", events)
	refresh()
	return true


## 3 回分の成立役を決めて、そのまま戦闘へ進む。空の役は「役なし」。grade は 0 = PERFECT 〜 3 = MISS。
func play_roles(roles: Array[StringName], grade: int = 0) -> bool:
	if not ready_to_edit():
		return false
	if game.rush.is_active():
		_say("RUSH 中は使えません")
		return false
	game.stock.clear()
	for role in roles:
		game.stock.add(make_action(role, grade))
	return game.pass_turn()


func make_action(role: StringName, grade: int) -> SpinAction:
	var a := SpinAction.new()
	a.grades = [grade, grade, grade]
	a.grade_name = game.rules.aim_grade_name(grade)
	a.grade_percent = game.rules.aim_effect(grade)
	a.line_multipliers = PackedInt32Array([1])
	a.bolt_count = 1
	if role != &"":
		a.wins.assign([{"symbol": role, "line": 0, "multiplier": 1}])
	if BONUS_ROLES.has(role):
		a.bonus = role
		a.flag = role
	return a


## ---- スロット ----

## 役を決めて 1 回転を自動で打つ。リールは中段にその絵柄が来る瞬間に止める。ボーナスは内部成立もさせる。
func spin_role(role: StringName) -> bool:
	if _auto_role != &"":
		return false
	for r in SlotMachine.REEL_COUNT:
		if not game.machine.config.strips[r].symbols.has(role):
			_say("リール %d に %s がありません" % [r + 1, SpinAction.NAMES.get(role, role)])
			return false
	if not ready_to_edit() or not game.can_play():
		return false
	if BONUS_ROLES.has(role):
		game.bonus_flag = &""
		game.force_bonus = role
	if not stage.cabinet.pull_lever():
		game.force_bonus = &""
		_say("いまはレバーを引けません")
		return false
	stage.cabinet.game_slip = func(_reel: int, _pos: int, _base: int) -> int: return 0
	_auto_role = role
	_auto_reel = 0
	_auto_wait = STOP_GAP
	_auto_at = -1
	return true


func auto_spinning() -> bool:
	return _auto_role != &""


func _process(delta: float) -> void:
	if _auto_role == &"":
		return
	var cab := stage.cabinet
	if _auto_reel >= SlotMachine.REEL_COUNT:
		if cab.machine.state == SlotMachine.State.IDLE:
			_auto_role = &""
			cab.game_slip = game.provide_slip
		return
	var now := cab.now_usec()
	if not cab.machine.can_stop(_auto_reel, now):
		return
	_auto_wait -= delta
	if _auto_wait > 0.0:
		return
	if _auto_at < 0:
		_auto_at = _find(_auto_reel, _auto_role, now)
	if now < _auto_at:
		return
	var mark := game.aim_target
	game.aim_target = &""
	cab.press_stop(_auto_reel, _auto_at)
	game.aim_target = mark
	_auto_reel += 1
	_auto_at = -1
	_auto_wait = STOP_GAP


## 絵柄の中心が中段へ来る、いちばん早い時刻（PERFECT になる時刻）。
func _find(reel: int, role: StringName, from: int) -> int:
	var model := stage.cabinet.machine.reels[reel]
	var strip := game.machine.config.strips[reel]
	for i in 3000:
		var t := from + i * FIND_STEP
		var pos := model.pos_mk_at(t)
		var base := posmod((pos + ReelModel.MK - 1) / ReelModel.MK, model.strip_len)
		if strip.symbol_at(base) == role and int(game.judge_press(reel, pos, &"").grade) == 0:
			return t
	return from


## 次のレバーオンの内部成立・予告・運命干渉を決める（1 回だけ効く）。
func set_flag(role: StringName) -> void:
	game.force_bonus = role
	_say("次のレバーで %s が内部成立します" % SpinAction.NAMES.get(role, "なし") if role != &"" else "内部成立の指定を外しました")


func set_omen(key: StringName, tier: StringName) -> void:
	if tier == &"":
		game.debug.erase(key)
	elif key == &"divine":
		game.debug[key] = true
	else:
		game.debug[key] = tier


func start_rush(rank: int) -> bool:
	return ready_to_edit() and game.debug_enter_rush(rank)


## 覚醒の段（0 = 第 1 幕、2 = 第 3 幕）。
func set_stage(n: int) -> void:
	loadout.stage = -1
	for slot in loadout.upgrades:
		loadout.upgrades[slot] = 0
	loadout.advance(n, loadout.rules.growth_levels[n])
	if stage != null and is_node_ready():
		_apply_loadout()


## 装備を付け替える（効果と見た目の両方）。id が空なら外す。
func equip(slot: StringName, id: StringName) -> void:
	loadout.slots[slot] = -1   # 筐体も外せるように、Loadout.unequip は通さない（本番では筐体は外せない）
	if id != &"":
		var r := loadout.equip(loadout.add_item(id), slot)
		if not r.ok:
			_say(r.error)
	_apply_loadout()


func _apply_loadout() -> void:
	stage.cabinet.apply_equipment(loadout)
	loadout.hero = game.hero.kit.id if game.hero.kit != null else &""
	game.awaken_styles = loadout.awaken_styles()
	game.set_equipment_effects(loadout.active_effects())
	refresh()


## ---- 演出 ----

## 戦場の構図だけを見る。もう一度呼ぶと構図が切り替わる。end_view() で筐体へ戻る。
func view_shot(shot: StringName) -> bool:
	if not viewing and not ready_to_edit():
		return false
	if not viewing:
		viewing = true
		stage.cabinet.input_enabled = false
		presenter.director.jump_to_field(shot)
	else:
		presenter.director.shot(shot, 0.0)
	return true


## 構図の値を、その場で変える（ファイルには書かない。よければ値を data/battle_stage.tres へ写す）。
func edit_shot(shot: StringName, pos: Vector3, target: Vector3, fov: float) -> void:
	presenter.director.config.shots[shot] = {"pos": pos, "target": target, "fov": fov}
	if viewing:
		presenter.director.shot(shot, 0.0)


func end_view() -> void:
	if viewing:
		viewing = false
		stage.cabinet.input_enabled = true
		presenter.director.jump_to_slot()


## 筐体 → 戦場、または戦場 → 筐体の移り変わりだけを再生する。
func play_transition(into_field: bool) -> bool:
	var director := presenter.director
	if into_field:
		if viewing or not ready_to_edit():
			return false
		viewing = true
		stage.cabinet.input_enabled = false
		director.dive()
		return true
	if not viewing or not director.in_field():
		_say("先に「筐体 → 戦場」か構図を選んでください")
		return false
	director.leave(func() -> void:
		viewing = false
		stage.cabinet.input_enabled = true)
	return true


const VFX := {&"dash": "踏み込み", &"slash": "斬撃", &"cut": "斬撃（とどめ）", &"thunder": "落雷", &"smash": "叩きつけ", &"flurry": "乱れ斬り",
	&"finale": "必殺技の大爆発", &"charge": "力を溜める", &"bless": "回復の光", &"windup": "敵の溜め", &"hit": "被弾", &"crumble": "敵の崩れ", &"burst": "撃破の爆発"}


func play_vfx(id: StringName) -> bool:
	if not view_shot(&"WIDE" if id in [&"dash", &"charge", &"bless", &"hit"] else &"IMPACT"):
		return false
	var fx := presenter.fx
	var gold := Color(1.0, 0.78, 0.36)
	var blue := Color(0.45, 0.8, 1.0)
	match id:
		&"dash": fx.dash(blue)
		&"slash": fx.slash(&"slash_a", blue, 0.6, false)
		&"cut": fx.cut(fx.contact_point(), 38.0, blue, 1.0, true)
		&"thunder": fx.thunder(gold, 1.0, true)
		&"smash": fx.smash(Color(0.72, 0.4, 1.0), 1.0, null)
		&"flurry":
			for i in 8:
				fx.flurry(&"rainbow_seven", gold, i)
		&"finale": fx.finale(&"seven", gold)
		&"charge": fx.charge(gold, 3, 1.0)
		&"bless": fx.bless(Color(0.5, 1.0, 0.6), 1.0)
		&"windup": fx.enemy_windup(Color(1.0, 0.35, 0.25), true)
		&"hit": fx.take_hit(20, 0, true)
		&"crumble": fx.crumble(gold)
		&"burst": fx.burst_down(gold)
	return true


## 戦闘演出の速さ（スローでの確認）。リールの速さと目押しには影響しない。
func set_battle_speed(speed: float) -> void:
	presenter.director.config.speed = clampf(speed, 0.05, 4.0)
	presenter._apply_rate()


## ---- 検証 ----

func inputs() -> Dictionary:
	var m := stage.cabinet.machine
	var stops := []
	for r in SlotMachine.REEL_COUNT:
		stops.append(m.can_stop(r, stage.cabinet.now_usec()))
	return {"lever": game.can_play() and main._can_operate() and not presenter.active and not main._need_release and m.state == SlotMachine.State.IDLE,
		"stops": stops, "skip": presenter.active, "target": main._can_operate() and not presenter.active}


func _log_turn(plan: Dictionary) -> void:
	log_lines.clear()
	log_lines.append("── ターン %d：自分の番" % game.battle.turn)
	_log_events("", plan.get("events", []))


func _log_events(head: String, events: Array) -> void:
	if head != "":
		log_lines.append("── " + head)
	for e: Dictionary in events:
		var parts := PackedStringArray()
		for k: Variant in e:
			if str(k) != "type":
				parts.append("%s=%s" % [k, e[k]])
		log_lines.append("%s  %s" % [e.get("type", "?"), " ".join(parts)])
	while log_lines.size() > 200:
		log_lines.remove_at(0)


func _say(text: String) -> void:
	message.emit(text)
