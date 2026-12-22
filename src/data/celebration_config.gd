class_name CelebrationConfig
extends Resource
## 祝福演出（docs/CELEBRATION.md）の見た目の調整値。結果には効かない。時刻と音は assets/audio/celebration/score.json。

## 段階ごとの見た目。
## color / color2: 光の色（sRGB）。wave: 衝撃波の色。words: 立体の題字 [[文字, 何番目の着地で出るか], …]
## gather / shards / ribbons / rain: 粒の量（0〜1）。crack: 画面のひび割れ。shatter: 解放で「元の世界」が割れて飛び散る
## sky: 空の置き換え（0 なし / 1 天の門 / 2 神降臨 / 3 回る虹の光芒、祝福の間だけ）。dolly: 蓄積でカメラが寄る割合。pull: 解放で引く割合。shake: 揺れ。flash: 閃光
## rainbow: 粒・光・題字の虹色の度合い。prism: 画面の縁の虹・虹の輪・虹の空の強さ。fountain: 噴き上がるコインの量。hide_enemy: 解放から余韻まで敵を光に溶かす。word_drop: 題字を下げる量（神の顔を隠さないため）
@export var looks: Dictionary = {
	&"normal": {"color": Color(1.0, 0.80, 0.36), "color2": Color(1.0, 0.96, 0.80), "wave": Color(1.0, 0.85, 0.5), "words": [],
		"gather": 0.0, "shards": 0.0, "ribbons": 0.0, "rain": 0.0, "crack": 0.0, "shatter": false, "sky": 0,
		"dolly": 0.0, "pull": 0.0, "shake": 0.0, "flash": 0.10, "rays": 0.0, "wave_size": 0.0, "rainbow": 0.0, "prism": 0.0, "fountain": 0.0, "hide_enemy": false},
	&"bar": {"color": Color(1.0, 0.58, 0.20), "color2": Color(1.0, 0.86, 0.60), "wave": Color(1.0, 0.62, 0.28), "words": [["BAR", 0], ["BONUS", 1]],
		"gather": 0.55, "shards": 0.6, "ribbons": 0.35, "rain": 0.45, "crack": 0.25, "shatter": false, "sky": 0,
		"dolly": 0.10, "pull": 0.07, "shake": 1.15, "flash": 0.55, "rays": 0.45, "wave_size": 0.8, "rainbow": 0.35, "prism": 0.35, "fountain": 0.5, "hide_enemy": false},
	&"seven": {"color": Color(1.0, 0.74, 0.25), "color2": Color(1.0, 0.96, 0.80), "wave": Color(1.0, 0.42, 0.30), "words": [["777", 0], ["JACKPOT!!", 1]],
		"gather": 0.8, "shards": 0.8, "ribbons": 0.8, "rain": 0.7, "crack": 0.45, "shatter": false, "sky": 3,
		"dolly": 0.14, "pull": 0.10, "shake": 0.95, "flash": 0.80, "rays": 0.8, "wave_size": 1.25, "rainbow": 0.75, "prism": 0.75, "fountain": 0.8, "hide_enemy": false},
	&"rainbow": {"color": Color(1.0, 0.80, 0.42), "color2": Color(1.0, 0.98, 0.92), "wave": Color(0.62, 1.0, 0.95), "words": [["777", 0], ["RAINBOW JACKPOT", 2]],
		"gather": 1.0, "shards": 0.9, "ribbons": 1.0, "rain": 0.9, "crack": 0.55, "shatter": false, "sky": 3,
		"dolly": 0.15, "pull": 0.11, "shake": 1.0, "flash": 0.85, "rays": 1.0, "wave_size": 1.25, "rainbow": 1.0, "prism": 1.0, "fountain": 1.0, "hide_enemy": false},
	&"rush": {"color": Color(1.0, 0.74, 0.25), "color2": Color(1.0, 0.96, 0.80), "wave": Color(0.70, 1.0, 0.92), "words": [["JACKPOT", 0], ["RUSH", 1]],
		"gather": 1.0, "shards": 1.0, "ribbons": 0.9, "rain": 0.85, "crack": 0.6, "shatter": false, "sky": 3,
		"dolly": 0.16, "pull": 0.11, "shake": 1.0, "flash": 0.85, "rays": 0.9, "wave_size": 1.35, "rainbow": 0.9, "prism": 0.9, "fountain": 1.0, "hide_enemy": false},
	&"upper": {"color": Color(0.98, 0.86, 0.52), "color2": Color(0.92, 1.0, 0.98), "wave": Color(0.62, 1.0, 0.96), "words": [["HEAVEN'S", 0], ["GATE", 1]],
		"gather": 1.0, "shards": 1.0, "ribbons": 0.9, "rain": 0.9, "crack": 1.0, "shatter": true, "sky": 1,
		"dolly": 0.18, "pull": 0.13, "shake": 1.15, "flash": 0.9, "rays": 0.9, "wave_size": 1.6, "rainbow": 0.7, "prism": 0.75, "fountain": 1.0, "hide_enemy": false},
	&"top": {"color": Color(1.0, 0.86, 0.50), "color2": Color(1.0, 1.0, 0.96), "wave": Color(1.0, 0.95, 0.80), "words": [["GOD'S", 0], ["DOMAIN", 1]],
		"gather": 1.0, "shards": 1.0, "ribbons": 1.0, "rain": 1.0, "crack": 1.0, "shatter": true, "sky": 2,
		"dolly": 0.20, "pull": 0.16, "shake": 1.3, "flash": 1.0, "rays": 1.0, "wave_size": 1.9, "rainbow": 1.0, "prism": 0.85, "fountain": 1.0, "hide_enemy": true, "word_drop": 0.62},
}
## 光の集まる点（ワールド）。リールの中心の手前。
@export var focus: Vector3 = Vector3(0.0, 1.62, 1.05)
## 古代文字の並び（筐体の前面の左右の柱と、梁の上）。x の半幅、柱の下端と上端、梁の高さ、手前への距離。
@export var glyph_side_x: float = 1.08
@export var glyph_low: float = 1.10
@export var glyph_high: float = 1.84
@export var glyph_top: float = 1.99
@export var glyph_z: float = 1.16
@export var glyph_size: float = 0.21
## 題字の 1 行目・2 行目の高さと、手前への距離。
@export var word_y: PackedFloat32Array = PackedFloat32Array([2.60, 2.19])
@export var word_z: float = 1.55
## 粒の数（品質 高のとき。中は 65%、低は 30%）
@export var gather_count: int = 320
@export var shard_count: int = 260
@export var ribbon_count: int = 110
@export var rain_count: int = 2400
@export var coin_count: int = 1500


func look(tier: StringName) -> Dictionary:
	return looks.get(tier, looks[&"normal"])
