# アーキテクチャ

## 全体像

```
入力（キー・マウス。マウスは画面の点から光線を飛ばして 3D のレバー・ボタンを直接押す）
   │  押した瞬間のロジック時刻を添えて渡す
   ▼
Cabinet3D（表示とロジックの橋渡し・時計）──読む──▶ Reel3D ×3 / ボタン ×3 / レバー / LineGlow3D / 宝石・照明
   │ 操作
   ▼
SlotMachine ── ReelModel ×3      ← ロジック層。ノード・描画・実時間に依存しない
   │ シグナル（聞くだけ）
   ▼
FxDirector3D ──▶ CameraRig3D / Backdrop3D / SparkBurst3D / DamageNumber / FlashOverlay / AudioManager
```

2D 版（`SlotCabinet` / `ReelView` / `FxDirector`）も同じロジック層・同じシグナルの上に載っている。
3D への移行でロジック層（`src/core/`）は1行も変えていない。

依存は上から下への一方向。**演出層からロジック層へ書き込む経路は存在しない。**

## ディレクトリ

| 場所 | 役割 |
| --- | --- |
| `src/core/` | ゲームロジック。`ReelModel`（リール1本）、`SlotMachine`（3リールの進行）、`RngService`（乱数）、`SlotGame`（抽選〜戦闘〜RUSH の進行）、`ReelControl`（滑りの決定）、`LineJudge`（役判定）、`Battle`（戦闘） |
| `src/core/lottery/` | `BonusLottery`（ボーナスの内部抽選と確率補正）、`ReelValidator`（配列の検査） |
| `src/core/announce/` | `AnnouncePlanner`（告知の抽選。告知専用の乱数） |
| `src/core/rush/` | `RushController`（RUSH の進行）`RushState` `MachineSetting`（設定）`RushModifiers`（レリック・装備の合算）`RushPhase`（フェーズ） |
| `src/data/` | データ定義（Resource）。`SymbolData` `SymbolSet` `ReelStrip` `Payline` `SlotConfig` `GameRules` `ReelFxConfig` |
| `src/view/` | 表示。`SlotStage`（舞台一式）`SlotCabinet`（筐体）`ReelView` `StopButton` `Lever` `LineOverlay` `SymbolAtlas` |
| `src/view3d/` | 3D 表示。`SlotStage3D`（舞台一式）`Cabinet3D`（筐体）`Reel3D`（円筒リール）`LineGlow3D`（ライン発光）`CameraRig3D`（カメラ演出）`Backdrop3D`（簡易背景） |
| `src/fx/` | 演出。`FxDirector`（進行役）と独立した演出部品、`FxSettings`（autoload） |
| `src/audio/` | `AudioManager`（autoload）、`PlaceholderSynth`（仮音源の合成） |
| `src/ui/` `src/debug/` | 画面スクリプト、デバッグパネル、演出テスト |
| `data/` | 調整値と配列・絵柄の `.tres` |
| `shaders/` | 3D: `toon.gdshader`（木・石・真鍮・宝石のセル調）`outline.gdshader` `reel_3d.gdshader` `magic_circle.gdshader` / 2D: `reel.gdshader` `background.gdshader` |
| `tools/blender/` | `build_cabinet.py`：筐体モデルを生成する bpy スクリプト |
| `assets/models/` | 生成した `slot_cabinet.glb` |
| `assets/art/` | 外部制作の画像の置き場（`docs/ASSET_SPEC.md`） |
| `scenes/` | 3D: `main_3d.tscn`（起動シーン）`fx_test_3d.tscn` `3d/slot_stage_3d.tscn` / 2D: `main.tscn` `fx_test.tscn` `slot/slot_stage.tscn` / `fx/*.tscn` |
| `tests/` | 自動テストと確認用シーン |
| `tools/sim/` | バランス検証（`rush_sim.gd`・`lottery_sim.gd`）。結果は `docs/reports/` |

責務の対応（今後追加するもの）: ゲーム進行管理・戦闘ロジック・内部抽選・成立役判定・目押し判定・
効果解決は `src/core/` に、レリック効果は `src/core/` + `data/`、セーブは `src/core/save/` に置く予定。

## 時間とフレームレート非依存

- ロジックの時刻は **マイクロ秒の整数**。`SlotCabinet` が実時間（`Time.get_ticks_usec()`）から進める。
- リールの位置は「時刻の関数」として解析的に求める（`ReelModel.pos_mk_at(t)`）。
  毎フレーム積分しないので、何fpsで描いても、何回 `advance()` を呼んでも結果は変わらない。
- 位置の単位は **mk（1/1000 コマ）の整数**。結果の計算に浮動小数を使わない。
- 操作は「押した瞬間のロジック時刻」付きでロジックへ渡す。停止位置はその時刻の位置だけで決まる。
- 操作ログ（`SlotMachine.input_log`）＋シードがあれば同じ結果を再現できる（リプレイ・将来の通信同期の土台）。
- 描画は毎フレーム `pos_mk_at(now)` を読んで描くだけ。60fps でも 240fps でも同じ速度で回る。

`tests/test_logic.gd` が、同じ操作列を 7 通りの更新間隔で流して結果が一致することを確認している。

## 1ターンの流れ

```
レバーオン ─▶ SlotGame が大当たりフラグを抽選（RngService.game）
停止 ×3   ─▶ SlotMachine が slip_provider を呼ぶ ─▶ ReelControl.choose_slip（配列とフラグから毎回計算）
全停止    ─▶ LineJudge.evaluate（成立ライン）＋ 目押し評価 ─▶ Battle.resolve_player ─▶ Battle.resolve_enemy
          ─▶ turn_resolved(result) を発行 ─▶ 表示側（main_3d.gd / BattleHud / FxDirector3D）が見せる
```

状態は全停止の瞬間にロジック側で確定する。表示はその結果を後から見せるだけなので、演出中でも次のレバーを引ける。
同じシード・同じ操作時刻なら戦闘の経過は完全に一致する（テストあり）。

## 3D の構成

**役割分担**: 3D は筐体・リール・レバー・ボタン・照明・背景・パーティクル。2D は UI（HP、ダメージ数字、
メニュー、ツールチップなど）とディーラーの絵（当面は板に貼る。後で 3D に差し替え可能）。

**筐体モデル**: `tools/blender/build_cabinet.py`（Blender Python API）で生成して GLB に書き出す。
部品はすべて名前付きの別オブジェクト（`Body` `Frame` `Deck` `Button_Base_0..2` / `Button_Cap_0..2`
`Lever_Base` / `Lever_Arm` / `Lever_Knob` `Gem_*` `Vine_L/R` `Coins` など）。`Cabinet3D` が読み込み、
マテリアル名（Wood / WoodDark / Brass / Stone / GemTeal / GemRed / ButtonCap / Inner）ごとに
セル調のシェーダーへ差し替える。部品は `Cabinet3D.parts[名前]` で個別に取り出せるので、
筐体変形やロングフリーズで部品単位の移動・発光・材質変更ができる。
スクリプトと `Cabinet3D` の寸法定数（`REEL_R` `REEL_W` など）は揃えておくこと。

**リール（`Reel3D`）**: 本物の円筒メッシュ（コードで生成）を X 軸まわりに回す。
- 1コマの角度は `TAU / コマ数`。配列のコマ数が変われば自動で変わる（21コマ固定ではない）。
- 物理エンジンは使わない。角度 = ロジックの位置（時刻の関数）× 1コマの角度。
- 「表示の角度」「論理的な停止位置」「内部成立役」は別物。バウンド・振動・始動の沈み込みは表示だけに上乗せする。
- 絵柄は 2D 版と同じアトラス＋配列テクスチャ。配列や絵柄の差し替えはテクスチャを書き換えるだけ（`rebuild_strip()`）。
- シェーダーは照明の影響を受けない（unshaded）。目押しの視認性を照明演出に左右させないため。

**マウス操作**: 物理エンジンの当たり判定は使わず、画面の点からの光線とレバーの玉・ボタンの球との交差を計算する。

**カメラ（`CameraRig3D`）**: 一人称に近い固定カメラ。ズーム、パン、振動、ドリーイン、スローモーション、
被写界深度の変更を持つ。スローは `Engine.time_scale` を使うが、ロジックの時計は実時間なので目押しには影響しない。
回転中（停止可能な間）にこれらを掛ける演出は作らない。

**有効ライン（`LineGlow3D`）**: `SlotConfig.paylines` から光の帯を作る。通常は非表示、成立時だけ発光。
複数成立時は1本ずつ順に光らせ、最後に全ラインを同時に光らせる（`play_sequence()`）。

## リールの描画（2D 版）

`ReelView` は `ColorRect` 1枚にシェーダー（`shaders/reel.gdshader`）を掛けて帯を描く。

- **絵柄アトラス**: `SymbolAtlas` が `SymbolSet` の SVG を1枚（ミップマップ付き）にまとめる。
- **配列テクスチャ**: 1コマ=1ピクセル。R=絵柄番号、G=発光量、B=減光量。配列の変更や発光はここを書き換えるだけ。
- **円筒**: 画面の高さ → 円筒の角度（asin）→ 帯の上の距離、と変換して貼る。`curvature=0` で平面。
- **陰影**: 角度による減光＋上下端の影＋ガラスの映り込み（`SlotCabinet._Glass`）。
- **モーションブラー**: 速度×強さぶんの範囲を縦に12点サンプリング。強さ0で無効（1点のみ）。
- **バックライト**: 上・中・下段で独立した光量（`ReelView.backlight`）。消灯・点滅演出に使う。
- **発光**: ミップの粗い段を後光として加算。HDR 2D では 1.0 を超えてグローに掛かる。
- **バウンド・振動・始動の沈み込み**: `ReelView` 内で完結する見た目だけの上乗せ。ロジックの位置は変えない。

## 演出

- `FxDirector` が `SlotMachine` / `SlotCabinet` のシグナルを聞いて再生する。`play(&"名前")` で単体再生もできる。
- 演出部品は独立したシーン／スクリプト（`scenes/fx/`, `src/fx/`）。`spawn()` / `play()` を呼ぶだけで使える。
- 始動演出（逆回転・フリーズ）: `SlotMachine.lever_on(t, lock_usec)` でロジック側は「その時間だけ回転開始を遅らせる」だけ。
  その間に何を見せるかは `FxDirector` が決める。
- `FxSettings`（autoload）: 画面振動の有無と強さ、ブラーの有無と強さ、点滅軽減、演出スキップ、演出用乱数。
- 新しい演出を足す手順: ①部品を `src/fx/` に作る ②`FxDirector.play()` に名前を足す ③`fx_test.gd` にボタンを足す。

## サウンド

バス構成（`audio/default_bus_layout.tres`）:

```
Master ─┬─ BGM
        ├─ SFX ─┬─ Reel
        │       └─ UI
        ├─ Jackpot      （BGM や SFX を絞っても確定音だけ通せるよう独立）
        └─ Ambient
```

`AudioManager`（autoload）の主な API: `play(id)` / `start_loop(id)` / `stop_loop(id)` /
`play_bgm(id)` / `duck_bgm()` / `pause_bgm()` / `restore_bgm()` / `stop_bgm()` / `set_bus_volume(bus, 0..1)`。

音 ID（仮音源あり）: `lever` `reel_start` `reel_loop` `reel_stop` `reverse` `button` `button_empty`
`all_stop` `impact` `spark` `glow` `hit` `freeze` `bgm_placeholder`。
`audio/sfx/<ID>.ogg|wav|mp3`（BGM は `audio/bgm/`）を置けば、その ID は自動でファイルに切り替わる。

## レンダラー

Forward+ ＋ HDR 2D ＋ WorldEnvironment のグロー。Compatibility でも同じ見た目になるよう、
シェーダーは sRGB で計算して最後に変換する（`RenderInfo.linear_canvas()`）。理由は `DECISIONS.md` D-003。

## 乱数

`RngService` がシードから2系列を作る: `game`（結果に効く）と `fx`（見た目だけ）。
Phase 1A のロジックは乱数を使っていない（内部抽選は 1B）。演出は `FxSettings.rng` を使う。

## 装備システム（予定。未実装）

仕様と統合方針は `docs/EQUIPMENT_SYSTEM.md`。構成の要点だけここに書く。

- データ: `EquipmentData` / `EquipmentSetData` / `EffectData`（`src/data`、Resource）と `data/equipment_rules.tres`。
- 状態: `Loadout`（`src/core`）。プレイヤー 1 人ぶんの装備 ID・強化値・状態カウンター・発動済み記録。ID と整数だけ。
- 計算: `LoadoutEval`（`src/core`）。セット数・覚醒段階・有効な効果の一覧を `Loadout` から求める。状態を持たない。
- 差し込み: `SlotGame` が 1 ターンの 12 段階（EQUIPMENT_SYSTEM 8.3）で効果を引き、`GameRules` / `SlotConfig` を
  書き換えずに「このターンの実効値」を作って `ReelControl` / `LineJudge` / `Battle` へ渡す。
- 表示: `EquipmentVisuals3D`（`src/view3d`）。筐体シーンの `Marker3D`（CabinetAnchor / LeverAnchor / …ButtonAnchor /
  ReelAnchor / CoreBoardAnchor / AuraAnchor / OrnamentAnchor）へ部位モデルを付け替える。
  `Loadout` の変更を聞くだけで、結果には関与しない。
- いまの `Cabinet3D` は 1 つの GLB から名前で部品を探している。装備の実装時に部位ごとの GLB とアンカーへ分ける。


## 表示側の追加（2026-12-21、D-028 以降）

どれも「見せるだけ」で、`src/core/` の結果には関与しない。調整値は `data/*.tres`。

| 役割 | クラス | データ | 入口 |
| --- | --- | --- | --- |
| 戦闘カメラの構図切り替え | `BattleCameraController`（`CameraRig3D` を動かす） | `data/battle_camera.tres` | `go(state)`、`show_then_return()`、`on_lever()` |
| 敵（3D の番人）の動き | `Boss3D` | — | `play_intro/attack/guard/hit/down` |
| 被弾・防御の障壁 | `BarrierOverlay` | — | `play(&"perfect" / &"partial" / &"guard")` |
| 当たりの演出 | `WinFx` | — | `on_result(result)` |
| 装備の強化・覚醒・系統の発光 | `EquipVfx`（部品の `material_overlay`） | `data/equip_vfx.tres` | `set_level / set_awaken / set_element` |
| 攻撃の見た目（成立役 × 系統） | `AttackFx3D` | `data/equip_vfx.tres` の `attack_shapes` / `attack_styles` | `play(symbol, element, power)` |
| 石板のリール | `Reel3D`（石板・真鍮は動的メッシュ） | `data/reel_fx_config.tres` の「石板」 | `rebuild_strip()`、`set_symbol_upgrade(index, level, color)` |

- リールは論理配列（`ReelStrip`、15〜30 コマ）と表示メッシュ（円筒 1 周ぶんの石板。祠の筐体で 11 枚）を分けている。配列が変わったら `Reel3D.rebuild_strip()` を呼ぶだけでよく、石板の大きさは変わらない。
- コマごとの個体データ（強化値・系統・エンチャント）はロジック側（別ブランチ）で定義中。表示側は「配列上の位置 → 強化値と色」を `set_symbol_upgrade` で受け取る。
- 装備・系統のロジックができたら、`main_3d.gd` のデバッグキー（U/I/O/P）の代わりに、その状態を `EquipVfx` と `AttackFx3D` へ渡す。
