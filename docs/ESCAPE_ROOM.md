# 隠し脱出ゲーム「坂井孝信の脱出」（D-119）

タイトルの「パスワード」に **キボウ** と入れると（D-124）、坂井孝信が本編の主人公に加わり（D-120）、メニューに「脱出ゲーム」が出る。そこから入る、おまけの脱出ゲーム。1 部屋、5〜10 分くらいの想定（実測なし）。
ラン・セーブ・抽選・オンラインには一切関わらない。Esc でいつでもタイトルへ戻る（進み具合は残らない）。

## 入り方

- 入力の画面は `PasswordScreen`（`src/ui/run/`）、文字とローマ字の変換は `SecretPassword`（`src/core/secret/`、答えは `ANSWER`）。矢印と Enter・クリック・ローマ字・十字キーと A で入れる。
- 開いている間のキーは `PasswordScreen._input` が全部受ける（B や Y を打っても、ほかの画面が開かない）。
- `TitleScreen.secret_entered` → `RunOverlay._on_secret()`（`Collection.secret` に残す）→ 登場シーン `SecretEntrance`（何か押すと飛ばせる）→ メニューの「脱出ゲーム」→ `RunOverlay.escape_requested` → `main_3d.gd` の `open_escape()` → `scenes/escape_room.tscn`。

## 操作

- マウス: 調べたい物を押すと歩いていって調べる。床を押すとそこへ歩く。
- キー: 矢印か WASD で歩く、Enter・E・Space で調べる、H でヒント、Esc で窓を閉じる（窓がなければタイトルへ）。
- ゲームパッド: 左スティックか十字キー、A で調べる、B で取り消し、Y でヒント。
- 文字盤: 左右で選び、上下で回す。マウスは矢印かホイール。

## 謎と答え

| 謎 | 手がかり | 答え | もらえる物 |
| --- | --- | --- | --- |
| 古いスロット機 | 石碑の詩（朝は剣、昼は盾、夜は心）。窓は夜・朝・昼の順 | ハート・剣・盾 | 金のメダル |
| 数字錠の宝箱 | メモの順（壺 → 木箱 → 樽 → 歯車）に、部屋にある数 | 3524 | 銀のメダル |
| 4 つの水晶 | ランタンを拾い、かがり火で火をつけ、左の壁画を照らす | 雲 → 月 → 星 → 日 | 銅のメダル |
| 丸い扉 | メダル 3 枚をはめると「汝の名を刻め」 | 坂井孝信（画面の左上に出ている） | 脱出 |

ヒントは、まだ解けていない謎について 3 段（3 段目は答え）。使った回数とかかった時間をクリアの画面に出す。

## 構成

| ファイル | 役割 |
| --- | --- |
| `src/escape/escape_logic.gd` | 謎の状態・答え・ヒント（描画なし） |
| `src/escape/escape_room.gd` | 操作・せりふ・窓の出し入れ・クリア |
| `src/escape/escape_stage_3d.gd` | 部屋、歩き、当たり、扉の演出 |
| `src/escape/escape_panel.gd`・`escape_wheels.gd`・`escape_mural.gd` | 近くで見る窓・文字盤・壁画 |
| `data/characters/sakai.tres`・`assets/models/sakai.glb` | 主人公。`PlayerCharacter3D.ROSTER` には入れない（ランでは選べない） |
| `audio/bgm/bgm_escape.wav` | 曲（`tools/audio/bgm.py bgm_escape`） |

- 壺・木箱・樽・歯車を足すと宝箱の答えが変わる。置く数は `EscapeStage3D` の `VASES`・`CRATES`・`BARRELS`・`GEARS`、答えは `EscapeLogic.COUNTS`。食い違いは `escape_look` が見つける。
- 名前は `EscapeLogic.HERO_NAME`（4 文字とも違う字で書くこと）と `sakai.tres` の `display_name`、ヒントの文にある。

## 主人公のモデル

人間が渡した 10 方向の設定画から、正面・左・後ろ・右の 4 枚（`docs/reference/regular/`）を切り出し、Tripo Studio（H3.5、4K）で 1 体だけ作った。
骨と動きは `tools/blender/build_character.py <Tripo の GLB> assets/models/sakai.glb sakai 70000`。胴が太いので腕を開き（`arm_open`）、白い襟は頭に付いていかせない（`collar`）。
元の GLB は大きいのでリポジトリに入れず、プロジェクトの Files（`hidden-character/tripo_original/`）に置いた。

## 確認

```sh
$GODOT --headless --path . -s tests/test_escape.gd                              # パスワードと謎（数秒）
$GODOT --headless --path . --fixed-fps 20 res://tests/escape_look.tscn          # タイトルからクリアまでの操作
$GODOT --path . --fixed-fps 8 --resolution 1280x720 res://tests/escape_look.tscn -- <出力先> [room|play|end]   # 静止画
```
