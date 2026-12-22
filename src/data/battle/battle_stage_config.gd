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
	# 攻撃ごとの構図（AttackPresentation から名前で選ぶ）
	&"SLASH_L": {"pos": Vector3(-4.4, 1.7, 1.8), "target": Vector3(0.5, 2.0, -3.4), "fov": 48.0},
	&"SLASH_LOW": {"pos": Vector3(2.6, 0.5, 2.2), "target": Vector3(0.4, 2.3, -3.6), "fov": 56.0},
	&"CAST": {"pos": Vector3(-0.2, 0.9, 0.6), "target": Vector3(-1.6, 1.15, 3.6), "fov": 44.0},
	&"SKY": {"pos": Vector3(-3.0, 8.2, 4.4), "target": Vector3(0.7, 1.2, -3.6), "fov": 48.0},
	&"HEAVY_LOW": {"pos": Vector3(-2.6, 0.45, 1.2), "target": Vector3(0.6, 2.5, -3.8), "fov": 58.0},
	# 必殺技（顔 → 横 → 背後 → 着弾）
	&"FACE": {"pos": Vector3(-0.98, 1.30, 2.26), "target": Vector3(-1.7, 1.30, 3.6), "fov": 34.0},
	&"SIDE": {"pos": Vector3(-4.0, 1.5, 3.2), "target": Vector3(-1.5, 1.3, 3.2), "fov": 42.0},
	&"BEHIND": {"pos": Vector3(-2.9, 1.25, 6.3), "target": Vector3(0.4, 2.1, -4.2), "fov": 46.0},
	&"FINISH": {"pos": Vector3(3.6, 0.7, 1.4), "target": Vector3(0.3, 2.3, -3.4), "fov": 58.0},
	# 敵の大技は見上げる
	&"ENEMY_LOW": {"pos": Vector3(-1.4, 0.5, 1.6), "target": Vector3(0.9, 2.9, -4.2), "fov": 58.0},
	&"VICTORY": {"pos": Vector3(-3.0, 1.3, 0.2), "target": Vector3(-1.5, 1.05, 3.6), "fov": 40.0},
	&"DEFEAT": {"pos": Vector3(3.4, 6.4, 10.5), "target": Vector3(-0.6, 0.6, 0.6), "fov": 46.0},
}

@export_group("光（薄暗い遺跡。青緑の弱い光に、灯火と結晶）")
## 筐体と戦場で共通の平行光（月明かり）と、影の側の照り返し。
@export var moon_color: Color = Color(0.62, 0.86, 0.96)
@export var moon_energy: float = 0.24
@export var fill_color: Color = Color(0.40, 0.62, 0.86)
@export var fill_energy: float = 0.14
@export var ambient_color: Color = Color(0.46, 0.64, 0.74)
@export var ambient_energy: float = 0.30
## 背景の絵に掛ける色（筐体の画面と戦場の空）。
@export var backdrop_tint: Color = Color(0.10, 0.17, 0.21)
@export var fog_color: Color = Color(0.030, 0.085, 0.105)
## 灯火の色と明るさ。位置は戦場の座標。
@export var lamp_color: Color = Color(1.0, 0.66, 0.34)
@export var lamp_energy: float = 3.2
@export var lamp_range: float = 8.5
@export var lamp_positions: Array[Vector3] = [Vector3(-4.3, 0.0, -5.6), Vector3(5.3, 0.0, -5.2), Vector3(-5.6, 0.0, 3.4), Vector3(7.4, 0.0, 4.6)]
## 結晶の照り返し。
@export var crystal_color: Color = Color(0.30, 0.95, 0.85)
@export var crystal_energy: float = 1.1
## 天井の穴から落ちる光の筋。
@export var shaft_color: Color = Color(0.42, 0.72, 0.84, 0.13)
## 筐体を手前から照らす灯り（リールと石の質感を沈ませない）。
@export var cabinet_lamp_energy: float = 0.75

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
## 全体の速さの倍率。
@export var speed: float = 1.0
## 設定「戦闘の演出」ごとの速さ（CINEMATIC / STANDARD / FAST / MINIMAL）。ふだんの攻撃と、必殺技・決着。
@export var tempo_rates: PackedFloat32Array = [1.0, 1.35, 2.0, 3.2]
@export var tempo_special_rates: PackedFloat32Array = [1.0, 1.0, 1.5, 3.2]

@export_group("液晶")
## 液晶に映す 3D の解像度（縦横比は 16:9 固定）と、筐体の画面での更新の間隔（コマ）。
@export var lcd_size: Vector2i = Vector2i(1280, 720)
@export var lcd_update_every: int = 2


func enemy_points(count: int) -> Array:
	return enemy_positions.get(clampi(count, 1, 3), [Vector3.ZERO])


func shot(name: StringName) -> Dictionary:
	return shots.get(name, shots[&"WIDE"])
