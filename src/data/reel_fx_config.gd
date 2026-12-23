class_name ReelFxConfig
extends Resource
## リールの見た目・手触り（演出側）の調整値。ゲーム結果には一切影響しない。

@export_group("形状")
## 円筒の湾曲の強さ。0 で平面。値は見えている範囲の半角（ラジアン）。
@export_range(0.0, 1.2, 0.01) var curvature: float = 0.62
## 窓に見えるコマ数（3 より少し大きくすると上下のコマが覗く）。
@export_range(3.0, 4.0, 0.01) var visible_rows: float = 3.24
## 絵柄の表示倍率（コマの高さに対する比）。
@export_range(0.5, 1.5, 0.01) var symbol_scale: float = 1.24

@export_group("石板")
## 石板が連結した魔導装置の見た目にする。偽なら以前の紙の帯（なめらかな円筒）。
@export var stone_slabs: bool = true
## 石板どうしの隙間（コマの高さに対する比）。seam_color の薄い影が見える。
@export_range(0.0, 0.2, 0.005) var slab_gap: float = 0.05
## 石板の角の面取りの幅（コマの高さに対する比）と深さ（メートル）。
@export_range(0.0, 0.2, 0.005) var slab_bevel: float = 0.06
@export_range(0.0, 0.05, 0.001) var slab_bevel_depth: float = 0.010
## 石板の厚み（メートル）。
@export_range(0.0, 0.1, 0.001) var slab_thickness: float = 0.030
## 左右の真鍮の縁の幅（メートル）。
@export_range(0.0, 0.08, 0.001) var rim_width: float = 0.015
## 石の色（絵柄が読みやすい明るい石灰岩）と、真鍮の色。
@export var stone_color: Color = Color(0.87, 0.85, 0.79)
@export var brass_color: Color = Color(0.40, 0.32, 0.19)
## 石板どうしの境目の色（薄い影）。明るい色や金色にすると、マーキングの枠と紛れる。
@export var seam_color: Color = Color(0.46, 0.43, 0.38)
## 刻印の彫りの深さ（影とハイライトの強さ）。
@export_range(0.0, 1.0, 0.01) var engrave: float = 0.45
## 停止時に石板が奥へ沈む量（メートル）。
@export_range(0.0, 0.05, 0.001) var stop_sink: float = 0.012

@export_group("陰影・バックライト")
## 窓の下の端の暗さ。
@export_range(0.0, 1.0, 0.01) var edge_shadow: float = 0.60
## 上段よりさらに上（これから来る絵柄の予告。有効ラインに入らない）の明るさ。刻印した絵柄は暗くしない。
@export_range(0.0, 1.0, 0.01) var preview_level: float = 0.62
@export_range(0.0, 2.0, 0.01) var backlight_strength: float = 1.0
@export var paper_color: Color = Color(0.93, 0.88, 0.76)
@export var backlight_color: Color = Color(1.0, 0.93, 0.78)

@export_group("モーションブラー")
## ブラーの強さ。0 で無効。1 で 1/60 秒ぶんの移動量を露光する。
@export_range(0.0, 2.0, 0.01) var blur_strength: float = 0.45

@export_group("始動")
## レバーオン直後に一瞬逆方向へ沈む量（コマ）。
@export_range(0.0, 0.5, 0.01) var kick_back: float = 0.10
@export_range(0.02, 0.5, 0.01) var kick_time: float = 0.11

@export_group("停止")
## 停止時に行き過ぎる量（コマ）。
@export_range(0.0, 0.4, 0.005) var bounce_amplitude: float = 0.085
## バウンドの周波数（Hz）。
@export_range(4.0, 40.0, 0.5) var bounce_frequency: float = 15.0
## バウンドの減衰の速さ。
@export_range(4.0, 60.0, 0.5) var bounce_decay: float = 20.0
## 停止時のリール枠の微細な振動（ピクセル）。
@export_range(0.0, 12.0, 0.1) var stop_shake_px: float = 2.4
@export_range(0.02, 0.6, 0.01) var stop_shake_time: float = 0.16
