# 遺跡の小物と背景（AF-RUIN-1）

ゲームの小物 81 種類（床を含む）を、祭壇の「風の遺跡」と同じ作風で作り直したもの。作風は戦闘の広間の見本で人間が承認した（2026-12-24）。**ゲーム本体にはまだ入れていない（人間の確認待ち）。**

- 形: `engine/afengine/components/` の `ruin.py`（広間）・`ruin_goods.py`（宝物庫・野営地・工房）・`ruin_site.py`（門・壁・店・行商人・マップ・草木）、色: `engine/specs/ruin/ruin_wind.json`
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
| `treasure` | `chest_base` `chest_lid` `coin_pile` `coins_scatter` `vase_a` `vase_b` `goblet` |
| `camp` | `tent` `campfire` `pot_tripod` `log_seat` `backpack` `bedroll` `crate` `barrel` `lantern` |
| `forge` | `furnace` `anvil` `hammer` `workbench` `tools_set` `tool_rack` |
| `gate` | `seal_gate` `seal_disc` `gear_b` `steps` `dais` `plinth` |
| `walls` | `wall_ruin` `arch_gate` `cliff_wall` `floor_tile` |
| `shop` | `shop_shelf` `shop_awning` |
| `merchant` | `merchant_body` `merchant_head` `merchant_arm` |
| `wares` | `item_stand` `item_potion` `item_board` `item_reel` |
| `map` | `map_room` `map_parapet` `map_bridge` `map_step` `map_post` |
| `marks` | `marker_battle` `marker_elite` `marker_shop` `marker_rest` `marker_treasure` `marker_event` |
| `nature` | `round_tree` `ginkgo_branch` `flowers` `moss_edge` `fallen_leaves` `rock_a` `rock_b` `pebbles` `crystal_purple` `crystal_shard` |

作っていないのは `knob_cut` `knob_round`（筐体のレバーの玉。祭壇の新しい部品が代わりになる）だけ。

ゲーム側のシェーダーは `export/godot/`: `af_paint`（石・金属・布。`moss` で苔）、`af_crystal`、`af_foliage`（葉は 1 枚ずつ形で作り、法線だけをかたまりの外へ向ける）、`af_ground`（戦闘の広場の床）、`af_floor`（ほかの場面の石畳。世界の位置から計算で描くので、`floor_tile` を並べても継ぎ目が出ない）。

## 石の番人（敵の見本）

`engine/afengine/components/ruin_guard.py`、組の名前は `guard`。今の石の番人と同じ 4 つの部品（`guard_body` `guard_arm_l` `guard_arm_r` `guard_halo`）に分け、同じ原点（胴は足元、腕は肩、輪は中心）で作る。5m で作るので、ゲームでは 1/5 にして元の部品の節にぶら下げる。骨は要らず、今の待機・攻撃・防御・被弾・撃破の動きがそのまま使える（ゲームの写しで静止画を確認）。目の光（`Boss3D._light`）は 0.55 に弱める。**作風の採用は確認待ち。**

## 確かめたこと・まだのこと

- 名前・大きさ・材質・三角形の数は `tests/test_ruin.py` で検査する。
- 戦闘画面の描画時間は、差し替えの前後で差がなかった（1920×1080、2 回ずつ、前 32.8・34.3 ms、後 32.8・31.5 ms）。ほかのアプリも動いている Mac での値で、どちらも 60fps には届いていない。
- 苔の量（`af_paint` の `moss`）は組ごとに変える: `map` 0.42、`marks` 0.5、`forge` 0.6、`gate` `shop` 0.62、`walls` `nature` 0.8、ほかは 1.0。1.0 のままだと、足場や棚の上が緑一色になって読みにくい。
- `map_room` と `map_parapet` は同じ組で焼く（マップの場面が材質を差し替えるため）。
- 宝物庫・野営地・工房・門・ショップ・マップは、ゲームの写しに入れて静止画で確かめた。攻撃や必殺技の最中の見え方は確かめていない。
- マップの 1 コマの時間（中央の値、1920×1080、2 回ずつ、電池で動く Mac）: 前 27.3・27.1 ms、後 28.8・28.0 ms。約 1 ms（4%）重くなる。三角形は 26 万から 46 万に増えた。ショップなどほかの場面は測っていない。
