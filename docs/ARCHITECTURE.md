# アーキテクチャ

## 全体像

```
入力（キー・マウス）
   │  押した瞬間のロジック時刻を添えて渡す
   ▼
SlotCabinet（表示とロジックの橋渡し・時計）──読む──▶ ReelView ×3 / StopButton ×3 / Lever / LineOverlay
   │ 操作
   ▼
SlotMachine ── ReelModel ×3      ← ロジック層。ノード・描画・実時間に依存しない
   │ シグナル（聞くだけ）
   ▼
FxDirector ──▶ ScreenShake / SparkBurst / DamageNumber / FlashOverlay / AudioManager
```

依存は上から下への一方向。**演出層からロジック層へ書き込む経路は存在しない。**

## ディレクトリ

| 場所 | 役割 |
| --- | --- |
| `src/core/` | ゲームロジック。`ReelModel`（リール1本）、`SlotMachine`（3リールの進行）、`RngService`（乱数） |
| `src/data/` | データ定義（Resource）。`SymbolData` `SymbolSet` `ReelStrip` `SlotConfig` `ReelFxConfig` |
| `src/view/` | 表示。`SlotStage`（舞台一式）`SlotCabinet`（筐体）`ReelView` `StopButton` `Lever` `LineOverlay` `SymbolAtlas` |
| `src/fx/` | 演出。`FxDirector`（進行役）と独立した演出部品、`FxSettings`（autoload） |
| `src/audio/` | `AudioManager`（autoload）、`PlaceholderSynth`（仮音源の合成） |
| `src/ui/` `src/debug/` | 画面スクリプト、デバッグパネル、演出テスト |
| `data/` | 調整値と配列・絵柄の `.tres` |
| `shaders/` | `reel.gdshader`（リール）、`background.gdshader` |
| `scenes/` | `main.tscn`、`fx_test.tscn`、`slot/slot_stage.tscn`、`fx/*.tscn` |
| `tests/` | 自動テストと確認用シーン |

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

## リールの描画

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
