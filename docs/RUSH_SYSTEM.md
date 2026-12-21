# RUSH・設定・SECOND WIND 仕様

2026-12-21 の人間の指示（DECISIONS D-029）をまとめたもの。**ロジック・データ・テスト・シミュレーションは実装済み。HUD と演出は表示側の接続待ち。**
数値はすべて暫定で、外部データにある。「提案」「暫定」と書いた箇所は Claude の案で、人間の承認前（未確定は 12 章）。

| 置き場所 | 中身 |
| --- | --- |
| `data/rush_rules.tres`（`RushRules`） | ランク・攻撃倍率・設定別継続率・ストック・SECOND WIND・設定の範囲・安全装置・フェーズ上限 |
| `data/relics/rush/*.tres`（`RushRelicData`） | 専用レリック 10 種。効果は値の組み合わせ |
| `data/bonus_lottery.tres`（`BonusLotteryRules`） | BAR・赤 777・虹 777 の内部抽選と目押しの恩恵（`docs/SLOT_SPEC.md` 8 章） |
| `data/rush_fx_config.tres`（`RushFxConfig`） | 演出の合図と所要時間（フル・短縮・スキップ） |
| `data/rush_sim_config.tres`（`RushSimConfig`） | シミュレーションの前提 |
| `src/core/rush/` | `RushController`（進行）`RushState`（状態）`MachineSetting`（設定）`RushModifiers`（レリック・装備の合算）`RushPhase`（フェーズ） |
| `tests/test_rush.gd` | 自動テスト 65 件 |
| `tools/sim/rush_sim.gd` / `run_rush_sim.sh` | バランス検証。結果は `docs/reports/RUSH_SIM_REPORT.md` |

## 0. 以前の RUSH との関係

指示では「従来の固定回転数型 RUSH を廃止」とあったが、コードにも設計書にも固定回転数型の RUSH は無かった
（`BATTLE_SYSTEM.md` 5 章で「名前だけ決まっていて中身が未定義」U-204）。今回の仕様で U-204 と U-117（大当たりの中身）を決着とした。
赤 7 が揃ったときの「威力 40 の攻撃」は、ボーナス役の戦闘効果として残している。

## 1. RUSH のランクと突入

| ランク | 名前 | 基本攻撃倍率 | 突入 |
| --- | --- | --- | --- |
| 0 | JACKPOT RUSH | 2 倍 | 通常時に赤 777 を揃える |
| 1 | HEAVEN'S GATE | 3 倍 | 通常時に虹 777 を揃える（提案 U-401）、昇格、天国への扉 |
| 2 | GOD'S DOMAIN | 5 倍 | 昇格のみ |
| — | SECOND WIND | 通常倍率 | 継続失敗・ストック 0 のとき（5 章） |

- 突入する絵柄とランクは `RushRules.entry_rank_by_symbol`。ランクは配列なので数を増やせる。
- 攻撃倍率は敵へのダメージにだけ掛かる（`Battle.resolve_player` の `attack_percent`）。回復・ブロック・宝石には掛けない（提案 U-406）。
- 目押しの PERFECT で揃えると、突入と同時に昇格抽選（暫定 30%）とストック +1（`SLOT_SPEC.md` 8.6）。

## 2. 設定

- プレイヤーの筐体ごとに設定 1〜6（`MachineSetting`）。ラン開始時は 1、ラン終了（`SlotGame.start_run`）で戻す。
- 変更の入口は `SlotGame.change_setting(差分, 出どころ)` と `add_rush_relic(レリック)` の 2 つだけ。
  出どころは `relic` / `board`（魔導基板）/ `shop` / `event` / `boss_reward` / `debug`。履歴を残す。
- 固定（裏モード）中は増減しても値が変わらない。固定を外すと積み上げた値に戻る。
- 継続率の表（`RushRules.continue_bp_table`、1 万分率）:

| 設定 | 通常 | 上位 | 最上位 |
| --- | ---: | ---: | ---: |
| 1 | 70% | 85% | 90% |
| 2 | 71% | 86% | 91% |
| 3 | 72% | 87% | 92% |
| 4 | 73% | 88% | 93% |
| 5 | 74% | 89% | 94% |
| 6 | 75% | 90% | 95% |

- 設定はボーナスの内部抽選の確率も変える（`SLOT_SPEC.md` 8.2）。継続率の加算（装備など）は上限 98%（`continue_bp_cap`）。

## 3. 1 回転ごとの処理（`RushController.on_spin_end`）

1. 成立役の戦闘効果（`Battle`。RUSH 中はランクの攻撃倍率）
2. ストック獲得・昇格（役 → 目押しの恩恵の順）
3. 継続抽選（乱数は最低保証中も必ず 1 回引く。保証の有無で以後の乱数がずれないように）
4. 成功 → 次の回転（ストックは使わない）
5. 失敗 → ストックを確認
6. ストックがあれば 1 個使って続行
7. 無ければ SECOND WIND（未使用なら）
8. それも無ければ RUSH 終了

- 突入時は最低 1 回転を保証（`min_guaranteed_spins`）。継続抽選は 1 回転目の終わりから。SECOND WIND からの復帰後も同じ。
- 2 の結果で 5〜6 が救われる（その回転で得たストックで、その回転の失敗を救える）。
- RUSH 中は敵の通常行動を止める。敵は RUSH が終わった回転のあと、またはフェーズの上限で区切った回転のあとに動く（9 章）。
- 連チャン数 = 消化した RUSH 回転数（SECOND WIND の回転は数えない。提案 U-405）。
- 戦闘が決着したら RUSH は終える（`end_rush_on_battle_end`、提案 U-410）。

## 4. ストックと昇格

| 役（RUSH 中） | 効果 |
| --- | --- |
| BAR | ストック +1 |
| 赤 777 | ストック +2 |
| 虹 777 | ランク +1。最上位ではストック +3 |
| 目押し PERFECT | 昇格抽選（暫定 30%）＋ストック +1 |
| 目押し GREAT | ストック +1 |

- ボーナスは 1 回転に 1 回の発動として数える（複数ラインに揃っても 1 つ。提案 U-402）。
- **ランク別の倍率（U-411、2026-12-21 の人間の指示）**: 獲得するストックは JACKPOT RUSH 100%、HEAVEN'S GATE 35%、GOD'S DOMAIN 15%（D-034。最初の指示は 50%・25%）
  （`RushRules.stock_gain_percent_by_rank`）。上の表のすべての経路（絵柄・目押し・最上位の昇格・レリック・SECOND WIND の復帰）に掛かる。
  端数は 1 回の RUSH の中で積み立て（`RushState.stock_fraction`、1/100 個単位）、100 たまったら 1 個にする。乱数は使わないので期待値どおり。
  継続率とボーナスの成立確率は変えない。
- 減らしたストックを攻撃に振り替える案（検討中）: 減らした 1 個ぶんにつきその RUSH の攻撃倍率 +`stock_cut_attack_percent`%（上限 `stock_cut_attack_cap_percent`）。
  既定は 0（振り替えない）。+10%・上限 100% の試算は `docs/reports/RUSH_TUNING_REPORT.md`。
- ストック上限 5。超えたぶんは捨て、`stock_gain` の `overflow` と `RushState.stock_lost_to_cap` に記録する。
- 追加のストック獲得条件（装備・セット効果）は `RushModifiers.add_stock_trigger(絵柄, 確率bp, 個数, 出どころ)`。
  雷鳴の祝福もこの形。効果ごとの分岐をコードに書かない。

## 5. SECOND WIND

- 基本 3 回転、1 回転ごとに 10% で復帰。3 回転での復帰率は 1 − 0.9³ = 27.1%（テストで 10 万回実測して確認）。
- 成功 → 直前のランクへ復帰。失敗（全回転外れ）→ 通常戦闘へ。
- 1 回の RUSH につき 1 度（`second_wind_uses_per_rush`）。復帰後も、昇格しても使用済みのまま。
- 攻撃倍率は通常（100%）。成立役の戦闘効果は普段どおり。
- SECOND WIND 中に揃えたボーナスはストック・昇格にしない（暫定 `second_wind_allows_stock = false`、U-404）。

## 6. 専用レリック（`data/relics/rush/`）

| ファイル | 名前 | 効果（データの値） |
| --- | --- | --- |
| setting_key | 設定師の鍵 | `setting_delta = 1` |
| golden_board | 黄金の基板 | `setting_delta = 2`、`max_hp_percent = -20` |
| ura_mode | 裏モード | `setting_fixed = 1`、`attack_bonus_percent = 50`（暫定。通常時にも掛かる、U-407） |
| heaven_door | 天国への扉 | `rank_on_first_max_setting = 1`（設定 6 に初到達で HEAVEN'S GATE。通常時なら突入、RUSH 中なら昇格） |
| embers | 残り火 | `second_wind_extra_spins = 1` |
| indomitable | 不屈の魂 | `second_wind_last_spin_percent = 200`（最終回転 20%） |
| rebirth_feather | 転生の羽 | `second_wind_return_stock = 1` |
| miracle_wind | 奇跡の風 | `second_wind_return_rank_up = 1` |
| endless_festival | 終わらぬ祭典 | `entry_stock = 1` |
| thunder_blessing | 雷鳴の祝福 | 雷成立時 25%（暫定）でストック +1 |

レリックの入手経路（報酬・ショップ）はまだ無い。`SlotGame.add_rush_relic()` を呼べば効く。

## 7. 演出（表示側が後からつなぐ）

ロジックは出来事を `SlotGame.rush_event(event)` で 1 件ずつ流し、HUD の値が変わるたびに `rush_changed(snapshot)` を流す。
`RushFxConfig.cue_for(event, rules)` が出来事を演出の合図と部品に対応づける。部品の実装は表示側。

| 出来事 | 合図 | 部品（仕様 7 章） |
| --- | --- | --- |
| `rush_enter` / `rank_up`（JACKPOT RUSH） | `enter_jackpot_rush` | 専用 BGM、筐体の属性発光強化、専用停止音、連チャン数、累計ダメージ |
| 同（HEAVEN'S GATE） | `enter_heavens_gate` | 全リール逆回転、一時的な無音、天空に門が出現、門が開いて光、コーラス BGM、白銀と黄金のエンチャント |
| 同（GOD'S DOMAIN） | `enter_gods_domain` | 特殊フリーズ、時間停止、神殿の覚醒、筐体の最終形態、虹色エンチャント、専用 BGM と確定音 |
| `stock_consume`（HEAVEN'S GATE） | `stock_revive_heavens_gate` | 門が閉まり始め、閉まり切る直前に再開放 |
| `second_wind_start` | `second_wind_start` | 発光が消える、BGM 停止、風の音、古代文字の明滅、残り回転数 |
| `second_wind_return` | `second_wind_return` | 風の逆流、直前の RUSH のエンチャント再点灯 |
| `continue_roll`（成功）、`stock_gain`、`rush_end`、`heaven_door`、`setting_changed` | 同名など | 連チャン数の加算、ストック獲得、リザルト など |

- すべての合図にフル・短縮の所要時間がある。`skip_level` を SKIP にすると 0。演出は結果に影響しない（決まり 2）。
- 特殊フリーズ・逆回転のようにレバーオンからリール始動を遅らせる演出は、既存の `SlotMachine.lever_on(t, lock_usec)` を使う。

## 8. HUD（`RushController.hud_snapshot()`）

`rush_name`（現在の RUSH 名称）、`continue_bp`（現在の継続率）、`setting`、`chain`（連チャン数）、`stock` / `stock_max`、
`total_damage`（累計ダメージ）、`attack_percent`（攻撃倍率）、`second_wind_available`（使用可否）、`second_wind_left`（残り回転）、`active`、`mode`。
いまは F1 のデバッグ表示に 1 行で出している。正式な HUD は表示側の作業。

## 9. 回転権とフェーズ（マルチプレイ）

- RUSH の回転は基本回転の回転権とは別に数える（`RushPhase`）。全員の基本回転のあとに RUSH フェーズを開き、RUSH 中の人が同時に消化する。
  RUSH に入っていない人は観戦（出来事は `rush_event` で流れるので、観戦側も同じものを見られる）。
- 1 フェーズの消化上限（ソロ `spins_per_phase_solo` = 0 は無制限、協力 `spins_per_phase_multi` = 10 暫定）。残りは次ターンの RUSH フェーズへ繰り越す。
  繰り越しが起きたターンは、敵がそのターンの最後に行動する（RUSH 中でも。U-409）。
- いまのゲームは「1 ターン = 1 回転」のまま（D-026 の 1 ターン 3 回転は未実装）。ソロでは RUSH が終わるまで敵は動かない。
- 通信はまだ無い。待機時間の見積もりは `docs/reports/RUSH_SIM_REPORT.md` 5 章。

## 10. 無限ループの防止

- 1 回の RUSH の回転数上限 `max_spins_per_rush`（暫定 500）。達したら `rush_end`（`reason = safety_cap`）。
- 継続率の上限 98%、ストック上限 5、SECOND WIND は 1 回の RUSH に 1 度。
- 追加回転・装備・覚醒は、RUSH の回転を「その場で再帰的に回す」ことはしない（権利を積むだけ）。
- テスト: 全レリック・設定 6・毎回ボーナスが揃う最悪条件でも上限内で終わること（`_test_termination`）。

## 11. バランス検証（`docs/reports/RUSH_SIM_REPORT.md`）

各条件 10 万回。モード別・設定別の平均連チャン、ストックと SECOND WIND の寄与、レリック別、最悪ケース、
10/30/50/100 連の到達率、平均総ダメージ、平均消化時間（フル・短縮・スキップ）、協力プレイの待機時間（上限 無制限/20/10/5）。
内部抽選の 100 万回検証は `docs/reports/LOTTERY_REPORT.md`。

**主な所見（暫定値のまま）:**
- 上位・最上位ではストックの獲得が消費を上回り、上限 500 回転まで止まらない RUSH が多い（GOD'S DOMAIN・設定 6 で過半数）。
  継続率 90〜95% では失敗が 1 回転あたり 5〜10% しか起きないのに、ボーナスの成立（設定 6 で約 7%）と目押しの恩恵でストックが同程度以上に入るため。
  対策案（U-411）: 上位ランクのストック獲得を減らす、ストックで救える回数に RUSH ごとの上限を置く、上位ランクでボーナス確率を下げる（`rush_percent`）、継続率を下げる。
- 協力プレイで上限を無制限にすると観戦の最大待機が数十分になる。上限 10 回転で最大 1 分強。

**ストック倍率と判定幅の調整後（D-033、`docs/reports/RUSH_TUNING_REPORT.md`、各 2 万回）:**
- プレイヤーの腕前は `docs/reports/AIM_REPORT.md` の実測から作った（上手 = 絵柄を知っていて ±250mk、人間 = 告知から推測して ±500 / ±1000mk、最悪 = 毎回 PERFECT）。
- 判定幅を広げただけ（倍率 100%）だと PERFECT が増えて暴走が悪化する（上手の GOD'S DOMAIN 設定 6 で 500 回転到達 41.6% → 51.7%）。
- 倍率 100/50/25 で、旧想定と人間 ±1000 は全設定 1% 未満を達成。人間 ±500 は GOD'S DOMAIN 設定 6 で 1.04%、上手は HEAVEN'S GATE 2.0%・GOD'S DOMAIN 3.7% で未達。
- **採用（D-034）**: 100/35/15。上手でも最大 0.14%（最悪の想定では 1.6%）。100/25/10 は最悪でも 0.1% 未満だが、上位 RUSH の平均連チャンが 20〜30 まで縮む。
- 攻撃への振り替え（減らしたストック 1 個ぶんにつき攻撃 +10%）は連チャンを変えず、上位 RUSH の総ダメージを 1〜2 割増やす。

## 12. 未確定事項

| 番号 | 内容 | いまの暫定 |
| --- | --- | --- |
| U-401 | 通常時に虹 777 を揃えたら何に突入するか | HEAVEN'S GATE |
| U-402 | ボーナスが複数ラインに揃ったとき、ストックはライン数ぶんか | 1 回ぶん |
| U-403 | 通常時の BAR（RUSH に入らない）の扱い。目押しの恩恵のストックは捨てるか | 戦闘効果（威力 20）だけ。ストックは捨てる |
| U-404 | SECOND WIND 中のボーナスはストック・昇格になるか | ならない（フラグは消費する） |
| U-405 | 連チャン数の数え方 | RUSH 回転数（SECOND WIND は数えない） |
| U-406 | 攻撃倍率が回復・ブロック・宝石に掛かるか | 掛からない |
| U-407 | 裏モードの「攻撃倍率上昇」の量と、通常時にも掛かるか | +50%、通常時にも掛かる |
| U-408 | 雷鳴の祝福の「一定確率」 | 25% |
| U-409 | 協力プレイで RUSH を繰り越すとき、敵はそのターンに行動するか（「RUSH 中は敵が止まる」と衝突） | 行動する（でないと他の人のターンが進まない） |
| U-410 | 戦闘が終わったら RUSH はどうなるか（次の戦闘へ持ち越すか） | 終える。ボーナスのフラグは持ち越す |
| U-411 | 上位ランクのストック過多（11 章） | 決着: 倍率 100/35/15（D-033・D-034） |
| U-412 | PERFECT の「上位 RUSH 昇格抽選」の確率 | 30% |
| U-413 | 持ち越した RUSH があるプレイヤーの、次ターンの基本回転の扱い（通常回転か RUSH 回転か） | シミュレーションでは基本回転をしない扱い。実装は 1 ターン 3 回転の導入時に決める |
| U-414 | 黄金の基板の HP 低下は、ラン中に何度も取ったら重なるか | 重なる（加算） |
