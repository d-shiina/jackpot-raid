class_name ReelFxConfig
extends Resource
## リールの見た目・手触り（演出側）の調整値。ゲーム結果には一切影響しない。

@export_group("形状")
## 円筒の湾曲の強さ。0 で平面。値は見えている範囲の半角（ラジアン）。
@export_range(0.0, 1.2, 0.01) var curvature: float = 0.62
## 窓に見えるコマ数（3 より少し大きくすると上下のコマが覗く）。
@export_range(3.0, 4.0, 0.01) var visible_rows: float = 3.24
## 絵柄の表示倍率（コマの高さに対する比）。
@export_range(0.5, 1.2, 0.01) var symbol_scale: float = 0.95

@export_group("陰影・バックライト")
@export_range(0.0, 1.0, 0.01) var edge_shadow: float = 0.85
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
