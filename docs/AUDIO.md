# 音響（効果音・Audio Bus・サウンドテスト）

効果音はすべて Python（NumPy / SciPy）でプロシージャルに合成した自作音源。既存機種の音源の抽出・流用・模倣はしていない。
有料の素材・API は使っていない（D-033）。

**聴いての確認はまだ。** 開発環境に音声出力がないため、波形・スペクトログラム・ピーク値・音量・継ぎ目の数値検証だけを行った
（`docs/reports/AUDIO_REPORT.md`）。音の良し悪し・気持ちよさは人間が聴いて判断する。

## ファイル

| 場所 | 内容 |
| --- | --- |
| `tools/audio/dsp.py` | 合成の部品（帯域制限したノコギリ波・矩形波、FM、倍音合成、ピッチスイープ、ADSR、フィルター、ノイズバースト、金属・鐘・ガラスの共鳴、サブベース、ディレイ、畳み込みリバーブ、ステレオ定位、サチュレーション） |
| `tools/audio/sounds.py` | 音ごとの設計図（1 関数 = 1 音源）。説明・バス・候補グループ・VFX 同期の時刻もここ |
| `tools/audio/build_sfx.py` | 全音源を書き出す。音量合わせ・トゥルーピーク制限・端のフェード・ループの継ぎ目処理・検証レポート・試聴用まとめ |
| `tools/audio/set_import_flags.py` | `.wav.import` を無圧縮 PCM・ループ音源は前方ループにそろえる |
| `tools/audio/make_bus_layout.gd` | `audio/default_bus_layout.tres` を作り直す |
| `assets/audio/sfx/*.wav` | 音源（48kHz / 16bit PCM / ステレオ） |
| `assets/audio/sfx/sfx_manifest.json` | 一覧（分類・バス・説明・候補グループ・既定の候補・長さ・VFX 同期の時刻） |
| `src/audio/audio_manager.gd` | 再生・候補の採用・BGM のダッキング・スロー時のローパス |
| `scenes/sound_test.tscn` | サウンドテスト画面 |
| `tests/sound_check.tscn` | 組み込みの自動確認 |

## 作り直す手順

```sh
pip install numpy scipy matplotlib
python3 tools/audio/build_sfx.py            # 全音源（数秒）。--plots で build/audio_plots/ に波形とスペクトログラム
$GODOT --headless --path . --import          # 新しい WAV を取り込む
python3 tools/audio/set_import_flags.py && $GODOT --headless --path . --import
$GODOT --headless --path . res://tests/sound_check.tscn
```

`build/audio_preview/` に試聴用のまとめ（候補を並べた `compare_*.wav`、通常スピン→大当たり→RUSH の通し
`sequence_spin_jackpot_rush.wav`）が出る。ゲームでは使わない（Git にも入れない）。

## 音の設計

- **調をそろえる。** 主音は D（レ）。停止音（第一 D6、第二 A6、第三 D5＋A5）・先告知・確定音・RUSH の和音が同じ調に乗る。
  3 つの停止で D の和音が完成し、続く確定音・RUSH 突入が同じ和音を広げる。
- **音量より静寂・音程・タイミング。** 確定音は 0.03〜0.15 秒を完全な無音にし、RUSH 突入は 0.80〜1.00 秒を無音にしてから衝撃を置く。
  先告知の 3 段階は音量をそろえ（最大 300ms の RMS が同じ）、音程・倍音・前打ちのリズム・重ねる層で差を付けた。
- **耳に刺さる高域を避ける。** 9.5kHz より上を半分に、17kHz で切る。8kHz より上のエネルギーは全音源で数 % 以下。
- 音量は分類ごとに「最大 300ms の RMS」をそろえた（例: 確定音 -15dB、先告知 -17dB、停止音 -21dB、回転ループ -27dB）。
  トゥルーピークは -1 dBTP 以下。

### 研究にもとづく「快感」の設計（2026-12-22、人間の指示「科学的に脳汁出す音に」）

脳の反応は測っていない。次の研究で快感と結び付けられている音の性質を、確定音・RUSH 突入・リーチに組み込んだ。

| 研究で分かっていること | 音への落とし込み |
| --- | --- |
| 音楽の快感の頂点で側坐核に、その直前の「期待」の間に尾状核にドーパミンが出る（Salimpoor ほか 2011） | 解放の前に必ず「溜め」を置く。終わりなく昇るシェパード・トーン、間隔が縮む脈（心拍が速まる感覚）、吸い込む逆再生音 |
| 鳥肌（フリッソン）の引き金: 急な音量の増加、新しい声部の登場、予想外の和音、倚音（解決する不協和音）、音域の拡大（Sloboda 1991、Grewe ほか 2007 など） | 解放の直前に 35ms の息継ぎ（無音）→ 合唱が加わる → 高い E が D へ解決 → サブベースと高音が同時に入る。確定音 F は短調で溜めて長調で解放、RUSH 突入 D は予想外の B♭ 和音から D へ解決 |
| 空間が開く感覚 | 解放の瞬間に狭いステレオから一気に広げる（`bloom`） |
| 勝利の音は興奮（皮膚電気反応）を高め、勝ちを多く見積もらせる（Dixon ほか 2014） | 当たりの大きさで音の大きさ・長さ・層を段階的に変える（通常役 < レア役 < 確定 < RUSH） |
| 同じ刺激の繰り返しには慣れる | 停止音・RUSH 継続などは鳴らすたびに音程（±8〜25 セント）と音量（±1dB 以内）をわずかに揺らす（`AudioManager.JITTER`） |

数値での確認（`docs/reports/AUDIO_REPORT.md` の最後の表）: 溜めから解放で RMS が +6〜9dB 上がり、ステレオ幅が約 4 倍に広がる。

現金を賭けない本作では、外れを当たりのように聞かせる音（負けを勝ちに見せかける音）は作らない。

### パチスロ全開版（2026-12-22、人間の指示「日本のパチスロを見習え。やばい身体に悪そうな音」）

先告知 `_c`、確定音 `_g`、RUSH 突入 `_e` を追加し、既定にした。それまでの案も残してあり、サウンドテストで切り替えられる。

- 歪ませた矩形波とノコギリ波の束（ハードクリップ、2 倍オーバーサンプリング）、ビットクラッシュのザラつき、2〜5kHz の張り出し
- サイレンのように揺れる高音、32 分音符の高速アルペジオ、加速するロール、シンバルの炸裂、鳴き続ける高音（ピーーー）
- 音圧: 最大 300ms の RMS が先告知 -12dB、確定音 -10dB、RUSH 突入 -9.5dB（通常版より 5dB ほど大きい）。高域の抑えも弱めた
- トゥルーピークの上限 -1dBTP と Master のリミッターはそのまま（クリップはしない）
- 溜め→無音→解放の型（上の研究の表）はそのまま使っている

### ホール直撃版（2026-12-22 夜、人間の指示「本物のパチスロの脳汁音がいいよ。まだ上品すぎる」）

祝福音（大当たり・RUSH 突入・上位 RUSH）は別の作業で作り直す（`tools/audio/celebration.py`）。ここではそれ以外を同じ方向へ寄せた。

- 残響と合唱・鐘を外し、耳元で鳴る乾いた音にした。残響の代わりに 20〜40ms の短い跳ね返り（`_slap`）だけ使う
- 主役は 2〜5kHz に張り出した歪んだ電子音（`_lead`）、機械の連打（`_tick` / `_ticks`、メダルが数えられていくチチチチ）、硬いキックとスネア（`_hot_kick` / `_snare_raw`）
- 差し替えた音: `lever_on`、`reel_stop_1`〜`_3`、`reel_stop_3_win`、`stop_button`、`reach`、`reach_double`、`win_normal`、`win_rare`、
  `aim_perfect`、`aim_good`、`stock_gain`、`stock_use`、`rush_continue_1`〜`_5`（中身は `sounds.py` 末尾の `_override`。以前の版は Git の履歴）
- 先告知に `_d`（直撃）を足して既定にした。`_c`（全開）は候補として残る
- BGM の `bgm_rush` / `bgm_heavens` / `bgm_gods` も作り直した（`bgm.py` の `_rush_raw`）: 合唱・鐘・長い残響を外し、硬い四つ打ち、16 分の機械の連打、
  16 分の歪んだアルペジオ、裏で刻む歪んだ和音、最初から前に出る歪んだリード。上位はサイレンとシンバル、GOD'S DOMAIN は重低音と 2 本目のリード。音量は 2dB 上げた
- 音量: 差し替えた音は「全開」扱い（分類の目標より 5dB 大きい）。トゥルーピーク -1dBTP と Master のリミッターはそのまま

### 主な音 ID

| 用途 | 音 ID（候補） | 呼び方 |
| --- | --- | --- |
| 起動核（以前のレバー ON。いまの音は `core_press`、`tools/audio/altar_sfx.py`） | `lever_on` | `play(&"lever_on")`（`&"lever"` でも鳴る） |
| リール回転 | `reel_spin_3` / `_2` / `_1`（ループ） | `start_reel_spin(speed)` → 停止ごとに `on_reel_stopped(残り本数)`、速度は `set_reel_speed()` |
| 停止 | `reel_stop_1` / `_2` / `_3`、役成立の追加 `reel_stop_3_win` | `play_reel_stop(order 0..2, win)` |
| 停止ボタン | `stop_button`、`button_empty` | `&"button"` でも鳴る |
| 先告知 | `announce_normal` / `announce_strong` / `announce_premium`（各 `_a` FM の金属音・`_b` 結晶の澄んだ音・`_c` パチスロ全開・`_d` ホール直撃＝既定） | グループ名で `play(&"announce_strong")` |
| 大当たり確定 | `jackpot_confirm`（`_a`〜`_g`。既定 `_g` パチスロ全開） | `play(&"jackpot_confirm")` |
| RUSH 突入 | `rush_enter`（`_a` 黄金の翼・`_b` 神秘の合唱・`_c` 電子の高揚・`_d` 報酬予測型・`_e` パチスロ全開＝既定） | `play(&"rush_enter")`。0.15/0.40/0.75/1.00/1.50 が VFX の合図と一致 |
| RUSH 継続 | `rush_continue_1`〜`_5` | `play_rush_continue(連チャン数)`。1〜3・4〜6・7〜9・10〜19・20〜 で音色が変わり、段階内は半音ずつ（上限 +4 半音） |
| RUSH 終了・上位 | `rush_end`、`heavens_gate`、`gods_domain` | |
| 運命干渉 | `fate_enter`、`heartbeat`（ループ）、`clock_tick`（ループ）、`fate_metal_far`、`reel_slowdown`、`aim_release` | `set_slow_motion(true/false)` で BGM を下げ、BGM と環境音にローパス |
| SECOND WIND | `second_wind_fall`、`second_wind_return`（間に `heartbeat`）。通しの試聴用 `second_wind_full` | |
| その他 | `win_normal`、`win_rare`、`reach`、`reach_double`、`aim_perfect`、`aim_good`、`aim_miss`、`stock_gain`、`stock_use`、`equip_upgrade`、`set_bonus`、`enchant_awaken`、`true_awaken`、`boss_defeat` | |

候補のある音は、サウンドテストの「この候補を採用」で切り替わる（`user://sound_choice.cfg`、その PC だけ）。
正式に決めたら `sounds.py` の `default` を変えて作り直す。

## Audio Bus

`Master`（コンプレッサー → リミッター -1dB）の下を、用途で分けている（`tools/audio/make_bus_layout.gd`、17 系統）。

- `World`（ゲームの音全体。祝福演出のときに音量とローパスで遠ざける）: `BGM`、`Ambient`、`Mechanical`、`Reel`、`Battle`、`Announcement`、`Jackpot`、`Rush`
- `UI`: World を通らない
- `Celebration`（祝福演出の音量。リミッターつき）: `CelImpact`、`CelLow`、`CelHigh`、`CelTone`、`CelReverb`（`docs/CELEBRATION.md`）
- `Sigil`（PERFECT 魔法陣の音。`Celebration` の下。`docs/PERFECT_SIGIL.md`）。素材は `tools/audio/sigil.py` → `assets/audio/sigil/`

`BGM` と `Ambient` には運命干渉用のローパス（ふだんは無効）。

- 確定音・強／プレミア先告知・RUSH 突入・SECOND WIND・上位 RUSH 突入・真覚醒・ボス撃破を鳴らすと、BGM を自動で下げ（`DUCK` 表）、
  鳴り終わると 0.7 秒で戻す。RUSH 突入は BGM を無音まで下げる（演出側が 1.5 秒で新しい BGM を流すと自動ダッキングは解除）。
- `AudioManager` のフェードは `Engine.time_scale` の影響を受けない。スロー中も停止ボタン等の音はすぐ鳴る。

## サウンドテスト画面

```sh
$GODOT --path . res://scenes/sound_test.tscn
```

一覧（分類ごと、★お気に入り、［採用］の表示）、個別再生、分類／全体の連続再生、A/B 比較（A・B に設定して交互・続けて再生）、
音量（dB）・ピッチ・各バスの音量、VFX 同期（演出の合図の時刻を赤線で表示し、再生位置が通ると光る）、お気に入り（`user://sound_favorites.cfg`）。
通し再生: 通常スピン→大当たり→RUSH 突入／通常スピン／先告知 3 段階／RUSH 連チャン 1→25／運命干渉→目押し成功／SECOND WIND。
「BGM（仮）を流す」を入れるとダッキングを確かめられる。キー: Space 再生、S 停止、A / B、Tab で A/B 交互、F お気に入り。

## BGM

`tools/audio/bgm.py` が `audio/bgm/` に 4 曲を合成する（継ぎ目のないループ、既存曲の旋律・音源は使っていない）。

| ID | 場面 | 作り |
| --- | --- | --- |
| `bgm_battle` | 通常の戦闘 | D ドリア、116BPM、Dm–C–B♭–C。撥弦の 16 分アルペジオ、控えめなドラム、4 小節ごとに鐘 |
| `bgm_rush` | JACKPOT RUSH | D メジャー、140BPM、D–A–Bm–G。硬い四つ打ち、16 分の機械の連打と歪んだアルペジオ、16 分で走るベース、裏で刻む歪んだ和音、歪んだリード。残響ほぼなし |
| `bgm_heavens` | HEAVEN'S GATE | 140BPM、D–Bm–G–A。上にサイレンの鳴きとシンバル |
| `bgm_gods` | GOD'S DOMAIN | 148BPM、D リディア。重低音、サイレン、シンバル、オクターブで重ねた 2 本のリード |

`AudioManager.set_bgm(id)` で場面の曲にする（同じ曲なら頭から鳴らし直さない）。戦闘開始・やり直しで `bgm_battle`、RUSH 突入・昇格の祝福演出の余韻で
段階に合った曲（拍に乗って入る）、RUSH 終了で `bgm_battle` に戻る。勝敗が付くと止まる。

## ゲームへの組み込み（2026-12-22）

人間の指示「基本は推奨で完成にもっていけ」により、候補はおすすめ案（全開版）で確定し、本体に組み込んだ。

| 場面 | 鳴る音 | 場所 |
| --- | --- | --- |
| レバー・停止ボタン | `lever_on`、`stop_button`／`button_empty` | `fx_director.gd`（以前の ID のまま振り替え） |
| 回転と停止 | `start_reel_spin` → 停止ごとに `play_reel_stop(順番)` と `on_reel_stopped(残り)` | `fx_director.gd` |
| 先バレ（回し始めの確定告知だけ。鳴れば必ず成立） | `sakibare`（0.12 秒後、BGM を消して鳴らす。`tools/audio/sakibare.py`） | `main_3d.gd` |
| 予告（弱・強・激熱・プレミア） | `announce_normal`／`announce_strong`／`announce_strong`＋鼓動／`announce_premium` | `fate_fx.gd` |
| 運命干渉 | `fate_enter`、`set_slow_motion`、鼓動と時計のループ、`fate_metal_far` → 成功で `aim_release` | `fate_fx.gd` |
| 神域干渉 | `announce_premium`＋`fate_metal_far` | `fate_fx.gd` |
| 目押し評価 | PERFECT は続いた本数で `perfect_1`〜`perfect_3`（`audio/sfx/`、D-136）、GREAT／GOOD `aim_good`、MISS はリーチ中だけ `aim_miss` | `win_fx.gd` |
| リーチ・大きな当たり | `reach`、`win_rare` | `win_fx.gd` |
| 通常当たり・大当たり・RUSH 突入・昇格 | 祝福演出の専用素材（`assets/audio/celebration/`、`docs/CELEBRATION.md`）。`jackpot_confirm`・`rush_enter`・`heavens_gate`・`gods_domain` は本編では使わず、サウンドテストにだけ残る | `src/fx/celebration/` |
| RUSH・ストック・SECOND WIND | `play_rush_continue`、`stock_*`、`rush_end`、`second_wind_*` | `rush_fx.gd`・`rush_world_fx.gd`（表示側が組み込み） |
| ボス撃破 | `boss_defeat` | `main_3d.gd` |
| フリーズ・逆回転・衝撃・打撃・火花・光・うなり・鐘・カウント | 同名の合成音（仮音源を置き換え） | 各所 |

| ラン画面（マップ・報酬・ショップ・休憩・イベント・設定） | `ui_select`、`ui_cancel`、`ui_open`、`map_move`、`gold_gain`、`shop_buy`、`relic_gain`、`rest_heal`、`reel_edit`、`run_won`、`run_lost` | 表示側が組み込む |

まだの音: `reach_double`（ダブルリーチの判定が表示側にない）、`equip_upgrade`・`set_bonus`・`enchant_awaken`・`true_awaken`（装備システム未実装）、
`reel_stop_3_win`（第三停止の時点で役の成立を表示側が知らない。成立音は結果の演出で鳴る）。

## リールカスタマイズの音（2026-12-22）

`python3 tools/audio/synergy_sfx.py` で合成して `audio/sfx/` へ出す（その後 `--import`）。聴いての確認はまだ。

| 音 ID | 場面 |
| --- | --- |
| `reel_set` | 絵柄をリールへ置いた |
| `synergy_tick_1`〜`synergy_tick_3` | 3 つの絵柄が順に光る |
| `synergy_on` | シナジー成立（金属音） |

## 3D 戦闘の音（2026-12-23）

`python3 tools/audio/battle_sfx.py` → `audio/sfx/battle_*.wav`（17 種、Battle バス。レア敵の乱入 `rare_lever`・`rare_appear` と `overkill` を含む）。振り（軽・重）、斬撃（軽・重）、大槌の着地、落雷、溜め、駆け込み、武器の呼び出し、防御、強化、受け止め、被弾、大爆発。
当たりの音は先頭が当たる瞬間。鳴らすのは `BattleHitFx` と `BattlePresenter`。耳での確認はまだ。

## 縦役（共鳴）・複合役の音（2026-12-23）

`python3 tools/audio/resonance_sfx.py` → `audio/sfx/resonance_*.wav` など 22 種。絵柄ごとの共鳴、PERFECT の和音の層、複合役、FULL BOARD。鳴らすのは `ResonanceFx`・`ResonanceFullStage`（`docs/RESONANCE.md` 8 章）。
ほかのリールが回っている間は -5dB。耳での確認はまだ。
