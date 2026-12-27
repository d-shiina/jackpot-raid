# ラン構造（マップ・敵・報酬・ショップ・休憩・イベント・レリック）

2026-12-22 未明、人間の指示「ゲームとして完成に近づけて。決められないところは飛ばして、基本は推奨で」による。
**ロジックとデータはロジック側（ブランチ `claude/project-thread-q6culi`）、画面は表示側（`src/ui/run/`・`scenes/run/`）。**
この文書は両者の取り決め。数値はすべて暫定で、外部データ（`data/run_rules.tres` ほか）に置く。

> 状態: ロジックは実装済み（下の「実装状況」）。数値はすべて暫定。

## 1. 全体の流れ

```
RunState.start(seed)
  └→ MAP: next_nodes() から choose_node(id)
        ├ battle / elite / boss → BATTLE: begin_battle(game) … 戦闘 … finish_battle(game)
        │      ├ 勝ち → REWARD: rewards() / take_reward(i) / skip_rewards()
        │      │        （ボスに勝つと次の幕へ。最後の幕のボスなら RUN_WON）
        │      └ 負け → RUN_LOST
        ├ shop   → SHOP: shop_items() / buy(i) / leave()
        ├ rest   → REST: rest_options() / rest(kind)
        ├ event  → EVENT: event_view() / choose_event(i)
        └ treasure → REWARD（レリック 1 つ）
  REWARD・SHOP・REST・EVENT の終わり → MAP に戻る
```

画面は `RunState.screen` を見て切り替える。状態が変わるたびに `changed` シグナルが出る。

## 2. `RunState`（`src/core/run/run_state.gd`、ロジック層・ノードなし）

```gdscript
class_name RunState extends RefCounted
signal changed                      # 何か変わった（画面は読み直すだけでよい）

enum Screen { MAP, BATTLE, REWARD, SHOP, REST, EVENT, RUN_WON, RUN_LOST }
var screen: Screen
var act: int                        # 幕（1 始まり、既定 3 幕）
var hp: int
var max_hp: int
var gold: int
var seed_value: int

func start(seed: int = 0) -> void   # 新しいラン
# --- マップ ---
func map_nodes() -> Array[Dictionary]      # この幕の全ノード { id, type, row, col, links: [id...], visited, current, reachable }
func current_node() -> Dictionary          # いまいるノード（幕の開始時は {}）
func next_nodes() -> Array[Dictionary]     # 選べる次のノード
func choose_node(id: int) -> Dictionary    # { ok, error?, screen }
# --- 戦闘 ---
func current_enemy() -> EnemyData          # BATTLE のときの敵
func begin_battle(game: SlotGame) -> void  # game.start_battle(enemy, self) を呼ぶ（HP・レリックを渡す）
func finish_battle(game: SlotGame) -> Dictionary   # 戦闘の結果を取り込み、REWARD か RUN_LOST へ。{ outcome, gold, ... }
# --- 報酬 ---
func rewards() -> Array[Dictionary]        # { kind, label, description, taken, choices?: [...] }
func take_reward(index: int, choice: int = -1) -> Dictionary   # { ok, error?, reel_edit?: {...} }
func skip_rewards() -> void                # 残りを捨てて MAP へ
# --- ショップ ---
func shop_items() -> Array[Dictionary]     # { kind, id, label, description, price, sold, affordable }
func buy(index: int) -> Dictionary         # { ok, error?, reel_edit?: {...} }
func leave() -> void                       # SHOP / REST / EVENT を出て MAP へ
# --- 休憩 ---
func rest_options() -> Array[Dictionary]   # { kind: &"heal" / &"upgrade" / &"forge", label, description, enabled }
func rest(kind: StringName, slot: StringName = &"") -> Dictionary  # { ok, error?, reel_edit?: {...}, level? }。forge の slot を省くと、装備付きで段階の最も低いスロット
# --- イベント ---
func event_view() -> Dictionary            # { id, title, text, options: [{ label, description, enabled }] }
func choose_event(index: int) -> Dictionary   # { ok, result_text, reel_edit?: {...}, next? }。next があるときは続きの場面へ進んだだけで、まだ終わっていない
# --- リール改造（報酬・ショップ・休憩・イベントから） ---
func pending_reel_edit() -> Dictionary     # 改造待ち { op, arg, source, label }。無ければ {}
func apply_reel_edit(game: SlotGame, target: Dictionary) -> Dictionary
        # target = { reel, index }（追加は { reel, at }）。中で begin_reel_edit → 操作 → commit。{ ok, error?, problems? }
func cancel_reel_edit() -> void            # 改造をやめる（報酬は消費したまま）
# --- レリック ---
func relics() -> Array[Dictionary]         # 持っているレリック { id, label, description, kind }
# --- 装備（7 章） ---
var loadout: Loadout                       # ラン内の装備
var collection: Collection                 # 永続の所持品。表示側が読み込んで start の前に入れる（null なら永続の処理なし）
func start(seed, game, bring: StringName = &"")   # bring = 持ち込む永続装備の ID
func offer_starting_equipment() -> void    # 持ち込みなしの見返り。start 直後に呼ぶと REWARD（レア装備 3 択）から始まる
func equipment_view() -> Dictionary        # { slots: [...], items: [...], sets: [...], can_change, can_buy_upgrade }
func equip(index: int, slot: StringName) -> Dictionary
func unequip(slot: StringName) -> Dictionary
func discard_equipment(index: int) -> Dictionary
func buy_upgrade(slot: StringName) -> Dictionary   # SHOP のときだけ。{ ok, level, cost }
# --- セーブ ---
func to_dict() -> Dictionary
static func from_dict(d: Dictionary) -> RunState
```

- 戻り値の Dictionary の `label` / `description` は画面にそのまま出せる日本語。
- `reel_edit` が返ったら、画面はリール改造画面を開き、プレイヤーが選んだ位置で `apply_reel_edit()` を呼ぶ。
  `op`: `add`（arg = 絵柄 ID）/ `remove` / `upgrade` / `enchant`（arg = エンチャント ID）/ `convert`（arg = 絵柄 ID）/ `duplicate`。

## 3. `SlotGame` の入口

```gdscript
func start_battle(enemy: EnemyData = null, run: RunState = null) -> void
```

- `enemy` が null なら従来どおり `GameRules` の敵（宵の番人）。`run` が null なら HP は満タン（従来どおり）。
- `run` を渡すと、HP・最大 HP を持ち越し、ランのレリックを効かせる。戦闘が終わったら `run.finish_battle(game)` で HP を戻す。
- 戦闘の記録 `SlotGame.battle_log`: `{ spins, turns, dealt, taken, blocked, healed, max_hit, bonuses, perfects, max_chain, gold_percent, guard_spins }`（リザルト画面用）。
- マップの座標: `row` は 0 始まりで上へ進むほど大きい。`col` は 0〜`map_columns`−1。ボスは `row` = `map_rows`、`type` = `boss`。
- 改造の target: `add` は `{reel, at}`、それ以外は `{reel, index}`。`duplicate` は同じリールの元のコマのすぐ後ろに複製する。

## 4. 敵（`EnemyData`、`data/enemies/*.tres`）

```gdscript
class_name EnemyData extends Resource
@export var id: StringName
@export var display_name: String
@export var tier: StringName          # normal / elite / boss
@export var acts: PackedInt32Array    # 出てくる幕
@export var max_hp: int
@export var actions: Array[EnemyActionData]   # 順に繰り返す
@export var start_random: bool        # 最初の行動を並びのどこから始めるか（ランの乱数）
# 見た目（表示側が使う。3D モデルが 1 種類のあいだは色違い・大きさで区別）
@export var model: StringName = &"stone_guardian"
@export var tint: Color = Color(1, 1, 1)
@export var scale: float = 1.0
@export var glow: Color = Color(0, 0, 0, 0)
```

```gdscript
class_name EnemyActionData extends Resource
@export var kind: StringName   # attack / multi_attack / charge / guard / buff / poison / jam
@export var value: int         # ダメージ・ブロック・強化量・毒の量
@export var hits: int = 1      # multi_attack の回数
@export var label: String      # 予告に出す名前（空なら種類の既定名）
```

- `charge` = 大技の準備（このターンは何もしない。次の行動が大技であることを予告する）。
- `buff` = 以後の攻撃力 +value%。`poison` = ターン終了時に value ダメージ（ブロック無視、ターンごとに 1 減る）。
  `jam` = 次のターンの回転権 −value（最低 1）。目押しの視認性・入力精度には触れない（CLAUDE.md 決まり 9）。
- 予告: `Battle.enemy_intent()` → `{ kind, value, hits, label, damage }`（damage は強化込みの 1 発のダメージ）。
- 予想被ダメージ: `Battle.preview_incoming()` → `{ damage, blocked, hp_after, poison }`（状態を変えない計算だけ。毒を含む）。
- HUD が読める値（`Battle`）: `enemy`（EnemyData）、`enemy_name`、`enemy_max_hp`、`enemy_hp`、`enemy_block`、`enemy_strength_percent`（強化の累計 %）、
  `player_hp`、`player_max_hp`、`player_block`、`player_poison`（毒。敵のターンの終わりにこの量を受けて 1 減る）、
  `spin_penalty`（回転妨害。次のターンの開始で回転権から引いて 0 に戻る）、`gem_stacks`、`damage_percent()`。
- 敵のターンの出来事（`enemy_turn_resolved`）: 多段攻撃は `damage_player` が回数ぶん（`hit` = 何発目）。
  `enemy_block` / `enemy_buff {percent}` / `poisoned {amount}` / `jammed {amount}` / `enemy_charge {next_label}`、
  毒のダメージは `damage_player {self: true, source: &"poison"}`。最後に必ず `enemy_action {kind, label, value, hits}`（どの行動だったか）。

## 5. 防御回転

`SlotGame.set_guard_spin(on: bool)`。次のレバーオンを防御回転にする（Shift+Space）。
基礎ブロック `GameRules.guard_spin_block` を得て、敵へのダメージは `guard_spin_attack_percent`%（回復・ブロック・宝石には掛けない）。
乱数の消費は通常回転と同じ。`turn_resolved` の result に `guard_spin: bool`。

## 6. 実装状況

| 項目 | 状態 |
| --- | --- |
| この文書の API の形 | 決定（2026-12-22 未明） |
| EnemyData・行動・予告・予想被ダメージ・敵 14 体 | 実装済み（2026-12-22） |
| RunState・マップ・報酬・ショップ・休憩・イベント 8 種・セーブ | 実装済み（`tests/test_run.gd`）。数値の調整は未 |
| 戦闘レリック 19 種（役の成立条件を壊す 5 種を含む、`data/relics/battle/`） | 実装済み（テストは途中） |
| レア改造（強敵・宝箱・ボス・ショップ）と共鳴のレリック 8 種 | 実装済み（2026-12-23、`tests/test_rare_reel.gd`、`docs/RESONANCE.md` 9・10 章） |
| 防御回転・戦闘の記録 | 実装済み（テストは途中） |
| 装備（7 章）・パス | 実装済み（`tests/test_run.gd` の装備 50 項目余り）。画面は未接続 |

## 7. 装備（`docs/EQUIPMENT_SYSTEM.md`、2026-12-22 に土台を実装、D-037）

**装備の決まりは D-132 で替わった。`docs/EQUIPMENT_SYSTEM.md` 16 章を見る。** ランの中の入手・付け替え・強化・持ち込みは無い。この章は以前の決まり（比較用の旗で動く）。

- ランは初期の筐体「石の祠」を付けて始まる。持ち込み（`start(..., bring)`）は `collection.owned` にある装備だけ。空いている合うスロットに付く。
- 入手: 強敵の報酬（60%）、ボスの報酬（3 択。そのボスのシリーズを優先）、ショップ（1 品）、持ち込みなしの見返り（レア以上 3 択）。
  報酬・ショップの `kind` は `&"equipment"`。報酬は `choices` から `take_reward(i, choice)` で選ぶ（1 択でも choice = 0）。
  受け取った装備は、合う部位のスロットが空いていれば自動で付く。埋まっていれば手持ちに入るだけ（画面で `equip` する）。
- 付け替え・外す・分解は戦闘の外ならいつでも（`can_change`）。筐体は外せない（付け替えはできる）。持ち込みと初期の筐体は分解できない。
- 部位強化: ショップで `buy_upgrade(slot)`（+1: 60、+2: 90、+3: 130 ゴールド）、休憩所の「部位を鍛える」（無料で +1）。強化値はスロットが持つ（装備を替えても残る）。魔導基板は強化しない。
- `equipment_view()`:
  - `slots`: `{ slot, item（手持ちの番号、空は -1）, id, label, upgrade, upgrade_cost（-1 は強化不可） }`。スロットは `cabinet, core_board, lever, button_left, button_center, button_right`。
  - `items`: `{ index, id, label, description, slot_kind, rarity, set_id, set_label, glow, origin（starter / brought / run）, equipped }`。
  - `sets`: `{ id, label, count, counts: [2,3,5], texts: [...] }`（付けているシリーズだけ）。
- ボスを倒すと素材（永続）が `collection.materials` に入る（宵の番人 → 血の結晶、天秤の審問官 → 雷の核、蛾の仮面の主 → 鱗粉）。`last_battle.material` に素材 ID。
- ランが終わると `collection.runs` / `clears` が増え、手持ちの装備が図鑑（`codex`）に載る。`Collection` の保存は表示側（`to_dict` / `from_dict`、例 `user://collection.dat`）。
  制作は `collection.craft(EquipmentData)`（ランの外の画面から。設計図は未決 U-125 のため、いまは素材だけで作れる）。
- `SlotGame.pass_turn()`: 回転権を残してターンを終える（U-207）。RUSH 中はできない。
- 覚醒（2026-12-22 朝）: `equipment_view().awakening = { type: none/enchant/true/fusion/unique, label, texts }`。
  `equip` / `buy_upgrade` / `rest(&"forge")` / `change_series` の結果に、新しく覚醒したときだけ `awakening` が載る（覚醒の演出の合図）。
- 鍛冶屋のシリーズ変更: ショップで `change_series(index, set_id)`（`series_change_cost` ゴールド）。候補は `equipment_view().series`。手持ちの `set_id` / `series_changed` に反映。
- ボスを倒すと設計図を 1 枚得る（`last_battle.blueprint` / `blueprint_label`。素材は `material_label`・`material_count`）。制作は設計図＋素材。
- 抽選を変える基板: 結果の `pity_hit`（天井で確定した回転）、`player_events` の `{ type: free_spin, source: chain_board }`（連鎖の追加回転）。

## 報酬の流れ（D-081、2026-12-24）

**いまの流れ（D-133、2026-12-27）。** 選ぶのは 1 戦に 1 回だけで、選ぶとそのままマップへ戻る。「先へ進む」は押さない。

| 場所 | 選ぶもの | 自動で入るもの |
| --- | --- | --- |
| 通常戦 | 強化 3 つから 1 つ | ゴールド・素材 |
| 強敵・宝箱 | レリック 2 つと改造 1 つから 1 つ（`elite_pick` / `treasure_pick`） | ゴールド・素材・設計図 |
| 1・2 幕の主 | 珍しいレリック 2 つ・改造 1 つ・魔導基板 1 枚から 1 つ（`boss_pick`） | 同じ。続けて覚醒の段が開く |

賭け札に勝った通常戦だけは、選ぶ回数が増える（以前と同じ）。店のレア改造は `RunRules.shop_rare_mods` 枚。以下の、1 つずつ受け取る流れは `quick_rewards = false` のときのもの。

| 場面 | 内容 | 配置画面 |
| --- | --- | --- |
| 通常戦 | ゴールドは自動で受け取る。「強化」3 つから 1 つを選ぶと、その場で効く（絵柄の強化・刻印・装備を鍛える・素材・ゴールド・進化）。もう一度押す確認は無い | 開かない |
| 強敵・宝箱 | レリック、装備、特殊絵柄・進化・レア改造から選ぶ | 絵柄を足すときだけ、自動配置の窓（下の表） |
| ボス（1・2 幕） | レリックの 3 択、装備の 3 択、レア改造、素材と設計図 | 同上 |
| ボス（最後の幕） | 素材と設計図だけ。選ぶものはなく、そのまま踏破の記録へ（D-129） | なし |
| ショップ | 足す・特殊絵柄・削る・替える・強化のリールの品が 1 つずつ並ぶ。加えてレア改造 1 つ、レリック、装備 | 選んで買ったときだけ |
| 整備所（休憩） | 回復・強化・装備・「リールを整える」から 1 つ。整えるときは、コマの入れ替えを何回でも試せる | 全画面の編集 |

- `rewards()` の `kind: &"boost"` が通常戦の強化。`take_reward(i, choice)` の戻り値は `boost`（選んだ品）と `cells`（効いたコマ、`Vector2i(リール, 番号)`）で、`reel_edit` は付かない。計算は `BattleBoost`、値は `RunRules` の `boost_*`。
- 「絵柄の強化」は 6 コマに 1 段ずつ（D-113。以前は 3 コマ）。それ以外の場面の「足す」「強化する」は、3 本のリールへ 1 コマずつまとめて施す。強化の少ないリールから配るので、1 本に偏らない。
- `rest(&"arrange")` で整備所の並べ替えが始まる（`op: &"arrange"`、`source: &"workshop"`）。受け付けるのは入れ替えだけ。つながり（`AutoPlacer.bond_count`）が前より増えたぶんだけ、1 つ `ReelBuildRules.workshop_bond_price` ゴールドかかる。減らす・ならすのは無料。
- 確認: `tests/test_rewards.gd`、`tests/rewards_check.tscn`。

## マップの見渡しと書き込み（D-073）

| 操作 | すること |
| --- | --- |
| ホイール・2 本指・ドラッグ・W / S・上下の矢印・右スティック | 見る場所を動かす |
| Ctrl（Cmd）+ ホイール・つまむ操作 | 拡大・縮小 |
| M（パッドは Y） | 1 幕ぶんの全体を見る ⇔ 戻る。引くと道のつながりが線で出る |
| C | いまの場所へ戻る |
| 右ドラッグ、または P のあと左ドラッグ | 線を引く |
| E のあとドラッグ／Z／「全部消す」 | なぞった線を消す／1 つ戻す／自分の線を全部消す |

- **種類の札（D-123）**: まだ通っていない部屋すべてに、近くで見ても引いて見ても、印と名前の札（`MapInk._tag`）が付く。進める部屋は番号と金の枠で大きく、もう行けない部屋は暗く。選んでいる部屋か、マウスを乗せた部屋（まだ進めない部屋も）は、何ができるかを 1 行で出す。札を押しても部屋を選べる。
  マスの種類を足すときは、`RunMap3D.TYPE_NAMES`・`TYPE_NOTES`、`MapInk.TYPE_TINTS`、印の `assets/ui/icons/map_<種類>.svg` をそろえる。見え方は `tests/map_tags_look.tscn`。
- 線のデータは `MapSketch`（`RunState.sketch`、`src/core/run/`）。床の位置（x, z）で持ち、操作は `apply(席, 命令)` の 1 つの入口を通る。オンラインでは同じ命令を仲間へ送る。
- 画面は `RunMap3D`（カメラと入力）と `MapInk`（線・名前・票を 2D で重ねる）。
- 確認: `tests/map_route_check.tscn`。

## マスの配分と出来事（D-086）

1 幕の道を 1 本通ったときに踏むマスの平均（ボスを除く 12 段、2,000 枚のマップで各 5 本）。

| | 戦闘 | 強敵 | 出来事 | ショップ | 休憩 | 宝箱 |
| --- | --- | --- | --- | --- | --- | --- |
| 以前 | 5.9 | 0.7 | 2.1 | 0.8 | 1.5 | 1.0 |
| D-086 のとき（いまは D-098） | 3.8 | 0.7 | 3.8 | 1.2 | 1.6 | 1.0 |

- 重みは `RunRules.node_weights`。`max_streak` で、どの道でも戦闘（強敵を含む）と出来事は続けて 2 つまで。置けるものが無くなった段だけ、出来事が 3 つ続くことがある。
- 最初の段が戦闘、7 段目が宝箱、最後が休憩なのは以前と同じ。
- 出来事は 20 種（1 幕は 17 種）。同じランでは、出尽くすまで同じものは出ない。文と数値は `tools/data/gen_events.py`、効果のキーは `EventData` の冒頭。
- 続きの場面: 効果に `next` を書くと、結果を出さずに `page = true` の出来事へ進む（倍がけの台）。
- 手に入れたレリックと装備の名前は、結果の文に付く。
- 踏破率の試算（`run_sim` casual・buy・place=even、各 120 ラン、± は標準誤差）。戦闘が減っても難しさはほぼ変わらない。

| | 剣士 | 魔法使い | 1 ランの戦闘の数（剣士） |
| --- | --- | --- | --- |
| 以前 | 62%（±4） | 32%（±4） | 22.4 |
| いま | 61%（±4） | 40%（±4） | 16.0 |
| いま、出来事を優先して歩く | 57%（±5） | 37%（±4） | 14.5 |

## 大宝物庫（D-092）

**D-133 で、箱は 1 つになり自動で開く。** 中身の候補から 1 つ選ぶとマップへ戻る。

1・2 幕の主を倒したあとの報酬の画面（最後の幕では開かない、D-129）。封印の扉が転がって開き、金貨の山の前に宝箱が並ぶ。報酬の中身・数・抽選は「報酬の流れ」の表のまま変えていない。

| 操作 | すること |
| --- | --- |
| ← →・マウスを乗せる | 箱を選ぶ |
| Enter・クリック・数字キー | 箱を開ける（中身の選択肢が出る） |
| Esc・「ほかの箱を見る」 | 箱の一覧へ戻る（受け取りは残る。開けた箱は次からすぐ中身が出る） |
| 演出中のスペース・Enter・クリック・数字キー・パッドの A | 演出を終わりまで飛ばす |
| 「残りを置いて進む」 | 次の幕へ |

- 箱: レリック＝緑の「秘宝の箱」、装備＝青い「武具の箱」、レア改造＝赤銅の「機関の箱」。
- 箱は 3 回震え、隙間の光の色が 白 → 緑（アンコモン）→ 青（レア）→ 紫（エピック）→ 金（レジェンダリー）と上がる。最後の色が、選択肢の中のいちばん高いレア度。開ける前には分からない。
- 背景の色と飾りは幕ごとに変わる（1 幕は青緑の水晶、2 幕は歯車）。
- 設定の「演出スキップ」では、扉と開封の演出を出さない。
- 確認: `tests/treasure_hall_check.tscn`。

## 賭け札・深度・懸ける札・ボスの予兆（D-093〜D-097）

値はすべて `RunRules`。確認は `tests/test_stakes.gd`（計算）と `tests/stakes_look.tscn`（画面と操作）。

| | 中身 | 画面 |
| --- | --- | --- |
| 賭け札 | 通常戦の最初のレバーの前だけ。速攻（2 ターン以内）か無傷。勝つと強化を 3 回選べる、負けると無し。1 幕 3 枚（`wagers_per_act`、`wager_win_boosts`） | `WagerPanel`。B で切り替え、クリック、Esc で取り消し |
| 深度 | 0〜10。1 段ごとに敵の HP +8%・攻撃 +5%（`depth_*`）。記録は `Collection.depths` | `DepthPicker`（主人公を選ぶ画面とロビー） |
| 懸ける札 | 役の 6 コマを +25%、代わりに別の役を −25%（`lean_*`、`RunState.leans`） | 通常戦の報酬 |
| 作戦札 | 3 スピンの組み合わせ 1 つの効果を 2 倍（`tactic_percent`、`RunState.tactics`） | 通常戦の報酬 |
| ボスの予兆 | ランの始めに幕ごとの候補から決まる（`RunState.boss_omen()`） | `BossOmen`（マップの右上）。影は `tests/boss_shadow.tscn` で撮った `assets/art/omens/` |

深度の決まり（`RunRules.depth_laws`）は、書いてある段から先でずっと効く。

| 深度 | 決まり |
| --- | --- |
| 2 | 変異した敵が増える |
| 4 | 幕を越えたときの回復が 50% |
| 6 | 店の値段 +25% |
| 8 | 幕の主も変異する |
| 10 | 最大 HP −15% |

- 賭けに勝ったときの 2 つ目からの強化は、前を受け取ってから中身を決める（`_open_next_boost()`）。
- 懸ける札と作戦札の効果は、保存した一覧から `_vow_effects()` が毎回作る。

## 試練と工房のマス（D-098）

「出来事が多すぎる」という人間の指摘で、出来事を半分にし、空いた分を 2 種類の新しいマスにした。1 幕の道を 1 本通ったときの平均（測り方は D-086 と同じ）。

| 戦闘 | 強敵 | 出来事 | 試練 | 工房 | ショップ | 休憩 | 宝箱 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 3.7 | 0.6 | 2.0 | 1.2 | 1.2 | 0.9 | 1.5 | 1.0 |

- **試練（`Screen.TRIAL`、画面は `TrialScreen`）**: いまのリールの写しを 3 回転する。敵はいない。回転ごとに狙う絵柄が 1 つ決まっていて、刻印は自動で付く。9 回の停止の点数（PERFECT 2 点、GREAT と GOOD 1 点、MISS 0 点。`RunRules.trial_points`、D-110）と、狙った絵柄が有効ラインにそろった回転ごとの 3 点（`RunRules.trial_line_points`、ワイルドで補っても数える、D-130）の合計で報酬が決まる。止めた評価は押した瞬間の位置だけで決まり、滑りには左右されない。
  - 段階は `RunRules.trial_tiers`: 0 点から 25 ゴールド、4 点から 55 ゴールド、8 点からレリック + 20、14 点からレリック + 60、22 点から珍しいレリック + 80（満点は 27）。3 回転ともそろえば、それだけで 9 点なのでレリックに届く。届いたうちのいちばん上だけを受け取る。
  - 回すのは `TrialPlay`（本番と同じ速さ・判定・入力の補正）で、本番のストック・ボーナスの抽選・乱数には触れない。数えるのと報酬は `RunState.record_trial_spin()`。1 回転ごとにセーブされ、続きから始まる。
  - リールは 3D の筐体ではなく、リール編集の試し打ちと同じ平らな表示（`TrialReels`）。窓は本番と同じ上下 0.5 コマ＋中央 3 コマで、回転中は刻印していない絵柄を暗くし、止めたあとに早い・遅いを出す。回転中は後ろの 3D を止める（`SceneView3D.hold()`）。
- **工房（`Screen.WORKSHOP`）**: 代金なしで、強化（2 コマ、`RunRules.workshop_upgrades`）・削る（1 コマ）・複製（1 コマ、強化ごと隣へ）から 1 つ。選んだあとは、いつものリールの画面で場所を決める。強化の残りの数は `_pending_edit.repeat`。
- どちらも続けて 2 段は並ばない（`no_repeat`）。
- オンラインでは 1 人ずつ自分のリールで遊ぶ。通信の版は 9。
- 確認: `tests/trial_look.tscn`、`tests/test_run.gd`。

踏破率の試算（条件は D-086 の表と同じ。賭け札・深度など D-093〜D-097 を取り込んだあと、深度 0。± は標準誤差）。剣士はやや下がったように見えるが、差は誤差の 2 倍に届かない。

| | 剣士（240 ラン） | 魔法使い（120 ラン） | 1 ランの戦闘の数（剣士） |
| --- | --- | --- | --- |
| この変更の前 | 57%（±3） | 37%（±4） | 16.1 |
| この変更のあと | 49%（±3） | 39%（±4） | 15.7 |

この打ち手（casual）の試練の PERFECT は平均 2.2 本で、レリックに届いたのは 17%（715 回）。人間の実測ではない。
