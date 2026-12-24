class_name ResonanceFxConfig
extends Resource
## 共鳴・複合役の演出の見た目と時間（data/resonance_fx.tres）。結果には関わらない。

@export_group("共鳴（リールが止まった瞬間）")
## 上下の光が中央で出会うまで。
@export_range(0.05, 0.6, 0.01) var converge_time: float = 0.20
## 光の柱が落ち着くまで。落ち着いたあとは、縁の細い光だけがレバーまで残る。
@export_range(0.2, 2.0, 0.05) var pillar_time: float = 0.75
@export_range(0.0, 1.0, 0.01) var rest_level: float = 0.34
## 「共鳴」の文字が出ている時間。
@export_range(0.2, 2.0, 0.05) var label_time: float = 0.70
## まだ回っているリールがある間の、柱の明るさと音量（ほかのリールの目押しを邪魔しないため）。
@export_range(0.0, 1.0, 0.01) var spinning_level: float = 0.72
@export_range(-24.0, 0.0, 0.5) var spinning_db: float = -5.0
## 停止結晶の外周の光が残る時間。
@export_range(0.2, 2.0, 0.05) var ring_time: float = 0.60

@export_group("複合役（全リール停止後）")
## 魔法陣が描かれ始めるまで（ラインの光が走り終わるのを待つ）と、描き切るまで。
@export_range(0.0, 1.0, 0.01) var sigil_delay: float = 0.20
@export_range(0.05, 1.0, 0.01) var sigil_draw_time: float = 0.26
## 倍率の数え上げ。
@export_range(0.05, 1.5, 0.05) var count_time: float = 0.35
## 次のレバーまで待たせる長さ。並びは DOUBLE・TRIPLE・T・CROSS・X・（FULL BOARD の報酬の表示）。
@export var lead: Dictionary[StringName, float] = {
	&"double": 0.55, &"triple": 0.75, &"t": 0.90, &"cross": 1.10, &"x": 1.25, &"full_board": 1.40,
}
## 魔法陣の派手さ（光の強さ・画面の揺れ・粒の量に掛かる）。
@export var power: Dictionary[StringName, float] = {
	&"double": 0.55, &"triple": 0.75, &"t": 0.95, &"cross": 1.10, &"x": 1.25, &"full_board": 1.5,
}

@export_group("FULL BOARD（秒）")
## 暗転、完全な静寂、十字と X の魔法陣（GRAND CROSS）、カットイン。このあと爆発して結果を見せる。
@export var full_dark: float = 0.35
@export var full_hush: float = 0.45
@export var full_cross: float = 1.00
@export var full_cut_in: float = 1.10
@export var full_fade: float = 1.10
## 同じ戦闘の 2 回目からと、「長い演出を短くする」設定のときの長さ（静寂は縮めない）。
@export_range(0.1, 1.0, 0.05) var full_short_scale: float = 0.45

@export_group("色")
@export var gold: Color = Color(1.0, 0.80, 0.32)
