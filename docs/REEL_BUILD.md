# リール構築（デッキ構築にあたる改造）

2026-12-21 の人間の指示（リール構築・動的 3D 生成・攻撃 VFX 仕様）のうち、ロジック側をまとめたもの。
3D メッシュ・UI・VFX は表示側（`src/view3d`・`src/ui/reel_editor.gd`）。**ロジック・データ・テストは実装済み、画面からの操作は未接続。**

## 1. データの持ち方

- **定義**（変わらない）: `SymbolData`（`data/symbols/*.tres`、特殊絵柄は `data/symbols/special/`）、`EnchantData`（`data/enchants/`）。`ReelCatalog.load_default()` が読む。
- **ランのデータ**（ランごと）: `ReelBuild` = リール 3 本 × `ReelCell` の配列。
  `ReelCell`: instance_id, symbol_id, symbol_type, upgrade_level, element, enchantment_id, effect_id, texture, rarity, is_locked。
- 役の判定は従来どおり `SlotConfig.strips`（`ReelBuild.role_strips()`）。特殊絵柄は元の絵柄（`SymbolData.base_symbol`、例: 吸血の剣 → 剣）として揃う。
- 表示側は `build.display_symbols(reel)`（コマの絵柄 ID）と `build.cell_visual(reel, index)`（強化段階・属性・エンチャント・レア度）で見た目を引く。
- セーブ: `ReelBuild.to_dict()` / `from_dict()`。

編集の画面・隣接シナジー・おすすめ配置・試し打ちは `docs/REEL_CUSTOMIZATION.md`。

## 2. 改造の操作（`ReelBuildEditor`）

追加・削除・変換・複製・強化・入れ替え・エンチャントの 7 種。`SlotGame.begin_reel_edit(source)` で始め、`commit_reel_edit(editor)` で確定する。
入手経路（source）: battle_reward / shop / smith / event / debug。戦闘中は始められない。取り消し（undo）あり。

## 3. 制限（`data/reel_build_rules.tres`、すべて暫定）

| 項目 | 値 |
| --- | --- |
| 初期 / 最小 / 最大コマ数 | 21 / 15 / 30 |
| 同じ絵柄（1 リール） | 6 まで |
| ワイルド（1 リール） | 2 まで |
| ボーナス絵柄（BAR・赤 7・虹 7） | 通常の改造では触れない |
| 戦闘報酬で行える操作 | 1 回（ショップ・鍛冶・イベントは制限なし） |
| 強化の上限 / 1 段の威力 | 3 段 / +25% |

確定時に、ボーナス絵柄が揃えられなくならないか・蹴飛ばせなくならないか（`ReelValidator`）を検査する。不正な構成は確定できない。
コマ数が変わったら `SlotMachine.rebuild_reels()` でリールのモデルを作り直す（表示は `reel_build_changed` で作り直す）。

## 4. 特殊絵柄とエンチャント

| 絵柄 | 成立する役 | 効果 |
| --- | --- | --- |
| 吸血の剣 | 剣 | 与ダメージの 10% を回復 |
| 双刃の剣 | 剣 | 2 回攻撃 |
| 呪われた剣 | 剣 | HP を 2 消費して威力 3 倍 |
| 反射の盾 | 盾 | このターン、防いだダメージを反撃 |
| 蓄電の雷 | 雷 | 次の雷撃の威力 +50% |
| 不死の心臓 | ハート | ラン中の最大 HP +1 |
| 強欲の宝石 | 宝石 | ゴールド獲得量増加（ゴールドは未実装。出来事だけ出す） |

エンチャント: 炎（威力 +20%）、氷（防いだダメージの 30% を反撃）、雷（次の同じ役 +25%）、血（与ダメージの 5% を回復）。

## 5. 重複発動のルール

- 威力系（威力・攻撃回数・強化）は**ラインごと**に掛かる。同じコマが 2 ラインに乗れば 2 ラインとも強くなる。
- 発動系（回復・反撃・蓄電・最大 HP・ゴールド・HP 消費）は**1 回転につきコマごと 1 回**。複数ラインに乗っても 1 回だけ。

## 6. テスト

`tests/test_reelbuild.gd`（45 項目）: 7 種の操作、制限、15〜30 コマでの判定と停止、セーブとロード、不正な構成の拒否、重複発動のルール。

## 7. 未確定事項

| ID | 内容 | 暫定 |
| --- | --- | --- |
| U-301 | 各操作の費用（ゴールド・素材）。ゴールドの仕組みが無い | 費用なし |
| U-302 | 強化の上限と 1 段の効果 | 3 段・+25% |
| U-303 | 確定時の検査（全押し位置の総当たり）は 1 回数秒かかる | 確定時だけ実行 |
| U-304 | 特殊絵柄の入手経路と出現率 | 未定 |
