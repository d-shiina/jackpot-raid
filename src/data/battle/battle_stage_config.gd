class_name BattleStageConfig
extends Resource
## 3D 戦場の並び・カメラの構図・液晶の設定（見た目だけの調整値）。結果には影響しない。
## 位置はすべて戦場の中の座標（広場の中央が原点、敵側が -Z、味方側が +Z）。

@export_group("並び")
## 味方の立ち位置（先頭から。最大 4 人ぶん）。
@export var ally_positions: Array[Vector3] = [Vector3(-1.7, 0.0, 3.6), Vector3(-3.6, 0.0, 4.8), Vector3(0.4, 0.0, 5.2), Vector3(-1.6, 0.0, 6.4)]
## 敵の立ち位置。敵の数 → 位置の並び。
@export var enemy_positions: Dictionary = {
	1: [Vector3(0.9, 0.35, -4.2)],
	2: [Vector3(-1.9, 0.35, -4.4), Vector3(3.1, 0.35, -3.6)],
	3: [Vector3(-3.4, 0.35, -4.4), Vector3(0.6, 0.35, -5.4), Vector3(4.2, 0.35, -3.4)],
}
@export var ally_height: float = 1.75
@export var enemy_height: float = 4.6

@export_group("カメラ")
## 構図。{ pos, target, fov }。WIDE は液晶に映る構図と同じ（突入のつなぎ目になるので、液晶もこれを使う）。
@export var shots: Dictionary = {
	&"WIDE": {"pos": Vector3(4.6, 3.1, 9.4), "target": Vector3(-0.1, 1.9, -1.6), "fov": 42.0},
	&"ALLY": {"pos": Vector3(-3.9, 1.9, 7.4), "target": Vector3(-0.2, 1.7, -1.8), "fov": 46.0},
	&"IMPACT": {"pos": Vector3(4.9, 2.2, 3.6), "target": Vector3(-0.1, 2.0, -3.2), "fov": 46.0},
	&"ENEMY": {"pos": Vector3(-2.9, 1.3, 3.0), "target": Vector3(0.7, 2.3, -4.2), "fov": 50.0},
	&"HIT": {"pos": Vector3(2.6, 2.0, 7.6), "target": Vector3(-1.4, 1.3, 2.4), "fov": 44.0},
	&"VICTORY": {"pos": Vector3(-3.0, 1.3, 0.2), "target": Vector3(-1.5, 1.05, 3.6), "fov": 40.0},
	&"DEFEAT": {"pos": Vector3(3.4, 6.4, 10.5), "target": Vector3(-0.6, 0.6, 0.6), "fov": 46.0},
}

@export_group("時間（秒）")
## 液晶へ飛び込むまで / 突き抜けたあと最初の構図に落ち着くまで。合計が突入の長さ。
@export var dive_time: float = 0.30
@export var emerge_time: float = 0.22
## 飛び込む前の溜め（ストックのエネルギーが筐体へ集まる）。
@export var gather_time: float = 0.42
## 筐体へ戻る長さ（戦場側 / 液晶から離れる側）。
@export var return_in_time: float = 0.14
@export var return_out_time: float = 0.30
## 構図の切り替え。
@export var cut_time: float = 0.20
## 演出速度の倍率（1 で標準、2 で倍速）。
@export var speed: float = 1.0

@export_group("液晶")
## 液晶に映す 3D の解像度（縦横比は 16:9 固定）と、筐体の画面での更新の間隔（コマ）。
@export var lcd_size: Vector2i = Vector2i(1280, 720)
@export var lcd_update_every: int = 2


func enemy_points(count: int) -> Array:
	return enemy_positions.get(clampi(count, 1, 3), [Vector3.ZERO])


func shot(name: StringName) -> Dictionary:
	return shots.get(name, shots[&"WIDE"])
