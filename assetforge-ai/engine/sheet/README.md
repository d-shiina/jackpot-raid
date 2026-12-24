# AssetForge 四面図コンパイラ

assetforge-ai ディレクトリから実行。Blender 4.3.2 と Godot 4.8 で検証。
出力先は毎回新しいディレクトリを指定する。Godot 検証を省く場合は --godot を外す。

```sh
PYTHONPATH=backend python -m assetforge.sheet mol /path/to/stone-sheet.png out/mol --godot godot
PYTHONPATH=backend python -m assetforge.sheet moss /path/to/moss-sheet.png out/moss --godot godot
```

入力は指定構図の 1536×1024 PNG。上段が正面・左向き、下段が背面・右向き。
mol は石像版のモル、moss は手なしのモスリム専用。輪郭・部品・投影位置は個体ごとの定義で決まる。
別のキャラクターには新しい定義と基準座標が必要。左右の投影には左向きの図を共用し、右向きは比較に使用する。

- stone.blend または moss.blend に編集用メッシュを保存。
- asset.glb は面数を減らし、模様を焼き付けたモデル。三角形上限は mol 80000、moss 55000。
- game_*.png は GLB を読み直した四方向と斜めの画像。
- quality.json の silhouette_iou は元絵と描画のアルファマスクの共通領域を和集合で割った値。色や材質、ポーズの評価は含まない。
- モルの reel1〜3 はローカル X 軸。裏面にも同じ 7 を配置。抽選用の図柄やアニメーションは含まない。
- 処理は既存の Blender 起動設定を使用。GPU 必須ではない。Linux の bubblewrap 実行には名前空間を作成できる環境が必要。

## 形状の加工と自動補正

ゲーム用複製に対し、投影前の座標で溝の中心からの距離を測り、底と斜面をメッシュに刻む。明暗だけで溝を推定しない。モルは左右の肩と背面の環、モスリムは腹の石板の外周を加工する。加工する部品に面数を多めに配分し、軽量化した後でテクスチャを焼く。quality.json の carving は軽量化前に追加した加工量を Blender 単位で記録する。

正面・左右・背面の描画マスクから各高さの横幅と奥行きを求め、滑らかな補正を一度適用する。リールと軸受は固定する。候補の GLB を再読込し、輪郭 IoU の平均が 0.001 を超えて向上し、どの方向の低下も 0.002 以下で、面数と材質数も一致するときだけ採用。fit に両方の測定値と採否を記録する。比較は見た目や動作全体の合否を保証しない。

clay.png と detail.png は選ばれた GLB に無地の材質を適用した全景と拡大図。成果物は出力先直下の asset.glb。candidate は判定用の中間データ。

## Studio の四面図画面

AssetForge の依存パッケージを入れた環境で、assetforge-ai ディレクトリから起動する。

```sh
PYTHONPATH=backend python -m assetforge serve
```

[四面図画面](http://127.0.0.1:8765/sheets) はフロントエンドのビルドなしで利用できる。Studio 本体の「四面図」タブと Three.js による 3D 表示を使う場合は studio で npm ci と npm run build を実行し、サーバーを再起動する。

1. プロジェクトと造形テンプレートを選択する。
2. 1536 × 1024 の PNG（16 MB 以下）を指定し、生成キューに追加する。
3. 完了したら履歴で正面・左右・背面、元絵、無着色、彫刻の拡大を切り替える。
4. GLB、軽量化前の編集用 Blender データ、検査結果を個別に保存する。

通常の生成と同じジョブキューで実行する。履歴は「四面図」に保存される。実行中の中止、失敗・中断・中止した処理の再実行に対応する。画面からの生成で Godot の外部プロセスは自動起動しない。Godot 検査を含める場合は上記 CLI の --godot を使う。
