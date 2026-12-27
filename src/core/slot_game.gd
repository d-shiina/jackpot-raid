class_name SlotGame
extends RefCounted
## スロット1台と戦闘1つをつなぐ進行役（ロジック層）。
## レバーオンでボーナスの内部抽選 → 停止のたびにリール制御・目押し判定 → 全停止で役判定 → 戦闘 → RUSH の進行。
## 表示側は各シグナルを聞いて見せるだけで、結果には関与しない。
##
## 内部抽選と目押し: docs/SLOT_SPEC.md、RUSH: docs/RUSH_SYSTEM.md、予告・時間干渉: docs/FATE_SYSTEM.md。

## 戦闘の進行状態。レバーを引けるのは PLAYER_READY だけ。
## 1 ターンの流れ: スピン × 回転権の数（結果は stock に貯める）→ ACTION_RESOLUTION（まとめて戦闘へ反映）
## → SLOT_TO_BATTLE → PLAYER_BATTLE → 敵の行動 → BATTLE_TO_SLOT → 次のターン（docs/BATTLE_PHASE.md）。
## 表示側は「見せ終わった」ことを finish_player_presentation() / finish_player_battle() / finish_enemy_turn() で知らせ、
## それまで次の PLAYER_READY へは進まない（固定の秒数ではなく、演出の完了で進む）。
## RUSH 中の回転は通常の残りスピンを使わない（rush_spin_available()）。RUSH フェーズが続く間は敵のターンへ移らない。
enum Phase {
	TURN_START, PLAYER_READY, SPINNING, REEL_STOPPING, RESULT_RESOLVING, SPIN_RESULT, RUSH,
	ACTION_RESOLUTION, SLOT_TO_BATTLE, PLAYER_BATTLE,
	ENEMY_PREPARING, ENEMY_ATTACK, ENEMY_RESOLVING, BATTLE_TO_SLOT, TURN_END, VICTORY, DEFEAT,
	PARTY_WAIT,   # 協力: 自分のスピンが終わり、仲間を待っている
}

signal phase_changed(phase: Phase)
## ターンが始まった（残りスピンが回復した）。
signal turn_started(turn: int)
## 残りスピンを使い切り（RUSH フェーズも終わり）、敵が行動した。events は Battle.resolve_enemy の結果（確定済み）。
signal enemy_turn_resolved(events: Array)
## 互換用: ボーナスのフラグを持っているか（旧「大当たりフラグ」）。
signal lottery_drawn(jackpot_flag: bool)
## ボーナスの内部抽選の結果。flag: 持っているフラグ（&"" なら無し）。new_flag: この回転で成立したか。
signal bonus_drawn(flag: StringName, new_flag: bool)
## 1 リールの目押し判定（全リールで毎回行う）。slip: 滑りコマ数。grade: 判定名。
signal reel_graded(reel: int, slip: int, grade: String)
## 1 リールの目押し判定の詳細。{ reel, order, grade（0〜3）, grade_name, distance_mk・error_mk（狙った絵柄の中心とのずれ。error は + = 早い）,
##   aim_symbol（基準にした絵柄。&"" ならいちばん近いコマ）, slip, press_pos_mk, cruise_speed, manual,
##   stop_distance_mk・stop_grade（止まった絵柄との距離とその判定。ボーナスの報酬だけに使う） }
## 評価は入力した瞬間に確定し、滑り・逆転では変わらない。
signal reel_aimed(info: Dictionary)
## 告知・予告の合図。timing になった瞬間に届く。
## { timing, cue, kind }。kind: &"confirm" = 確定（成立時だけ）/ &"omen" = 予告（tier: oddity・weak・strong・hot、期待度つき）
## / &"foresight" = 未来視の瞳（symbol、成立時だけ）/ &"expect" = 旧来の期待演出（既定では出ない）
signal announce_cue(cue: Dictionary)
## 「狙え！」演出。{ symbol, reel_speed_percent }。告知済みのフラグを持ち越している回転のレバーオンで届く。
signal aim_prompt(info: Dictionary)
## 運命干渉（第 2 停止でボーナス絵柄のリーチ、最後のリールが回っている）。見せ方だけで結果には効かない（VISUAL_SLOW は表示側）。
## { tier: &"time_stop" / &"super_slow", symbol, cue, reel（残りのリール）, line・row（リーチのラインと、最後のリールで絵柄を止める段。
##   止める位置 = 絵柄のコマ + row）, assist_percent（同時に実速度が落ちていれば 100 未満） }
signal fate_intervention(info: Dictionary)
## ASSIST_SLOW（リールの実速度が変わる。ゲーム効果）。{ reels, percent, level, trigger（prompt / reach / debug）, source }
## 表示はリールの位置を machine から読むだけで同期する。速度は全停止で元に戻る（次の回転は next_speed_percent 次第）。
signal assist_slow(info: Dictionary)
## 運命逆転（ゲーム効果で許された復活）。turn_resolved より先に届く。最後のリールの位置は to_index に変わっている。
## { pattern, reel, from_index, to_index, symbol, source }
signal fate_reversal(info: Dictionary)
## 神域干渉（通常時のごくまれな抽選。HEAVEN'S GATE へ）。レバーオンで届く（結果は全停止で RUSH 突入）。{ rank }
signal divine_intervention(info: Dictionary)
## result: { wins, grade_percent, grade_name, line_bonus, player_events, enemy_events, jackpot,
##           bonus, bonus_grade, bonus_grade_name, reel_grades, spin_mode, attack_percent, rush_events, rush, enemy_acted,
##           voided, omens, fate, assist, reversal, divine, turn, spins_left, rush_spin }
## 1 スピンごとに届く（名前は 1 ターン 1 スピンだった頃の名残）。敵の行動は enemy_turn_resolved で別に届くので、
## enemy_events はいつも空、enemy_acted はいつも false（互換のため残す）。
## 通常の回転では、player_events は「この役だけで見込める効果」で、まだ戦闘には反映していない（stocked = true、action: SpinAction）。
## RUSH の回転ではその場で反映済み（stocked = false）。
signal turn_resolved(result: Dictionary)
## 貯めた成立役が変わった（スピンの確定・ターンの開始）。表示側は stock.actions と stock_preview() を読む。
signal stock_changed
## 全スピンが終わり、貯めた成立役を戦闘へ反映した（確定済み）。plan は TurnActionBuffer.resolve の結果。
signal player_battle_resolved(plan: Dictionary)
signal battle_started
## 協力 RUSH: 回せる共鳴の回転が増えた。left: 残り。
signal joint_changed(left: int)
## 協力: 仲間のこのターンのスピンが決まった（見せるのは Party の時刻表に合わせて表示側が行う）。
signal party_turn_ready
## RUSH・設定の出来事 1 件ごと（演出の入口。種類は docs/RUSH_SYSTEM.md 7 章）。turn_resolved より先に届く。
signal rush_event(event: Dictionary)
## RUSH の HUD に出す値が変わった（RushController.hud_snapshot()）。
signal rush_changed(snapshot: Dictionary)
## リール構成が変わった（改造の確定・ラン開始）。表示側はリールを作り直す。build: ReelBuild
signal reel_build_changed(build: ReelBuild)
## 魔力ゲージ・運命解放の状態が変わった（FateGauge.snapshot()）。
signal mana_changed(snapshot: Dictionary)
## ALL PERFECT で魔力を得た。turn_resolved より先に届く。{ gained, streak, became_ready }
signal mana_gained(info: Dictionary)
## 運命解放を発動した / 効果が終わった。
signal release_started(snapshot: Dictionary)
signal release_ended
## 必殺技の予約・固有能力の段階が変わった（character_snapshot()）。
signal character_changed(snapshot: Dictionary)
## 固有能力が働いた。turn_resolved より先に届く。{ chain: 連撃の段階, percent, mana: 得た魔力, role: 働いた役 }
signal ability_triggered(info: Dictionary)
## 暴食の顎: リールのコマを 1 つ食べた { reel, index, symbol, count }（戦闘が終わると戻る）。
signal cell_eaten(info: Dictionary)

## リールが止まった瞬間に縦役が成立した（予告。確定は全停止の result.resonance）。{ reel, symbol, perfect }
signal resonance_ready(info: Dictionary)

var machine: SlotMachine
var rules: GameRules
var rng: RngService
var battle: Battle
## このターンに貯めた成立役。
var stock: TurnActionBuffer
## 協力（null なら 1 人）。代表の SlotGame だけが持つ。
var party: Party
## 仲間（コンピューター）の筐体か。RUSH の回転もその場では反映せず貯め、スピンが尽きたら PARTY_WAIT で止まる。
var is_ally: bool = false
## RUSH の回転もターンの終わりにまとめて反映するか（仲間の筐体と、オンライン協力の全員）。
var defers_rush: bool:
	get: return is_ally or (party != null and party.online)
## 縦役（共鳴）と複合役の調整値。
var resonance_rules: ResonanceRules = preload("res://data/resonance.tres")
## RUSH の調整値。
var rush_rules: RushRules
## 筐体の設定（ランをまたがない。start_run でリセット）。
var setting: MachineSetting
## レリック・装備による RUSH 関連の修正値（ランごと）。
var rush_mods: RushModifiers
var rush: RushController
## RUSH フェーズ（1 フェーズの消化上限と繰り越し）。ソロはプレイヤー 0 の 1 人。
var rush_phase: RushPhase
## 魔力ゲージと運命解放（docs/FATE_RELEASE.md）。このプレイヤー 1 人ぶん。
var gauge: FateGauge
## プレイヤーが狙うと決めた絵柄（マーキング。&"" なら未指定）。レバーオンの前に表示側が入れる。
## 目押しの評価の基準になる。抽選・滑り・役の成立・ボーナスの報酬には使わない。
var aim_target: StringName = &""
## 入力の補正（マイクロ秒）。+ なら、押した時刻をその分だけ早かったとみなして評価する。止まる位置・抽選・ボーナスの報酬には使わない。
var aim_offset_usec: int = 0
## 刻印ありの判定の幅を緩和案にするか（比較用）。ボーナスの報酬の判定には使わない。
var aim_relaxed: bool = false
## ボーナスの内部抽選。
var lottery: BonusLottery
## 内部抽選の確率補正（筐体・レバー・魔導基板・レリック・セットボーナス・覚醒・特殊イベント）。BonusLottery の形式。
var lottery_mods: Array[Dictionary] = []
## 告知の抽選。
var announcer: AnnouncePlanner
## 予告・運命干渉の抽選（告知用の乱数だけを使う）。
var omen: OmenPlanner
## 時間干渉のゲーム効果の調整値。
var time_rules: TimeRules
## 時間干渉のレリック・装備の修正値（ランごと）。
var time_mods: TimeModifiers
## デバッグ指定を受け付けるか。本番ビルドでは false（表示側が OS.is_debug_build() で決める）。
var debug_enabled: bool = false
## デバッグ指定（debug_enabled のときだけ効く。使ったら消える。assist_percent だけは消えない）。
## { omen: 段階, fate: 段階, premium: true, divine: true, reversal: 見せ方の名前 or true, assist_percent: 速度% }
var debug: Dictionary = {}
## 絵柄・エンチャントの定義。
var catalog: ReelCatalog
## リール構築の制限。
var build_rules: ReelBuildRules
## このプレイヤーのリール構成（ラン中の個体データ）。役の判定は machine.config.strips（= build.role_strips()）。
var build: ReelBuild
## ラン開始時の配列（ラン開始で戻す）。キャラクターごとの初期リール。
var base_config: SlotConfig
## キャラクターを選ぶ前の共通の設定（ラインなどの元）。
var common_config: SlotConfig
## 固有能力と必殺技（docs/CHARACTERS.md）。キャラクターなしなら何も起きない。
var hero: CharacterState = CharacterState.new()
## ラン中に増えた最大 HP（不死の心臓など）。戦闘をまたいで残る。
var run_max_hp_bonus: int = 0
## 戦闘・役の判定に効くレリックの効果（ランごと、BattleRelicData）。
var battle_mods: BattleModifiers = BattleModifiers.new()
## 隣接シナジー（docs/REEL_CUSTOMIZATION.md）。リール構成が変わるたびに判定し直す。停止結果には関係なく常に効く。
var synergies: SynergyCatalog
## いまの判定結果（SynergyDetector.detect の戻り値）と、効果の合計。
var synergy_state: Dictionary = {}
var synergy_mods: SynergyModifiers = SynergyModifiers.new()
## 得たレリック（得た順）。装備を付け替えたときに修正値を作り直すために持つ。
var _rush_relics: Array[RushRelicData] = []
var _time_relics: Array[TimeRelicData] = []
var _battle_relics: Array[BattleRelicData] = []
var _lottery_relics: Array[LotteryRelicData] = []
## 内部抽選への修正（魔導基板など）。
var lot_mods: LotteryModifiers = LotteryModifiers.new()
## 天井の数（通常時にフラグなしの回転が続いた数）。天井の効果が無くなると 0 に戻る。
var pity_count: int = 0
## 確変の残り回転数。
var after_bonus_left: int = 0
## 装備の効果（Loadout.active_effects() の固定順）。レリックと同じ型で、同じ式に入る。
var equipment_effects: Array[Resource] = []
## 真覚醒・融合覚醒の戦い方（Loadout.awaken_styles()。{} なら無し）。set_equipment_effects の前に入れる。
var awaken_styles: Dictionary = {}
## ランのマップ・ショップなど戦闘の外にいる（RunState が立てる）。真ならリール改造を始められる。
var outside_battle: bool = false
## 次のレバーオンを防御回転にする（Shift+Space）。レバーオンで消費して偽に戻る。RUSH の回転では無視する。
var guard_spin: bool = false
## この戦闘の記録（リザルト・ランの報酬用）。start_battle で空にする。
## { spins, dealt, taken, blocked, healed, max_hit, bonuses, perfects, max_chain, gold_percent, guard_spins }
var battle_log: Dictionary = {}
## 持っているボーナスのフラグ（&"" なら無し）。揃えるまで持ち越す。戦闘をまたいで残り、ラン開始で消える。
var bonus_flag: StringName = &""
## 互換用: フラグを持っているか（旧「大当たりフラグ」）。
var jackpot_flag: bool:
	get:
		return bonus_flag != &""
## デバッグ用: 次のレバーオンで必ず赤 7 を成立させる（フラグが無いときだけ）。
var force_jackpot: bool = false
## デバッグ・テスト用: 次のレバーオンで必ずこのボーナスを成立させる（フラグが無いときだけ）。
var force_bonus: StringName = &""
var phase: Phase = Phase.TURN_START
## このターンの残りスピン（通常）。
var spins_left: int = 0
## 通常スピンを消費しない追加スピン。残っている間はこちらから先に使い、敵のターンへは移らない。
var free_spins: int = 0
## 真なら演出の完了を待たずに進める（表示のないテスト・シミュレーション用）。
## 表示側は偽にして、finish_player_presentation() / finish_enemy_turn() で進める。
var auto_advance: bool = true

var _stopped: Dictionary = {}
var _aims: Dictionary = {}
var _stop_count: int = 0
var _plan: Array[Dictionary] = []
## レバーオン時点の RUSH の状態（この回転がどの種類か）と攻撃倍率。
var _spin_mode: RushState.Mode = RushState.Mode.NONE
var _spin_attack: int = 100
var _pity_hit: bool = false
## この回転のレバーオンで持っていたボーナスのフラグ（記録用）。
var _flag_at_lever: StringName = &""
## この回転のレバーオン時点でフラグを持っていなかったか（予告を抽選する回転）。
var _fresh: bool = true
## この回転の内部抽選の確率 { 役: ppm }。
var _spin_ppm: Dictionary = {}
var _divine: bool = false
## この回転で予告・運命干渉を抽選するか（レバーオンでフラグなし、かつ告知前）。
var _omen_ok: bool = true
var _omens: Array[StringName] = []
var _fate: Dictionary = {}
## この回転で減速したリール { リール: 速度% }。
var _slowed: Dictionary = {}
var _assist_spins_left: int = 0
var _assist_next: Dictionary = {}
var _reversal_left: int = 0
## この回転が RUSH の回転（通常の残りスピンを使っていない）か。
var _rush_spin: bool = false
var _guard_this_spin: bool = false
## 協力 RUSH（docs/MULTIPLAYER.md 0.8 章）: 味方の RUSH で回せるようになった回転の数、このターンに使った RUSH と共鳴の回転の数。
var joint_grant: int = 0
var _extra_used: int = 0
var _joint_spin: bool = false
## この回転が運命解放中か（レバーオンで決まる）。
var _released_spin: bool = false
var _haste_cleared: bool = false
## ワイルドの共鳴で、次に成立する通常役へ足す威力（+%）。
var _next_role_percent: int = 0
## 赤 7 の共鳴による、次の RUSH の突入時のストックと、この戦闘で渡したストックの数。
var _entry_stock: int = 0
var _resonance_stock: int = 0
var _resonance_mana: int = 0
## 運命の歯車（1 戦闘に 1 回の追加の回転）を使ったか。
var _formation_spin_used: bool = false
var _full_boards: int = 0
## この回転の aim_target（最初の停止で固定する。回っているあいだは狙いを変えられる）。
var _spin_target: StringName = &""


func _init(p_machine: SlotMachine, p_rules: GameRules, p_rng: RngService, p_rush_rules: RushRules = null,
		p_lottery: BonusLotteryRules = null, p_announce: AnnounceConfig = null, p_omen: OmenConfig = null,
		p_time: TimeRules = null) -> void:
	machine = p_machine
	rules = p_rules
	rng = p_rng
	rush_rules = p_rush_rules if p_rush_rules != null else RushRules.new()
	lottery = BonusLottery.new(p_lottery if p_lottery != null else BonusLotteryRules.new())
	announcer = AnnouncePlanner.new(p_announce if p_announce != null else AnnounceConfig.new())
	omen = OmenPlanner.new(p_omen if p_omen != null else load("res://data/omen_config.tres"))
	time_rules = p_time if p_time != null else load("res://data/time_rules.tres")
	gauge = FateGauge.new(load("res://data/fate_release.tres"))
	catalog = ReelCatalog.load_default()
	build_rules = load("res://data/reel_build_rules.tres")
	synergies = SynergyCatalog.load_default()
	stock = TurnActionBuffer.new(load("res://data/turn_rules.tres"))
	common_config = machine.config
	base_config = common_config
	reel_build_changed.connect(_refresh_synergies)   # 表示側より先に判定し直す
	machine.lever_pulled.connect(_on_lever)
	machine.reel_started.connect(_on_reel_started)
	machine.reel_stop_accepted.connect(_on_stop_accepted)
	machine.reel_stopped.connect(_on_reel_stopped)
	machine.all_reels_stopped.connect(_on_all_stopped)
	start_run()


## キャラクターを替える（ランの始まり・セーブの読み込みの前に呼び、そのあと必ず start_run を呼ぶ）。null なら共通の性能。
func set_character(kit: CharacterKit) -> void:
	hero = CharacterState.new(kit)
	base_config = kit.config_from(common_config) if kit != null else common_config


## ラン開始。設定を初期値へ戻し、RUSH 関連のレリック効果とボーナスのフラグを外す。
func start_run() -> void:
	setting = MachineSetting.new(rush_rules)
	rush_mods = RushModifiers.new()
	rush = RushController.new(rush_rules, setting, rush_mods)
	rush_phase = RushPhase.new(rush_rules.spins_per_phase_multi if is_ally else rush_rules.spins_per_phase_solo)
	lottery_mods.clear()
	time_mods = TimeModifiers.new()
	omen.fate_rate_percent = 100
	_assist_spins_left = 0
	bonus_flag = &""
	announcer.on_flag_cleared()
	run_max_hp_bonus = 0
	battle_mods = BattleModifiers.new()
	_rush_relics.clear()
	_time_relics.clear()
	_battle_relics.clear()
	_lottery_relics.clear()
	lot_mods = LotteryModifiers.new()
	pity_count = 0
	after_bonus_left = 0
	equipment_effects.clear()
	awaken_styles = {}
	guard_spin = false
	if machine.config != base_config and machine.state == SlotMachine.State.IDLE:
		machine.config = base_config
		machine.rebuild_reels()
	build = ReelBuild.from_strips(base_config.strips, catalog)
	_full_reels = null
	reel_build_changed.emit(build)
	start_battle()


## 次の戦闘を始める。ボーナスのフラグは持ち越す（ラン開始でだけ消える）。
## enemy: 敵（null なら GameRules の旧形式の敵）。run: ラン（null なら HP 満タン）。HP を持ち越し、敵の最初の行動を run が決める。
func start_battle(enemy: EnemyData = null, run: RefCounted = null) -> void:
	if rush != null and rush.is_active():
		_emit_rush(rush.force_end(&"battle_reset"))
	var start_index := 0
	if run != null and run.has_method("enemy_start_index"):
		start_index = run.enemy_start_index(enemy)
	var others: Array[EnemyData] = []
	if run != null and run.has_method("other_enemies"):
		others = run.other_enemies(enemy)
	battle = Battle.new(rules, 100 + rush_mods.max_hp_percent, enemy, start_index, others, rng.enemy.randi())
	battle.player_max_hp = player_max_hp()
	battle.player_hp = battle.player_max_hp
	outside_battle = false
	stock.clear()
	if run != null and int(run.get("hp")) > 0:
		battle.player_hp = clampi(int(run.get("hp")), 1, battle.player_max_hp)
	_push_battle_mods()
	if party != null:
		party.assemble(self)
	if battle_mods.start_block > 0:
		battle.add_block(battle_mods.start_block, &"relic")
	battle_log = {"spins": 0, "dealt": 0, "taken": 0, "blocked": 0, "healed": 0, "max_hit": 0, "bonuses": 0,
		"perfects": 0, "max_chain": 0, "gold_percent": 0, "guard_spins": 0, "turns": 0}
	guard_spin = false
	_reversal_left = time_mods.reversal_charges
	free_spins = 0
	gauge.reset()
	hero.begin_battle()
	_blood_paid = 0
	_released_spin = false
	_next_role_percent = 0
	_entry_stock = 0
	_resonance_stock = 0
	_formation_spin_used = false
	_full_boards = 0
	_feed = 0
	restore_reels()
	_prepare_next_spin()
	battle_started.emit()
	mana_changed.emit(gauge.snapshot())
	rush_changed.emit(rush.hud_snapshot())
	_begin_turn()


## レバーを引けるか。PLAYER_READY で、残りスピン・追加スピン・RUSH の回転のどれかがあるときだけ。
## キーボード・マウスなど、どの入力経路もここを通す（Cabinet3D の lever_gate）。
func can_play() -> bool:
	return phase == Phase.PLAYER_READY and _has_spin() and battle.outcome == Battle.Outcome.ONGOING


## 次のレバーオンが RUSH の回転になるか（通常の残りスピンを使わない）。HUD 用。
func rush_spin_available() -> bool:
	return rush.is_active() and rush_phase.can_spin(0, true)


## RUSH 中は RUSH フェーズの回転だけ。フェーズの上限に達したら（マルチプレイ）通常スピンが残っていても敵のターンへ移り、
## RUSH は次のターンへ繰り越す。ソロは上限なし（RushRules.spins_per_phase_solo = 0）。
func _has_spin() -> bool:
	if battle.fallen:
		return false
	if rush.is_active():
		return rush_spin_available()
	return spins_left > 0 or free_spins > 0 or joint_left() > 0


## まだ回せる共鳴の回転の数。自分の RUSH で回したぶんは差し引く（全員がだいたい同じ回数を回す）。
func joint_left() -> int:
	return maxi(joint_grant - _extra_used, 0) if battle != null and not battle.fallen else 0


## 次のレバーオンが共鳴の回転になるか。
func joint_spin_available() -> bool:
	return not rush.is_active() and spins_left <= 0 and free_spins <= 0 and joint_left() > 0


## 味方の RUSH で、このターンに回せる回転が増えた。もう終えて待っていたら、筐体へ戻って続きを回す。
func grant_joint(total: int) -> void:
	if total <= joint_grant or battle.fallen or battle.outcome != Battle.Outcome.ONGOING:
		return
	joint_grant = total
	joint_changed.emit(joint_left())
	if phase == Phase.PARTY_WAIT and joint_left() > 0:
		_uncommit_ultimate()
		_set_phase(Phase.PLAYER_READY)


## 運命解放を発動できるか。自分のターンのレバーオン前（PLAYER_READY）で、魔力が必要量（FateReleaseRules.release_cost）あるときだけ。RUSH 中も使える。
func can_release_fate() -> bool:
	return can_play() and gauge.can_release()


## 運命解放を発動する（プレイヤーの操作。自動では発動しない）。次の回転から効く。
func release_fate() -> bool:
	if not can_release_fate() or not gauge.release():
		return false
	_apply_release_speed()
	mana_changed.emit(gauge.snapshot())
	release_started.emit(gauge.snapshot())
	return true


# ---------------------------------------------------------------- 必殺技

## 必殺技を予約できるか。自分のターンのレバーオン前で、このターンにまだ予約していないときだけ。
func can_use_ultimate() -> bool:
	return can_play() and hero.kit != null and hero.kit.ultimate != null and hero.paid == 0 and (gauge.mana >= hero.cost(gauge.rules.gauge_max) or _blood_price() > 0)


## 必殺技を予約する。魔力はここで払い、技はターンの最後の攻撃として出る。
func use_ultimate() -> bool:
	if not can_use_ultimate():
		return false
	_blood_paid = _blood_price()
	hero.paid = hero.cost(gauge.rules.gauge_max)
	_mana_paid = mini(gauge.mana, hero.paid)
	gauge.mana -= _mana_paid
	stock.pending = _ultimate_action()
	_tell_ultimate()
	return true


## 予約を取り消して、払った魔力を戻す（レバーオン前だけ）。
func cancel_ultimate() -> bool:
	if hero.paid == 0 or not can_play():
		return false
	gauge.mana = mini(gauge.mana + _mana_paid, gauge.rules.gauge_max)
	hero.paid = 0
	stock.pending = null
	_tell_ultimate()
	return true


## 予約した必殺技のために払う HP（技を放つときに引かれる。取り消せば払わない）。
var _blood_paid: int = 0
var _mana_paid: int = 0
## 足りない魔力を HP で払うときの量。払えない・決まりが無い・魔力が足りているときは 0。
func _blood_price() -> int:
	var per := int(battle.play.get("hp_for_mana", 0))
	var lack := hero.cost(gauge.rules.gauge_max) - gauge.mana
	if per <= 0 or lack <= 0:
		return 0
	var price := battle.player_max_hp * per * lack / 100
	return price if price < battle.player_hp else 0


func _tell_ultimate() -> void:
	mana_changed.emit(gauge.snapshot())
	character_changed.emit(character_snapshot())
	stock_changed.emit()


## いまの連撃の段階で出る必殺技。
func _ultimate_action() -> SpinAction:
	var a := SpinAction.new()
	a.ultimate = hero.kit.ultimate.pack(hero.chain_stage, hero.spread())
	a.ultimate["hits"] = int(a.ultimate.hits) + hero.art.ultimate_hits()
	a.ultimate["power"] = int(a.ultimate.power) * (100 + hero.ultimate_boost) / 100
	a.attack_percent = 100 + battle_mods.attack_bonus_percent
	if _blood_paid > 0:
		a.ultimate["blood"] = _blood_paid
	return a


## ターンの終わり: 予約した必殺技を、最後の行動として貯める。協力では、共鳴の回転が増えて戻ることがあるので、反映の直前に呼ぶ。
func _commit_ultimate() -> void:
	if stock.pending == null:
		return
	stock.add(_ultimate_action())
	stock.pending = null
	_blood_paid = 0
	hero.ultimate_boost = 0
	hero.art.on_ultimate()
	hero.used += 1
	battle_log["ultimates"] = int(battle_log.get("ultimates", 0)) + 1


## 共鳴の回転が増えて筐体へ戻るとき、貯めた必殺技を予約に戻す（まだ反映していない）。
func _uncommit_ultimate() -> void:
	if not stock.actions.is_empty() and not (stock.actions.back() as SpinAction).ultimate.is_empty():
		stock.pending = stock.actions.pop_back()
		hero.used -= 1


## HUD 用。{ id, ready, reserved, cost, name, chain, chain_percent, chain_max, resonance, resonance_max }
func character_snapshot() -> Dictionary:
	if hero.kit == null:
		return {"id": &""}
	var k := hero.kit
	return {"id": k.id, "ready": can_use_ultimate(), "reserved": hero.paid > 0, "blood": _blood_paid if hero.paid > 0 else _blood_price(),
		"cost": hero.paid if hero.paid > 0 else hero.cost(gauge.rules.gauge_max), "name": k.ultimate.display_name if k.ultimate != null else "",
		"ability": k.ability.display_name if k.ability != null else "", "chain": hero.chain_stage, "chain_percent": hero.chain_bonus(),
		"chain_max": hero.max_stage(), "resonance": hero.resonance, "resonance_max": k.ability.mana_turn_cap if k.ability != null else 0,
		"art": hero.art.view(), "art_name": k.ability.art_name if k.ability != null else ""}


## デバッグ用: 魔力を最大にする（debug_enabled のときだけ）。
func debug_fill_mana() -> void:
	if debug_enabled and not gauge.is_active():
		gauge.mana = gauge.rules.gauge_max
		mana_changed.emit(gauge.snapshot())


## デバッグ用: 役を揃えずに RUSH へ入る（debug_enabled のときだけ）。すでに RUSH 中なら上のランクへ昇格する。
func debug_enter_rush(rank: int) -> bool:
	if not debug_enabled or phase != Phase.PLAYER_READY or battle.outcome != Battle.Outcome.ONGOING:
		return false
	if not rush.is_active():
		rush_phase.begin([0])
	_emit_rush(rush.enter(rank, &"debug"))
	return true


## 次の回転のリール速度へ運命解放の減速を重ねる。ASSIST_SLOW とは掛け合わせず、遅いほうだけを使う。
func _apply_release_speed() -> void:
	if not gauge.is_active():
		return
	var cap := gauge.rules.speed_percent()
	var speeds := machine.next_speed_percent
	for i in speeds.size():
		speeds[i] = mini(speeds[i], cap)
	machine.next_speed_percent = speeds


## 表示側: スピンの結果（当たりの演出・攻撃・RUSH の演出）を見せ終わった。
func finish_player_presentation() -> void:
	if phase != Phase.SPIN_RESULT:
		return
	if battle.outcome == Battle.Outcome.WIN:
		_set_phase(Phase.VICTORY)
	elif battle.outcome == Battle.Outcome.LOSE:
		_set_phase(Phase.DEFEAT)
	elif _has_spin():
		_set_phase(Phase.PLAYER_READY)
	elif is_ally:
		_commit_ultimate()
		_set_phase(Phase.PARTY_WAIT)
	else:
		_start_player_battle()


## 協力: まだスピンを見せ終わっていない仲間を待っている。全員がそろった（または待たずに進む）ときに呼ぶ。
func finish_party_wait() -> void:
	if phase == Phase.PARTY_WAIT and not is_ally and (party == null or party.can_resolve()):
		_resolve_player_battle()


## 全スピンが終わった: 貯めた成立役を戦闘へまとめて反映する（ここで 1 回だけ。演出を飛ばしても結果は同じ）。
func _start_player_battle() -> void:
	_commit_ultimate()
	if party != null and (party.online or not auto_advance):
		_set_phase(Phase.PARTY_WAIT)
	else:
		_resolve_player_battle()


func _resolve_player_battle() -> void:
	_set_phase(Phase.ACTION_RESOLUTION)
	var plan := party.resolve(self) if party != null else stock.resolve(battle)
	_log_events(plan.events)
	_set_phase(Phase.SLOT_TO_BATTLE)
	player_battle_resolved.emit(plan)
	if auto_advance:
		finish_player_battle()


## 表示側: 戦場への突入が終わり、攻撃を見せ始めた。
func begin_player_battle() -> void:
	if phase == Phase.SLOT_TO_BATTLE:
		_set_phase(Phase.PLAYER_BATTLE)


## 表示側: 自分の攻撃を見せ終わった。勝敗が付いていなければ敵の行動へ。二重に呼ばれても 1 回しか進まない。
func finish_player_battle() -> void:
	if phase != Phase.SLOT_TO_BATTLE and phase != Phase.PLAYER_BATTLE:
		return
	if battle.outcome == Battle.Outcome.WIN:
		_set_phase(Phase.VICTORY)
	elif battle.outcome == Battle.Outcome.LOSE:
		_set_phase(Phase.DEFEAT)
	else:
		_start_enemy_turn()


## いま貯まっている成立役で行動したときの見込み（TurnActionBuffer.preview）。
func stock_preview() -> Dictionary:
	return stock.preview(battle)


## 進行状態ごとに受け付ける入力。{ lever, stop, skip }。レバーの可否は can_play() も満たす必要がある。
static func allowed_inputs(p: Phase) -> Dictionary:
	return {
		"lever": p == Phase.PLAYER_READY,
		"stop": p == Phase.SPINNING or p == Phase.REEL_STOPPING,
		"skip": p in [Phase.SLOT_TO_BATTLE, Phase.PLAYER_BATTLE, Phase.ENEMY_PREPARING, Phase.ENEMY_ATTACK, Phase.ENEMY_RESOLVING],
	}


## 回転権を残したままターンを終える（パス、U-207 推奨案）。残りの回転権・追加回転は捨てる（繰り越さない）。
## RUSH 中はパスできない（RUSH の回転は敵の手番を進めないので、パスする意味がない）。パスできたら true。
func pass_turn() -> bool:
	if phase != Phase.PLAYER_READY or battle.outcome != Battle.Outcome.ONGOING or rush.is_active():
		return false
	spins_left = 0
	free_spins = 0
	_start_player_battle()   # 貯めた役があればそれで戦う
	return true


## オンライン協力の時間切れ: 残りの回転を捨ててターンを終える。RUSH の残りは次のターンへ持ち越す。
func force_end_turn() -> bool:
	if phase != Phase.PLAYER_READY or not defers_rush or battle.outcome != Battle.Outcome.ONGOING:
		return false
	spins_left = 0
	free_spins = 0
	joint_grant = 0
	_start_player_battle()
	return true


## 表示側: 敵の攻撃の動きが始まった / 攻撃が届いて被弾・防御を見せている。
func begin_enemy_attack() -> void:
	if phase == Phase.ENEMY_PREPARING:
		_set_phase(Phase.ENEMY_ATTACK)


func begin_enemy_resolving() -> void:
	if phase == Phase.ENEMY_PREPARING or phase == Phase.ENEMY_ATTACK:
		_set_phase(Phase.ENEMY_RESOLVING)


## 表示側: 敵の行動を見せ終わり、筐体へ戻り始めた。
func begin_return_to_slot() -> void:
	if phase in [Phase.ENEMY_PREPARING, Phase.ENEMY_ATTACK, Phase.ENEMY_RESOLVING]:
		_set_phase(Phase.BATTLE_TO_SLOT)


## 表示側: 敵の行動（待機への復帰とカメラの戻りまで）を見せ終わった。二重に呼ばれても 1 回しか進まない。
func finish_enemy_turn() -> void:
	if not phase in [Phase.ENEMY_PREPARING, Phase.ENEMY_ATTACK, Phase.ENEMY_RESOLVING, Phase.BATTLE_TO_SLOT]:
		return
	_set_phase(Phase.TURN_END)
	if battle.outcome == Battle.Outcome.LOSE:
		_set_phase(Phase.DEFEAT)
	elif battle.outcome == Battle.Outcome.WIN:
		_set_phase(Phase.VICTORY)
	else:
		_begin_turn()


func _set_phase(p: Phase) -> void:
	if phase == p:
		return
	phase = p
	if p == Phase.VICTORY or p == Phase.DEFEAT:
		_end_gauge()
	phase_changed.emit(p)


## 戦闘の終わり: 魔力も運命解放も残さない。
func _end_gauge() -> void:
	var was_active := gauge.is_active()
	gauge.reset()
	mana_changed.emit(gauge.snapshot())
	if was_active:
		release_ended.emit()


func _begin_turn() -> void:
	if battle.time_stolen and rush.is_active():
		battle.spin_penalty = 0   # RUSH の間は時間を盗まれない
	battle.time_stolen = false
	spins_left = maxi(rules.spins_per_turn + battle_mods.spins_per_turn_add - battle.spin_penalty, 1)
	battle.spin_penalty = 0
	free_spins += battle.bonus_spins
	battle.bonus_spins = 0
	joint_grant = 0
	_extra_used = 0
	_joint_spin = false
	stock.clear()
	battle_log["turns"] = int(battle_log.get("turns", 0)) + 1
	# 上限で区切った RUSH は次のターンの RUSH フェーズへ繰り越す
	if rush.is_active():
		rush_phase.begin([0])
	hero.begin_turn()
	_feed_spin = false
	_seen_roles = []
	_eat_cell()
	_resonance_mana = 0
	_haste_cleared = false
	_apply_haste()
	if battle.fallen:
		spins_left = 0
		free_spins = 0
	_set_phase(Phase.TURN_START)
	if party != null:
		party.begin_turn(self)
		party_turn_ready.emit()
	stock_changed.emit()
	turn_started.emit(battle.turn)
	if battle.fallen and is_ally:
		_set_phase(Phase.PARTY_WAIT)   # 解決するのは代表だけ
	elif battle.fallen:
		_start_player_battle()   # 倒れている間は仲間だけが戦う
	else:
		_set_phase(Phase.PLAYER_READY)


## 仲間の筐体の次のターン（代表のターンの始まりに Party が呼ぶ）。
func next_ally_turn() -> void:
	if is_ally:
		phase = Phase.TURN_END
		_begin_turn()


func _start_enemy_turn() -> void:
	_set_phase(Phase.ENEMY_PREPARING)
	var events := battle.resolve_enemy()
	if party != null:
		party.contribution.tally(events)
	for e in events:
		if e.type == &"damage_player" and int(e.get("member", 0)) == battle.member:
			battle_log["taken"] = int(battle_log.get("taken", 0)) + int(e.amount)
			battle_log["blocked"] = int(battle_log.get("blocked", 0)) + int(e.blocked)
	enemy_turn_resolved.emit(events)
	if auto_advance:
		finish_enemy_turn()


## シリーズの戦い方のうち、回転の結果ですぐ決まるもの。
## _feed: 暴食の餌（ハズレた数）、_eaten: この戦闘で食べたコマの数、_hungry: 前のターンにハズレたか、_full_reels: 食べる前のリール、_seen_roles: このターンに揃えた役。
var _feed: int = 0
var _feed_spin: bool = false
var _hungry: bool = false
var _eaten: int = 0
var _full_reels: ReelBuild
var _seen_roles: Array = []
func _play_spin(wins: Array[Dictionary], action: SpinAction, result: Dictionary) -> void:
	var p := battle.play
	if p.is_empty():
		return
	if action.is_miss():
		_hungry = true
		if p.has("reverse"):
			action.stars = _star_row(action.stop_indices, int(p.reverse))
			result["stars"] = action.stars
		if p.has("feed_spin"):
			_feed += 1
			if _feed >= int(p.feed_spin) and not _feed_spin:
				_feed = 0
				_feed_spin = true
				free_spins += 1
				result.player_events.append({"type": &"free_spin", "amount": 1, "source": &"maw_feast"})
	if p.has("new_role_mana") and not _released_spin:
		var fresh := false
		for w in wins:
			if not _seen_roles.has(w.symbol):
				_seen_roles.append(w.symbol)
				fresh = true
		if fresh and _seen_roles.size() >= 2:
			gauge.gain(int(p.new_role_mana))


## 中段の 3 つが、たがいに違う通常の役なら、その役と割合。
func _star_row(indices: PackedInt32Array, percent: int) -> Dictionary:
	var roles: Array[StringName] = []
	for r in indices.size():
		var s := machine.config.strips[r].symbol_at(indices[r])
		if roles.has(s) or rules.is_bonus(s) or s == rules.wild_symbol or not rules.role_power.has(s):
			return {}
		roles.append(s)
	return {"roles": roles, "percent": percent}


## 暴食: 前のターンにハズレていたら、いちばん長いリールから、いちばん枚数の少ない絵柄を 1 コマ食べる。戦闘が終わると元に戻る。
func _eat_cell() -> void:
	var hungry := _hungry
	_hungry = false
	if not hungry or _eaten >= int(battle.play.get("eat_cells", 0)) or machine.state != SlotMachine.State.IDLE:
		return
	var totals := {}
	for r in build.reel_count():
		var c := build.role_counts(r)
		for k: StringName in c:
			totals[k] = int(totals.get(k, 0)) + int(c[k])
	var best := Vector2i(-1, -1)
	for r in build.reel_count():
		if build.length(r) <= build_rules.eaten_min_cells or (best.x >= 0 and build.length(r) <= build.length(best.x)):
			continue
		var at := -1
		for i in build.length(r):
			var role := catalog.role_of(build.cell_at(r, i).symbol_id)
			if rules.is_bonus(role) or role == rules.wild_symbol:
				continue
			if at < 0 or int(totals[role]) < int(totals[catalog.role_of(build.cell_at(r, at).symbol_id)]):
				at = i
		if at >= 0:
			best = Vector2i(r, at)
	if best.x < 0:
		return
	if _full_reels == null:
		_full_reels = build.copy()
	var gone := build.cell_at(best.x, best.y).symbol_id
	(build.reels[best.x] as Array).remove_at(best.y)
	_eaten += 1
	_reload_reels()
	cell_eaten.emit({"reel": best.x, "index": best.y, "symbol": gone, "count": _eaten})


## 食べたコマを戻す（戦闘の終わりと、次の戦闘の始め）。
func restore_reels() -> void:
	_eaten = 0
	_hungry = false
	if _full_reels == null:
		return
	build.assign(_full_reels)
	_full_reels = null
	_reload_reels()


func _reload_reels() -> void:
	machine.config = ReelBuildEditor.new(build_rules, rules, base_config).config_of(build)
	machine.rebuild_reels()
	reel_build_changed.emit(build)


## いまの設定・RUSH 状態・補正での内部抽選の確率（ppm）。[役] の並び（BonusLotteryRules.roles）。
func lottery_table() -> PackedInt32Array:
	var rank := rush.state.rank if rush.mode() == RushState.Mode.RUSH else -1
	var mods: Array = lottery_mods.duplicate()
	mods.append_array(lot_mods.bonus_mods)
	if after_bonus_left > 0 and lot_mods.after_bonus_percent != 100:
		mods.append({"source": &"after_bonus", "role": &"all", "percent": lot_mods.after_bonus_percent})
	return lottery.table(setting.value(), rank, mods)


## RUSH 関連のレリックを得る（レリック・ショップ・ボス報酬など入手経路は問わない）。出来事を返す。
func add_rush_relic(relic: RushRelicData) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	_rush_relics.append(relic)
	rush_mods.add_relic(relic)
	battle.player_max_hp = player_max_hp()
	battle.player_hp = mini(battle.player_hp, battle.player_max_hp)
	if relic.setting_fixed != 0:
		events.append_array(setting.set_fixed(relic.setting_fixed, &"relic"))
	if relic.setting_delta != 0:
		events.append_array(setting.change(relic.setting_delta, &"relic"))
	events.append_array(rush.on_setting_events(events.duplicate()))
	_emit_rush(events)
	return events


## 設定を変える（魔導基板・ショップ・特殊イベント・ボス報酬など。source は MachineSetting.SOURCES）。
func change_setting(delta: int, source: StringName) -> Array[Dictionary]:
	var events := setting.change(delta, source)
	events.append_array(rush.on_setting_events(events.duplicate()))
	_emit_rush(events)
	return events


## 時間干渉のレリック・装備・セット効果を得る。
## 戦闘・役の判定のレリックを得る。最大 HP の増加は戦闘中でもすぐ効く（増えたぶん回復）。
func add_battle_relic(relic: BattleRelicData) -> void:
	_battle_relics.append(relic)
	battle_mods.add_relic(relic)
	if battle != null:
		if relic.max_hp_add != 0:
			battle.player_max_hp = player_max_hp()
			battle.player_hp = clampi(battle.player_hp + maxi(relic.max_hp_add, 0), 1, battle.player_max_hp)
		_push_battle_mods()


func _push_battle_mods() -> void:
	battle.gem_bonus_add = battle_mods.gem_bonus_add
	battle.skull_self_add = battle_mods.skull_self_damage_add
	battle.role_power_bonus = role_power_total()
	battle.combo_strike_bonus = battle_mods.combo_strike_bonus.duplicate()
	battle.counter_percent = synergy_mods.counter_percent
	battle.awaken = awaken_pack()
	hero.art.tune(battle.awaken.get("art", {}))
	battle.play = battle_mods.play.duplicate()


## 覚醒の戦い方を、いまのキャラクターに合わせた値にする（AwakenStyleData.pack）。
func awaken_pack() -> Dictionary:
	return AwakenStyleData.pack(awaken_styles.get("main"), awaken_styles.get("sub"), hero.kit.id if hero.kit != null else &"")


## 役ごとの効果 +%（レリック・装備 ＋ シナジー ＋ キャラクターの得意な役。同じ段で足す）。
func role_power_total() -> Dictionary:
	var out := battle_mods.role_power_bonus.duplicate()
	for role: StringName in synergy_mods.role_power:
		out[role] = int(out.get(role, 0)) + int(synergy_mods.role_power[role])
	if hero.kit != null:
		for role: StringName in hero.kit.role_power:
			out[role] = int(out.get(role, 0)) + hero.kit.role_power[role]
	return out


## リール構成が変わった: シナジーを判定し直して、効果を入れ替える。
func _refresh_synergies(p_build: ReelBuild) -> void:
	synergy_state = SynergyDetector.detect(p_build.role_strips(), synergies, rules.wild_symbol)
	synergy_mods = SynergyModifiers.from_state(synergy_state, synergies)
	if battle != null:
		_push_battle_mods()


## 戦闘で得るゴールドの増加（%）。レリック・装備 ＋ シナジー。
func gold_bonus_percent() -> int:
	return battle_mods.gold_percent + synergy_mods.gold_percent


## 成立中のシナジーのうち、効果 key を持つもの（演出で名前を出すため）。
func _synergy_with(key: StringName) -> StringName:
	for s in synergies.list:
		if synergy_state.stacks.has(s.id) and int(s.get(key)) > 0:
			return s.id
	return &""


## シナジーの追撃のうち、この回転で起きるもの。確率のものだけ、ここで乱数を引いて決めておく（ゲーム効果の系列）。
func _roll_follows(wins: Array[Dictionary]) -> Array:
	var out := []
	for f in synergy_mods.follows:
		var hit := false
		for w in wins:
			hit = hit or w.symbol == f.role
		if not hit:
			continue
		if int(f.chance_bp) < 10000 and rng.effect.randi_range(0, 9999) >= int(f.chance_bp):
			continue
		out.append(f)
	return out


## 装備の効果を入れ替える（ラン開始・付け替え・部位強化のあと。RunState が呼ぶ）。
## レリックと装備の効果から修正値を作り直す。RUSH 系の「得たときに 1 回」の効果（設定の固定・増減）は装備では起きない。
## 最大 HP が増えたぶんは回復し、減ったぶんは HP を切り詰める。戦闘中に呼んでもよいが、付け替えは戦闘の外で行う決まり。
func set_equipment_effects(effects: Array[Resource]) -> void:
	equipment_effects.assign(effects)
	var before := player_max_hp()
	var rm := RushModifiers.new()
	var tm := TimeModifiers.new()
	var bm := BattleModifiers.new()
	var lm := LotteryModifiers.new()
	for r in _lottery_relics:
		lm.add(r)
	for r in _rush_relics:
		rm.add_relic(r)
	for r in _time_relics:
		tm.add(r)
	for r in _battle_relics:
		bm.add_relic(r)
	for e in equipment_effects:
		if e is RushRelicData:
			rm.add_relic(e)
		elif e is TimeRelicData:
			tm.add(e)
		elif e is BattleRelicData:
			bm.add_relic(e)
		elif e is LotteryRelicData:
			lm.add(e)
	lot_mods = lm
	if lm.pity_spins == 0:
		pity_count = 0
	if lm.after_bonus_spins == 0:
		after_bonus_left = 0
	rush_mods = rm
	rush.mods = rm
	time_mods = tm
	omen.fate_rate_percent = tm.fate_rate_percent
	battle_mods = bm
	if battle != null:
		var after := player_max_hp()
		battle.player_max_hp = after
		battle.player_hp = clampi(battle.player_hp + maxi(after - before, 0), 1, after)
		_push_battle_mods()


## いまの最大 HP（基本 × RUSH レリックの % ＋ラン中の増加＋戦闘レリック）。戦闘をまたいで同じ式。
func player_max_hp() -> int:
	var base := hero.kit.max_hp if hero.kit != null else rules.player_max_hp
	return maxi(base * (100 + rush_mods.max_hp_percent) / 100, 1) + run_max_hp_bonus + battle_mods.max_hp_add


## 次のレバーオンを防御回転にするか（Shift+Space）。
func set_guard_spin(on: bool) -> void:
	guard_spin = on


## 内部抽選を変えるレリックを得る。
func add_lottery_relic(relic: LotteryRelicData) -> void:
	_lottery_relics.append(relic)
	lot_mods.add(relic)


func add_time_relic(relic: TimeRelicData) -> void:
	_time_relics.append(relic)
	time_mods.add(relic)
	omen.fate_rate_percent = time_mods.fate_rate_percent
	_reversal_left += relic.reversal_charges
	_prepare_next_spin()


## リール改造を始める（戦闘の決着後だけ）。source: battle_reward / shop / smith / event / debug。
## 操作は戻り値の ReelBuildEditor で行い、commit_reel_edit で確定する。始められなければ null。
func begin_reel_edit(source: StringName) -> ReelBuildEditor:
	var ed := ReelBuildEditor.new(build_rules, rules, base_config)
	var r := ed.begin(build, source, battle.outcome == Battle.Outcome.ONGOING and not outside_battle)
	return ed if r.ok else null


## 改造を確定し、配列を差し替える。{ ok, error, problems }
func commit_reel_edit(ed: ReelBuildEditor) -> Dictionary:
	if machine.state != SlotMachine.State.IDLE:
		return {"ok": false, "error": "リールが回っている", "problems": PackedStringArray()}
	var r := ed.commit()
	if not r.ok:
		return r
	machine.config = ed.config_of(build)
	machine.rebuild_reels()
	reel_build_changed.emit(build)
	return r


## SlotMachine.slip_provider に渡す関数。
func provide_slip(reel: int, press_pos_mk: int, base_index: int) -> int:
	# 狙いは最初の停止で決まる（_on_stop_accepted が _spin_target に入れる。ここはその直前に呼ばれる）
	var aim := aim_target if _aims.is_empty() else _spin_target
	var near := ReelControl.near_bonus(machine.config.strips[reel], rules, press_pos_mk) if aim == &"" else &""
	return ReelControl.choose_slip(machine.config, rules, _stopped, reel, base_index, bonus_flag, aim, near)


func _on_lever(_t: int, _lock: int) -> void:
	# RUSH の回転 → 追加スピン → 通常の残りスピン の順に使う
	_rush_spin = rush_spin_available()
	_joint_spin = joint_spin_available()
	if _rush_spin or _joint_spin:
		_extra_used += 1
	if not _rush_spin and not _joint_spin:
		if free_spins > 0:
			free_spins -= 1
		else:
			spins_left = maxi(spins_left - 1, 0)
	_guard_this_spin = guard_spin and not _rush_spin and not _joint_spin
	guard_spin = false
	_released_spin = gauge.is_active()
	_set_phase(Phase.SPINNING)
	_stopped.clear()
	_aims.clear()
	_stop_count = 0
	_spin_mode = rush.mode()
	_spin_attack = rush.spin_attack_percent()
	_fresh = bonus_flag == &""
	_omens.clear()
	_fate = {}
	_slowed.clear()
	# 内部抽選はレバーオンのたびに必ず 1 回引く（フラグ持ち越し中は結果を捨てる。乱数の消費数を一定にする）
	var table := lottery_table()
	if after_bonus_left > 0:
		after_bonus_left -= 1
	_spin_ppm.clear()
	for i in table.size():
		_spin_ppm[lottery.rules.roles[i]] = table[i]
	var roll := rng.game.randi_range(0, BonusLotteryRules.PPM - 1)
	var drawn := lottery.pick(roll, table)
	# 神域干渉: 同じ乱数の「外れ」の末尾（ボーナスの確率は変わらない）。通常時・フラグなしの回転だけ。
	_divine = _fresh and drawn == &"" and force_bonus == &"" and not force_jackpot and _spin_mode == RushState.Mode.NONE \
		and roll >= BonusLotteryRules.PPM - time_rules.divine_ppm
	if _debug_take(&"divine") and _spin_mode == RushState.Mode.NONE and _fresh:
		_divine = true
	if force_jackpot and force_bonus == &"":
		force_bonus = rules.jackpot_symbol
	if force_bonus != &"":
		drawn = force_bonus
	# 天井: 通常時にフラグなしの回転が続いたら、次の抽選で確定（乱数は上で引いたまま。消費数は変えない）
	if lot_mods.pity_spins > 0 and _fresh and _spin_mode == RushState.Mode.NONE and drawn == &"" \
			and pity_count >= lot_mods.pity_spins:
		drawn = lot_mods.pity_role
		_pity_hit = true
	force_jackpot = false
	force_bonus = &""
	var new_flag := false
	if bonus_flag == &"" and drawn != &"":
		bonus_flag = drawn
		new_flag = true
	if lot_mods.pity_spins > 0 and _spin_mode == RushState.Mode.NONE:
		pity_count = 0 if bonus_flag != &"" else pity_count + 1
	_flag_at_lever = bonus_flag
	bonus_drawn.emit(bonus_flag, new_flag)
	lottery_drawn.emit(jackpot_flag)
	# 狙え: 告知済みのフラグを持ち越している回転
	var lr := lottery.rules
	if bonus_flag != &"" and not new_flag and announcer.announced and lr.aim_prompt_after_announce:
		aim_prompt.emit({"symbol": bonus_flag, "reel_speed_percent": lr.aim_reel_speed_percent})
	# 告知と予告（告知専用の乱数だけを使う）。予告を抽選するかは、この回転の告知より前の状態で決める
	# （この回転の確定告知で知らされたかどうかで抽選の有無を変えると、成立時だけ予告が減って期待度がずれる）
	_omen_ok = _fresh and not announcer.announced
	_plan = announcer.plan(bonus_flag, new_flag, rng.announce)
	if _divine:
		_plan.clear()   # 神域干渉は予告なしで突然起こる
		divine_intervention.emit({"rank": time_rules.divine_rank})
	else:
		_plan_omens()
	# ASSIST_SLOW（前の回転の終わりに決めて、このレバーオンで反映済み）
	var slowed_reels := PackedInt32Array()
	for i in SlotMachine.REEL_COUNT:
		# 運命解放だけの減速は ASSIST_SLOW として数えない（減速中の成功で発動する装備を誘発しない）
		if (not _released_spin or not _assist_next.is_empty()) and machine.reel_speed_percent(i) < time_mods.base_speed_percent:
			_slowed[i] = machine.reel_speed_percent(i)
			slowed_reels.append(i)
	if not slowed_reels.is_empty() and not _assist_next.is_empty():
		var info := _assist_next.duplicate()
		info["reels"] = slowed_reels
		if _released_spin:
			info["percent"] = machine.reel_speed_percent(slowed_reels[0])
		assist_slow.emit(info)
	_assist_next = {}
	_fire_announce(&"lever")


func _on_reel_started(reel: int) -> void:
	if reel == 0:
		_fire_announce(&"reel_start")


func _on_stop_accepted(reel: int, info: Dictionary) -> void:
	_set_phase(Phase.REEL_STOPPING)
	if _aims.is_empty():
		_spin_target = aim_target
	_stopped[reel] = info.target_index
	# 目押しの評価: 入力した瞬間の位置だけで決める（滑り・止まった絵柄・内部成立は使わない）
	var press := int(info.press_pos_mk)
	var speed := machine.reels[reel].cruise_speed()
	var span := machine.config.strips[reel].length() * ReelModel.MK
	var seen := posmod(press - speed * aim_offset_usec / 1000000, span)
	var aim := judge_press(reel, seen, _spin_target)
	# 狙ったコマ（評価の基準にしたコマ）と、実際に止まったコマの差。評価とは別に見せるだけ
	var aimed_index := roundi((seen + int(aim.error_mk)) / float(ReelModel.MK))
	var passed := posmod(int(info.target_index) - aimed_index, span / ReelModel.MK)
	if passed > span / ReelModel.MK / 2:
		passed -= span / ReelModel.MK
	var stop_distance := _stop_distance(reel, info.target_index, press)
	aim.merge({"reel": reel, "order": info.get("order", _aims.size()), "slip": info.slip, "speed_percent": machine.reel_speed_percent(reel),
		"slowed": _slowed.has(reel), "press_pos_mk": press, "stop_distance_mk": stop_distance, "stop_grade": rules.aim_grade(stop_distance),
		"manual": bool(info.get("manual", true)), "cruise_speed": speed, "passed_koma": passed, "aimed_index": aimed_index})
	_aims[reel] = aim
	reel_aimed.emit(aim)
	reel_graded.emit(reel, info.slip, aim.grade_name)


## 押した位置の目押しの評価。{ grade, grade_name, distance_mk, error_mk（+ = 早い、- = 遅い）, aim_symbol }
## 基準は target（刻印した絵柄）。無ければ、いちばん近いコマの中心（幅は aim_window_free_mk）。
## 「狙え！」の絵柄は基準にしない（告知の出し方の設定で、与ダメージが変わってしまうため）。
## 整数の位置だけから決まるので、フレームレートには依存しない。
func judge_press(reel: int, press_pos_mk: int, target: StringName) -> Dictionary:
	var strip := machine.config.strips[reel]
	# 通常の役を狙っているときは、代わりになるワイルドを狙って押しても同じ評価にする（D-128）
	var wild: StringName = rules.wild_symbol if target != &"" and not rules.is_bonus(target) else &""
	var symbol := target if strip.symbols.has(target) or (wild != &"" and strip.symbols.has(wild) and machine.config.strips.any(func(s: ReelStrip) -> bool: return s.symbols.has(target))) else &""
	var error := 0
	if symbol != &"":
		error = AimFeedback.nearest_error_mk(strip, symbol, press_pos_mk, wild)
	else:
		error = posmod(-press_pos_mk, ReelModel.MK)
		if error > ReelModel.MK / 2:
			error -= ReelModel.MK
	var grade := rules.aim_grade(absi(error), symbol == &"", aim_relaxed)
	return {"grade": grade, "grade_name": rules.aim_grade_name(grade), "distance_mk": absi(error), "error_mk": error, "aim_symbol": symbol}


## 押した位置と、止まった絵柄の中心の距離（mk）。滑りを含む。
func _stop_distance(reel: int, index: int, press_pos_mk: int) -> int:
	var span := machine.config.strips[reel].length() * ReelModel.MK
	var d := posmod(index * ReelModel.MK - press_pos_mk, span)
	return mini(d, span - d)


func _on_reel_stopped(reel: int, index: int) -> void:
	_stop_count += 1
	var s := ResonanceJudge.vertical_at(machine.config.strips[reel], index, rules, resonance_rules)
	if s != &"":
		resonance_ready.emit({"reel": reel, "symbol": s, "perfect": _is_perfect(reel)})
	if _stop_count == 1:
		_fire_announce(&"first_stop")
	elif _stop_count == 2:
		_on_second_stop(reel)
		_fire_announce(&"second_stop")


## プレイヤー自身が PERFECT で止めたリールか。
func _is_perfect(reel: int) -> bool:
	var a: Dictionary = _aims.get(reel, {})
	return int(a.get("grade", 9)) == 0 and bool(a.get("manual", false))


## 縦役と複合役を、この回転の行動へ入れる。line_mods には複合役の倍率と、ワイルドの共鳴の強化を足す。
## 戻り値は result.resonance（表示と記録用）。
func _judge_resonance(action: SpinAction, line_mods: Array) -> Dictionary:
	var out := ResonanceJudge.evaluate(machine.config, rules, resonance_rules, action.stop_indices, action.wins)
	var percent := {}
	for f: Dictionary in out.formations:
		percent[f.symbol] = f.percent
	out["boost"] = 0
	for i in action.wins.size():
		var w := action.wins[i]
		var m: Dictionary = (line_mods[i] as Dictionary).duplicate()
		if int(percent.get(w.symbol, 100)) != 100:
			m["formation_add"] = int(percent[w.symbol]) - 100
		if _next_role_percent > 0 and not rules.is_bonus(w.symbol):
			m["power_percent"] = int(m.get("power_percent", 100)) * (100 + _next_role_percent) / 100
			out.boost = _next_role_percent
		line_mods[i] = m
	if int(out.boost) > 0:
		_next_role_percent = 0
	for v: Dictionary in out.verticals:
		v["perfect"] = _is_perfect(v.reel)
		v["strength"] = 100 + (resonance_rules.perfect_add_percent if v.perfect else 0) + battle_mods.resonance_power_add \
			+ build.resonance_add(v.reel, action.stop_indices[v.reel], build_rules)
		v["formation"] = int(percent.get(v.symbol, 100))
		_resonance_extras(v, action.stop_indices[v.reel])
	if battle_mods.twin_strike_power > 0 and out.verticals.size() >= 2:
		out.verticals[0]["twin"] = battle_mods.twin_strike_power
	action.formations = out.formations
	action.line_mods = line_mods
	if out.full != &"":
		action.full_board = {"symbol": out.full, "percent": resonance_rules.full_repeat(_full_boards)}
		_full_boards += 1
	else:
		action.resonances = out.verticals
	return out


## 共鳴 1 つに付く、レリック・キャラクター・黄金のコマの効果。戦闘はここで確定した値だけを使う（ほかの端末でも同じ結果になる）。
func _resonance_extras(v: Dictionary, index: int) -> void:
	resonance_perks(v)
	var golden := 0
	for d in [-1, 0, 1]:
		golden += build_rules.golden_gold if build.cell_at(v.reel, index + d).golden else 0
	if golden > 0:
		v["gold"] = golden


## そのうち、止まった位置によらないもの（レリックとキャラクター）。役の一覧（RoleTable）も同じものを使う。
func resonance_perks(v: Dictionary) -> void:
	var chase := battle_mods.bolt_resonance_chase if v.symbol == &"bolt" else 0
	if hero.kit != null and hero.kit.ability != null:
		var a := hero.kit.ability
		chase += a.chase_percent if v.symbol == a.chase_role else 0
		if v.symbol == &"gem" and a.gem_resonance_stacks > 0:
			v["gem"] = a.gem_resonance_stacks
	if chase > 0:
		v["chase"] = chase
	if v.symbol == &"heart" and battle_mods.heart_overflow_block > 0:
		v["overflow"] = battle_mods.heart_overflow_block
	if v.symbol == &"skull" and battle_mods.skull_rage_percent > 0:
		v["rage"] = battle_mods.skull_rage_percent


## 次に成立する通常役の威力の増加（ワイルドの共鳴。%）。
func next_role_percent() -> int:
	return _next_role_percent


## 次の FULL BOARD の強さ（%。同じ戦闘で繰り返すと弱まる）。
func next_full_percent() -> int:
	return resonance_rules.full_repeat(_full_boards)


## 縦役のうち、戦闘の外に効くもの（この回転の攻撃力・次の役の強化・魔力）。戻り値は得た魔力。
func _resonance_gains(action: SpinAction) -> int:
	var mana := 0
	var perfect_add := hero.kit.ability.perfect_resonance_mana if hero.kit != null and hero.kit.ability != null else 0
	if battle_mods.cross_mana > 0 and action.formations.any(func(f: Dictionary) -> bool: return f.id == &"cross"):
		mana += battle_mods.cross_mana
	for r: Dictionary in action.resonances:
		var e := resonance_rules.effect_of(r.symbol)
		if e == null:
			continue
		var strength := int(r.strength)
		action.attack_percent = action.attack_percent * (100 + e.spin_attack_percent * strength / 100) / 100
		_next_role_percent = maxi(_next_role_percent, e.next_role_percent * strength / 100)
		mana += e.mana + (resonance_rules.perfect_mana + perfect_add if r.perfect else 0)
	mana = mini(mana, resonance_rules.mana_turn_cap - _resonance_mana)
	if not action.full_board.is_empty():
		var e := resonance_rules.effect_of(action.full_board.symbol)
		mana += e.full_mana * int(action.full_board.percent) / 100 if e != null else 0
	# RUSH と運命解放の回転では魔力を得ない（魔力が魔力を呼ぶ循環を防ぐ。固有能力と同じ）
	if _rush_spin or _joint_spin or _released_spin:
		return 0
	_resonance_mana += mini(mana, resonance_rules.mana_turn_cap - _resonance_mana)
	return gauge.gain(mana + hero.resonance_mana(action.resonances))


## 赤 7 の共鳴: RUSH 中ならストック、通常時なら次の突入に付ける。突入そのものは起こさない。1 戦闘の合計に上限がある。
func _resonance_rush(action: SpinAction, rush_events: Array[Dictionary]) -> Array[Dictionary]:
	var got := 0
	for r: Dictionary in action.resonances:
		var e := resonance_rules.effect_of(r.symbol)
		got += e.rush_stock if e != null else 0
	got = mini(got, resonance_rules.rush_stock_battle_cap - _resonance_stock)
	_resonance_stock += got
	var entered := rush_events.any(func(x: Dictionary) -> bool: return x.type == &"rush_enter")
	if rush.mode() == RushState.Mode.RUSH:
		if entered:
			got += _entry_stock
			_entry_stock = 0
		return rush.grant_stock(got, &"resonance")
	_entry_stock += got
	return []


## 第 2 停止: リーチなら ASSIST_SLOW（ゲーム効果）と運命干渉（見せ方）を決める。
func _on_second_stop(reel: int) -> void:
	var stopped := {}
	var remaining := -1
	for i in SlotMachine.REEL_COUNT:
		if machine.reels[i].state == ReelModel.State.STOPPED:
			stopped[i] = machine.reels[i].stopped_index()
		elif machine.reels[i].state == ReelModel.State.RUNNING:
			remaining = i
	if remaining < 0 or stopped.size() != SlotMachine.REEL_COUNT - 1:
		return   # 最後のリールもすでに止める操作を受け付けている
	var syms := FateLogic.reach_symbols(machine.config, rules, stopped)
	var t := machine.reels[reel].stop_time()
	# ASSIST_SLOW: リーチの有無だけを見る（フラグは見ない。減速が成立のヒントにならないように）
	var pct := 100
	var level: StringName = &""
	var source: StringName = &""
	if not syms.is_empty():
		var bp := time_rules.assist_on_reach_bp + time_mods.assist_bp
		if bp > 0 and rng.effect.randi_range(0, 9999) < bp:
			level = time_mods.assist_level if time_mods.assist_level != &"" else time_rules.assist_on_reach_level
			pct = time_rules.level_percent(level)
			source = &"assist"
		for rs in time_mods.reach_slows:
			if syms.has(rs.symbol) and rng.effect.randi_range(0, 9999) < int(rs.bp):
				var p2 := time_rules.level_percent(rs.level)
				if p2 < pct:
					pct = p2
					level = rs.level
					source = rs.source
	var slow_to := pct * time_mods.base_speed_percent / 100
	# 運命解放中は、いまより遅くなるときだけ変える（重ねがけせず、強い減速だけを使う）
	if pct < 100 and (not _released_spin or slow_to < machine.reel_speed_percent(remaining)) \
			and machine.set_reel_speed_percent(remaining, t, slow_to):
		_slowed[remaining] = machine.reel_speed_percent(remaining)
		assist_slow.emit({"reels": PackedInt32Array([remaining]), "percent": _slowed[remaining], "level": level,
			"trigger": &"reach", "source": source})
	# 運命干渉（告知用の乱数だけ）
	if _divine:
		return
	var forced: StringName = _debug_take(&"fate")
	if forced != &"":
		_fate = {"tier": forced, "symbol": bonus_flag if bonus_flag != &"" else rules.jackpot_symbol,
			"cue": (omen.config.tier_cues.get(forced, [forced]) as Array)[0], "kind": &"fate", "debug": true}
	else:
		_fate = omen.plan_fate(bonus_flag, _omen_ok, syms, _spin_ppm, announcer.config.mode, rng.announce)
	if not _fate.is_empty():
		_fate["reel"] = remaining
		# リーチのライン（最後のリールでどの段に絵柄を止めればよいか。表示側が狙う段を示すのに使う）
		_fate["line"] = -1
		_fate["row"] = 0
		for rc in FateLogic.reaches(machine.config, rules, stopped):
			if rc.symbol == _fate.symbol:
				_fate["line"] = rc.line
				_fate["row"] = (machine.config.paylines[rc.line] as Payline).rows[remaining]
				break
		_fate["assist_percent"] = machine.reel_speed_percent(remaining) * 100 / maxi(time_mods.base_speed_percent, 1)
		fate_intervention.emit(_fate)


func _on_all_stopped(stop_indices: PackedInt32Array) -> void:
	_set_phase(Phase.RESULT_RESOLVING)
	var config := machine.config
	var indices := stop_indices
	var judge_mods := battle_mods.judge_mods()
	var wins := LineJudge.evaluate_with(config, rules, indices, judge_mods)
	# 運命逆転: フラグを持っていてリーチだったのに外した → ゲーム効果で許されていれば最後のリールを揃う位置へ戻す
	var reversal := _try_reversal(indices, wins)
	if not reversal.is_empty():
		indices = machine.result_indices()
		wins = LineJudge.evaluate_with(config, rules, indices, judge_mods)
	# 代替処理: 内部成立していないボーナスが揃っていたら（蹴飛ばし不能な配列）、その役を無効にする
	var voided: Array[Dictionary] = []
	var kept: Array[Dictionary] = []
	for w in wins:
		if rules.is_bonus(w.symbol) and w.symbol != bonus_flag:
			voided.append(w)
		else:
			kept.append(w)
	wins = kept
	# 目押しの集計: 通常役 = 3 リールの効果の平均、ボーナス = 最も悪い判定
	var effect_sum := 0
	var worst := 0
	var bonus_worst := 0   # ボーナスの報酬の判定（止まった絵柄との距離。これまでどおり）
	var own := true
	var grades := []
	for r in indices.size():
		var a: Dictionary = _aims.get(r, {"grade": rules.aim_window_mk.size()})
		effect_sum += battle_mods.aim_effect(rules, a.grade)
		worst = maxi(worst, a.grade)
		bonus_worst = maxi(bonus_worst, int(a.get("stop_grade", a.grade)))
		grades.append(a.grade)
		own = own and bool(a.get("manual", false))
	# 視覚干渉は、そのリールを正確に止めた回転で解ける（敵への反動はターンの終わりに反映する）
	if not battle.reel_haste.is_empty() and int((_aims.get(int(battle.reel_haste.reel), {"grade": 9}) as Dictionary).grade) <= 1:
		_haste_cleared = true
	var grade_percent := effect_sum / maxi(indices.size(), 1)
	# ボーナスの発動
	var bonus: StringName = &""
	for w in wins:
		if w.symbol == bonus_flag and bonus_flag != &"":
			bonus = bonus_flag
	var auto := false
	if bonus == &"" and bonus_flag != &"" and not ReelValidator.formable(config, bonus_flag):
		# 代替処理: 物理的に揃えられない配列なのにフラグがある → 全停止で自動発動（判定は GOOD 扱い）
		bonus = bonus_flag
		bonus_worst = mini(bonus_worst, 2)
		auto = true
	if bonus != &"":
		bonus_flag = &""
		announcer.on_flag_cleared()
		if lot_mods.after_bonus_spins > 0:
			after_bonus_left = lot_mods.after_bonus_spins
	var bolt_count := 0
	for r in indices.size():
		for row in [-1, 0, 1]:
			if config.strips[r].symbol_at(indices[r] - row) == &"bolt":
				bolt_count += 1
	var mults := PackedInt32Array()
	for line in config.paylines:
		mults.append(line.multiplier)
	var bonus_line := config.line_bonus(LineJudge.bonus_lines(wins, rules))
	var result := {
		"wins": wins,
		"grade_percent": grade_percent,
		"grade_name": rules.aim_grade_name(worst) if not wins.is_empty() else "",
		"reel_grades": grades,
		"line_bonus": bonus_line,
		"jackpot": bonus == rules.jackpot_symbol,
		"bonus": bonus,
		"bonus_auto": auto,
		"bonus_grade": bonus_worst if bonus != &"" else -1,
		"bonus_grade_name": rules.aim_grade_name(bonus_worst) if bonus != &"" else "",
		"voided": voided,
		"player_events": [] as Array[Dictionary],
		"enemy_events": [] as Array[Dictionary],
		"spin_mode": _spin_mode,
		"attack_percent": _spin_attack,
		"rush_events": [] as Array[Dictionary],
		"enemy_acted": false,
		"omens": _omens.duplicate(),
		"fate": _fate.duplicate(),
		"assist": _slowed.duplicate(),
		"reversal": reversal,
		"divine": _divine,
		"turn": battle.turn,
		"spins_left": spins_left,
		"rush_spin": _rush_spin,
		"joint_spin": _joint_spin,
		"guard_spin": _guard_this_spin,
		"released": _released_spin,
		"all_perfect": grades.count(0) == SlotMachine.REEL_COUNT,
	}
	# 特殊絵柄・強化・エンチャント: ラインごとの威力と、コマごとの発動
	var cell_info := _cell_effects(wins, indices)
	result["line_cells"] = cell_info.line_cells
	# 斜めのライン（段がそろっていないライン）の倍率（レリック）
	if battle_mods.diagonal_line_percent != 100:
		for wi in wins.size():
			var pl: Payline = config.paylines[wins[wi].line]
			if pl.rows.size() > 0 and pl.rows.count(pl.rows[0]) != pl.rows.size():
				var lm: Dictionary = (cell_info.line_mods[wi] as Dictionary).duplicate()
				lm["power_percent"] = int(lm.get("power_percent", 100)) * battle_mods.diagonal_line_percent / 100
				cell_info.line_mods[wi] = lm
	var attack := (_spin_attack + battle_mods.attack_bonus_percent) * (rules.guard_spin_attack_percent if _guard_this_spin else 100) / 100
	if bonus == &"" and lot_mods.normal_power_percent != 100:
		attack = attack * lot_mods.normal_power_percent / 100
	if bonus != &"" and lot_mods.after_bonus_free_spin_bp > 0 and rng.effect.randi_range(0, 9999) < lot_mods.after_bonus_free_spin_bp:
		free_spins += 1
		result.player_events.append({"type": &"free_spin", "amount": 1, "source": &"chain_board"})
	var snipe := _snipe(wins, bonus) if own else {}
	result["snipe"] = snipe
	# キャラクターの固有能力。RUSH の回転と運命解放中の回転では働かない
	var skilled: bool = result.all_perfect and own and _spin_target != &""
	var ability := {}
	var bonus_spin := _rush_spin or _joint_spin   # 固有能力の段階・魔力・シリーズの決まりは、通常の回転でだけ働く
	if not bonus_spin and battle.outcome == Battle.Outcome.ONGOING:
		var roles := []
		for w in wins:
			if not roles.has(w.symbol):
				roles.append(w.symbol)
		if snipe.get("full", false):
			roles.append(snipe.symbol)
		var pct := hero.advance_chain(roles, skilled)
		attack = attack * (100 + pct) / 100
		var creed := hero.creed_percent(roles, _guard_this_spin, battle.player_hp, battle.player_max_hp)
		attack = attack * (100 + creed) / 100
		var was_ready := gauge.is_ready()
		var got := 0 if _released_spin else gauge.gain(hero.mana_for(roles, skilled))
		if pct > 0 or got > 0 or creed > 0:
			ability = {"creed": creed, "chain": hero.chain_stage, "percent": pct, "mana": got, "roles": roles, "became_ready": not was_ready and gauge.is_ready()}
	result["ability"] = ability
	result["pity_hit"] = _pity_hit
	_pity_hit = false
	result.attack_percent = attack
	# この回転で確定した行動。通常の回転は貯めておき、ターンの終わりにまとめて反映する。RUSH の回転はその場で反映する
	var action := SpinAction.new()
	action.flag = _flag_at_lever
	action.rush = bonus_spin
	action.joint = _joint_spin
	action.bonus = bonus
	action.stop_indices = indices
	action.grades = grades
	action.grade_name = result.grade_name
	action.wins = wins
	action.grade_percent = grade_percent
	action.line_bonus = bonus_line
	action.line_multipliers = mults
	action.bolt_count = bolt_count
	action.snipe = snipe
	action.attack_percent = attack
	action.chain_stage = int(ability.get("chain", 0))
	result["resonance"] = _judge_resonance(action, cell_info.line_mods)
	if not action.formations.is_empty() and not bonus_spin and battle.outcome == Battle.Outcome.ONGOING:
		action.attack_percent = action.attack_percent * (100 + hero.advance_formation(action.formations)) / 100
		action.chain_stage = hero.chain_stage
		if battle_mods.formation_free_spin and not _formation_spin_used:
			_formation_spin_used = true
			free_spins += 1
			result.player_events.append({"type": &"free_spin", "amount": 1, "source": &"fate_gear"})
	result.resonance["mana"] = _resonance_gains(action) if battle.outcome == Battle.Outcome.ONGOING else 0
	result.attack_percent = action.attack_percent
	if _released_spin:
		var gr := gauge.rules
		action.release_effect = {"attack": gr.attack_percent, "guard": gr.guard_percent, "heal": gr.heal_percent, "add": gr.combine == &"add"}
	action.guard_spin = _guard_this_spin
	action.guard_block = rules.guard_spin_block + battle_mods.guard_block_add if _guard_this_spin else 0
	action.triggers = _triggers(cell_info, wins)
	action.heal_to_block_percent = synergy_mods.heal_to_block_percent
	action.heal_to_block_id = _synergy_with(&"heal_to_block_percent") if synergy_mods.heal_to_block_percent > 0 else &""
	if not bonus_spin and battle.outcome == Battle.Outcome.ONGOING:
		_play_spin(wins, action, result)
	if battle.outcome == Battle.Outcome.ONGOING:
		_play_art(action, grades.count(0) if own else 0, bonus_spin)
	result["action"] = action
	result["stocked"] = not _rush_spin or defers_rush
	if battle.outcome == Battle.Outcome.ONGOING:
		action.follows = _roll_follows(wins)
		action.slow_hits = _slow_success_hits()
		battle.spin_count += 1
		if _rush_spin and not defers_rush:
			result.player_events.append_array(BattleResolver.resolve_now(battle, action))
			_log_events(result.player_events)
			if battle.outcome == Battle.Outcome.WIN:
				# RUSH で倒し切った: 使わなかった役から、ランに残る効果だけを受け取る
				for a in stock.actions:
					_log_events(BattleResolver.salvage(battle, a))
				stock.clear()
		else:
			stock.add(action)
			result.player_events.append_array(stock.preview_action(battle, action))
		# RUSH の進行（突入・継続・ストック・昇格）
		result.rush_events = _advance_rush(wins, bonus, bonus_worst, result.player_events)
		result.rush_events.append_array(_resonance_rush(action, result.rush_events))
		if not _rush_spin and rush.is_active() and not defers_rush:
			_log_events(stock.commit_support(battle))
	if battle.outcome != Battle.Outcome.ONGOING and rush.is_active() and rush_rules.end_rush_on_battle_end:
		result.rush_events.append_array(rush.force_end(&"battle_end"))
	result["rush"] = rush.hud_snapshot()
	_log_spin(result)
	_emit_rush(result.rush_events)
	_fire_announce(&"all_stop")
	var mana := gauge.on_spin_end(skilled, _released_spin)
	result["mana"] = mana
	_prepare_next_spin()
	if not reversal.is_empty():
		fate_reversal.emit(reversal)
	mana_changed.emit(gauge.snapshot())
	if int(mana.gained) > 0 or mana.became_ready:
		mana_gained.emit(mana)
	if not ability.is_empty():
		ability_triggered.emit(ability)
	if stock.pending != null:
		stock.pending = _ultimate_action()   # 連撃の段階で技の回数が変わる
	character_changed.emit(character_snapshot())
	if mana.release_ended:
		release_ended.emit()
	_set_phase(Phase.SPIN_RESULT)
	stock_changed.emit()
	turn_resolved.emit(result)
	if auto_advance:
		finish_player_presentation()


## 回し方（剣気・詠唱・弾倉）を 1 回転ぶん進め、出た技を行動へ入れる。
func _play_art(action: SpinAction, perfect: int, bonus_spin: bool) -> void:
	var list := hero.art.on_spin(action.roles(), perfect, spins_left <= 0 and free_spins <= 0, bonus_spin)
	for s in list:
		s["attack"] = 100 + battle_mods.attack_bonus_percent
	action.skills = list


func _log_spin(result: Dictionary) -> void:
	var L := battle_log
	L["spins"] = int(L.get("spins", 0)) + 1
	if result.guard_spin:
		L["guard_spins"] = int(L.get("guard_spins", 0)) + 1
	if result.bonus != &"":
		L["bonuses"] = int(L.get("bonuses", 0)) + 1
	for v: Dictionary in result.resonance.verticals:
		L["resonances"] = int(L.get("resonances", 0)) + 1
		if v.perfect:
			L["perfect_resonances"] = int(L.get("perfect_resonances", 0)) + 1
	for f: Dictionary in result.resonance.formations:
		var key := "form_" + String(f.id)
		L[key] = int(L.get(key, 0)) + 1
	for g: int in result.reel_grades:
		if g == 0:
			L["perfects"] = int(L.get("perfects", 0)) + 1
	if result.spin_mode != RushState.Mode.NONE or rush.is_active():
		L["max_chain"] = maxi(int(L.get("max_chain", 0)), rush.state.chain)


## 戦闘へ反映した出来事を、戦闘の記録とランに残る値（最大 HP）へ足す。
func _log_events(events: Array) -> void:
	var L := battle_log
	for e: Dictionary in events:
		if int(e.get("member", 0)) != battle.member:
			continue   # 仲間のぶん
		match e.type:
			&"max_hp_gain":
				run_max_hp_bonus += int(e.amount)
			&"damage_enemy":
				L["dealt"] = int(L.get("dealt", 0)) + int(e.amount)
				L["max_hit"] = maxi(int(L.get("max_hit", 0)), int(e.amount))
			&"heal":
				L["healed"] = int(L.get("healed", 0)) + int(e.amount)
			&"gold_bonus":
				L["gold_percent"] = int(L.get("gold_percent", 0)) + int(e.percent)
			&"damage_player":
				L["taken"] = int(L.get("taken", 0)) + int(e.amount)


## 成立ラインごとのコマと効果。{ line_cells: [[instance_id ×3]], line_mods: [{power_percent, hits}], effects: {id: effect}, symbols: {id: 役} }
func _cell_effects(wins: Array[Dictionary], indices: PackedInt32Array) -> Dictionary:
	var line_cells := []
	var line_mods := []
	var effects := {}
	var symbols := {}
	for w in wins:
		var line: Payline = machine.config.paylines[w.line]
		var ids := []
		var effs := []
		for r in indices.size():
			var cell := build.cell_at(r, indices[r] - line.rows[r])
			ids.append(cell.instance_id)
			if not effects.has(cell.instance_id):
				effects[cell.instance_id] = SymbolEffects.cell_effect(cell, catalog, build_rules.upgrade_power_percent)
				symbols[cell.instance_id] = w.symbol
			effs.append(effects[cell.instance_id])
		line_cells.append(ids)
		line_mods.append(SymbolEffects.line_mods(effs))
	return {"line_cells": line_cells, "line_mods": line_mods, "effects": effects, "symbols": symbols}


## 狙い撃ち: 刻印した絵柄を PERFECT で止めたのに、その役が揃わなかった回転の効果（SpinAction.snipe）。無ければ {}。
## 止まった盤面・滑り・抽選には関わらない。威力は、狙って押したコマ（進化・強化を含む）から決まる。
func _snipe(wins: Array[Dictionary], bonus: StringName) -> Dictionary:
	var sym := _spin_target
	if sym == &"" or bonus != &"" or rules.is_bonus(sym) or not SpinAction.ROLES.has(sym) \
			or wins.any(func(w: Dictionary) -> bool: return w.symbol == sym):
		return {}
	var perfect := 0
	var effs := []
	for r in SlotMachine.REEL_COUNT:
		var a: Dictionary = _aims.get(r, {})
		if a.get("aim_symbol", &"") != sym:
			return {}   # その絵柄が無いリールがある
		if int(a.grade) == 0:
			perfect += 1
			effs.append(SymbolEffects.cell_effect(build.cell_at(r, int(a.aimed_index)), catalog, build_rules.upgrade_power_percent))
	var percent := rules.snipe_percent[mini(perfect, rules.snipe_percent.size() - 1)]
	var full := perfect == SlotMachine.REEL_COUNT
	if percent <= 0 or (sym == &"gem" and not full):   # 宝石は段階なので、半分にはできない
		return {}
	var mods := SymbolEffects.line_mods(effs)
	return {"symbol": sym, "percent": percent, "full": full, "perfect": perfect, "multiplier": machine.config.paylines[0].multiplier,
		"mods": {"power_percent": int(mods.get("power_percent", 100)), "hits": int(mods.get("hits", 1))}}


## 発動系の効果（コマごと 1 回）。lines はそのコマを含む wins の番号（与ダメージは反映するときに数える）。
func _triggers(info: Dictionary, wins: Array[Dictionary]) -> Array:
	var out := []
	var ids: Array = info.effects.keys()
	ids.sort()
	for id in ids:
		var eff: Dictionary = info.effects[id]
		var has_trigger := false
		for k in SymbolEffects.TRIGGER_KEYS:
			has_trigger = has_trigger or eff.has(k)
		if not has_trigger:
			continue
		var lines := []
		for wi in wins.size():
			if (info.line_cells[wi] as Array).has(id):
				lines.append(wi)
		out.append({"cell": id, "effect": eff, "symbol": info.symbols[id], "lines": lines})
	return out


## ボーナスを揃えた回転の目押しの恩恵。PERFECT = 昇格抽選＋ストック、GREAT = ストック、GOOD・MISS = なし。
## 揃ったこと自体の基本報酬（突入・ストック・昇格）は判定にかかわらず保証する。
func _aim_reward(bonus: StringName, grade: int) -> Dictionary:
	if bonus == &"":
		return {}
	var lr := lottery.rules
	match grade:
		0:
			return {"stock": lr.perfect_stock, "promote_bp": lr.perfect_promote_bp}
		1:
			return {"stock": lr.great_stock}
	return {}


func _advance_rush(wins: Array[Dictionary], bonus: StringName, grade: int, player_events: Array[Dictionary]) -> Array[Dictionary]:
	# ボーナスは 1 回転に 1 回だけ発動として数える（複数ラインに揃っても 1 つ）。通常役はラインごと。
	var symbols: Array[StringName] = []
	for w in wins:
		if not rules.is_bonus(w.symbol):
			symbols.append(w.symbol)
	if bonus != &"":
		symbols.append(bonus)
	var extra := _aim_reward(bonus, grade)
	if _spin_mode == RushState.Mode.NONE:
		var entry := rush.entry_rank_for(symbols)
		if entry < 0 and _divine and battle.outcome == Battle.Outcome.ONGOING:
			rush_phase.begin([0])
			return rush.enter(time_rules.divine_rank, &"divine")
		if entry < 0 or battle.outcome != Battle.Outcome.ONGOING:
			return []
		rush_phase.begin([0])
		var events := rush.enter(entry, &"symbol")
		events.append_array(rush.apply_aim_reward(extra, rng.game))
		return events
	var dealt := 0
	for e in player_events:
		if e.type == &"damage_enemy":
			dealt += int(e.amount)
	rush_phase.record_spin(0)
	return rush.on_spin_end(symbols, dealt, rng.game, extra)


func _fire_announce(timing: StringName) -> void:
	for c in _plan:
		if c.timing == timing:
			announce_cue.emit(c)


func _emit_rush(events: Array[Dictionary]) -> void:
	for e in events:
		rush_event.emit(e)
	if not events.is_empty():
		rush_changed.emit(rush.hud_snapshot())


## 予告（レバーで決める段階）と未来視の瞳。告知用の乱数だけを使う。
func _plan_omens() -> void:
	var mode := announcer.config.mode
	var forced: StringName = _debug_take(&"omen")
	var cues: Array[Dictionary] = []
	if forced != &"":
		var list: Array = omen.config.tier_cues.get(forced, [forced])
		cues.append({"timing": &"lever", "tier": forced, "cue": list[0], "kind": &"omen", "debug": true})
	else:
		cues = omen.plan_lever(bonus_flag, _omen_ok, _spin_ppm, mode, rng.announce)
	for c in cues:
		_omens.append(c.tier)
		_plan.append(c)
	if _debug_take(&"premium"):
		_plan.append({"timing": &"lever", "cue": announcer.config.premium_cues[0], "kind": &"confirm", "debug": true})
	if bonus_flag != &"" and time_mods.foresight_bp > 0 and rng.announce.randi_range(0, 9999) < time_mods.foresight_bp:
		_plan.append({"timing": &"reel_start", "cue": &"foresight_glow", "kind": &"foresight", "symbol": bonus_flag})


## 次の回転のリール速度を決める（ASSIST_SLOW の「狙え！」と継続、時間系の代償、デバッグ）。全停止と戦闘開始で呼ぶ。
func _prepare_next_spin() -> void:
	var pct := 100
	_assist_next = {}
	if bonus_flag == &"":
		_assist_spins_left = 0
	var forced := int(debug.get("assist_percent", 0)) if debug_enabled else 0
	if forced > 0:
		pct = forced
		_assist_next = {"percent": pct, "level": &"debug", "trigger": &"debug", "source": &"debug"}
	elif _assist_spins_left > 0:
		_assist_spins_left -= 1
		var level := time_mods.assist_level if time_mods.assist_level != &"" else time_rules.assist_on_prompt_level
		pct = time_rules.level_percent(level)
		_assist_next = {"percent": pct, "level": level, "trigger": &"prompt", "source": &"assist"}
	elif bonus_flag != &"":
		var bp := time_rules.assist_on_prompt_bp + time_mods.assist_bp
		if bp > 0 and rng.effect.randi_range(0, 9999) < bp:
			var level := time_mods.assist_level if time_mods.assist_level != &"" else time_rules.assist_on_prompt_level
			pct = time_rules.level_percent(level)
			_assist_spins_left = maxi(time_rules.assist_duration_spins + time_mods.assist_extra_spins - 1, 0)
			_assist_next = {"percent": pct, "level": level, "trigger": &"prompt", "source": &"assist"}
	var total := pct * time_mods.base_speed_percent / 100
	machine.next_speed_percent = PackedInt32Array([total, total, total])
	_apply_release_speed()
	_apply_haste()


## 敵の視覚干渉: 予告したリール 1 本だけを速くする。通常の回転だけで、RUSH の回転・減速の効果中・運命解放中には掛けない。
## そのリールを GREAT 以上で止めると、次の回転から元の速さに戻る。
func _apply_haste() -> void:
	if battle == null or battle.reel_haste.is_empty() or _haste_cleared or rush.is_active() or gauge.is_active() or not _assist_next.is_empty():
		return
	var speeds := machine.next_speed_percent
	speeds[int(battle.reel_haste.reel)] = time_mods.base_speed_percent * (100 + int(battle.reel_haste.percent)) / 100
	machine.next_speed_percent = speeds


## 狙う敵を替える（レバーを引ける間だけ。貯めた攻撃は、ターンの終わりに狙っている敵へ向かう）。
func set_target(i: int) -> bool:
	if phase != Phase.PLAYER_READY or not battle.set_target(i):
		return false
	stock_changed.emit()
	return true


## 運命逆転を試す。起きたら最後のリールの停止位置を変えて情報を返す。起きなければ {}。
func _try_reversal(indices: PackedInt32Array, wins: Array[Dictionary]) -> Dictionary:
	if bonus_flag == &"" or battle.outcome != Battle.Outcome.ONGOING:
		return {}
	for w in wins:
		if w.symbol == bonus_flag:
			return {}
	var order := machine.stop_order()
	if order.is_empty():
		return {}
	var reel: int = order.back()
	var to := FateLogic.reversal_index(machine.config, rules, indices, reel, bonus_flag, time_rules.reversal_max_koma)
	if to < 0:
		return {}
	var forced: Variant = _debug_take(&"reversal")
	var source: StringName = &""
	if forced != null and not (forced is bool and forced == false) and str(forced) != "":
		source = &"debug"
	elif _reversal_left > 0 and time_mods.reversal_bp > 0:
		if rng.effect.randi_range(0, 9999) < time_mods.reversal_bp:
			source = &"relic"
			_reversal_left -= 1
	elif time_rules.reversal_base_bp > 0 and rng.effect.randi_range(0, 9999) < time_rules.reversal_base_bp:
		source = &"base"
	if source == &"":
		return {}
	var pats := time_rules.reversal_patterns
	var pattern: StringName = forced if forced is StringName and forced != &"" else (pats[rng.fx.randi_range(0, pats.size() - 1)] if not pats.is_empty() else &"reverse_spin")
	var from := indices[reel]
	machine.reels[reel].set_rest_index(to)
	# ボーナスの報酬の判定は逆転後の停止位置で付け直す（逆転は目押しの成功にはならない）。目押しの評価は入力時のまま
	if _aims.has(reel):
		var d := _stop_distance(reel, to, int(_aims[reel].press_pos_mk))
		_aims[reel]["stop_distance_mk"] = d
		_aims[reel]["stop_grade"] = rules.aim_grade(d)
	return {"pattern": pattern, "reel": reel, "from_index": from, "to_index": to, "symbol": bonus_flag, "source": source}


## 減速中のリールを PERFECT・GREAT で止めたときの効果（因果の魔導基板・時空シリーズ 3 部位）。
func _slow_success_hits() -> Array:
	var out := []
	for r: int in _slowed:
		var a: Dictionary = _aims.get(r, {})
		if a.is_empty() or int(a.grade) > 1:
			continue
		if time_mods.slow_success_damage > 0 or time_mods.slow_success_mana > 0:
			out.append({"reel": r, "damage": time_mods.slow_success_damage, "mana": time_mods.slow_success_mana})
	return out


## デバッグ指定を 1 回だけ取り出す（debug_enabled でなければ常に空）。
func _debug_take(key: StringName) -> Variant:
	if not debug_enabled or not debug.has(key):
		return &"" if key != &"divine" and key != &"premium" else false
	var v: Variant = debug[key]
	debug.erase(key)
	return v
