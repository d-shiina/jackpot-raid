# 運命機関の祭壇（筐体の画面）

2026-12-23（日本時間）の人間の指示で、筐体・レバー・上部液晶の画面を作り直したもの。決定は D-048。目標画像は `docs/reference/altar_target_2026-12-23.png`。
**見た目と操作の手応えだけの仕組みで、抽選・停止・役・目押しの判定・回転数・装備の効果・セーブには触らない。**

## 1. 画面

- 画面全体が戦闘の映像を映す 1 枚の液晶。3 本のリールは、その液晶に開いた窓の奥にある。下に祭壇（操作台）。
- 左上: このターンの役（`StockPanel`）。右上: まとめと予想被ダメージ（`ForecastPanel`）。上の中央: 敵の名前・HP・次の行動。左下: 顔と HP。右の円盤: 魔力の計器（`ManaDial3D`、D-080）。
- 祭壇の右の盤: 刻印（`MarkingBar`）。1 枚ずつ、盤の傾きと遠近に合わせて貼る（`SlotStage3D.marking_point`）。

### 液晶（`BattleLcd3D`）

- `battle_lcd.gdshader` … 画面のいちばん奥に、戦場の映像を画面の座標で貼る。
- `battle_lcd_window.gdshader` … リールの手前の面。同じ映像を出し、窓だけを抜く。黒い縁取りと、ガラスの切り口の屈折と光が付く。
- 窓は中央 3 コマと上下 0.5 コマ（D-077）。3 本を 1 つの枠にまとめ、石の台から離して上へ置く（`Cabinet3D.REEL_LIFT`、D-080）。検査は `tests/reel_window_check.tscn`。円筒の太さは 17 コマぶん（`Cabinet3D.DRUM_KOMA`、配列は 21 コマのまま）。
- 窓の寸法は `Cabinet3D.LCD_*` と `tools/blender/build_altar.py` の `LCD_Z`・`WIN_*` を合わせる。
- 映像らしさ: 走査線、画素の並び、端の色ずれ、下りる光の帯、ざらつき、ガラスの映り込み、合図の瞬間の乱れ。`data/battle_stage.tres` の `lcd_*`（0 で消える）。画素の並び（`lcd_grid`）は 1 マスに赤・緑・青の粒と黒いすき間、`lcd_backlight` は後ろから光る面らしさ（にじみ・鮮やかさ・縁の漏れ光）、`lcd_bezel` は角の丸い外枠（2026-12-24 の指示「液晶感」）。**リールには掛けない。**
  縞（モアレ）を避けるため、走査線の幅は画面の高さから決めた整数の画素。`RenderBudget` が 3D を縮める大きい画面では、縮めた画素で描いて引き伸ばす（実機で未確認）。
- 止まったあとの演出はリールの上も通る。回転中だけ、画面全体の 2D はリールを避ける（`ReelCutout`、D-079）。
- 空・蝶の羽・覚醒の光輪は `show_inside()` で液晶の映像の中に映す。窓のふちで途切れず、走査線も一緒に掛かる。
- 突入: リールが窓ごと液晶へたたまれ（`Cabinet3D.set_fold`）、祭壇が沈み、映像の効果が消えて、そのまま戦場になる。

## 2. 部品（`FateEngine3D`、`src/view3d/altar/`）

| 部品 | クラス | 装備の部位 |
| --- | --- | --- |
| 祭壇の本体、リールの窓、装填部 | `FateEngine3D`・`FateShardRack3D` | `cabinet` |
| 魔導基板と回路 | `MagicCircuits3D` | `core_board` |
| 起動核（以前のレバー） | `ActivationCore3D` | `lever`（内部の名前はセーブのため変えない） |
| 必殺技の封印ボタン・運命解放のレバー（右の台、D-106） | `UltimateSeal3D`・`FateLever3D` | `cabinet` |
| 停止結晶 3 つ | `StopCrystal3D` | `button_left` / `button_center` / `button_right` |

- モデルは自作（`python3 tools/blender/build_altar.py` → `assets/models/altar/altar.glb`、108 部品）。部品名は `<部品>_<shrine|thunder|blood|bastion|maw|orrery>`。maw = 暴食の顎（モル。牙と琥珀）、orrery = 天球の機構（オルディア。軌道の輪と赤・青・緑の核）。この 2 つの起動核の重ね音は、血・雷神のものを流用している。
- 装備 → 見た目は `data/altar_skins.tres`。部位ごとに独立していて、混ぜても寸法は同じ。血の祭壇と城塞の見た目は、効果のあるセットがまだ無いので、その名前の装備だけで使う。
- 時間と光の強さは `data/altar_fx.tres`。

## 3. 起動核

SPACE・クリック・ゲームパッドの受付は以前のレバーと同じ（`Cabinet3D.pull_lever`、`PLAYER_READY` のときだけ）。演出は受付のあとに流れ、リールの始動を待たせない。
0 秒 沈む → 0.04 光が集まる → 0.08 リング → 0.12 欠片の魔力 → 0.16 回路 → 0.22 リールのまわり → 0.35 戻る。

**「押せ！」**: `set_push_prompt(true)` でせり上がり、`try_push()` で一度だけ `pushed` を出す。通常の回転とは別の状態。抽選にも進行にもまだつないでいない。

## 3.5 運命解放のレバーと、必殺技の封印ボタン（D-106）

右の台に載る、専用の 2 つの仕掛け。クリックでもキー（F・V）でもゲームパッドでも同じ。発動の条件は `SlotGame` のまま変えていない。

- **運命解放のレバー**（`FateLever3D`）: 魔力が必要量に届くと玉が灯って震える。倒すと 3 段の歯を噛みながら下がり、ひと呼吸おいて 0.5 秒で叩きつけ、祭壇全体が目を覚ます。倒れた角度が残りの回転数で、1 回転ごとに 1 段戻る。
- **必殺技の封印ボタン**（`UltimateSeal3D`）: 魔力が必要量に届くと 6 枚の蓋が開き、主人公の色の結晶がせり上がる。押すと沈んだまま灯り、光の帯が液晶の中の主人公へ飛んで武器に力が宿る。もう一度押すと取り消し。放ったあとは蓋が閉じる。
- 足りないときに押すと、揺れて鈍い音がするだけ。魔力のたまり具合は、玉の明るさと蓋の石の数で分かる。
- 演出は `AltarTriggerFx`（`src/fx/`）。何も待たせず、演出の途中でも起動核を押せる。回転中は脈や震えを止める。
- 状態は `main_3d.gd` の `_sync_triggers()` が毎コマ写す。戦闘の画面だけに出し、練習・試練・情景の筐体には出さない（`FateEngine3D.show_triggers`）。
- モデルは `tools/blender/build_altar_triggers.py` → `altar_triggers.glb`（6 シリーズ）、音は `tools/audio/trigger_sfx.py`、時間は `data/altar_fx.tres`（`fate_slam_at` は音 `release_start` と合わせる）。確認は `tests/trigger_look.tscn`。

## 4. 運命の欠片

- **数えるのは `SlotGame` だけ**（`spins_left + free_spins`）。`main_3d.gd` の `_sync_shards()` が写す。
- 減ったら 1 個砕けて起動核へ流れる。増えたら組み上がり「+1 SPIN」。ターンの始めは左から装填。4 個目からは石碑の小さな欠片と数字。
- 通らなかった入力では数が変わらないので、演出も出ない。

## 5. セットと覚醒

`Loadout` の判定をそのまま使う。セットが増えたら共鳴（`play_resonance`）、真覚醒で起動核の装甲が開き、古代文字・リールの冠・光輪が出る（`play_awakening`）。
`awakening_started` でカメラが祭壇へ寄る。起動核を押せばすぐ操作の構図へ戻る。

### 上位 RUSH の変形（`AltarAscension3D`）

真覚醒とは別の仕組みで、RUSH のランクに合わせて祭壇の形と材質が変わる。シリーズ共通の部品 `ascend_*` と、石の面に重ねる `altar_ascend.gdshader` を使う。

- **天の門**: 石の面が中央から白い大理石へ入れ替わり、リールの肩の歯車から刃が 4 枚ずつ扇に開き、中央に冠が立つ。
- **神域**: 石の面と刃が星の浮かぶ藍になり、刃が 5 枚に増え、リールの後ろで大きな歯車の輪が組み上がって回る。
- `RushWorldFx` が黄金の魔力と一緒に開き、SECOND WIND・終了・やり直しでたたむ。昇格は祝福演出の解放の瞬間まで見せない（`hold_form`）。
- 開く角度・大きさ・時間は `data/altar_fx.tres` の「上位 RUSH の変形」。リールの窓の前には何も出さない。
- RUSH の間に残る空（`CelebrationFx.HELD_SKY`）は、敵が隠れて白く見えたので薄くした（0.5 → 天の門 0.20・神域 0.40）。

## 6. 音

`python3 tools/audio/altar_sfx.py` が `audio/sfx/` へ書き出す 14 音。装填 3・消費・追加・起動核・リング・停止・共鳴・覚醒と、シリーズの重ね音 4。クラウドでは音を聴けないので、聴こえ方は未確認。

## 7. 確認

| テスト | 見ること |
| --- | --- |
| `tests/altar_check.tscn`（画面なし、約 30 秒） | 欠片の数が残り回転数と同じ、通らない入力で減らない、部位ごとの見た目、「押せ！」の分離 |
| `tests/altar_stage_look.tscn` | 実際の画面の静止画（起動・回転・4 シリーズ・覚醒・突入・RUSH・上位 RUSH の変形 gate / god・大当たり） |
| `tests/altar_look.tscn` | 祭壇だけの静止画 |

操作だけの確認（`input_check`・`marking_check`・`rush_check`・`play_check`・`run_check`）は、引数に `fast` を付けると 3D を粗く描いて速くなる。
