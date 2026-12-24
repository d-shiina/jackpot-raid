# 四面図から部品に分かれたモデルを作る（engine/recon）

正面・左・背面・右の 4 つが 1 枚に並んだ絵から、体と飾りが別々の GLB を作る。CPU だけで動き、外部の生成サービスは使わない。
個体の種類やゲームのことは、エンジンは知らない。個体ごとに用意するのは「どこが部品か」を書いた JSON だけ。

## 準備

- Python に `numpy` と `bpy`（PyPI）を入れるか、Blender 本体を使う。`uv sync --extra recon --extra depth`
- 奥行きモデル: Depth Anything V2 Small の ONNX（Apache-2.0）。場所は `ASSETFORGE_DEPTH_MODEL`、省くと `var/models/`
- 部品を点で見分けるモデル: SAM 2.1 hiera tiny の ONNX（Apache-2.0、`vision_encoder.onnx` と `prompt_encoder_mask_decoder.onnx`）。場所は `ASSETFORGE_SEGMENT_MODEL`、省くと `var/models/sam2.1-hiera-tiny`。囲み線だけで指定するなら不要

## 実行

```bash
python engine/recon/pipeline.py -- 四面図.png 出力先 parts=部品.json tris=40000 tex=2048
```

出力は `asset.glb`、質感の画像、確認用の画像、`report.json`。`parts` を省くと 1 つの塊になる。
左右の図の向きは色から推定する。確信がないときは「注意」と出るので、`order=front,left,back,right` のように並びを指定する。

確認の道具:

- `bench/show_parts.py` 部品をばらした図と、回る部品のコマ
- `bench/shape.py` 形だけを手早く作る。正解の形があれば採点する
- `engine/recon/check_godot.gd` Godot で読み込み、部品・面数・回る部品を数える

## 部品の JSON

座標は元の絵の画素（左上が原点）。例は `bench/parts/`。

| 項目 | 意味 |
| --- | --- |
| `name` | 部品の名前。GLB のノード名になる |
| `points` | 部品の中の点 `[x, y]` か、囲み線 `[[x, y], …]`。見えている図ごとに 1 つ以上。囲み線は図の枠をはみ出してよい |
| `parent` | 親の部品。省くと体 |
| `spin` | 回る軸（`x` か `y`）。円筒になり、体にくぼみが空き、`spin` という動きが付く |
| `stops` | 回る部品の、1 周あたりの絵柄の数（はじめは 3） |
| `form` | `round` 丸い、`box` 角ばった、`card` 絵を切り抜いた板（花や草） |
| `under` | ほかの部品の下になる（台座など） |

全体の項目に `opening`（回る部品が見える開口部）と `ignore`（部品にしない所）がある。

## できないこと

- 図どうしで前後が食い違う細い形（羽の重なり、交わる輪）は、位置は合っても面が荒れやすい
- 部品を自動で提案する機能はない。点か囲み線は人が決める
- 骨と、回転以外の動きは付かない
