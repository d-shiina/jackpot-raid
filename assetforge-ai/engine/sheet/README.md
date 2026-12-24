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
