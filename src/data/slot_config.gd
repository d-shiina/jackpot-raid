class_name SlotConfig
extends Resource
## スロットの挙動（ゲームロジック側）を決める調整値。
## ここにある値は目押しの結果に影響するため、演出用の ReelFxConfig とは分けている。

## 定速回転時の速度（コマ/秒）。実機の約80回転/分 × 21コマ ≒ 28コマ/秒。
@export_range(4.0, 60.0, 0.1) var reel_speed: float = 28.0
## 停止状態から定速に達するまでの時間（ミリ秒）。
@export_range(0, 2000, 1) var accel_time_ms: int = 380
## レバーオンから各リールが回り始めるまでの遅延（ミリ秒）。左・中・右。
@export var start_delay_ms: PackedInt32Array = PackedInt32Array([0, 70, 140])
## 全リールが定速に達してから停止ボタンが有効になるまでの追加待ち（ミリ秒）。
@export_range(0, 2000, 1) var stop_enable_delay_ms: int = 60
## 最大滑りコマ数。
@export_range(0, 8, 1) var max_slip: int = 4
## 前のゲームのレバーオンから次のレバーオンまでの最短間隔（ミリ秒）。0 でウェイトなし。
@export_range(0, 5000, 1) var min_game_interval_ms: int = 0
## 各リールの配列。左・中・右。
@export var strips: Array[ReelStrip] = []
## 有効ライン。標準は5本（上段・中段・下段・右下がり・右上がり）。
@export var paylines: Array[Payline] = []
## 同時成立ボーナス。[成立ライン数 - 1] の倍率（暫定: 1 / 2 / 5 / 10 / 25 倍）。
## これより多く成立した場合は最後の値を使う。
@export var multi_line_bonus: PackedInt32Array = PackedInt32Array([1, 2, 5, 10, 25])


## 成立ライン数に対する同時成立ボーナスの倍率。
func line_bonus(line_count: int) -> int:
	if line_count <= 0 or multi_line_bonus.is_empty():
		return 0
	return multi_line_bonus[mini(line_count, multi_line_bonus.size()) - 1]
