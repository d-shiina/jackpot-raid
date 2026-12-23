# 遺跡の小物と背景（AF-RUIN-1）

戦闘の広間で使う小物 19 種類と床を、祭壇の「風の遺跡」と同じ作風で作り直した見本。**ゲーム本体にはまだ入れていない（人間の確認待ち）。**

- 形: `engine/afengine/components/ruin.py`、色: `engine/specs/ruin/ruin_wind.json`
- 名前・原点・大きさはゲームの `PropLib` と同じ。置き場所を変えずに差し替えられる（`curb` だけは新しい名前で、広場の縁の段）
- 作風: 小さな煉瓦を積まず、丸みのある大きな石を少なく組む。彫りは渦と羽根だけ。上を向いた面に苔。巨大な歯車は、風を受けて回る羽根の輪に替えた

```sh
blender -b --factory-startup --python engine/run_altar.py -- engine/specs/ruin/ruin_wind.json <組> <出力> 2048
```

| 組 | 部品 |
| --- | --- |
| `hall` | `wall_arch` `pillar` `pillar_glyph` |
| `relics` | `gear_giant` `gear_a` `brazier` `banner` |
| `debris` | `curb` `pillar_broken` `wall_low` `rubble_a` `rubble_b` `rubble_c` `crystal_teal` `stele` |
| `green` | `ginkgo_tree` `bush` `ivy` `grass_tuft` |

ゲーム側のシェーダーは `export/godot/`: `af_paint`（石・金属・布。`moss` で苔）、`af_crystal`、`af_foliage`（葉は 1 枚ずつ形で作り、法線だけをかたまりの外へ向ける）、`af_ground`（床。模様は計算で描く）。

## 確かめたこと・まだのこと

- 名前・大きさ・材質・三角形の数は `tests/test_ruin.py` で検査する。
- 戦闘画面の描画時間は、差し替えの前後で差がなかった（1920×1080、2 回ずつ、前 32.8・34.3 ms、後 32.8・31.5 ms）。ほかのアプリも動いている Mac での値で、どちらも 60fps には届いていない。
- 攻撃や必殺技の最中の見え方、ほかの情景（野営地・ショップ・マップなど）に出したときの見え方は確かめていない。
- 残り約 50 種類（宝箱・テント・焚き火・店・マップの部品など）は未着手。
