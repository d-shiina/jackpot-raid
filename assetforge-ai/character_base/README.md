# character_base

キャラクターの顔と髪を、比率のつまみから作る土台です。Blender の Python（`bpy`）だけで動き、外部の生成サービスや有料素材は使いません。

| ファイル | 役割 |
|---|---|
| `charbase/ratios.py` | 顔の比率のつまみ（`FaceRatios`）と、美しく見える条件の式 |
| `charbase/surface.py` | 比率からなめらかな頭の面を作る。鼻筋から口の上までの折れ目もここで付ける |
| `charbase/topology.py` | 目と口を輪で囲む面の流れ、まつ毛・二重・眉・瞳の部品 |
| `charbase/hair.py` | 髪の房 |
| `charbase/tuft.py` | つむじから毛先の点へ流れる、立体の毛束 |
| `charbase/heroes.py` | 主人公の少年の頭(比率と毛先の位置は承認済みの絵から測定) |
| `charbase/looks.py` | 試作の少女と少年（つまみ・髪・配色） |
| `charbase/toon.py` | 確認用の2段塗りの描画 |
| `charbase/shade.py` | 仕上げ用の塗り。色・影色・つや色・法線を画像に描き出し、丸くならした法線で影を2色に分け、輪郭強調と光のにじみを足す |

```sh
pip install bpy scipy pillow
python preview.py out.png girl 0,-35,-80
python sheet.py sheet.jpg
python hero.py hero.png 0,-40,-90,180
```

まだ無いもの: 体、骨、シェイプキーの書き出し。髪は試作です。
