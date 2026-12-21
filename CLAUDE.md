# JACKPOT RAID — 開発ガイド（Claude / 開発者向け）

パチスロ×ローグライクデッキ構築のインディーゲーム（仮題）。Godot 4.8 / GDScript / 2D。
このファイルはセッションをまたいで開発を続けるための入口。作業前に必ず
`docs/PROGRESS.md`（いまどこまで出来ているか）と `docs/DECISIONS.md`（なぜそうしたか）を読むこと。

## 現在地

- **Phase 1A（リール単体）実装済み。人間による操作感の確認待ち。**
- 美術の方向性は `docs/DECISIONS.md` D-011（古代文明の神秘的な賭博場）。いまの見た目は 1A の仮素材で未反映。
- 次は Phase 1B（内部抽選・滑り制御・目押し判定）。着手前に `docs/SLOT_SPEC.md` の「要相談」を解決する。

## コマンド

```sh
GODOT=/path/to/Godot_v4.8-stable          # 4.8 stable を使う
$GODOT --headless --path . --import       # 初回・アセット追加後（.godot/ を生成）
$GODOT --path .                           # ゲーム起動（main.tscn）
$GODOT --path . res://scenes/fx_test.tscn # 演出テストシーン
$GODOT --headless --path . -s tests/test_logic.gd   # ロジックの自動テスト（必須・数秒）
$GODOT --path . res://tests/input_check.tscn        # キー・マウス入力の確認（要ディスプレイ）
$GODOT --path . res://tests/capture.tscn -- <出力先> [main|fx]  # スクリーンショット撮影
```

ディスプレイのない環境では `xvfb-run -a -s "-screen 0 1920x1080x24"` を前に付ける。
Compatibility での確認は `--rendering-method gl_compatibility --rendering-driver opengl3` を付ける。

## 絶対に守ること

1. **ロジックと表示の分離。** `src/core/` はノード・描画・autoload・実時間に依存しない。
   時刻は必ず引数（マイクロ秒の整数）で受け取る。浮動小数を結果の計算に使わない。
2. **演出は結果に影響しない。** 演出は `SlotMachine` のシグナルを聞くだけ。
   演出の追加・変更でロジックを書き換える必要が出たら設計が間違っている。
3. **乱数は2系列。** ゲーム進行用（`RngService.game`）と演出用（`FxSettings.rng` / `RngService.fx`）を混ぜない。
4. **調整値は外部データ。** 結果に効く値は `data/slot_config.tres`（SlotConfig）、
   見た目だけの値は `data/reel_fx_config.tres`（ReelFxConfig）。コードに直書きしない。
5. **未検証を検証済みと書かない。** `docs/PROGRESS.md` の「検証状況」を必ず更新する。
6. 既存作品の固有デザイン・素材・音源・コードは使わない。素材は自作（`assets/`）か、ライセンスを確認して記録したものだけ。
7. 現金を賭ける機能・有料抽選は実装しない。
8. ゲームの根幹に関わる仕様変更は、実装前に人間へ相談する（`docs/DECISIONS.md` に記録）。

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
| `docs/ROADMAP.md` | フェーズ計画 |
| `docs/DECISIONS.md` | 決定事項と理由、未決事項 |
| `docs/PROGRESS.md` | 進捗・検証状況・未解決事項 |
