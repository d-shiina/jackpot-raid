class_name ReelFxConfig
extends Resource
## リールの見た目・手触り（演出側）の調整値。ゲーム結果には一切影響しない。

@export_group("形状")
## 円筒の湾曲の強さ。0 で平面。値は見えている範囲の半角（ラジアン）。
@export_range(0.0, 1.2, 0.01) var curvature: float = 0.62
## 窓に見えるコマ数（3 より少し大きくすると上下のコマが覗く）。
@export_range(3.0, 4.0, 0.01) var visible_rows: float = 3.24
## 絵柄の表示倍率（コマの高さに対する比）。
@export_range(0.5, 1.5, 0.01) var symbol_scale: float = 1.08
## 絵柄の横の引き伸ばし。コマは横長なので、少し横へ広げて余白を減らす。1 で元の比率。
@export_range(1.0, 1.5, 0.01) var symbol_wide: float = 1.18

@export_group("石板")
## 石板が連結した魔導装置の見た目（D-060 まで）にする。偽なら、なめらかな帯の円筒。
@export var stone_slabs: bool = false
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
## 円筒の丸みの暗さ（中段は変わらず、上下へゆるく）。
@export_range(0.0, 0.6, 0.01) var drum_round: float = 0.07
## 窓の上下の端（見切れる半コマ）の落ち込み。
@export_range(0.0, 1.0, 0.01) var drum_edge: float = 0.08
## 左右の端の接触影。
@export_range(0.0, 0.33, 0.01) var side_shadow: float = 0.18
## コマの境目の細い線の濃さ（光らせない）。
@export_range(0.0, 0.4, 0.01) var cell_line: float = 0.07
## 帯の紙の質感（むら・繊維）の量。0 で均一。
@export_range(0.0, 1.0, 0.01) var paper_texture: float = 0.0
@export_range(0.0, 2.0, 0.01) var backlight_strength: float = 0.80
## 帯と絵柄の明るさは、奥の暗い遺跡の映像から浮かないところまで抑える。
@export_range(0.5, 1.2, 0.01) var symbol_light: float = 0.92
@export var paper_color: Color = Color(0.925, 0.885, 0.775)
@export var backlight_color: Color = Color(1.0, 0.985, 0.94)

@export_group("帯の素材")
## 帯の素材。見た目だけで、絵柄の画像・配列・判定は同じ（shaders/reel_surface.gdshaderinc）。
enum Surface { PLAIN, STONE, CLOTH, GLASS, TILE, BLOCK, SLAB, WIND }
const SURFACE_NAMES: Array[String] = ["無地", "石", "古布", "硝子", "陶板", "生成りの石", "深緑の石板", "風彫りの石"]
@export var surface: Surface = Surface.WIND
## 素材ごとの帯の色（無地は paper_color）。
@export var surface_colors: Array[Color] = [Color(0.79, 0.75, 0.66), Color(0.69, 0.71, 0.66), Color(0.76, 0.68, 0.53), Color(0.075, 0.150, 0.160), Color(0.80, 0.75, 0.63), Color(0.77, 0.73, 0.62), Color(0.72, 0.68, 0.58), Color(0.60, 0.595, 0.515)]
## 素材ごとの x: 筆むらの強さ、y: 絵柄にも乗せる割合、z: 円筒の丸み、w: 祭壇の青緑の照り返し。
@export var surface_levels: Array[Vector4] = [Vector4.ZERO, Vector4(1.0, 0.55, 0.30, 0.16), Vector4(0.9, 0.55, 0.30, 0.10), Vector4(0.25, 0.0, 0.30, 0.30), Vector4(0.8, 0.0, 0.32, 0.12), Vector4(1.0, 0.0, 0.30, 0.20), Vector4(1.0, 0.0, 0.26, 0.24), Vector4(1.0, 0.0, 0.30, 0.20)]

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
## PERFECT で止まったコマの光の長さ（秒）。
@export_range(0.1, 1.5, 0.01) var snap_time: float = 0.55
