class_name SymbolMarkingConfig
extends Resource
## 絵柄マーキングの見た目の調整値（data/symbol_marking.tres、docs/SYMBOL_MARKING.md）。ゲーム結果には一切影響しない。
## 長さの単位はコマの高さに対する比。

@export_group("指定した絵柄")
## 輪郭の色と明るさ。1.0 を大きく超えると画面のグロー（しきい値 1.25）に掛かるので上げすぎない。
@export var outline_color: Color = Color(1.0, 0.76, 0.22)
@export_range(0.0, 1.5, 0.01) var glow_strength: float = 1.0
## 輪郭の太さ。
@export_range(0.0, 0.12, 0.001) var outline_width: float = 0.030
## 輪郭の外側の締め色（明るい石板の上でも金の輪郭が沈まないようにする）と、その太さ。
@export var ink_color: Color = Color(0.30, 0.17, 0.04)
@export_range(0.0, 0.05, 0.001) var ink_width: float = 0.010
## 輪郭の外を囲む、途切れた細い線（魔力の縁取り）。輪郭からの距離・太さ・濃さ。
@export_range(0.0, 0.15, 0.001) var rim_gap: float = 0.036
@export_range(0.0, 0.03, 0.001) var rim_width: float = 0.006
@export_range(0.0, 1.0, 0.01) var rim_strength: float = 0.75
## 輪郭の周りの石板を金色に染める量。
@export_range(0.0, 1.0, 0.01) var halo_strength: float = 0.45
## 絵柄そのものの明るさ（1 = 通常）。
@export_range(1.0, 1.6, 0.01) var symbol_brightness: float = 1.12
## 四隅の飾り（色に頼らない目印）の濃さ。0 で無し。
@export_range(0.0, 1.0, 0.01) var corner_strength: float = 1.0

@export_group("指定していない絵柄")
@export_range(0.3, 1.0, 0.01) var other_brightness: float = 0.80
@export_range(0.0, 1.0, 0.01) var other_saturation: float = 0.85

@export_group("動き")
## 停止中の呼吸（明滅）の周期（秒）と深さ。回転中は動かさない。点滅軽減の設定が入っていると止まる。
@export_range(1.0, 8.0, 0.1) var breath_period: float = 3.2
@export_range(0.0, 0.5, 0.01) var breath_depth: float = 0.18
## 指定・解除のときに強調が現れる時間（秒）。
@export_range(0.0, 1.0, 0.01) var fade_time: float = 0.16
## 回転中、指定した絵柄に掛けるモーションブラーの割合（1 = ほかの絵柄と同じ）。光が帯状に伸びるのを防ぐ。
@export_range(0.0, 1.0, 0.01) var spin_blur: float = 0.35

@export_group("絵柄の一覧（UI）")
@export_range(1.0, 1.4, 0.01) var icon_selected_scale: float = 1.15
@export_range(1.0, 1.4, 0.01) var icon_hover_scale: float = 1.08
@export_range(0, 40) var spark_count: int = 14
