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

## Tripo の元データから主人公を作り直す

元の GLB（リポジトリには入れていない）を部品に分け、着せ替えと全身の骨に対応したモデルにします。

```sh
python make_jaw.py 少女の作業フォルダ/R.npy         # 少年に使う頬と顎の形（少女から）。形を変えるときだけ
python make_hero.py 元.glb 作業フォルダ              # 切り分け、頭、素体。服と手は元の面のまま使う
python dress_hero.py 元.glb 作業フォルダ 2048        # UV を開き直して、色と凹凸を焼く
python dress_hero.py 元.glb 作業フォルダ 2048 boy 1  # 同じものに、敵と同じ大きな筆むらを掛ける（0〜1）
python rig_hero.py 作業フォルダ いまの主人公.glb 出力.glb   # 骨と重み、動きの引き継ぎ
```

魔法使いの少女は `make_mage.py`、`dress_hero.py … 2048 mage 1`、`rig_mage.py` を同じ順に使います。

| ファイル | 役割 |
|---|---|
| `charbase/split.py` `head.py` `body.py` `fill.py` `thin.py` | 切り分け、頭、素体、隠れた面、軽量化 |
| `charbase/garment.py` | 上着・胸の留め具・マフラーの背中側を、式で決めた縁で張り直す |
| `charbase/dress.py` `project.py` | 素材と柄の描き直し、元の細かい凹凸の写し |
| `charbase/heroware.py` `mageware.py` | 少年と少女の服の色、元の画像からの素材の読み取り、柄 |
| `charbase/brush.py` | 服と荷物を大きな筆の跡にまとめる（敵の `engine/repaint.py` と同じ画風） |
| `charbase/facepaint.py` `mageface.py` `mage.py` | 少年と少女の顔の絵、少女の寸法 |
| `charbase/rig.py` | 肩・指・つま先・裾の骨と重み |
| `godot/hero_*.gdshader` `hero_light.gdshaderinc` | 髪・肌・服の質感。灯りは `figure.gdshader` と同じ |
| `godot/hero_rig.gd` `hero_look.gd` | 足した骨の動き（握る手・裾）、材質の割り当てと部品の出し入れ |
| `godot/player_character_3d.patch` | ゲームへ入れるときの `PlayerCharacter3D` の変更。部品に分かれていないモデルはそのまま動く |
