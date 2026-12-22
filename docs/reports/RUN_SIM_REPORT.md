# ラン全体のシミュレーション（自動生成）

`tools/sim/run_sim.gd` がゲーム本体の `SlotGame` と `RunState` をそのまま動かした結果。打ち手はすべて想定（人間の実測ではない）。
- 狙わない: 適当な時刻に押す。防御回転なし。道・報酬は先頭。
- ふつう / 上手: 剣（大技や大ダメージの予告なら盾、HP が少なければハート）を中段へ早めに狙う。誤差 ±1000 / ±500mk。
  確定告知・「狙え！」でボーナス絵柄を推測して狙う。大技の準備・大ダメージの予告で防御回転。道は HP とゴールドで選ぶ。
- 目押し N%: 1 回の停止ごとに N% の確率で ±150mk の精度で狙い、残りは適当な時刻に押す。ほかの判断は「ふつう」と同じ。
- リール改造の確定時の蹴飛ばし検査は省いている（速度のため）。
- 装備: 初期の筐体（石の祠）から始まり、報酬の装備は 1 つ目を受け取って空いているスロットに付ける。部位強化・付け替え・ショップの装備は使わない。

## ランの結果

| 打ち手 | ラン数 | クリア | 第 1 幕で終了 | 第 2 幕で終了 | 第 3 幕で終了 | 平均レリック | 平均の戦闘数 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 目押し 0% | 300 | 14.0% | 30.7% | 39.0% | 16.3% | 5.5 | 13.3 |
| 目押し 100% | 300 | 79.7% | 0.3% | 3.0% | 17.0% | 12.8 | 23.2 |
| 目押し 25% | 300 | 22.0% | 14.0% | 38.7% | 25.3% | 7.3 | 16.0 |
| 目押し 50% | 300 | 37.7% | 4.3% | 25.7% | 32.3% | 9.5 | 19.0 |
| 目押し 75% | 300 | 58.0% | 0.0% | 12.3% | 29.7% | 11.5 | 21.8 |
| ふつう（±1000mk） | 300 | 53.7% | 0.3% | 8.0% | 38.0% | 11.4 | 21.9 |
| 狙わない | 300 | 0.3% | 95.7% | 4.0% | 0.0% | 0.8 | 4.6 |
| 上手（±500mk） | 300 | 67.0% | 0.0% | 5.0% | 28.0% | 12.4 | 22.9 |

## 敵ごと（目押し 0%）

| 敵 | 区分 | 幕 | 戦闘数 | 勝率 | 平均ターン | 平均被ダメージ | 1 回転の与ダメージ |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| float_eye | normal | 1 | 308 | 100.0% | 4.2 | 4.4 | 7.7 |
| gear_rat | normal | 1 | 367 | 100.0% | 4.2 | 5.4 | 7.3 |
| moss_crab | normal | 1 | 348 | 100.0% | 4.2 | 8.4 | 8.0 |
| moss_crab+lamp_wisp | normal | 1 | 242 | 97.1% | 5.5 | 5.6 | 12.7 |
| mosslim | normal | 1 | 411 | 99.3% | 4.8 | 11.3 | 6.9 |
| vault_keeper | normal | 1 | 22 | 90.9% | 8.4 | 12.8 | 14.9 |
| fate_warden | elite | 1 | 194 | 94.3% | 10.3 | 11.8 | 7.1 |
| dusk_warden | boss | 1 | 280 | 74.3% | 11.7 | 22.8 | 9.5 |
| clock_bird | normal | 2 | 299 | 99.7% | 5.2 | 6.3 | 22.1 |
| gear_rat+gear_rat | normal | 2 | 226 | 92.9% | 4.7 | 4.3 | 13.4 |
| golden_rat | normal | 2 | 44 | 100.0% | 3.1 | 4.4 | 23.8 |
| mosslim+float_eye | normal | 2 | 136 | 82.4% | 5.1 | 10.0 | 19.5 |
| rogue_engine | normal | 2 | 10 | 90.0% | 5.1 | 11.8 | 33.9 |
| scrap_golem+float_eye | normal | 2 | 88 | 89.8% | 4.5 | 2.7 | 47.6 |
| fate_warden+lamp_wisp | elite | 2 | 46 | 71.7% | 7.5 | 15.6 | 27.9 |
| odds_eater | elite | 2 | 70 | 95.7% | 6.4 | 7.2 | 41.0 |
| mol | boss | 2 | 113 | 80.5% | 10.1 | 15.3 | 35.1 |
| clock_bird+moss_crab | normal | 3 | 43 | 97.7% | 2.4 | -2.3 | 118.2 |
| gear_rat+gear_rat+lamp_wisp | normal | 3 | 68 | 82.4% | 3.5 | 6.8 | 79.3 |
| luck_wisp | normal | 3 | 40 | 100.0% | 3.2 | -4.5 | 29.0 |
| mimic | normal | 3 | 265 | 89.1% | 5.4 | 12.2 | 21.8 |
| scrap_golem | normal | 3 | 311 | 93.2% | 5.3 | 9.9 | 28.8 |
| time_executor | elite | 3 | 15 | 80.0% | 6.2 | 20.6 | 66.2 |
| ordia | boss | 3 | 49 | 85.7% | 5.1 | 9.8 | 203.2 |

## 敵ごと（目押し 100%）

| 敵 | 区分 | 幕 | 戦闘数 | 勝率 | 平均ターン | 平均被ダメージ | 1 回転の与ダメージ |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| float_eye | normal | 1 | 321 | 100.0% | 1.8 | -0.4 | 20.7 |
| gear_rat | normal | 1 | 377 | 100.0% | 1.6 | -0.2 | 22.2 |
| moss_crab | normal | 1 | 356 | 100.0% | 1.9 | 1.0 | 19.6 |
| moss_crab+lamp_wisp | normal | 1 | 359 | 100.0% | 2.4 | 3.1 | 41.8 |
| mosslim | normal | 1 | 407 | 100.0% | 1.9 | 1.2 | 19.4 |
| vault_keeper | normal | 1 | 40 | 100.0% | 4.2 | 2.5 | 48.6 |
| fate_warden | elite | 1 | 267 | 100.0% | 4.4 | 10.4 | 19.4 |
| dusk_warden | boss | 1 | 300 | 99.7% | 5.4 | 12.7 | 24.9 |
| gear_rat+gear_rat | normal | 2 | 361 | 100.0% | 2.3 | 1.2 | 45.6 |
| golden_rat | normal | 2 | 80 | 100.0% | 2.2 | -0.2 | 49.1 |
| mosslim+float_eye | normal | 2 | 254 | 100.0% | 3.0 | 3.1 | 48.3 |
| scrap_golem+float_eye | normal | 2 | 294 | 98.6% | 3.5 | 0.1 | 73.2 |
| fate_warden+lamp_wisp | elite | 2 | 119 | 99.2% | 5.3 | 3.8 | 51.9 |
| mol | boss | 2 | 298 | 97.3% | 5.6 | 4.9 | 72.9 |
| clock_bird | normal | 3 | 702 | 99.9% | 2.7 | 0.8 | 63.4 |
| clock_bird+moss_crab | normal | 3 | 179 | 100.0% | 3.8 | 1.2 | 82.0 |
| gear_rat+gear_rat+lamp_wisp | normal | 3 | 251 | 96.0% | 3.5 | 3.2 | 120.5 |
| luck_wisp | normal | 3 | 48 | 100.0% | 2.6 | -0.5 | 48.7 |
| mimic | normal | 3 | 629 | 97.9% | 3.5 | 6.2 | 44.2 |
| rogue_engine | normal | 3 | 29 | 100.0% | 4.4 | 8.5 | 46.9 |
| scrap_golem | normal | 3 | 703 | 100.0% | 3.2 | 2.8 | 61.1 |
| odds_eater | elite | 3 | 232 | 99.1% | 3.9 | 5.3 | 85.3 |
| time_executor | elite | 3 | 110 | 99.1% | 4.2 | -1.3 | 116.4 |
| ordia | boss | 3 | 259 | 92.3% | 7.7 | 8.0 | 135.8 |

## 敵ごと（目押し 25%）

| 敵 | 区分 | 幕 | 戦闘数 | 勝率 | 平均ターン | 平均被ダメージ | 1 回転の与ダメージ |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| float_eye | normal | 1 | 311 | 100.0% | 3.5 | 3.6 | 9.4 |
| gear_rat | normal | 1 | 360 | 100.0% | 3.6 | 4.1 | 8.6 |
| gear_rat+gear_rat | normal | 1 | 277 | 93.9% | 3.9 | 3.3 | 18.5 |
| luck_wisp | normal | 1 | 36 | 100.0% | 3.3 | -4.4 | 24.3 |
| moss_crab | normal | 1 | 351 | 100.0% | 3.7 | 5.8 | 9.7 |
| moss_crab+lamp_wisp | normal | 1 | 305 | 98.7% | 4.6 | 3.2 | 16.2 |
| mosslim | normal | 1 | 408 | 100.0% | 4.1 | 9.6 | 8.5 |
| vault_keeper | normal | 1 | 31 | 100.0% | 6.4 | 2.9 | 25.7 |
| fate_warden | elite | 1 | 209 | 95.2% | 9.2 | 11.4 | 8.5 |
| dusk_warden | boss | 1 | 288 | 89.6% | 10.3 | 17.1 | 11.4 |
| golden_rat | normal | 2 | 58 | 100.0% | 2.9 | 2.2 | 21.4 |
| mosslim+float_eye | normal | 2 | 169 | 89.3% | 5.0 | 10.9 | 20.4 |
| scrap_golem+float_eye | normal | 2 | 125 | 94.4% | 4.8 | 1.1 | 44.3 |
| fate_warden+lamp_wisp | elite | 2 | 65 | 81.5% | 7.7 | 7.2 | 30.5 |
| mol | boss | 2 | 168 | 84.5% | 8.3 | 14.8 | 44.1 |
| clock_bird | normal | 3 | 420 | 100.0% | 4.1 | 5.0 | 32.7 |
| clock_bird+moss_crab | normal | 3 | 67 | 97.0% | 4.4 | 1.7 | 60.8 |
| gear_rat+gear_rat+lamp_wisp | normal | 3 | 105 | 78.1% | 3.1 | 10.6 | 88.8 |
| mimic | normal | 3 | 381 | 91.3% | 4.9 | 11.1 | 25.9 |
| rogue_engine | normal | 3 | 17 | 82.4% | 5.1 | 16.9 | 29.1 |
| scrap_golem | normal | 3 | 413 | 94.4% | 4.5 | 6.5 | 34.6 |
| odds_eater | elite | 3 | 111 | 94.6% | 4.9 | 7.6 | 54.2 |
| time_executor | elite | 3 | 36 | 91.7% | 3.2 | 2.6 | 166.3 |
| ordia | boss | 3 | 83 | 79.5% | 5.5 | 14.1 | 162.1 |

## 敵ごと（目押し 50%）

| 敵 | 区分 | 幕 | 戦闘数 | 勝率 | 平均ターン | 平均被ダメージ | 1 回転の与ダメージ |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| float_eye | normal | 1 | 325 | 100.0% | 2.8 | 0.6 | 12.3 |
| gear_rat | normal | 1 | 371 | 100.0% | 2.6 | 2.2 | 12.3 |
| gear_rat+gear_rat | normal | 1 | 284 | 97.9% | 3.5 | 3.1 | 25.7 |
| moss_crab | normal | 1 | 363 | 100.0% | 2.9 | 5.0 | 12.5 |
| moss_crab+lamp_wisp | normal | 1 | 332 | 100.0% | 3.8 | 3.0 | 23.7 |
| mosslim | normal | 1 | 415 | 100.0% | 3.3 | 6.3 | 10.9 |
| vault_keeper | normal | 1 | 31 | 96.8% | 5.5 | 7.6 | 27.3 |
| fate_warden | elite | 1 | 224 | 99.1% | 7.9 | 12.0 | 10.4 |
| dusk_warden | boss | 1 | 298 | 96.3% | 8.8 | 13.5 | 13.8 |
| clock_bird | normal | 2 | 539 | 99.3% | 3.7 | 3.5 | 36.1 |
| golden_rat | normal | 2 | 59 | 100.0% | 2.6 | 0.6 | 37.6 |
| luck_wisp | normal | 2 | 45 | 100.0% | 2.8 | -2.2 | 35.1 |
| mosslim+float_eye | normal | 2 | 216 | 94.4% | 4.6 | 6.7 | 28.3 |
| scrap_golem+float_eye | normal | 2 | 194 | 94.8% | 4.3 | 1.9 | 52.9 |
| fate_warden+lamp_wisp | elite | 2 | 89 | 87.6% | 7.2 | 9.4 | 32.4 |
| mol | boss | 2 | 234 | 89.7% | 8.4 | 12.4 | 47.2 |
| clock_bird+moss_crab | normal | 3 | 118 | 97.5% | 4.1 | 2.2 | 76.4 |
| gear_rat+gear_rat+lamp_wisp | normal | 3 | 158 | 82.3% | 3.5 | 11.3 | 99.4 |
| mimic | normal | 3 | 483 | 93.6% | 4.7 | 8.0 | 30.8 |
| rogue_engine | normal | 3 | 20 | 100.0% | 4.0 | 3.6 | 44.0 |
| scrap_golem | normal | 3 | 554 | 96.9% | 4.3 | 5.7 | 41.9 |
| odds_eater | elite | 3 | 155 | 95.5% | 4.8 | 8.9 | 60.2 |
| time_executor | elite | 3 | 57 | 98.2% | 4.1 | 2.4 | 114.3 |
| ordia | boss | 3 | 132 | 85.6% | 6.0 | 9.4 | 164.2 |

## 敵ごと（目押し 75%）

| 敵 | 区分 | 幕 | 戦闘数 | 勝率 | 平均ターン | 平均被ダメージ | 1 回転の与ダメージ |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| float_eye | normal | 1 | 323 | 100.0% | 2.3 | 1.1 | 15.5 |
| gear_rat | normal | 1 | 376 | 100.0% | 2.1 | 0.4 | 16.8 |
| moss_crab | normal | 1 | 362 | 100.0% | 2.3 | 2.8 | 16.0 |
| moss_crab+lamp_wisp | normal | 1 | 354 | 99.7% | 3.3 | 3.7 | 29.4 |
| mosslim | normal | 1 | 410 | 100.0% | 2.7 | 4.7 | 13.9 |
| vault_keeper | normal | 1 | 38 | 100.0% | 5.4 | 6.5 | 36.4 |
| fate_warden | elite | 1 | 239 | 100.0% | 5.3 | 10.2 | 16.4 |
| dusk_warden | boss | 1 | 300 | 100.0% | 7.1 | 12.6 | 18.5 |
| gear_rat+gear_rat | normal | 2 | 351 | 98.3% | 3.0 | 2.1 | 32.0 |
| golden_rat | normal | 2 | 68 | 100.0% | 2.3 | 0.5 | 41.2 |
| mosslim+float_eye | normal | 2 | 258 | 97.7% | 3.9 | 5.4 | 35.9 |
| scrap_golem+float_eye | normal | 2 | 250 | 97.6% | 3.7 | 0.6 | 68.6 |
| fate_warden+lamp_wisp | elite | 2 | 93 | 97.8% | 6.7 | 5.1 | 35.6 |
| mol | boss | 2 | 281 | 93.6% | 7.1 | 9.0 | 56.8 |
| clock_bird | normal | 3 | 637 | 100.0% | 3.2 | 2.3 | 47.4 |
| clock_bird+moss_crab | normal | 3 | 174 | 98.9% | 4.2 | 1.0 | 74.3 |
| gear_rat+gear_rat+lamp_wisp | normal | 3 | 212 | 88.2% | 3.7 | 8.3 | 87.3 |
| luck_wisp | normal | 3 | 47 | 100.0% | 3.0 | -3.4 | 37.9 |
| mimic | normal | 3 | 574 | 96.5% | 4.2 | 6.7 | 37.4 |
| rogue_engine | normal | 3 | 25 | 96.0% | 3.4 | 6.2 | 66.3 |
| scrap_golem | normal | 3 | 642 | 99.7% | 3.7 | 3.7 | 50.0 |
| odds_eater | elite | 3 | 209 | 99.5% | 4.4 | 4.5 | 69.1 |
| time_executor | elite | 3 | 97 | 99.0% | 4.7 | -0.3 | 100.0 |
| ordia | boss | 3 | 209 | 83.3% | 7.4 | 12.7 | 144.0 |

## 敵ごと（ふつう（±1000mk））

| 敵 | 区分 | 幕 | 戦闘数 | 勝率 | 平均ターン | 平均被ダメージ | 1 回転の与ダメージ |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| float_eye | normal | 1 | 325 | 100.0% | 2.4 | 1.0 | 14.9 |
| gear_rat | normal | 1 | 370 | 100.0% | 2.2 | 0.7 | 14.6 |
| gear_rat+gear_rat | normal | 1 | 362 | 99.2% | 3.0 | 2.3 | 27.5 |
| moss_crab | normal | 1 | 367 | 100.0% | 2.3 | 3.0 | 16.1 |
| moss_crab+lamp_wisp | normal | 1 | 359 | 100.0% | 3.1 | 4.0 | 28.2 |
| mosslim | normal | 1 | 410 | 100.0% | 2.7 | 5.3 | 13.2 |
| vault_keeper | normal | 1 | 34 | 100.0% | 5.2 | 8.2 | 29.4 |
| fate_warden | elite | 1 | 232 | 100.0% | 5.4 | 10.3 | 15.3 |
| dusk_warden | boss | 1 | 300 | 99.7% | 7.3 | 14.0 | 17.4 |
| golden_rat | normal | 2 | 72 | 100.0% | 2.4 | 0.0 | 42.2 |
| luck_wisp | normal | 2 | 44 | 100.0% | 2.6 | -3.2 | 39.6 |
| mosslim+float_eye | normal | 2 | 234 | 99.6% | 4.0 | 5.9 | 31.8 |
| scrap_golem+float_eye | normal | 2 | 240 | 97.1% | 3.9 | 0.8 | 60.1 |
| fate_warden+lamp_wisp | elite | 2 | 111 | 98.2% | 6.2 | 3.3 | 37.3 |
| mol | boss | 2 | 290 | 94.8% | 7.7 | 10.5 | 52.1 |
| clock_bird | normal | 3 | 684 | 100.0% | 3.3 | 2.3 | 41.8 |
| clock_bird+moss_crab | normal | 3 | 147 | 98.0% | 3.7 | 2.7 | 76.1 |
| gear_rat+gear_rat+lamp_wisp | normal | 3 | 223 | 87.0% | 3.8 | 7.2 | 81.5 |
| mimic | normal | 3 | 582 | 96.9% | 4.0 | 6.7 | 35.3 |
| rogue_engine | normal | 3 | 23 | 100.0% | 4.3 | 3.9 | 47.8 |
| scrap_golem | normal | 3 | 673 | 98.1% | 3.9 | 5.5 | 44.2 |
| odds_eater | elite | 3 | 206 | 98.1% | 4.6 | 6.7 | 66.2 |
| time_executor | elite | 3 | 98 | 87.8% | 4.4 | 7.5 | 100.1 |
| ordia | boss | 3 | 192 | 83.9% | 8.0 | 9.9 | 125.2 |

## 敵ごと（狙わない）

| 敵 | 区分 | 幕 | 戦闘数 | 勝率 | 平均ターン | 平均被ダメージ | 1 回転の与ダメージ |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| float_eye | normal | 1 | 192 | 88.0% | 3.9 | 8.0 | 7.6 |
| gear_rat | normal | 1 | 263 | 93.2% | 4.0 | 7.9 | 7.4 |
| gear_rat+gear_rat | normal | 1 | 85 | 65.9% | 4.1 | 17.8 | 8.3 |
| golden_rat | normal | 1 | 16 | 87.5% | 3.3 | 6.6 | 7.1 |
| luck_wisp | normal | 1 | 6 | 100.0% | 4.0 | -6.7 | 2.8 |
| moss_crab | normal | 1 | 243 | 90.1% | 4.0 | 10.7 | 8.1 |
| mosslim | normal | 1 | 288 | 81.9% | 4.3 | 19.9 | 7.0 |
| vault_keeper | normal | 1 | 2 | 100.0% | 3.5 | -0.5 | 16.9 |
| fate_warden | elite | 1 | 96 | 33.3% | 6.1 | 26.3 | 7.6 |
| dusk_warden | boss | 1 | 51 | 25.5% | 7.1 | 44.5 | 10.6 |
| moss_crab+lamp_wisp | normal | 2 | 91 | 62.6% | 3.8 | 13.6 | 10.6 |
| mosslim+float_eye | normal | 2 | 4 | 75.0% | 2.0 | 20.5 | 51.8 |
| rogue_engine | normal | 2 | 1 | 0.0% | 6.0 | 60.0 | 7.9 |
| odds_eater | elite | 2 | 3 | 33.3% | 2.7 | 19.3 | 47.1 |
| mol | boss | 2 | 2 | 50.0% | 5.5 | 32.0 | 77.6 |
| clock_bird | normal | 3 | 8 | 87.5% | 4.5 | 14.9 | 25.5 |
| clock_bird+moss_crab | normal | 3 | 1 | 100.0% | 1.0 | 4.0 | 322.0 |
| gear_rat+gear_rat+lamp_wisp | normal | 3 | 1 | 100.0% | 1.0 | -4.0 | 509.3 |
| mimic | normal | 3 | 8 | 62.5% | 4.1 | 25.9 | 37.4 |
| scrap_golem | normal | 3 | 9 | 77.8% | 4.0 | 16.4 | 38.7 |
| scrap_golem+float_eye | normal | 3 | 1 | 100.0% | 1.0 | -4.0 | 619.3 |
| ordia | boss | 3 | 1 | 100.0% | 2.0 | -2.0 | 659.7 |

## 敵ごと（上手（±500mk））

| 敵 | 区分 | 幕 | 戦闘数 | 勝率 | 平均ターン | 平均被ダメージ | 1 回転の与ダメージ |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| float_eye | normal | 1 | 317 | 100.0% | 1.9 | -1.2 | 18.5 |
| gear_rat | normal | 1 | 372 | 100.0% | 1.8 | -0.4 | 20.5 |
| gear_rat+gear_rat | normal | 1 | 359 | 99.7% | 2.5 | 0.6 | 42.1 |
| luck_wisp | normal | 1 | 47 | 100.0% | 2.9 | -0.5 | 42.3 |
| moss_crab | normal | 1 | 359 | 100.0% | 2.0 | 1.5 | 19.0 |
| moss_crab+lamp_wisp | normal | 1 | 364 | 100.0% | 2.6 | 3.3 | 37.4 |
| mosslim | normal | 1 | 410 | 100.0% | 2.2 | 2.6 | 17.0 |
| vault_keeper | normal | 1 | 39 | 97.4% | 4.6 | 5.5 | 41.0 |
| fate_warden | elite | 1 | 271 | 100.0% | 4.7 | 11.1 | 18.2 |
| dusk_warden | boss | 1 | 300 | 100.0% | 6.2 | 12.5 | 21.0 |
| clock_bird | normal | 2 | 714 | 99.9% | 3.0 | 2.0 | 52.0 |
| golden_rat | normal | 2 | 72 | 100.0% | 2.0 | -0.6 | 46.8 |
| mosslim+float_eye | normal | 2 | 238 | 99.6% | 3.5 | 4.4 | 38.2 |
| fate_warden+lamp_wisp | elite | 2 | 110 | 98.2% | 5.9 | 5.4 | 42.3 |
| mol | boss | 2 | 293 | 97.3% | 6.3 | 9.0 | 64.0 |
| clock_bird+moss_crab | normal | 3 | 175 | 99.4% | 3.6 | 1.3 | 95.7 |
| gear_rat+gear_rat+lamp_wisp | normal | 3 | 246 | 91.5% | 3.8 | 6.3 | 80.9 |
| mimic | normal | 3 | 623 | 97.4% | 3.8 | 6.2 | 39.4 |
| rogue_engine | normal | 3 | 25 | 100.0% | 3.2 | 3.8 | 85.8 |
| scrap_golem | normal | 3 | 657 | 99.4% | 3.3 | 3.8 | 53.9 |
| scrap_golem+float_eye | normal | 3 | 294 | 99.3% | 3.2 | -1.0 | 84.3 |
| odds_eater | elite | 3 | 234 | 99.6% | 3.9 | 4.0 | 80.5 |
| time_executor | elite | 3 | 103 | 99.0% | 4.9 | 0.8 | 101.6 |
| ordia | boss | 3 | 240 | 83.8% | 7.8 | 10.7 | 131.9 |
