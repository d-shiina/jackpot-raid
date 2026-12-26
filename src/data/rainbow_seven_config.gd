class_name RainbowSevenConfig
extends Resource
## 虹 7 専用の見た目と音の値（data/rainbow_seven.tres、docs/CELEBRATION.md の「虹 7」）。抽選・報酬・停止の判定には関わらない。
## ふだんは控えめに流れる虹、成立したときに最大の明るさ、の順に強くなるようにそろえる。

@export var symbol: StringName = &"rainbow_seven"

@export_group("リールの絵柄")
## 虹の流れる速さ（1 秒に何周ぶん）と、絵柄の中に入る虹の本数。
@export_range(0.0, 1.0, 0.01) var flow_speed: float = 0.10
@export_range(0.2, 3.0, 0.05) var flow_bands: float = 1.10
## 絵柄の縁のうち、白金に塗り替える幅（絵柄の一辺に対する比）。画像を差し替えて縁の太さが変わったら合わせる。
@export_range(0.0, 0.2, 0.001) var rim_width: float = 0.026
@export_range(0.5, 2.0, 0.01) var rim_brightness: float = 1.12
## 縁を走る光の速さ（1 秒に何周）と強さ。
@export_range(0.0, 2.0, 0.01) var glint_speed: float = 0.32
@export_range(0.0, 2.0, 0.01) var glint_strength: float = 0.75
## 回転中のにじみを残す割合。reel_3d.gdshader の側で虹 7 はもう 0.16 倍に抑えてあるので、ふだんは 1。
@export_range(0.0, 1.0, 0.01) var spin_blur: float = 1.0
## 絵柄の外側の白金の線の太さと、コマの内側だけに敷く虹の光（止まっているとき・回っているとき）。
@export_range(0.0, 0.08, 0.001) var outline_width: float = 0.020
@export_range(0.0, 1.0, 0.01) var halo_still: float = 0.22
@export_range(0.0, 1.0, 0.01) var halo_spin: float = 0.50
## 揃って光っているときの、絵柄の明るさと光の走る速さの倍率。
@export_range(1.0, 2.0, 0.01) var win_brightness: float = 1.30
@export_range(1.0, 8.0, 0.1) var win_speed: float = 3.0

@export_group("停止したとき")
@export var stop_grains: int = 60
@export_range(0.2, 3.0, 0.05) var stop_time: float = 1.3
@export var stop_volume_db: float = -9.0

@export_group("テンパイ")
@export var reach_text: String = "虹の環 リーチ！"
@export var reach_volume_db: float = -2.0
@export var reach_loop_db: float = -6.0
## 画面の縁だけに出る虹の光の濃さ（リールの上には出さない）と、鼓動の長さ（秒。ループ音の拍に合わせる）。
@export_range(0.0, 1.0, 0.01) var reach_edge: float = 0.90
@export var reach_beat: float = 0.8
@export_range(0.0, 1.0, 0.01) var reach_lanterns: float = 0.25

@export_group("成立したとき")
## 液晶全体へ広がる虹の衝撃波の長さ（秒）と強さ。
@export_range(0.2, 1.2, 0.01) var wave_time: float = 0.75
@export_range(0.0, 1.0, 0.01) var wave_power: float = 0.90
## 暗闇で魔法陣が描かれ始めるまでの間（秒）。描き終わりは、解放の 0.2 秒前で必ず止まる。
@export_range(0.0, 0.5, 0.01) var circle_wait: float = 0.10
## 光柱の強さ、太さ（画面の高さ = 1）、祝福の間に残る割合（虹 7 だけの段階。RUSH へ続くときは残さない）。
@export_range(0.0, 1.0, 0.01) var pillar_power: float = 1.0
## 魔法陣の大きさ。リールの後ろに描くので、リールの外まではみ出す大きさにする。
@export_range(0.5, 2.0, 0.01) var circle_scale: float = 1.25
@export_range(0.05, 0.8, 0.01) var pillar_width: float = 0.60
@export_range(0.0, 1.0, 0.01) var pillar_stay: float = 0.30
