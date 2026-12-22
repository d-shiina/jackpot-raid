class_name AimGuideConfig
extends Resource
## 目押しガイド（判定ラインの照準）の見た目の値。結果には関わらない。
## 明るくする帯の範囲だけは、ここではなく GameRules の判定幅から計算する（見た目と判定をずらさないため）。

## 判定ライン（中段の中心）の細い金の線。
@export var line_color: Color = Color(1.0, 0.82, 0.42, 0.42)
@export var line_half: float = 0.0016
## リールの左右の三角形の照準。マーキングの金の輪郭と見分けるため青緑にする。
@export var arrow_color: Color = Color(0.45, 0.80, 0.74, 0.42)
@export var arrow_edge_color: Color = Color(0.05, 0.16, 0.17, 0.35)
@export var arrow_size: float = 0.018
## PERFECT になる範囲（絵柄の中心がここにあるときに押す）の背景の明るさ。
@export var zone_color: Color = Color(0.80, 1.0, 0.95, 0.04)
## 範囲の上下の端に付ける目盛り。
@export var tick_color: Color = Color(0.35, 0.62, 0.57, 0.35)
@export var tick_length: float = 0.016
@export var tick_half: float = 0.0014
## リールの面からの浮き（m）。小さいほど斜めから見たときのずれが小さい。
@export var lift: float = 0.004
