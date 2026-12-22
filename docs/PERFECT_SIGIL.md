# PERFECT 魔法陣演出（D-039）

3 リールを続けて PERFECT で止めると、筐体を中心に魔法陣が組み上がり、完成と同時に魔力が解放される。
**見せるだけの演出**で、目押し判定・PERFECT の報酬・内部抽選・リール制御・停止入力には触れない。

## 段階

| きっかけ | 段階 | 絵 | 音 |
| --- | --- | --- | --- |
| 第1停止 PERFECT | OUTER | 筐体の後ろに外周の円環・時計の目盛り・歯車・水晶。黄金の筆先が一周し、古代文字が順に点く | `sigil_outer` |
| 第2停止 PERFECT（連続） | INNER | リール窓のまわりに内周の円環・六芒星・回路。外周と逆に回り、魔力が吸い込まれ、画面の周辺が少し暗くなる。待つほど強まる | `sigil_inner` → `sigil_charge_loop` |
| 第3停止 PERFECT（連続） | FINALE | 下の時刻表 | `sigil_lock` → 無音 → `sigil_release` |
| 途中で GREAT 以下 | BREAK | ひび割れ、光の粒になって 0.75 秒で消える | `sigil_break`（小さい） |
| 次のレバー | CLEAR | 残りを 0.14 秒で片付ける | — |

停止の順番（左・中・右）は問わない。1 本目が PERFECT でなければ、その回転では何も出ない。

### 完成の時刻表（第 3 停止を押した瞬間から）

| 秒 | できごと |
| --- | --- |
| 0.00〜0.10 | 中央の術式が描き切られ、すべての輪が決まった角度に噛み合い、少し縮む |
| 0.10〜0.30 | **完全な静止と無音**。輪・粒・敵・背景が止まり、中央の小さな光だけが残る。ゲームの音も 0 にする |
| 0.30 | 解放（`released`）。衝撃波、空間のゆがみ、カメラの揺れ、破片と粒 |
| 0.50 | 「ALL PERFECT」の 10 文字が円周から集まって噛み合う |
| 0.78 | 魔力が敵へ届く（`struck`）。ここでダメージ・攻撃・HUD を見せる |
| 1.20 | 大当たり・RUSH 突入のときだけ、音を消し終えて祝福演出（D-038）へ渡す（`handed_off`） |
| 1.50 | 終わり |

静止は 0.2 秒を下回らない（「長い演出を短くする」でも同じ。縮むのは解放のあとだけ）。
戦闘の結果は第 3 停止の時点で `SlotGame` が確定していて、待たせるのは表示だけ。このため **ALL PERFECT の回だけ、次のレバーを引けるようになるのが最大 0.78 秒遅れる**。

## 決まりごと

- リール窓・停止ボタンの上には何も描かない（シェーダーの抜き `keep_clear`。位置は `setup()` が筐体から測る）。全画面へ広がるのは、3 本とも止まったあとの解放だけ。
- 運命干渉・神域干渉が出ている間は明るさと充填の低音を下げる（`is_busy`）。第 3 停止で PERFECT がそろえば運命干渉の画面効果を片付けてから静止に入る。
- 祝福演出とは重ねない。大当たりのときは 1.2 秒で音を消し切ってから渡す。
- 協力プレイ: 他人の台では `local = false`。世界の時間・ゲームの音量・画面全体・カメラに触れない。止めるのは演出用の `TimeDirector` だけで、ゲームの進行やリールの時刻は止めない。
- 「フラッシュを軽減」で白い光・光条・色ずれ・ゆがみを弱める。「VFX の品質」で粒の数が変わる。
- 乱数は使わない（粒の散り方は GPU 側）。

## 構成

`scenes/fx/perfect_sigil.tscn`（`PerfectSigil`）。ほかの場面でも `setup(stage, time_director)` → `begin_spin()` → `on_stop(perfect)` で動く。

- `Back`（筐体の後ろ）と `Front`（リール窓のまわり）: 輪・六芒星は `SigilLayer`。`spin_speed`・`energy`・`tilt_deg`・`lock_step_deg` をノードごとに変えられる。歯車は `SigilGear`、水晶は `SigilCrystals`
- `Particles`: 用途ごとの GPUParticles3D。`Waves`: 衝撃波
- `Audio`: 音ごとの AudioStreamPlayer（音量は `volume_db`）。バスは `Sigil`（`Celebration` の下。世界の音を 0 にしても鳴る）
- `OuterAnim`・`InnerAnim`: 展開の AnimationPlayer。停止の間隔が短くて途中でも、完成の 0.1 秒で描き切る
- 画面全体は `ScreenLayer`、文字は `TitleLayer/Title`（`SigilTitle`）
- 時刻・色・揺れ・白さは `data/perfect_sigil.tres`（`PerfectSigilConfig`）
- 音は `python3 tools/audio/sigil.py` で作り直す。もとは人間から受け取った `tools/audio/source/Sigil.wav`。測定値は `docs/reports/SIGIL_AUDIO_REPORT.md`

本編とのつなぎは `src/ui/main_3d.gd` の `_on_reel_graded`・`_on_lever_pulled`・`_on_turn_resolved`（`_after_sigil`）。

## 確認のしかた

- **F5**: プレビュー画面。1〜7 で再生。停止の間隔・演出の速さ・層・粒・音量を変えられる
- 戦闘中: F1（デバッグ表示）を出して **Shift+1〜7**

| 番号 | 内容 |
| --- | --- |
| 1 | 第1停止 PERFECT（残りは自分で止める） |
| 2 | 第2停止まで PERFECT（残りは自分で止める） |
| 3 | ALL PERFECT |
| 4 | 第2停止で失敗 |
| 5 | 第3停止で失敗 |
| 6 | ALL PERFECT＋赤7 |
| 7 | ALL PERFECT＋虹7 |

どれも本物の回転を `SigilDemo` が自動で打つ。演出だけの再生ではない。

```sh
$GODOT --headless --path . res://tests/sigil_check.tscn                                    # 自動確認（約 20 秒）
$GODOT --path . --resolution 1280x720 res://tests/sigil_look.tscn -- <出力先>              # 段階ごとの静止画
$GODOT --path . --resolution 1280x720 --write-movie <出力.avi> --fixed-fps 30 res://tests/sigil_movie.tscn -- 1,2,3,4,5,6,7   # 音つき動画
```
