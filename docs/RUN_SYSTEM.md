# ラン構造（マップ・敵・報酬・ショップ・休憩・イベント・レリック）

2026-12-22 未明、人間の指示「ゲームとして完成に近づけて。決められないところは飛ばして、基本は推奨で」による。
**ロジックとデータはロジック側（ブランチ `claude/project-thread-q6culi`）、画面は表示側（`src/ui/run/`・`scenes/run/`）。**
この文書は両者の取り決め。数値はすべて暫定で、外部データ（`data/run_rules.tres` ほか）に置く。

> 状態: **API の形を先に決めた段階**（下の「実装状況」を見る）。画面はこの形に合わせて先に作ってよい。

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
func rest_options() -> Array[Dictionary]   # { kind: &"heal" / &"upgrade", label, description, enabled }
func rest(kind: StringName) -> Dictionary  # { ok, error?, reel_edit?: {...} }
# --- イベント ---
func event_view() -> Dictionary            # { id, title, text, options: [{ label, description, enabled }] }
func choose_event(index: int) -> Dictionary   # { ok, result_text, reel_edit?: {...} }
# --- リール改造（報酬・ショップ・休憩・イベントから） ---
func pending_reel_edit() -> Dictionary     # 改造待ち { op, arg, source, label }。無ければ {}
func apply_reel_edit(game: SlotGame, target: Dictionary) -> Dictionary
        # target = { reel, index }（追加は { reel, at }）。中で begin_reel_edit → 操作 → commit。{ ok, error?, problems? }
func cancel_reel_edit() -> void            # 改造をやめる（報酬は消費したまま）
# --- レリック ---
func relics() -> Array[Dictionary]         # 持っているレリック { id, label, description, kind }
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
- 予想被ダメージ: `Battle.preview_incoming()` → `{ damage, blocked, hp_after }`（状態を変えない計算だけ）。

## 5. 防御回転

`SlotGame.set_guard_spin(on: bool)`。次のレバーオンを防御回転にする（Shift+Space）。
基礎ブロック `GameRules.guard_spin_block` を得て、敵へのダメージは `guard_spin_attack_percent`%（回復・ブロック・宝石には掛けない）。
乱数の消費は通常回転と同じ。`turn_resolved` の result に `guard_spin: bool`。

## 6. 実装状況

| 項目 | 状態 |
| --- | --- |
| この文書の API の形 | 決定（2026-12-22 未明） |
| EnemyData・行動・予告・予想被ダメージ | 実装中 |
| RunState・マップ・報酬・ショップ・休憩・イベント | 未実装 |
| 戦闘レリック（役の成立条件を壊す系） | 未実装 |
| 防御回転 | 未実装 |
