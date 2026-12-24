# AssetForge AI

ローカルの Blender で、ゲーム用の 3D アセットを「設計 → 生成 → 撮影 → 技術検査 → 比較 → 部分修正」まで進める制作基盤です。
外部の 3D 生成サービスは使いません。形・材質・テクスチャは、すべてこのリポジトリのエンジンが Blender の中で作ります。

いまは JACKPOT RAID のリポジトリに間借りしていますが、ゲームのコードには依存していません。あとでこのフォルダごと別のリポジトリへ移せます（`.gdignore` があるので、Godot はこのフォルダを読みません）。

## いまできること

- 画面から設計を選んで生成し、ブラウザで 3D 表示する（回転、材質・法線・ワイヤー表示、RUSH の光、レバーやリールの動き）
- 部品・材質・光・装飾の密度だけを変えて、新しい版を作る。元の版は残り、前後の画像と差分を見られる
- 同じカメラ・同じ照明で候補を並べ、採用・却下・コメントを残す
- ポリゴン数、UV、面の向き、可動部、アニメーションなどを実測して検査する
- BLEND / GLB / PNG / JSON を書き出す

まだできないことは [docs/TASKS.md](docs/TASKS.md) にまとめています。見た目の良し悪しは、自動では判定していません。

## 準備（最初の 1 回だけ）

必要なもの：[Blender](https://www.blender.org/download/) 4.2 以上（確認済みなのは macOS / Apple Silicon の 5.1.2 だけ）、[uv](https://docs.astral.sh/uv/)、[Node.js](https://nodejs.org/) 22 以上。

Blender は入っているだけで大丈夫です。開いておく必要はなく、生成のときも画面には出ません。

このフォルダ（`assetforge-ai`）で、1 行ずつ実行します。

```bash
uv sync
```

```bash
npm --prefix studio ci
```

```bash
npm --prefix studio run build
```

```bash
uv run python -m assetforge doctor
```

最後のコマンドで Blender の版と計算装置（METAL など）が出れば準備完了です。見つからないときは、起動後の「設定」画面で Blender の場所を指定できます。

## 使い方

```bash
uv run python -m assetforge serve
```

ブラウザで <http://127.0.0.1:8765> を開きます。止めるときは、実行した画面で Control + C を押します。

1. 「生成」で設計と品質を選び、「○ 案を生成」を押す
2. 「ジョブ」で進み具合を見る。途中で中止もできる
3. 終わったら「3D で見る」を押す
4. 「候補の比較」で並べて、採用・却下を決める
5. 直したいところは「ライブラリ」→「調整」で変えて、新しい版を作る

品質は「下書き」で形を確かめ、決まったら「標準」「仕上げ」で作り直すのがおすすめです。生成物は `var/` に保存され、Git には入りません。

## 開発

```bash
uv run pytest -m "not blender"
```

```bash
uv run pytest -m blender
```

部品（`engine/afengine/components/`）を変えたら、版を上げて `uv run python -m assetforge validate` を実行します。全部品を実際に作って確かめ、結果を `engine/validation.json` に記録します。

- [四面図から部品に分かれたモデルを作る](docs/RECON.md)
- [設計](docs/ARCHITECTURE.md)
- [開発計画](docs/PLAN.md)
- [タスクと未完了の項目](docs/TASKS.md)
