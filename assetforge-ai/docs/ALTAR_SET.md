# 祭壇の部品セット（取り決め AF-ALTAR-1）

JACKPOT RAID の筐体の画面（液晶・リール・手前の操作台）へ、そのままはめ込む部品の作り方。
置き型の筐体（`AF-SLOT-1`）とは別のもの。

## 目指すトーン

2026-12-24 の人間の指示は「原神や BotW、ティアキンのようなトーン」。参考にするのは塗りと形の考え方だけで、固有の紋章や意匠は写さない。

- 形: 大きく、丸みがある。細い線を増やさず、飾りは核・停止結晶・枠の紋・左右の縁に集める。
- 塗り: 手塗りの色を 1 枚のテクスチャに焼く。筆むらは大きく、縁は明るく、くぼみは黒ではなく冷たい色にする。
- 光: 影の境目がはっきりした 2 段。金属は幅の広い帯で照る。光る線は 1 案に 1 色だけ。

- 構成: 横長の石の台に丸いボタンを並べた、今の祭壇と同じ組み立てにしない（同日の指示「今のまんま再現は嫌」）。

## 作り方

交換パーツごとに、1 つずつ別に作る。ほかのパーツを作り直す必要はない。

```bash
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python engine/run_altar.py -- engine/specs/altar/altar_star.json button var/altar/star/button 1024
```

| パーツ | 中身 | 目安の解像度 |
| --- | --- | --- |
| `deck` | `body`・`circuit_*` | 2048 |
| `frame` | `reel` | 2048 |
| `core` | `core_*` | 1024 |
| `button` | `button_*`（左・中・右で別の案にできる） | 1024 |
| `shard` | `socket`・`shard`・`shard_glyph`・`counter` | 512 |
| `dial` | `board` | 512 |
| `set` | セットの成長（剣士・魔法使いの 2 案だけ） | 2048 |

- 出力は `part.glb` と、そのパーツ専用の `paint.png`。違う案のパーツを混ぜられる。
- 設計は `engine/specs/altar/*.json`（色と光）、形は `engine/afengine/components/altar.py`、塗りは `engine/afengine/paint.py`。Godot 用のシェーダーと動きは `export/godot/`。
- Studio の画面からは、まだ作れない。

## キャラクターとセット

- 初期筐体は全員共通の「旅立ちの祭壇」（`altar_origin.json`。木・縄・鉄）。セットの成長は持たない。
- 風の遺跡は剣士、星詠みは魔法使いのセット装備（2026-12-24 の指示）。熾火は控え。
- 装備の部位とパーツの対応: 筐体 = `deck`・`frame`・`shard`・`dial`、起動核 = `core`、左・中・右のボタン = `button`（ボタンごとに別の案を選べることをゲームの写しで確認済み）。
- 同じシリーズが 2・3・5 個で飾りが足される（`export/godot/af_set_fx.gd` の `set_stage`）。効果の案は `SET_PROPOSAL.md`。
- `grow_N` は操作台、`rise_N` はリールの枠、`spin_N` は起動核のまわりを回る。リールの窓とボタンの文字には重ねない。
- 起動核の花弁 `core_petal` は 6 枚、付け根が原点で 1 軸回転。内側に光る溝があり、結晶の真上は空けてある（力を放出する演出が使う）。

## 取り決め

原点・位置・リールの窓の寸法・目押しの基準の印は、ゲームの `tools/blender/build_altar.py` と同じ値。形を変えても、この値は変えない。

例外は次の 3 つ。起動核と J の間が詰まり、3 本目の欠片がリールの枠に重なっていたので、位置を直した。ゲームへ入れるときは `AltarLib` 側も同じ値にする。

| 値 | 今のゲーム | 新しい祭壇 |
| --- | --- | --- |
| `CORE_X`（起動核の位置） | -0.90 | -0.955（大きさは 0.84 倍） |
| `RACK`（欠片の位置）の x | -0.985 | -1.040 |
| `SOCKET_DX`（欠片の間隔） | 0.128 | 0.112 |

| ノード | 中身 |
| --- | --- |
| `body` | 核・停止結晶・刻印の盤を支えるもの。案ごとに構成が違う（浮き岩／金と瑠璃の弧／絡む石の根） |
| `reel` | リールの窓の枠、仕切り、紋 |
| `core_base` `core_outer` `core_inner` `core_emblem` `core_crystal` `core_petal` | 起動核 |
| `button_base` `button_cap` | 停止結晶 |
| `socket` `shard` `shard_glyph` `counter` | 運命の欠片 |
| `board` | 魔力の計器がはまる円盤 |
| `circuit_*` | 回路。UV の U が流れの向き（m） |

材質の名前 `gem` `shell` `emblem` `rune` `circuit` はゲームが光らせるので変えない。塗りの面は `af_stone` `af_metal` `af_enamel` `af_leaf`、常に光る線は `af_glow`。

## まだないもの

- 真覚醒の冠（`reel_awaken`）と上位 RUSH の変形は、ゲームの元の部品のまま。塗りの面には、石が変わる演出がまだ掛からない。
- 装備のシリーズごとの形（雷神・血・城塞・顎・天球）。
