class_name AimAssistConfig
extends Resource
## 目押しの補助（予兆音・目で追う光）と、PERFECT の手応えの調整値（data/aim_assist.tres、docs/AIM_TUNING.md 9 章）。結果には関わらない。

@export_group("予兆音")
## A 周期音: 案内のコマが、判定ラインの何コマ手前を通るときに鳴らすか。位置で決まるので、速さが変わっても同じ場所で鳴る。
@export_range(1.0, 10.0, 0.25) var pulse_koma: float = 6.0
## B 接近音: 1 つ目と 2 つ目を鳴らす位置（コマ手前）。
@export var approach_koma: PackedFloat32Array = PackedFloat32Array([8.0, 5.0])
## A と B の最後の音を、中心のこれより近くでは鳴らさない（ミリ秒）。音に反応して押すだけでは間に合ってしまわないように。
@export var min_lead_ms: int = 240
## 音ごとの大きさ（dB）。
@export var pulse_db: float = -6.0
@export var approach_db: float = -8.0
@export var single_db: float = -6.0
## テンパイ（鼓動の音と重なる）の間に下げる量（dB）。
@export var reach_duck_db: float = -5.0

@export_group("目で追う光（回転中だけ）")
## 刻印したコマの上に残る残像の濃さと、長さ（コマ）。
@export_range(0.0, 1.0, 0.01) var trail_strength: float = 0.55
@export_range(0.0, 1.0, 0.01) var trail_length: float = 0.70
## 刻印したコマの左右のくさびが、判定ラインへ近づくにつれて絵柄へ寄る量（コマの高さに対する比）と、明るさの伸び。
@export_range(0.0, 0.6, 0.01) var close_in: float = 0.30
@export_range(0.0, 1.0, 0.01) var close_glow: float = 0.55
## 刻印していないコマの明るさと鮮やかさ（回転中）。
@export_range(0.3, 1.0, 0.01) var other_brightness: float = 0.60
@export_range(0.0, 1.0, 0.01) var other_saturation: float = 0.50
## 窓に入る前の光: 案内のコマが何コマ手前に来たら出し始め、何コマ手前（窓の上の端 = 2）で真ん中に集まるか。
@export var gate_from_koma: float = 9.0
@export var gate_to_koma: float = 2.0
@export var gate_color: Color = Color(1.0, 0.86, 0.45)

@export_group("PERFECT の手応え")
## 1・2・3 本目の、筐体の光・ラインの光・音量（dB）。
@export var hit_gems: PackedFloat32Array = PackedFloat32Array([0.8, 1.5, 2.6])
@export var hit_line: PackedFloat32Array = PackedFloat32Array([0.75, 1.0, 1.4])
@export var hit_db: PackedFloat32Array = PackedFloat32Array([-6.0, -4.0, -2.0])
## 1 本の光が消えるまで（秒）と、3 本目で光が左から右へつながる時間（秒）。
@export var hit_time: float = 0.34
@export var link_time: float = 0.14
