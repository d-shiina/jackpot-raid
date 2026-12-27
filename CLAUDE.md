# Slot the Spire Ⅱ — 開発ガイド（Claude / 開発者向け）

パチスロ×ローグライクデッキ構築のインディーゲーム（仮題）。Godot 4.8 / GDScript / 3D＋2D ハイブリッド（筐体・リールは 3D、UI は 2D）。
このファイルはセッションをまたいで開発を続けるための入口。作業前に必ず
`docs/PROGRESS.md`（いまどこまで出来ているか）と `docs/DECISIONS.md`（なぜそうしたか）を読むこと。

## 現在地

- **戦闘は 1 ターン 3 スピンを貯め、全画面の 3D 戦闘でまとめて反映する（D-047、`docs/BATTLE_PHASE.md`）。** `SlotGame.Phase` で進行を管理し、表示側が `finish_player_presentation()` / `finish_player_battle()` / `finish_enemy_turn()` で「見せ終わった」を知らせて進む。
  結果は `TurnActionBuffer`（`src/core/battle_turn/`）、見せ方は `BattlePresenter`（`src/ui/battle/`）と `BattleCameraDirector`（`src/view3d/battle/`）、構図・時間・光は `data/battle_stage.tres`、組み合わせは `data/turn_rules.tres`、攻撃ごとの見せ方は `data/attack_presentations.tres`。
- **1戦を通して遊べる試作（抽選・リール制御・5ライン判定・目押し評価・戦闘・勝敗・やり直し）まで実装済み。人間の試遊待ち。**
  人間の指示（2026-12-21「見た目はあとで整えるとして遊べるところまで」）で 1B〜1D の骨組みを先に入れた。数値はすべて暫定（`data/game_rules.tres`）。
- **筐体は「運命機関の祭壇」（D-048、`docs/FATE_ENGINE.md`）。** 画面全体が戦闘を映す液晶（`BattleLcd3D`）で、リールはその窓の奥にある。レバーは「起動核」、残り回転数は「運命の欠片」（`FateEngine3D`、`src/view3d/altar/`）。
  数えるのは `SlotGame` だけで、欠片は写すだけ。モデルは `tools/blender/build_altar.py`、見た目の割り当ては `data/altar_skins.tres`、時間は `data/altar_fx.tres`。内部の部位名 `lever` は変えない。
- 戦闘と筐体の背景は「暗い遺跡の屋内」（D-047。以前は明るい屋外、D-018）。背景・ディーラー・絵柄・質感は受け取った画像（`assets/art/`）。
  以前の筐体（Tripo の石の祠・雷神など）のモデルは `assets/models/` に残してあるが、使っていない。
- 最初の 2D 版は `scenes/main.tscn` と `phase-1a-2d` ブランチ（D-012）。
- **ランとして遊べる（2026-12-22）。** タイトル → マップ → 戦闘 → 報酬（レリック・リール改造）→ ショップ・休憩・出来事 → ボス、を 3 幕。
  ロジックは `RunState`（`src/core/run/`、`docs/RUN_SYSTEM.md`）、画面は `RunOverlay`（`src/ui/run/`）、連戦の遷移は `main_3d.gd`。
  マップは立体の遺跡迷宮（`RunMap3D`）、ショップは行商人（`ShopView3D`）、ほかの画面は左に情景（`Diorama3D`）。以前の画面の枠やボタンは `UiSkin` 経由だが、見た目は新しい部品（`GameTheme`）に統一済み。
  **UI は全面リファクタリング中（2026-12-22 午後の指示、`docs/UI_DESIGN.md`）。** 新しい部品は `src/ui/kit/`、最初の 1 画面は野営地（`CampScreen`）。人間のデザイン確認後にほかの画面へ広げる。
  目標画像は `docs/reference/map_target_2026-12-22.png`・`shop_target_2026-12-22.png`。大きな半透明パネル・文字だけの表示・標準 UI の見た目は使わない（2026-12-22 の指示）。
  敵は固有能力つきの 13 体と以前からの敵、1〜3 体の編成（`docs/ENEMIES.md`、固有能力つきの 13 体は専用の 3D モデルで、以前からの敵は石の番人の色違い）。セーブは戦闘の外で自動（`user://run_save.dat`）。設定メニュー（`PauseMenu`）は画面の「メニュー」ボタンか Esc。**Esc は、まず開いているものを 1 つ閉じ、閉じるものがないときだけメニューを開く（D-083）。**新しい画面や窓は Esc で閉じられるようにする。
  `main_3d.gd` の `run_enabled = false` で 1 戦だけのモード（自動テスト用）。
- **オンライン協力（D-054、`docs/MULTIPLAYER.md` 0.5 章）。** 部屋は `NetSession`、ゲーム本体とのつなぎは `OnlineRun`（`src/net/`）、戦闘は `NetParty`（`src/core/party/`）、画面は `src/ui/online/`。
  抽選は回した本人の端末、戦闘は全員の行動がそろってから席の順に同じ計算。`Battle` や敵の計算を変えたら `test_net_party` を必ず通す（端末ごとに結果が違うと壊れる。乱数は `RunState._world_rng` か敵の系列だけ）。送る中身を変えたら `NetSession.PROTOCOL` を増やす。
  中継サーバー（`server/relay/`、Cloudflare）は公開済み。離れた 2 台では未確認。
- **試練と工房のマス（D-098、`docs/RUN_SYSTEM.md` の末尾）。** 試練は `TrialScreen`（`src/ui/run/`）で 3 回転し、止めた評価の点数（`RunRules.trial_points`、PERFECT 2・GREAT と GOOD 1、D-110）と、狙った絵柄がそろった回転の 3 点（`RunRules.trial_line_points`、D-130）の合計の報酬（`RunRules.trial_tiers`）を `RunState.record_trial_spin()` が渡す。工房は `RunState.workshop()`。`RunState.Screen` はセーブに番号で残るので、足すときは末尾へ。確認は `tests/trial_look.tscn`。
- **賭け札・深度・懸ける札と作戦札・ボスの候補と予兆（D-093〜D-097、`docs/RUN_SYSTEM.md` の末尾）。** 計算は `RunState`（値は `RunRules`）、画面は `WagerPanel`（戦闘、B）・`DepthPicker`（主人公の選択とロビー）・`BossOmen`（マップの右上）。
  幕のボスは 2 体の候補からランの始めに決まる（`RunState.boss_id`、`data/encounters.tres`）。借り物のモデルに付ける飾りは `BossRegalia3D`。覚醒の条件は `EquipmentRules.awaken_level`（全 5 部位 +1）。
- **マスの配分と出来事（D-086、`docs/RUN_SYSTEM.md` の末尾）。** 配分は `RunRules.node_weights` と `max_streak`（戦闘は続けて 2 回まで）。出来事 20 種の文と数値は `tools/data/gen_events.py` の表から生成。続きの場面は `next` と `page`。
- **1・2 幕の主を倒したあとは大宝物庫（最後の幕は報酬なしで踏破の記録へ、D-129）（D-092、`docs/RUN_SYSTEM.md` の末尾）。** `TreasureHall3D` と `ChestSpot`（`src/ui/run/`）。報酬 1 つにつき宝箱 1 つを並べるだけで、中身と受け取りは `RunState.rewards()` / `take_reward()` のまま。報酬の種類を足したら `TreasureHall3D.KINDS` に箱の名前と色を足す（無ければ既定の箱）。確認は `tests/treasure_hall_check.tscn`。
- **マップの見渡しと書き込み（D-073、`docs/RUN_SYSTEM.md` の末尾）。** 線は `MapSketch`（`RunState.sketch`）、重ねて描くのは `MapInk`（`src/ui/run/`）。結果には関わらない。オンラインの行き先は多数決で、同票は自分で手を選ぶじゃんけん（`NetSession.duel`、画面は `RouteDuel`）。
- **協力（仲間 3 人はコンピューター、D-051、`docs/MULTIPLAYER.md` 0 章）。** こちらは通信なし。計算は `Party`・`PartyAlly`（`src/core/party/`）、画面は `PartyPanel`・`PartyStage`（`src/ui/battle/`）、値は `tools/data/gen_party.py` の表から生成。
  仲間のスピンはターンの始めに決まり、画面は時刻表に合わせて見せるだけ。自分のスピンのあとは `Phase.PARTY_WAIT` で待ち、表示側が `finish_party_wait()` を呼ぶ。
- **主人公と敵の質感は `FigureLook`（`src/view3d/figure_look.gd`、`shaders/figure.gdshader`、D-085）。** GLB の標準の材質を、フィギュアのようなやわらかい陰と控えめなつやへ置き換える（モデルのファイルは変えない）。主役の光はシェーダーの中の撮影用の灯りで、場面を暗くするときは `FigureLook.set_studio()` も下げる。確認は `tests/surface_look.tscn`（末尾に plain で元の材質）。
- **敵の質感は `FigureLook.make_paint`（`shaders/af_figure.gdshader`、D-101）。** 主人公（`hero_light.gdshaderinc`）と灯り・陰の境目・縁の光をそろえてある。片方だけ変えない。
- **主人公 2 人は部品に分かれたモデル（D-088、D-100）。** 材質と部品の出し入れは `HeroLook`（`src/view3d/hero_look.gd`、`shaders/hero_*.gdshader`）、肩・指・裾の骨は `HeroRig3D` が動かす。部品名は scarf・top・belt・arms・legs・boots・pack（少女は hat・cape・book・tie など。一覧は `HeroLook.PARTS`）で、`HeroLook.wear(model, 外す部品)`。作り直すスクリプトはブランチ `claude/project-thread-w9mn0q` の `assetforge-ai/character_base/`。`build_character.py` で上書きしない。
- **手に持つ武器は `WeaponLook.spawn(名前)`（`src/view3d/weapon_look.gd`、D-102）。** 指は `HeroRig3D.grasp_rod` が握りに触れるまで曲げるので、武器ごとの指の調整は要らない（握りの半径は約 0.0105 にそろえる）。足すときは `tools/blender/install_weapon.py` を通し、`WeaponLook.REACH`・`WeaponLook.CORE`（体をよけるための形、D-104）と `BattleWarmup.WEAPONS` に 1 行足す。
- **3D の背景と小物は `PropLib`（`src/view3d/prop_lib.gd`、D-045）。** `PropLib.place(親, &"pillar", 位置, 向き, 大きさ)` で置く。形は `assets/models/ruin/<組>.glb`、塗りは `assets/art/ruin/<組>.png`（D-089。`assetforge-ai` ブランチの `engine/` で作り、`export/godot/install_ruin.py` で置く）。部品の一覧は `PropLib.RUIN`、空気（暗めの照明）は `PropLib.gloom()`。
  画面に重ねる 3D は `SceneView3D` を継承する（実際の画素数で描き、輪郭をなめらかにする）。`SubViewportContainer` は使わない。
  メインの 3D は `RenderBudget`（autoload）が 300 万画素までに縮めて描く（目押しの 60fps のため。UI は縮めない）。
  `SceneView3D` が出ている間は、奥の戦闘の 3D と重なったほかの情景を描かない（`SceneView3D._rest_hidden()`）。情景は画面いっぱいで透けないものだけにする。
- **戦闘の VFX を足したら `BattleWarmup`（`src/fx/battle/battle_warmup.gd`）にも 1 行足す。** 起動直後に 1 回ずつ描き、はじめて出す瞬間の引っかかりを防ぐ。粒は `BattleVfx._emit` に種類の名前を渡す（材質を残し、シェーダーの作り直しを防ぐ）。
- **プレイヤーキャラクターは 2 人（D-044）。** `PlayerCharacter3D`（`src/view3d/`、`scenes/characters/player_character.tscn`）に `data/characters/*.tres` を渡す。動きは `play_idle / play_move / play_attack / play_hit / play_victory / play_rush`、装備は `socket(&"hand_r")` などへ付ける。
  マップと野営地に登場。増やすときは Tripo の GLB を `build_character.py` に通し、`CHARACTERS`（関節の位置）・`data/characters/`・`PlayerCharacter3D.ROSTER` に足す。
- **キャラクターは性能が違う（D-056、`docs/CHARACTERS.md`）。** 剣士（HP 60・連撃・天翔斬）と魔法使い（HP 50・魔力共鳴・メテオと星の障壁）。性能は `CharacterKit`（`tools/data/gen_characters.py` の表から生成）、状態は `CharacterState`（`src/core/character/`）、選ぶ画面は `CharacterSelectScreen`（タイトル → 選択 → 出発）、必殺技は V で予約して戦闘の最後に放つ（見せ方は `UltimateStage`・`UltimateFx`）。
- **キャラクターごとの「回し方」（D-134、試作、`docs/CHARACTER_PLAYSTYLES.md`）。** 剣士 = 剣気と一閃、魔法使い = 詠唱、坂井 = 弾倉。計算は `CharacterArt`（`src/core/character/`）だけ、値は `gen_characters.py` の `art_values`、出た技は `SpinAction.skills` → `Battle.cast_skill()`、計器は `ArtHud`（`src/ui/battle/`）。5 部位の真覚醒は同じ値を差し替える（`gen_equipment.py` の `HEROES`、`docs/CHARACTER_AWAKENING.md`）。ソロの完成が先で、協力 RUSH などマルチの開発は保留（途中の試作はコミット 2fbbed2、D-135）。
- **戦闘への入りは「筐体の力が主人公へ渡る」（D-082、`docs/BATTLE_PHASE.md`）。** `PowerTransfer`（`src/ui/battle/`）が起動核を開き、`PowerStream3D` の帯を主人公へ伸ばし、武器に光を宿す。時間は `data/battle_stage.tres` の `power_*`。
- **キャラクターの吹き出しは `ReactionBubbles`（`src/fx/reaction/`、D-084、`docs/REACTIONS.md`）。** 場面を足すときは `tools/data/gen_reactions.py` の表に 1 行足し、画面に見せた瞬間に `presenter.reactions.say(&"場面")` を呼ぶ。まだ見せていない結果では呼ばない。文字も記号も入れず、仮面（`ReactionFace`）の表情だけ。
- **デバッグルームは F7（D-052、`docs/DEBUG_ROOM.md`）。** `DebugRoom`（`src/debug/`、`scenes/debug_room.tscn`）が本番の画面を動かし、敵・役・RUSH・人数・カメラを指定する。F1〜F7 は開発用の起動だけで効く。大規模アップデート全体のまとめ・必要な素材・未実装は `docs/BATTLE_UPDATE.md`。
- **隠しキャラ「坂井孝信」（職業名も「坂井孝信」、武器は M4A1、D-120、`docs/CHARACTERS.md` 8 章）。** タイトルの「パスワード」に「キボウ」と入れると主人公に加わる（入力は `SecretPassword`（`src/core/secret/`）と `PasswordScreen`、D-124）（`Collection.secret`、`PlayerCharacter3D.secret_open`）。そのあとは `SecretUnlock`（希望・封印・セリフ）→ 登場シーン `SecretEntrance`（`src/ui/run/`、D-121、時刻表は `_plan()`、カメラは `SHOTS`、確認は `tests/entrance_look.tscn`）。銃の構えは `GunRig3D`、演出は `GunFx`。主人公を数えるときは `ROSTER.size()` ではなく `PlayerCharacter3D.open_count()`。
- **隠し脱出ゲーム（D-119、`docs/ESCAPE_ROOM.md`）。** パスワードが合うと、タイトルのメニューに出る「脱出ゲーム」→ `scenes/escape_room.tscn`（`src/escape/`）。本編のランとは無関係。部屋の壺・木箱・樽・歯車は数が謎の答えなので、足すときは `EscapeLogic.COUNTS` も合わせる。
- 未着手: 以前からの敵の 3D モデル、ラン踏破の演出、ランをまたぐ解放要素。
- **変異・レア敵・オーバーキル・素材・図鑑（D-050、`docs/ENEMIES.md` 9〜14 章）。** 変異は `EnemyMutations`、見た目は `EnemyAura3D`、乱入は `BattlePresenter.play_intro(…, true)`、図鑑は `BestiaryScreen`（タイトルとマップで B）。値は `tools/data/gen_enemies.py` の表から生成。
- **タイトルは `TitleScreen`（`src/ui/run/`、D-057）。** 全面の 3D は `TitleStage3D`（月夜の雲海と、リールの埋まった塔。リールは飾りで抽選とは無関係）、メニューの 1 行は `TitleMenuItem`。
  塔は `tools/blender/build_spire.py`、ロゴは `tools/art/build_title_logo.py`。出している間は後ろの筐体の 3D を描かず、ランに入ると 3D を手放す（`release()`）。
- **RUSH（D-029、`docs/RUSH_SYSTEM.md`）と、ボーナス役の内部抽選・目押し判定・告知（D-030、`docs/SLOT_SPEC.md` 8 章）はロジック・テスト・検証まで実装済み。**
  RUSH の HUD は `RushFx`（`src/fx/rush_fx.gd`）、世界の変化（筐体の覚醒・夕焼け・羽・魔法陣・継続の演出）は `RushWorldFx`（`src/fx/rush_world_fx.gd`）。
  確認は `tests/rush_check.tscn`（進行）、`tests/rush_look.tscn`（各段階の静止画）、`tests/rush_movie.tscn`（動画）。
  予告・確定告知・「狙え」・運命干渉は `main_3d.gd` でシグナルにつないである（見え方は未確認）。
  RUSH の回転は通常スピンを減らさず、敵も動かない（`SlotGame.rush_spin_available()`）。
- **大当たり・RUSH 突入・昇格の演出は `CelebrationDirector`（`src/fx/celebration/`、`docs/CELEBRATION.md`、D-038）。** 音と映像は同じ時刻表（`score.json`）から動く。プレビューは F4。
- **目押し中のリールには演出を重ねず、液晶の中だけに出す（D-077）。全リールが止まったあとは、大きい当たりだけ手前へ飛び出してよい。** 光は `BattleLcd3D.show_inside()` / `inside_fx()`、題字は `show_front()`、画面全体の 2D の効果は `add_overlay()`。`docs/CELEBRATION.md`。
- **虹 7 だけの演出（D-076、`docs/CELEBRATION.md`）。** リール上の見た目は `rainbow_seven.gdshaderinc`、停止の粒とテンパイの縁の光は `RainbowSevenFx`、成立は `CelebrationFx._seven_at()`。値は `data/rainbow_seven.tres`。
- **絵柄マーキング（D-039、`docs/SYMBOL_MARKING.md`）。** 狙う絵柄を金の輪郭で強調する視認性の補助。指定は `SymbolMarking`（`src/core/marking/`）、一覧は `MarkingBar`（`src/ui/marking/`）、
  描画は `reel_3d.gdshader`、調整値は `data/symbol_marking.tres`。抽選・ボーナス・役の判定からは参照しない。目押しの評価の基準になり（D-046）、通常役の引き込みで最優先になる（D-111）。回転中も変えられ、「狙え！」の絵柄は自動で付く（D-064）。評価へ渡すのは見えている刻印ではなく `SymbolMarking.basis`。
- **目押しの遊びやすさ（D-060、`docs/AIM_TUNING.md`）。** リールの速さは 4 段階（標準 18 コマ/秒、`SlotConfig.SPEED_MODES`、設定から）。速さが要る計算は `config.reel_speed` ではなく `machine.koma_per_sec()` を使う。
  停止は「最後に描いた時刻」で判定する（`Cabinet3D.seen_usec`）。練習モードは `scenes/aim_practice.tscn`（`src/ui/practice/`、記録は `AimStats`）。
- **目押しの補助は `AimAssist`（`src/fx/aim/`、D-136、`docs/AIM_TUNING.md` 9 章）。** 予兆音 3 種（音源の頭に `PAD` 秒の無音）と、刻印の残像・ラインへ寄る光。正解の瞬間の音や光は足さない。見えている刻印だけを読む。値は `data/aim_assist.tres`、組み合わせ A〜E は `FxSettings.apply_aim_preset()`、判定の幅は `FxSettings.aim_window_percent`。検証モードは練習モードの「検証」のページ（F7 からも開く）。
- **目押しの評価（D-046、`docs/FATE_RELEASE.md` 1 章）は入力した瞬間の位置だけで決まる**（`SlotGame.judge_press`、前後対称、幅は `GameRules.aim_window_mk` / 刻印なしは `aim_window_free_mk`）。滑りを含む距離は `stop_grade` で、ボーナスの報酬だけに使う。
- **滑り制御（D-111、`docs/SLOT_SPEC.md` 8.4 章）。** 刻印した絵柄が、ほかの役より必ず優先。外れたと決まったあとだけ、別の役を 4 コマまで拾う（フォロー役）。狙った環・三角は、成立していなくても窓の外へ流さない（D-127）。`ReelControl` を変えたら `HitRateSim` と `tools/sim/reel_layout_search.py` も合わせる。
- **初期リールは 16 コマ、追加と強化は 3 本まとめて（D-112・D-113）。ワイルドは中央だけに 2 枚で始まり、上限は左 1・中央 3・右 1、足すと選んだリールにだけ入る。ワイルドだけのラインは倍率に数えない（D-128）。** 難しさは `RunRules.enemy_hp_percent` / `enemy_attack_percent` でまとめて合わせる（`run_sim.gd` の `ehp=` `eatk=` で試せる）。
- **狙い撃ち（D-074、`docs/FATE_RELEASE.md` 8 章）。** 刻印した絵柄を PERFECT 2〜3 本で止めたのに揃わなかった回転でも、その役の効果を出す。条件は `SlotGame._snipe`、計算は `Battle.snipe`、割合は `GameRules.snipe_percent`。`action.wins` が空でもハズレとは限らないので、絵柄を出すときは `SpinAction.shown()` を使う。
- **縦役（共鳴）と複合役（D-062・D-063、`docs/RESONANCE.md`）。** 有効ラインは 5 本のまま。縦役は止まった盤面を読むだけの独立した判定（`ResonanceJudge`、`src/core/resonance/`）で、抽選・滑り・予告・RUSH の突入に関わらない。数値は `tools/data/gen_resonance.py` の表。
  演出は `ResonanceFx`（`src/fx/resonance/`、`data/resonance_fx.tres`）。レア改造（整列・移植・共鳴刻印・黄金化）は `ReelBuildEditor` と `RunState._offer_rare()`。共鳴のレリックは `needs_vertical` を満たすランでだけ抽選に混ざる。
- **図柄の分岐進化・3 スピンの締めの一撃・真覚醒の戦い方・武器と心得・協力の支援（D-066〜D-071）。** 新しい図柄の系統は作らず、特殊絵柄を段階でつないだ（`tools/data/gen_symbols.py`、`docs/REEL_BUILD.md` 9 章）。
  ターンの最後の一撃と覚醒ゲージの計算は `BattleFinishers`（`src/core/`）、見せ方は `FinisherStage`・`AwakenHud`、残りスピンで届く組み合わせの表示は `TurnRules.guide` → `StockPanel`（最大 3 つ、推奨は付けない）。
  覚醒の戦い方は `AwakenStyleData`、武器と心得は `CharacterGearTable`（`CharacterKit.with_gear` で差分を重ねる。強さは横並び＝初期装備との差 5 ポイント以内、数値の成長は付けない）。
  支援の宛先は C キー（`Battle.aid`。端末ごとに違ってよい値なので `BattleSync` の合計に入れない）、貢献度は `Contribution`。戦闘中に乱数は使わない。比較は `docs/reports/DEPTH_REPORT.md`。
- **報酬と自動配置（D-081、`docs/RUN_SYSTEM.md`「報酬の流れ」）。** 通常戦は `BattleBoost`（`src/core/run/`）の強化を 1 つ選ぶだけで、配置画面は開かない。絵柄を足すときは `AutoPlacer`（均等・連続、`src/core/reelcustom/`）と `AutoPlaceDialog`。整備所の並べ替えは、つながりを増やすぶんだけ有料。試算は `docs/reports/REWARD_BALANCE_REPORT.md`。
- **左下の自分の状態は `PlayerPanel`（`src/ui/battle/`、D-091）。** 顔・HP・ブロック・攻撃力・受けている異常。必殺技の札と覚醒ゲージはその上に積む（`main_3d.gd` の `_stack_left`）。幅は 332 までで、起動核と運命の欠片に重ねない。確認は `tests/status_look.tscn`。
- **役の一覧は `RoleTable`（`src/core/role_table.gd`、D-108）。** 次の回転でそろえたときの数字を、本番と同じ計算（`TurnActionBuffer.preview_action`）で出す。左の小さな表が `RoleListPanel`、Y で開くくわしい表が `RoleSheet`（`src/ui/battle/`）。攻撃力の掛け方（`SlotGame._on_all_stopped`）を変えたら `RoleTable._action` も合わせ、`test_role_table` を通す。確認は `tests/role_list_look.tscn`。
- **リールの窓は上下 0.5 コマ＋中央 3 コマ（D-077〜D-080）。** 刻印は金の光（A）が既定で、比較は F8。止まったあとの演出はリールの上も通るが、回転中は `ReelCutout` で避ける。魔力は祭壇の計器 `ManaDial3D`。
  帯の素材は `ReelFxConfig.surface`（既定は風彫りの石、D-087、`shaders/reel_surface.gdshaderinc`）。絵柄の画像は変えず、塗りはシェーダーで足す。
- **リールの絵柄の見せ方（D-115）。** 大きさと横幅は `ReelFxConfig.symbol_scale` / `symbol_wide`。剣は `tools/art/build_reel_symbols.py` が元の絵から整えた `assets/symbols/reel/` を使う（`SymbolData.reel_texture`）。元の絵は変えない。
- **赤 7・虹 7・BAR は「紅の環」「虹の環」「紺の三角」（D-125・D-126）。** 画面に出す名前と絵だけを替えた。内部の ID は `seven` / `rainbow_seven` / `bar` のままで、文書やコメントの「赤 7・虹 7・BAR」はこの 3 つを指す。画面の文に 7・777・BAR を使わない。
- **役が揃ったラインの演出は `Cabinet3D.play_win()`。** 光がラインを走り（`LineGlow3D`、`win_line.gdshader`）、通った絵柄から順に点火する（`reel_3d.gdshader`）。色・時間・強さは `data/win_line.tres`。確認は `tests/win_look.tscn`。
- **同じときのモニター（リールの後ろの戦場の映像）の演出は `MonitorRoleFx`（`src/fx/monitor_role_fx.gd`、D-061）。** 役ごとの模様と絵柄の像は `monitor_role.gdshaderinc`、値は `data/monitor_role.tres`。次のレバーですぐ消える。確認は `tests/monitor_role_look.tscn`。
- **PERFECT 魔法陣は `PerfectSigil`（`scenes/fx/perfect_sigil.tscn`、`src/fx/sigil/`、`docs/PERFECT_SIGIL.md`、D-040）。** 連続 PERFECT で組み上がり、3 本目で解放。プレビューは F5。
- **リールカスタマイズ（D-042、`docs/REEL_CUSTOMIZATION.md`）。** 隣接シナジー 9 種（`src/core/synergy/`、数値は `tools/data/gen_synergies.py` の表）、おすすめ配置・比較・成立率の試算・試し打ち（`src/core/reelcustom/`）、
  画面は `ReelEditScreen`（`src/ui/reelcustom/`、ランの改造と F1 → E から開く）。確定するまで本番の配列は変えない。同じ絵柄は 1 リール 4 枚まで（D-043）。
- **リール構築（`docs/REEL_BUILD.md`）と予告・運命干渉・時間干渉（D-032、`docs/FATE_SYSTEM.md`）もロジック・テストまで実装済み。**
- **装備は永続（D-132、`docs/EQUIPMENT_SYSTEM.md` 16 章）。** 5 部位を付けて出発し（`LoadoutScreen`、編成 3 つ）、ランの中では入手も付け替えも強化もしない。覚醒は幕を越えると自動で開く（第 1 幕 2 部位・第 2 幕 3 部位・第 3 幕 5 部位、`Loadout.stage`、演出は `AwakenShow`）。
  シリーズの効果は強さではなく遊び方を変える決まり（`BattleRelicData.play`、値は `tools/data/gen_equipment.py`）。毎回の確認や新しい操作は足さない。以前の決まりは比較用の旗（`staged`・`manual_forge`・`growth`・`RunRules.quick_rewards`）で動く。
- **報酬は 1 戦に 1 回選ぶだけで、選ぶとマップへ戻る（D-133、`docs/RUN_SYSTEM.md`「報酬の流れ」）。** 戦闘の終わりから次のレバーまでの待ちを短く保つ。余韻・登場・覚醒の演出は Space / Enter / Esc で飛ばせる。測るのは `tests/tempo_check.tscn`。オンラインで人を待った時間は `OnlineRun.waits`。

## Windows 版の配布（D-056）

`project.godot` の `config/version` を上げて push すると、`.github/workflows/windows-release.yml` が Release に zip を置く。タイトルは「Slot the Spire Ⅱ」だが、セーブの場所（`config/custom_user_dir_name`）は以前の名前のまま変えない（D-109）。書き出しの設定は `export_presets.cfg`、同梱する説明は `dist/windows/`。
**ゲームの中からの更新（D-122、`docs/UPDATE.md`）。** `Updater`（autoload、`src/update/`）が Release の `latest.json` を見て、タイトルに「新しい版に更新」を出す。Release は develop からだけ出る。版を上げるときは `dist/windows/更新内容.txt` と `dist/release_notes.md`（Release のページのリリースノート）も書き換える。
書き出したゲームでは `.tres` が `.tres.remap` になる。フォルダを走査するコードは `.remap` を外してから読むこと。

## コマンド

```sh
GODOT=/path/to/Godot_v4.8-stable          # 4.8 stable を使う
$GODOT --headless --path . --import       # 初回・アセット追加後（.godot/ を生成）
$GODOT --path .                              # ゲーム起動（main_3d.tscn）
$GODOT --path . res://scenes/fx_test_3d.tscn # 演出テストシーン
$GODOT --headless --path . -s tests/test_logic.gd   # ロジックの自動テスト（必須・数秒）
$GODOT --headless --path . -s tests/test_rush.gd    # RUSH・設定・SECOND WIND のテスト（必須・数秒）
$GODOT --headless --path . -s tests/test_lottery.gd # 内部抽選・滑り制御・目押し・告知のテスト（必須・約 50 秒。全押し順の総当たりを含む）
$GODOT --headless --path . -s tests/test_reelbuild.gd # リール構築のテスト（必須・約 40 秒）
$GODOT --headless --path . -s tests/test_fate.gd     # 予告・運命干渉・ASSIST_SLOW・運命逆転のテスト（必須・約 2 分）
$GODOT --headless --path . -s tests/test_release.gd  # 魔力ゲージ・運命解放・目押しのずれのテスト（必須・数秒）
$GODOT --path . --fixed-fps 12 --resolution 1280x720 res://tests/snipe_look.tscn -- <出力先>   # 狙い撃ちの確認と静止画（約 4 分）
$GODOT --headless --path . -s tests/test_stakes.gd   # 賭け札・深度・懸ける札・作戦札・ボスの候補のテスト（必須・数秒）
$GODOT --headless --path . res://tests/stakes_look.tscn   # 同じ、画面の操作の確認（画面つきで -- <出力先> [wager,reward,select,omen,end] を渡すと静止画）
$GODOT --path . res://tests/boss_shadow.tscn -- $PWD/assets/art/omens   # マップの予兆に使うボスの影（assets/art/omens/）を撮り直す。その後 --import
$GODOT --headless --path . -s tests/test_growth.gd   # 永続装備・段階的な覚醒・シリーズの効果・1 回で終わる報酬のテスト（必須・数秒）
$GODOT --headless --path . --fixed-fps 60 res://tests/tempo_check.tscn   # 勝ってから次のレバーを引けるまでの秒数と操作の回数（選ぶ時間は 0 として、演出と遷移だけを測る）
$GODOT --path . --fixed-fps 10 --resolution 1920x1080 res://tests/loadout_look.tscn -- <出力先> [prep,lobby,pick,awaken]   # 出発の準備・部屋の編成・報酬・覚醒の演出の操作と静止画（--headless なら操作だけ、数秒）
$GODOT --headless --path . -s tests/test_run.gd      # 敵・防御回転・戦闘レリック・ラン構造のテスト（必須・数十秒）
$GODOT --headless --path . -s tests/test_aim.gd      # リールの速さ・入力の補正・判定の幅・ずれの表示・練習の記録のテスト（必須・数秒）
$GODOT --headless --path . res://tests/aim_practice_check.tscn   # 練習モードの確認（約 20 秒。画面つきで出力先を渡すと静止画も撮る。-- title でタイトルからの出入り）
$GODOT --headless --path . res://tests/aim_assist_check.tscn   # 目押しの補助: キー入力と表示の一致（30〜144fps）・予兆音の時刻・A〜E の切り替え（約 70 秒。画面つきで出力先を渡すと検証のページの静止画）
$GODOT --path . --resolution 1600x900 --write-movie <出力.avi> --fixed-fps 60 res://tests/aim_movie.tscn -- E 6,-42,10   # 補助 A〜E の比較動画（止めるのは自動）。音の時刻は tools/audio/check_aim_cue.py で測る
python3 tools/audio/aim_cue_sfx.py            # 予兆音と連続 PERFECT の打音を合成して audio/sfx/ へ。その後 --import
python3 tools/sim/aim_width_report.py <フォルダ>   # PERFECT の幅ごとの試算（run_sim.gd の win=120 / chain で作った JSON）をまとめる
$GODOT --path . --fixed-fps 10 --resolution 1920x1080 res://tests/aim_look.tscn -- <出力先> spin,grade,menu sword   # 目押しの見え方の静止画
for p in 0 1 2; do $GODOT --headless --path . -s tools/sim/aim_speed_sim.gd -- 5000 /tmp/spd$p.json $p/3 & done; wait   # 速さ × 幅 × 打ち手の試算（数分）→ python3 tools/sim/aim_speed_report.py docs/reports/AIM_SPEED_REPORT.md /tmp/spd?.json
$GODOT --headless --path . -s tests/test_update.gd    # 版の比べ方と実行ファイルの入れ替えのテスト（必須・数秒）
$GODOT --path . --resolution 1920x1080 res://tests/update_look.tscn -- <出力先>   # 更新の窓の操作と静止画（--headless なら操作だけ）
$GODOT --headless --path . -s tests/test_escape.gd    # パスワードと脱出ゲームの謎のテスト（必須・数秒）
$GODOT --headless --path . --fixed-fps 20 res://tests/escape_look.tscn   # 脱出ゲームをタイトルからクリアまで操作（画面つきで -- <出力先> [room|play|end] を渡すと静止画）
$GODOT --path . --fixed-fps 20 --resolution 1920x1080 res://tests/password_look.tscn -- <出力先>   # パスワードの画面の静止画（--write-movie と movie で、登場シーンの終わりまでの動画）
$GODOT --headless --path . -s tests/test_role_table.gd   # 役の一覧の数字が本番の結果と同じことのテスト（必須・約 1 分）
$GODOT --headless --path . -s tests/test_marking.gd  # 絵柄マーキングのテスト（必須・約 10 秒。有無で結果が変わらないことの比較を含む）
$GODOT --headless --path . -s tests/test_battle_turn.gd  # 3 スピン制の 1 ターンの決まりごとのテスト（必須・数秒）
$GODOT --headless --path . res://tests/battle_flow_check.tscn   # 早送り・やり直し・勝敗・RUSH の撃破の確認（約 40 秒）
$GODOT --path . --fixed-fps 30 --resolution 1920x1080 res://tests/battle_turn_look.tscn -- <出力先> 60 5   # 1 ターンの連続写真
$GODOT --path . --fixed-fps 12 --resolution 960x540 res://tests/attack_look.tscn -- <出力先> sword,bolt,seven,rush2 [mage]   # 攻撃ごとの連続写真
$GODOT --path . --fixed-fps 12 --resolution 960x540 res://tests/power_look.tscn -- <出力先> full,brief,grand,miss [mage]   # 筐体の力が主人公へ渡るところの連続写真（--headless なら後始末の確認だけ、数秒）
$GODOT --path . --fixed-fps 12 --resolution 1280x720 res://tests/reaction_look.tscn -- <出力先> [rules,slot,crowd,rush,field,party] [mage]   # 吹き出しの決まりと見え方（--headless なら確認だけ、約 15 秒）
python3 tools/data/gen_reactions.py   # 吹き出しの場面と仮面を表から生成
python3 tools/art/build_reaction_icons.py   # 吹き出しの仮面の絵を作り直す（要 numpy pillow scipy）。その後 --import
$GODOT --path . --resolution 1920x1080 res://tests/menu_look.tscn -- <出力.jpg>   # 設定メニューが画面に収まるかの確認
$GODOT --path . --fixed-fps 20 --resolution 960x540 res://tests/slot_view_look.tscn -- <出力先> mosslim/gear_rat,gear_rat,lamp_wisp   # 筐体の画面で敵がリールに隠れないか（敵の組を / で区切る。省くと全部。はみ出しがあれば失敗）
$GODOT --path . --fixed-fps 12 --resolution 960x540 res://tests/art_look.tscn -- <出力先> explorer   # 回し方の計器と大きい技の静止画（mage / sakai。hud で計器だけ、blood で血族のハート）
python3 tools/art/build_blood_heart.py   # 血族のハートの絵（要 numpy pillow scipy）。その後 --import
$GODOT --path . --resolution 1920x1080 res://tests/battle_field_look.tscn -- <出力先> WIDE ENEMY   # 戦場の構図
python3 tools/data/gen_enemies.py && python3 tools/data/gen_battle_relics.py && python3 tools/data/gen_equipment.py   # 敵・戦闘レリック・装備のデータを表から生成（数値はこの表で直す）
$GODOT --headless --path . -s tools/sim/run_sim.gd -- 500 /tmp/run_casual.json casual   # ラン全体のシミュレーション（打ち手 random / casual / skilled / aim0〜aim100）
python3 tools/sim/run_report.py docs/reports/RUN_SIM_REPORT.md /tmp/run_*.json         # → クリア率・敵ごとの勝率
$GODOT --headless --path . -s tools/sim/omen_sim.gd -- 100000   # 予告の期待度の実測 → docs/reports/OMEN_REPORT.md
for p in 0 1 2 3; do $GODOT --headless --path . -s tools/sim/aim_sim.gd -- 100000 /tmp/aim$p.json $p/4 & done; wait   # 目押しと引き込みの実測（数十分）
python3 tools/sim/aim_report.py docs/reports/AIM_REPORT.md /tmp/aim?.json                                   # → 内部成立率・同回転入賞率・持ち越し率
$GODOT --headless --path . -s tools/sim/rush_sim.gd -- 20000 /tmp/r.md 6 "上手:6680:4820:630" after   # RUSH 調整前後の比較 1 条件（before/after/attack/gain_25_10 …）
python3 tools/sim/rush_tuning_report.py docs/reports/RUSH_TUNING_REPORT.md /tmp/r*.md                       # → 調整前後の比較表
$GODOT --headless --path . -s tools/sim/lottery_sim.gd   # 内部抽選の 100 万回検証 → docs/reports/LOTTERY_REPORT.md
GODOT=$GODOT sh tools/sim/run_rush_sim.sh 100000          # RUSH のバランス検証（4 並列で数十分）→ docs/reports/RUSH_SIM_REPORT.md
$GODOT --path . --resolution 1920x1080 res://tests/input_check.tscn   # キー・マウス入力の確認（3D。要ディスプレイ）
$GODOT --path . --resolution 1920x1080 res://tests/play_check.tscn -- <出力先>  # 1戦を通しで遊べるかの確認（要ディスプレイ）
$GODOT --path . --resolution 1920x1080 res://tests/run_check.tscn -- <出力先>   # ランの通し確認（タイトル〜連戦〜敗北〜新しいラン。要ディスプレイ、約 2 分）
$GODOT --headless --path . res://tests/restart_check.tscn   # ランの終わり →「新しいランを始める」→ 主人公の選択を、マウスのクリックで確かめる（約 15 秒）
$GODOT --path . --resolution 1920x1080 res://tests/run_ui_look.tscn -- <出力先> # ランの各画面の静止画
$GODOT --path . --fixed-fps 10 --resolution 1920x1080 res://tests/title_look.tscn -- <出力先> <接尾辞> [stage|save|shot]   # タイトルの静止画と操作の確認（--headless なら操作だけ、数秒）
python3 tools/blender/build_spire.py && python3 tools/art/build_title_logo.py   # タイトルの塔とロゴを作り直す（要 bpy numpy pillow scipy）。その後 --import
$GODOT --headless --path . res://tests/cancel_check.tscn   # Esc の取り消しと「メニュー」ボタンの操作（画面つきで出力先を渡すと静止画）
$GODOT --headless --path . res://tests/map_route_check.tscn   # マップのスクロール・全体表示・線の書き込みの操作（約 15 秒。画面つきで出力先を渡すと静止画、続けて duel でじゃんけんの画面）
$GODOT --path . --resolution 1920x1080 res://tests/map_tags_look.tscn -- <出力先>    # マスの種類の札と説明の静止画（約 1 分）
$GODOT --path . --resolution 1920x1080 res://tests/map_look.tscn -- <出力先>    # 立体マップとショップの静止画
$GODOT --path . --fixed-fps 6 --resolution 1920x1080 res://tests/event_look.tscn -- <出力先> three_cards,iron_coffin   # 出来事の画面の操作と静止画（--headless なら操作だけ）
$GODOT --path . --resolution 1920x1080 res://tests/trial_look.tscn -- <出力先>   # 試練と工房のマスの操作と静止画（--headless なら操作だけ、約 20 秒）
python3 tools/data/gen_events.py              # 出来事を表から生成
$GODOT --path . --resolution 1920x1080 res://tests/camp_look.tscn -- <出力先> <接尾辞>  # 野営地の静止画（解像度を変えて撮る）
$GODOT --path . --resolution 1920x1080 res://tests/relic_look.tscn -- <出力先> <接尾辞> # レリックの一覧（Tab）の静止画
python3 tools/art/build_ui_kit.py && $GODOT --headless --path . -s tools/ui/build_theme.gd   # UI の素材（assets/ui/）と ui/theme.tres を作り直す。その後 --import
$GODOT --path . --resolution 1920x1080 res://tests/marking_check.tscn   # マーキングの操作の確認（マウス・キー・十字キー。要ディスプレイ）
$GODOT --path . --fixed-fps 20 --resolution 1920x1080 res://tests/aim_callout_look.tscn -- <出力先> seven,bar   # 「狙え！」の表示の静止画
$GODOT --path . --resolution 1920x1080 res://tests/marking_look.tscn -- <出力先> seven sword   # マーキングの有無の静止画
$GODOT --path . --resolution 1280x720 --write-movie <出力.avi> --fixed-fps 60 res://tests/marking_movie.tscn -- <seven|off> 2   # 回転中の比較動画の素材
$GODOT --path . --resolution 1920x1080 --fixed-fps 60 res://tests/win_look.tscn -- <出力先>   # 役が揃ったラインの演出の静止画（約 2 分半）
$GODOT --path . --fixed-fps 30 --resolution 960x540 res://tests/monitor_role_look.tscn -- <出力先> sword/shield,bolt!   # 役が揃ったときのモニターの演出の静止画（役を / で区切る。同時は , 、大きい当たりは !）
$GODOT --headless --path . -s tests/test_synergy.gd  # 隣接シナジー・成立率の試算・おすすめ配置・試し打ちのテスト（必須・数十秒）
$GODOT --path . --resolution 1920x1080 res://tests/reel_edit_check.tscn -- <出力先> <接尾辞>   # リール編集画面の操作の確認と静止画（要ディスプレイ、約 1 分）
$GODOT --headless --path . -s tests/test_rewards.gd    # 報酬（1 回選ぶだけの強化）・自動配置・整備所のテスト（必須・約 30 秒）
$GODOT --headless --path . res://tests/rewards_check.tscn   # 報酬と自動配置の画面の操作（画面つきで -- <出力先> - boost,elite,place,arrange,shop を渡すと静止画）
$GODOT --headless --path . res://tests/reel_window_check.tscn   # リールの窓が上下 0.5 コマ＋中央 3 コマかの検査
$GODOT --path . --resolution 1920x1080 res://tests/reel_look.tscn -- <出力先>   # リールの停止・回転・刻印 A/B/C・PERFECT・役の静止画（種類はスクリプトの冒頭）
$GODOT --path . --resolution 1280x720 --write-movie <出力.avi> --fixed-fps 60 res://tests/reel_movie.tscn -- <spin|perfect|win> A 18 seven 1.2   # 速さごとの回転・PERFECT・役の動画
$GODOT --headless --path . -s tests/test_resonance.gd  # 縦役・複合役のテスト（必須・約 30 秒）
$GODOT --headless --path . -s tests/test_evolution.gd  # 図柄の進化・締めの一撃・覚醒の戦い方のテスト（必須・数秒）
$GODOT --headless --path . --fixed-fps 12 res://tests/evolution_look.tscn -- <出力先> [guide,edit,finisher,awaken]   # 同じ、案内と表示 HP の確認（画面つきなら静止画も。1 種 2〜4 分）
python3 tools/data/gen_symbols.py && python3 tools/data/gen_turn_rules.py   # 特殊絵柄と進化・ターンの組み合わせを表から生成
$GODOT --headless --path . -s tools/sim/run_sim.gd -- 200 /tmp/a.json casual 1 party1 mage gear=prayer_staff   # 比較用の追加の引数: gear=武器か心得 / build=進化先 / set=シリーズ [nostyle] / noevolve / tactic（案内に従う）
$GODOT --headless --path . -s tests/test_rare_reel.gd  # レア改造・共鳴のレリック・キャラとの相性のテスト（必須・約 25 秒）
$GODOT --headless --path . res://tests/resonance_check.tscn   # 縦役・複合役の演出の進行
$GODOT --path . --fixed-fps 10 --resolution 1280x720 res://tests/resonance_look.tscn -- <出力先> [vertical,perfect,cross,x,t,full]   # 同じ、静止画
$GODOT --path . --resolution 1920x1080 res://tests/rare_reel_check.tscn -- <出力先>   # レア改造の画面の通し（要ディスプレイ、約 6 分。単独で動かす）
python3 tools/data/gen_resonance.py           # 縦役・複合役・FULL BOARD の値を表から生成
python3 tools/audio/resonance_sfx.py          # 縦役・複合役の音 22 種を合成。その後 --import
for p in 0 1 2 3; do $GODOT --headless --path . -s tools/sim/resonance_sim.gd -- 100000 /tmp/rs$p.json $p/4 & done; wait   # 構成 9 × 打ち手 4 の検証（最後に all off で導入前）→ tools/sim/resonance_report.py
python3 tools/data/gen_synergies.py           # シナジーのデータを表から生成（数値はこの表で直す）
$GODOT --headless --path . -s tools/sim/reel_layout_sim.gd -- 3000 /tmp/lay0.json 0/3   # リール配列の比較（3 並列で数分。上書き off / line= / same= はスクリプトの冒頭）
python3 tools/sim/reel_layout_report.py docs/reports/REEL_LAYOUT_REPORT.md "いまの値=/tmp/lay0.json,/tmp/lay1.json,/tmp/lay2.json"   # → 比較表
python3 tools/audio/synergy_sfx.py            # リール編集とシナジー成立の音を合成して audio/sfx/ へ
python3 tools/audio/rainbow_sfx.py            # 虹 7 の音 3 つを合成して audio/sfx/ へ。その後 --import
$GODOT --path . --fixed-fps 6 --resolution 1920x1080 res://tests/rainbow_seven_look.tscn -- <出力先> still,spin,mark,grain,reach,win   # 虹 7 の見た目の静止画
$GODOT --path . --resolution 960x540 --write-movie <出力.avi> --fixed-fps 30 res://tests/rainbow_seven_movie.tscn -- upper   # 虹 7 の回転から成立までの動画
python3 tools/audio/sakibare.py               # 先バレの音を合成して audio/sfx/ へ（RUSH の節目の候補は build/rush_whirl/ へ）。その後 --import
$GODOT --headless --path . res://tests/sakibare_check.tscn   # 先バレが回し始めの確定告知だけで鳴るかの確認（約 10 秒）
python3 tools/audio/marking_sfx.py            # マーキングの操作音 2 つを合成して audio/sfx/ へ
$GODOT --path . res://tests/capture.tscn -- <出力先> [main|fx|main2d|fx2d]  # スクリーンショット撮影
python3 tools/blender/build_altar.py          # 祭壇の部品 108 個を作り直す（要 bpy numpy、数秒）。その後 --import
python3 tools/audio/battle_sfx.py             # 3D 戦闘の音 17 種を合成して audio/sfx/ へ。その後 --import
python3 tools/blender/build_weapons.py        # 大槌と、以前の剣と杖を作り直す（要 bpy）。その後 --import
python3 tools/blender/install_weapon.py <part.glb> <paint.png> <出力.glb> <握りの下端> <上端>   # AssetForge の武器をゲーム用にする（剣 -0.075 0.036、杖 -0.107 0.067）。その後 --import
$GODOT --headless --path . -s tests/test_enemies.gd   # 敵の固有能力・ブレイク・状態異常・複数の敵のテスト（必須・数秒）
$GODOT --headless --path . -s tests/test_hunt.gd      # 変異・レア敵・オーバーキル・素材・図鑑の記録のテスト（必須・数秒）
$GODOT --headless --path . -s tests/test_party.gd     # 協力（仲間はコンピューター）のテスト（必須・約 20 秒）
$GODOT --headless --path . -s tests/test_net_party.gd # オンライン協力の計算がどの端末でも一致するかのテスト（必須・約 30 秒）
$GODOT --headless --path . res://tests/net_session_check.tscn   # 部屋（席・準備・投票・確定・切断）。SLOT_RELAY=ws://… と -- relay で中継越し
GODOT=$GODOT sh tests/online_play.sh 3 2   # ゲームを 3 人ぶん起動して 2 戦を自動で遊び、全員の戦闘が一致したかを比べる（約 1 分）
$GODOT --headless --path . res://tests/debug_room_check.tscn   # デバッグルームとボスの登場（約 1 分。出力先を渡すと静止画、続けて boss mol でボスの登場）
$GODOT --headless --path . res://tests/party_check.tscn -- flow   # 協力の表示が計算と合うか（wait / flow / down / lose。省くと全部）
$GODOT --path . --fixed-fps 12 --resolution 960x540 res://tests/party_look.tscn -- <出力先> fate_warden sword,bolt "bolt,shield;shield,sword;seven,bolt" 2   # 4 人の 1 ターンの静止画（slot を付けると筐体の画面だけ）
python3 tools/data/gen_party.py   # 協力の調整値（人数倍率・仲間・連携）を表から生成
$GODOT --headless --path . res://tests/hunt_check.tscn   # 変異・乱入・オーバーキル・逃走の表示（出力先を渡すと静止画も撮る）
$GODOT --path . --resolution 1920x1080 res://tests/bestiary_check.tscn -- <出力先>   # 敵の図鑑の操作と静止画
$GODOT --headless --path . res://tests/enemies_check.tscn   # 複数の敵の表示が計算と合うか（約 1 分）
$GODOT --path . --fixed-fps 20 --resolution 1920x1080 res://tests/enemies_look.tscn -- <出力先> gear_rat,lamp_wisp sword,bolt,skull 6   # 敵の画面と 1 ターンの静止画（slot を付けると筐体の画面だけ）
python3 tools/blender/build_enemy.py <Tripo の GLB> <敵の id>   # 敵の GLB に骨と動きを付けて assets/models/enemies/ へ（定義は tools/blender/enemy_rigs/、D-053・D-055、要 bpy numpy pillow）。その後 --import
$GODOT --path . --fixed-fps 15 --resolution 960x540 res://tests/enemy_model_look.tscn -- <出力先> mosslim [heavy,down]　（別の姿は mol:mol_second のように書く）   # 専用モデルの敵の動きの一覧
$GODOT --headless --path . res://tests/enemy_forms_check.tscn   # 敵の別の姿への切り替え（約 10 秒。出力先を渡して画面つきで動かすと静止画も撮る）
$GODOT --path . --resolution 1920x1080 res://tests/moves_look.tscn -- <出力先>   # 主人公の戦闘の動きの一覧
$GODOT --path . --resolution 1920x1080 res://tests/hitch_perf.tscn -- sword,bolt,skull,seven,map,cost   # 攻撃とマップの重さ・カクつき（1 回目と 2 回目の差、画質の設定ごとの GPU の時間）
$GODOT --headless --path . res://tests/scene_rest_check.tscn   # マップなどの間は奥の 3D が休み、戦闘で戻るか（数秒）
$GODOT --headless --path . -s tests/test_characters.gd   # キャラクターの性能・必殺技・セーブの互換のテスト（必須・数秒）
python3 tools/data/gen_characters.py   # キャラクターの性能・初期リールを表から生成（数値はこの表で直す）
$GODOT --path . --fixed-fps 20 --resolution 960x540 res://tests/character_select_look.tscn -- <出力先> <接尾辞> [quick]   # 主人公を選ぶ画面の操作の確認と静止画
$GODOT --headless --path . --fixed-fps 12 res://tests/ultimate_check.tscn -- <出力先> <explorer|mage>   # 必殺技の予約・取り消し・発動の確認
python3 tools/sim/character_report.py docs/reports/CHARACTER_REPORT.md <run_sim の JSON …>   # キャラクターの比較（run_sim.gd の 6 番目の引数が explorer / mage）
python3 tools/audio/altar_sfx.py              # 起動核・欠片・停止結晶・覚醒の音を合成して audio/sfx/ へ。その後 --import
$GODOT --headless --path . res://tests/altar_check.tscn   # 欠片と残り回転数の一致、装備の見た目（約 30 秒）
$GODOT --path . --fixed-fps 20 --resolution 1920x1080 res://tests/altar_stage_look.tscn -- <出力先> idle,press,spin   # 祭壇の画面の静止画（種類はスクリプトの冒頭）
# 操作の確認（input / marking / rush / play / run の _check）は、最後の引数に fast を付けると 3D を粗く描いて速くなる
python3 tools/blender/lighten_glb.py <入力.glb> <出力.glb> 0.06 2048   # 受け取った GLB の軽量化（ポリゴン比率・テクスチャ幅）
$GODOT --path . --resolution 1920x1080 res://tests/model_view.tscn -- <出力先> [shrine|thunder|blood|bastion]   # 筐体単体の撮影
python3 tools/blender/build_character.py <Tripo の GLB> assets/models/player_<名前>.glb <explorer|mage>   # 人型の GLB に骨と動きを付けて軽量化。髪を顔から離し、目とまゆを描く（part_hair.py・draw_face.py、D-065。要 bpy numpy pillow scipy）。その後 --import
$GODOT --path . res://tests/hero_portrait.tscn -- $PWD/assets/art/portraits/player_explorer.png 0   # HUD の顔をゲームの質感のまま撮る（少年）
$GODOT --path . res://tests/hero_portrait.tscn -- $PWD/assets/art/portraits/player_mage.png 1 0.825 0.41   # 同じく少女
$GODOT --path . --resolution 1920x1080 res://tests/character_look.tscn -- <出力先> [lineup|game]   # プレイヤーキャラの確認（動きの一覧、マップと野営地）
python3 tools/art/build_prop_textures.py && python3 tools/blender/build_props.py   # 小物の質感と部品を作り直す（要 bpy numpy pillow scipy、数秒）。その後 --import
$GODOT --path . --resolution 1920x1080 res://tests/prop_look.tscn -- <出力先> [部品名,…]     # 小物の一覧の静止画
$GODOT --path . --resolution 1920x1080 res://tests/scene_look.tscn -- <出力先> [camp,vault,altar,gate,bench,forge]   # 情景だけの静止画
$GODOT --path . --resolution 1920x1080 res://tests/battle_perf.tscn -- 240   # 戦闘画面の 1 コマの描画時間を画質の設定ごとに測る（実機で使う）
$GODOT --path . --resolution 1920x1080 res://tests/cabinet_look.tscn -- <出力先> [shrine|thunder|both] [raw]   # 筐体のレバーとボタンの拡大（raw は輪郭をなめらかにしない比較用）
python3 tools/audio/build_sfx.py              # 効果音を合成して assets/audio/sfx/ へ（要 numpy scipy）。その後 --import と set_import_flags.py（docs/AUDIO.md）
python3 tools/audio/bgm.py                    # BGM 4 曲を合成して audio/bgm/ へ
$GODOT --path . res://scenes/sound_test.tscn  # サウンドテスト画面（全効果音の試聴・A/B 比較・採用・通し再生）
$GODOT --headless --path . res://tests/sound_check.tscn   # 効果音の組み込み確認
for p in 0 1 2 3; do $GODOT --headless --path . -s tools/sim/release_sim.gd -- 10000 /tmp/rel$p.json $p/4 & done; wait   # 目押し・運命解放の検証（約 3 分）。b7fcbe4 の作業ツリーで同じことをすると修正前の数字 → python3 tools/sim/release_report.py docs/reports/RELEASE_REPORT.md "修正前=…,…" "修正後=…,…"
$GODOT --headless --path . res://tests/release_check.tscn   # 魔力ゲージと魔法陣のつなぎ目の自動確認
$GODOT --path . --resolution 1920x1080 res://tests/release_look.tscn -- <出力先>   # 照準・魔力ゲージ・運命解放の静止画
python3 tools/audio/release_sfx.py            # 運命解放の効果音と BGM レイヤーを合成。その後 --import
python3 tools/audio/celebration.py            # 祝福演出の音素材と時刻表を合成（assets/audio/celebration/）。その後 --import と set_import_flags.py
$GODOT --headless --path . res://tests/celebration_check.tscn   # 祝福演出の自動確認（無音・同期・組み込み。約 10 秒）
$GODOT --path . res://scenes/celebration_preview.tscn   # 祝福演出のプレビュー（ゲーム中は F4）
python3 tools/audio/sigil.py                  # PERFECT 魔法陣の音素材を合成（assets/audio/sigil/）。その後 --import と set_import_flags.py
$GODOT --headless --path . res://tests/sigil_check.tscn   # PERFECT 魔法陣の自動確認（約 20 秒）
$GODOT --path . --resolution 1280x720 res://tests/sigil_look.tscn -- <出力先>   # PERFECT 魔法陣の段階ごとの静止画（動画は docs/PERFECT_SIGIL.md）
```

ディスプレイのない環境では `xvfb-run -a -s "-screen 0 1920x1080x24"` を前に付ける。
Compatibility での確認は `--rendering-method gl_compatibility --rendering-driver opengl3` を付ける。

## 絶対に守ること

1. **ロジックと表示の分離。** `src/core/` はノード・描画・autoload・実時間に依存しない。
   時刻は必ず引数（マイクロ秒の整数）で受け取る。浮動小数を結果の計算に使わない。
2. **演出は結果に影響しない。** 演出は `SlotMachine` のシグナルを聞くだけ。
   演出の追加・変更でロジックを書き換える必要が出たら設計が間違っている。
3. **乱数は系列を分ける。** ゲーム進行用（`RngService.game`）、ゲーム効果用（`RngService.effect`、時間干渉・運命逆転）、演出用（`FxSettings.rng` / `RngService.fx`）、告知・予告用（`RngService.announce`）を混ぜない。
4. **調整値は外部データ。** 結果に効く値は `data/slot_config.tres`（SlotConfig）、`data/game_rules.tres`（GameRules）、
   `data/rush_rules.tres`（RushRules）、`data/bonus_lottery.tres`（BonusLotteryRules）、`data/time_rules.tres`（TimeRules）、
   `data/reel_build_rules.tres`、`data/fate_release.tres`、`data/resonance.tres`、`data/relics/`、見せ方の抽選は `data/announce_config.tres`・`data/omen_config.tres`、
   見た目だけの値は `data/reel_fx_config.tres`（ReelFxConfig）・`data/symbol_marking.tres`・`data/celebration_config.tres`・`data/perfect_sigil.tres`・`data/aim_guide.tres`・`data/win_line.tres`・`data/monitor_role.tres`・`data/altar_fx.tres`・`data/altar_skins.tres`・`data/aim_callout.tres`・`data/resonance_fx.tres`・`data/rainbow_seven.tres`・`data/aim_assist.tres`。コードに直書きしない。
5. **未検証を検証済みと書かない。** `docs/PROGRESS.md` の「検証状況」を必ず更新する。
6. 既存作品の固有デザイン・素材・音源・コードは使わない。素材は自作（`assets/`）か、ライセンスを確認して記録したものだけ。
7. 現金を賭ける機能・有料抽選は実装しない。
8. **筐体は部品ごとに別オブジェクト。** 1つのメッシュにまとめない（個別に動かす・光らせる・変形させるため）。
   4 シリーズの部品は寸法と部品名を共通にする。装備ごとの切り替えは `Cabinet3D.apply_equipment()`。
9. **目押し中の視認性と入力精度を落とす演出を入れない。** 停止ボタンの入力はアニメーションの完了を待たない。
   レバーは別で、`SlotGame.phase` が PLAYER_READY のときだけ引ける（結果の演出中・敵のターン中は破棄。先行入力なし、D-031）。
10. 有効ライン・倍率はデータ（`Payline` / `SlotConfig`）。コードに直書きしない。
11. 有料素材・有料 API は使わない。Tripo AI は、人間がアプリ（Tripo Studio）で生成して渡した GLB だけを使う。
    API は別料金のため使わない（2026-12-21 の指示、D-021）。
12. ゲームの根幹に関わる仕様変更は、実装前に人間へ相談する（`docs/DECISIONS.md` に記録）。

## コードの決まり

- GDScript は静的型付け（`var x: int`, `-> void`）。`class_name` を付ける。インデントはタブ。
- コメント・UI・ドキュメントは日本語。識別子は英語。
- テスト用の `-s` スクリプト（SceneTree 継承）からは autoload を参照する型（表示層）を使えない。
  表示層を触るテストはシーン（`tests/*.tscn`）として書く。
- シェーダーの色計算は sRGB 相当で行い、最後に `linear_out` で変換する（`RenderInfo.linear_canvas()`）。
  Forward+（HDR 2D）と Compatibility で同じ見た目にするため。色の uniform に `source_color` を付けない。
- 整数の切り上げは `(a + b - 1) / b`。GDScript の整数除算は 0 方向へ切り捨てなので `-(-a / b)` は使えない。
- コミットメッセージ・PR にセッションURLを書かない。

## ドキュメント

| ファイル | 内容 |
| --- | --- |
| `docs/GAME_DESIGN.md` | ゲーム全体の設計 |
| `docs/ARCHITECTURE.md` | 構成・責務・データの流れ |
| `docs/SLOT_SPEC.md` | スロットの仕様（リール・抽選・滑り・目押し） |
| `docs/RUSH_SYSTEM.md` | RUSH・設定・SECOND WIND・専用レリック・演出の合図・HUD・フェーズ（実装済み） |
| `docs/REEL_BUILD.md` | リール構築（個体データ・改造・制限・特殊絵柄・エンチャント。ロジック実装済み） |
| `docs/REEL_CUSTOMIZATION.md` | リールカスタマイズ（隣接シナジー・おすすめ配置・プレビュー・図鑑・試し打ち・バランス実測） |
| `docs/FATE_SYSTEM.md` | 予告・期待度・運命干渉・ASSIST_SLOW・運命逆転・神域干渉・時間系レリック（ロジック実装済み） |
| `docs/reports/` | 自動生成の検証レポート（内部抽選 100 万回、RUSH 10 万回、RUSH 調整前後、目押しと引き込み、予告の期待度） |
| `docs/AIM_TUNING.md` | 目押しの遊びやすさ（リールの速さ・刻印の見え方・入力のずれと補正・判定の幅・練習モード） |
| `docs/reports/PERFECT_TIMING_REPORT.md` | PERFECT を狙って出せるようにする改善の報告（現行の数値・比較・推奨設定・試遊が必要な項目） |
| `docs/FATE_RELEASE.md` | 目押しガイド・早い遅いの表示・魔力ゲージ・運命解放（実装済み、試遊待ち） |
| `docs/RUN_SYSTEM.md` | ラン構造（マップ・敵・報酬・ショップ・休憩・イベント・レリック）のロジックと画面の取り決め |
| `docs/FATE_ENGINE.md` | 筐体の画面（祭壇・液晶・起動核・運命の欠片・装備の見た目・覚醒） |
| `docs/ENEMIES.md` | 敵の一覧・固有能力・ブレイク・状態異常・複数の敵・狙う相手と、その画面 |
| `docs/BATTLE_UPDATE.md` | 大規模アップデートのまとめ（資料の場所・回帰テスト・必要な素材・未実装・既知の問題） |
| `docs/CHARACTERS.md` | キャラクターの性能・必殺技・選ぶ画面・増やし方 |
| `docs/CHARACTER_PLAYSTYLES.md` | キャラクターごとの回し方（剣気・詠唱・弾倉） |
| `docs/CHARACTER_AWAKENING.md` | キャラクターごとの真覚醒 12 種と、血族・暴食の決まり |
| `docs/reports/CHARACTER_BUILD_REPORT.md` | 3 人 × 装備の試算 |
| `docs/REACTIONS.md` | キャラクターの吹き出し（場面・記号・出す場所・決まり） |
| `docs/DEBUG_ROOM.md` | デバッグルームの使い方 |
| `docs/BATTLE_PHASE.md` | 3 スピン → 3D 戦闘の 1 ターン（段階・組み合わせ・カメラ・実測・未実装） |
| `docs/BATTLE_SYSTEM.md` | 戦闘の仕様（1 ターン 3 回転・行動予告・防御回転。未実装） |
| `docs/MULTIPLAYER.md` | 協力プレイ。0 章が仲間はコンピューター、0.5 章がオンライン、1 章からは将来の仕様 |
| `docs/EQUIPMENT_SYSTEM.md` | 装備・強化・セット・覚醒・特殊装備の仕様（いまの決まりは 16 章） |
| `docs/CELEBRATION.md` | 大当たり・RUSH 突入・昇格の祝福演出（フェーズ・格付け・音の層・プレビュー） |
| `docs/SYMBOL_MARKING.md` | 絵柄マーキング（操作・見た目・責務の分離・将来の能力・既存仕様との矛盾） |
| `docs/RESONANCE.md` | 縦役（共鳴）・複合役・レア改造・共鳴のレリック・計算の順番と上限 |
| `docs/reports/DEPTH_REPORT.md` | 進化・締めの一撃・覚醒・武器と心得の試算 |
| `docs/reports/GROWTH_REPORT.md` | 育成の再設計の比較（A〜F・育て方 3 案・装備ごとの踏破率） |
| `docs/PERFECT_SIGIL.md` | PERFECT 魔法陣（段階・時刻表・決まりごと・構成・デバッグ再生） |
| `docs/UPDATE.md` | ゲームの中からの更新のしくみと、新しい版の出し方 |
| `docs/ESCAPE_ROOM.md` | 隠し脱出ゲーム（入り方・操作・謎と答え・構成・モデル） |
| `docs/UI_DESIGN.md` | UI のデザインシステム（色・文字・禁止事項・画面別レイアウト・部品・展開の状況） |
| `docs/AUDIO.md` | 効果音（合成ツール・音 ID・Audio Bus・サウンドテスト） |
| `docs/ROADMAP.md` | フェーズ計画 |
| `docs/ASSET_SPEC.md` | 外部で制作する画像素材の仕様（解像度・透過・ファイル名・保存先） |
| `docs/DECISIONS.md` | 決定事項と理由、未決事項 |
| `docs/PROGRESS.md` | 進捗・検証状況・未解決事項 |
