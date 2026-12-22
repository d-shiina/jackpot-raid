class_name WinLineConfig
extends Resource
## 役が揃ったときのライン演出の見た目の値（data/win_line.tres）。結果には関わらない。

@export_group("時間（秒）")
## 光がラインを左から右へ走り抜ける時間。
@export_range(0.05, 1.0, 0.01) var sweep_time: float = 0.24
## 複数ラインのとき、次のラインが走り出すまでの間隔。
@export_range(0.05, 1.0, 0.01) var line_step: float = 0.17
## コマが点火して光りきるまでの時間。
@export_range(0.05, 1.0, 0.01) var ignite_time: float = 0.20
## 全ラインが強く光ってから、薄れ始めるまでと、薄れる時間。揃ったコマは次のレバーまで光ったまま。
@export_range(0.0, 5.0, 0.05) var hold_time: float = 1.3
@export_range(0.05, 2.0, 0.05) var fade_time: float = 0.5

@export_group("ライン")
## 光の帯の半分の幅（m）。芯はこの 1 割ほど、残りはより合わさる糸と周りの光。
@export_range(0.01, 0.12, 0.001) var half_width: float = 0.050
## 絵柄の上を通るときの濃さ（絵柄を隠さないように薄くする）。
@export_range(0.0, 1.0, 0.01) var over_symbol: float = 0.22
## 2 本以上が同時に揃ったとき、1 本増えるごとに足す強さ。
@export_range(0.0, 1.0, 0.01) var multi_gain: float = 0.15

@export_group("揃ったコマ")
## 背景を暗く落とす量、放射する光、点火の閃光の強さ（閃光は点滅軽減の設定で切れる）。
@export_range(0.0, 1.0, 0.01) var cell_darken: float = 0.96
@export_range(0.0, 1.5, 0.01) var ray_strength: float = 0.60
@export_range(0.0, 1.5, 0.01) var ignite_flash: float = 0.80
## 揃わなかったコマを暗くする量。
@export_range(0.0, 1.0, 0.01) var other_dim: float = 0.55
## 絵柄ごとの光の色。
@export var colors: Dictionary[StringName, Color] = {
	&"sword": Color(0.30, 1.0, 0.55), &"shield": Color(0.35, 0.62, 1.0), &"heart": Color(1.0, 0.38, 0.52),
	&"bolt": Color(1.0, 0.78, 0.20), &"skull": Color(0.72, 0.42, 1.0), &"gem": Color(0.25, 0.98, 0.90),
	&"seven": Color(1.0, 0.32, 0.18), &"rainbow_seven": Color(1.0, 0.45, 0.95), &"bar": Color(1.0, 0.62, 0.22),
	&"wild": Color(1.0, 0.80, 0.42),
}
@export var default_color: Color = Color(0.30, 1.0, 0.85)


func color_of(symbol: StringName) -> Color:
	return colors.get(symbol, default_color)
