class_name SymbolMarkingConfig
extends Resource
## 絵柄マーキングの見た目の調整値（data/symbol_marking.tres、docs/SYMBOL_MARKING.md）。ゲーム結果には一切影響しない。
## 長さの単位はコマの高さに対する比。

@export_group("指定した絵柄")
## 枠と輪郭の色と明るさ。1.0 を大きく超えると画面のグロー（しきい値 1.25）に掛かるので上げすぎない。
@export var outline_color: Color = Color(1.0, 0.76, 0.22)
@export_range(0.0, 1.5, 0.01) var glow_strength: float = 1.0
## コマを囲む発光枠の太さと、コマの端から枠までの隙間。
@export_range(0.0, 0.12, 0.001) var frame_width: float = 0.065
@export_range(0.0, 0.10, 0.001) var frame_gap: float = 0.016
## 枠の内側へ広がる光の強さ（外側へは出さない）。
@export_range(0.0, 1.0, 0.01) var frame_glow: float = 0.40
## コマの背景の色と、染める量。
@export var background_color: Color = Color(1.0, 0.80, 0.36)
@export_range(0.0, 1.0, 0.01) var background_tint: float = 0.85
## 絵柄の輪郭の太さ。
@export_range(0.0, 0.12, 0.001) var outline_width: float = 0.022
## 輪郭と枠のきわの締め色（明るい石板の上でも金色が沈まないようにする）と、その太さ。
@export var ink_color: Color = Color(0.30, 0.17, 0.04)
@export_range(0.0, 0.05, 0.001) var ink_width: float = 0.016
## 絵柄そのものの明るさ（1 = 通常）。
@export_range(1.0, 1.6, 0.01) var symbol_brightness: float = 1.12
## 左右のくさび（色に頼らない目印。コマの中心の高さを指す）の濃さ。0 で無し。
@export_range(0.0, 1.0, 0.01) var corner_strength: float = 1.0

@export_group("指定していない絵柄（回転中だけ）")
@export_range(0.3, 1.0, 0.01) var other_brightness: float = 0.72
@export_range(0.0, 1.0, 0.01) var other_saturation: float = 0.60

@export_group("動き")
## 停止中の呼吸（明滅）の周期（秒）と深さ。回転中は動かさない。点滅軽減の設定が入っていると止まる。
@export_range(1.0, 8.0, 0.1) var breath_period: float = 3.2
@export_range(0.0, 0.5, 0.01) var breath_depth: float = 0.18
## 指定・解除のときに強調が現れる時間（秒）。
@export_range(0.0, 1.0, 0.01) var fade_time: float = 0.16
## 回転中、指定した絵柄に掛けるモーションブラーの割合（1 = ほかの絵柄と同じ、0 = 掛けない）。
@export_range(0.0, 1.0, 0.01) var spin_blur: float = 0.0

@export_group("絵柄の一覧（UI）")
@export_range(1.0, 1.4, 0.01) var icon_selected_scale: float = 1.15
@export_range(1.0, 1.4, 0.01) var icon_hover_scale: float = 1.08
@export_range(0, 40) var spark_count: int = 14
