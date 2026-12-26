class_name CelebrationConfig
extends Resource
## 祝福演出（docs/CELEBRATION.md）の見た目の調整値。結果には効かない。時刻と音は assets/audio/celebration/score.json。

## 段階ごとの見た目。1 段階 = 1 色を守り、虹色は虹 7 と最上位 RUSH だけに使う（格の違いが一目で分かるように。D-057）。
## color / color2: 光の色（sRGB）。wave: 衝撃波の色。tint / tint_amount: 解放のあと画面全体をその色へ染める度合い
## words: 立体の題字 [[文字, 何番目の着地で出るか, 大きさ（省くと 1）], …]。word_size: 大きさ。word_drop: 下げる量（神の顔を隠さないためなど）。word_gap: 1 行目だけ上げる量
## burst: 解放の瞬間から、題字・粒・輪が液晶を飛び出してリールの手前まで来る（通常当たりと BAR は液晶の中のまま）。
## word_motion: 出方（slam 手前から叩きつけ / drop 上から落ちる / sides 左右から突っ込む / far 遠くから近づく / descend 巨大なまま降りてくる）
## gather / shards / ribbons / rain: 粒の量（0〜1）。rain_speed: 降る速さ（負なら下から舞い上がる）。crack: 画面のひび割れ。shatter: 解放で「元の世界」が割れて飛び散る
## sky: 空の置き換え（0 なし / 1 天の門 / 2 神降臨 / 3 回る光芒 / 4 炎。3 と 4 は祝福の間だけ）。sky_cold: 天の門を冷たい色へ寄せる度合い
## dolly: 蓄積でカメラが寄る割合。pull: 解放で引く割合。shake: 揺れ。flash: 閃光。dim: 静止の間の暗さ（画面が消えない段階だけ）
## rainbow: 光と題字の虹色の度合い。grain_rainbow / sky_rainbow: 粒と空だけ別の値にするとき。sky_void: 空の外側を闇へ沈める度合い。prism: 画面の縁の光と輪の強さ。fountain: 噴き上がるコインの量。veil: 祝福の間の周りの暗さ
## omen: 暗闇に現れる予兆（0 小さな光 / 1 扉の隙間 / 2 神の眼）。hide_enemy: 解放から余韻まで敵を光に溶かす
@export var looks: Dictionary = {
	# 通常: 金の光が一瞬だけ
	&"normal": {"burst": false, "color": Color(1.0, 0.80, 0.36), "color2": Color(1.0, 0.96, 0.80), "wave": Color(1.0, 0.85, 0.5), "words": []},
	# BAR（紺の三角）: 青い鋼。短く、重く、1 発で終わる
	&"bar": {"burst": false, "color": Color(0.36, 0.62, 1.0), "color2": Color(0.88, 0.95, 1.0), "wave": Color(0.45, 0.70, 1.0), "tint": Color(0.40, 0.62, 1.0), "tint_amount": 0.55,
		"words": [["紺の三角", 0, 0.80]], "word_motion": &"drop", "word_drop": 0.25,
		"gather": 0.4, "shards": 0.55, "dolly": 0.06, "pull": 0.04, "shake": 0.8, "flash": 0.35, "rays": 0.25, "wave_size": 0.7, "prism": 0.25, "dim": 0.75},
	# 赤 7: 炎。灯りが落ち、火の粉が舞い上がる
	&"seven": {"color": Color(1.0, 0.20, 0.10), "color2": Color(1.0, 0.72, 0.30), "wave": Color(1.0, 0.30, 0.15), "tint": Color(1.0, 0.24, 0.12), "tint_amount": 0.55,
		"words": [["紅の環", 0]], "word_motion": &"slam", "word_size": 1.05, "word_drop": 0.21,
		"gather": 0.8, "shards": 0.7, "ribbons": 0.7, "rain": 0.9, "rain_speed": -1.3, "crack": 0.35, "sky": 4,
		"dolly": 0.12, "pull": 0.08, "shake": 0.95, "flash": 0.60, "rays": 0.6, "wave_size": 1.1, "prism": 0.45, "dim": 0.97},
	# 虹 7: 虹の洪水
	&"rainbow": {"color": Color(1.0, 0.80, 0.42), "color2": Color(1.0, 0.98, 0.92), "wave": Color(0.62, 1.0, 0.95),
		"words": [["虹の環", 0, 0.80], ["RAINBOW JACKPOT", 2, 0.92]], "word_motion": &"slam", "word_drop": 0.05, "word_gap": -0.03,
		"gather": 1.0, "shards": 0.9, "ribbons": 1.0, "rain": 0.9, "crack": 0.45, "sky": 3,
		"dolly": 0.15, "pull": 0.11, "shake": 1.0, "flash": 0.85, "rays": 1.0, "wave_size": 1.3, "rainbow": 1.0, "prism": 1.0, "fountain": 1.0, "veil": 0.30},
	# RUSH 突入: 黄金一色。左右から文字が突っ込み、コインが噴き上がる
	&"rush": {"color": Color(1.0, 0.70, 0.16), "color2": Color(1.0, 0.95, 0.70), "wave": Color(1.0, 0.82, 0.35), "tint": Color(1.0, 0.72, 0.22), "tint_amount": 0.50,
		"words": [["JACKPOT", 0, 0.62], ["RUSH", 1, 0.98]], "word_motion": &"sides", "word_gap": 0.06,
		"gather": 1.0, "shards": 1.0, "ribbons": 0.8, "rain": 0.6, "crack": 0.5, "sky": 3,
		"dolly": 0.16, "pull": 0.11, "shake": 1.0, "flash": 0.80, "rays": 0.8, "wave_size": 1.3, "prism": 0.55, "fountain": 1.0, "veil": 0.15},
	# 上位 RUSH: 青白い静けさ。暗闇に扉の隙間が開き、世界が割れて門が開く
	&"upper": {"color": Color(0.35, 0.95, 0.98), "color2": Color(0.94, 1.0, 1.0), "wave": Color(0.55, 1.0, 1.0), "tint": Color(0.60, 0.96, 1.0), "tint_amount": 0.45,
		"words": [["HEAVEN'S", 0, 0.72], ["GATE", 1, 0.95]], "word_motion": &"far", "word_gap": 0.05,
		"gather": 0.8, "shards": 1.0, "ribbons": 0.5, "rain": 0.8, "rain_speed": 0.35, "crack": 1.0, "shatter": true, "sky": 1, "sky_cold": 0.85,
		"dolly": 0.18, "pull": 0.15, "shake": 1.15, "flash": 0.90, "rays": 0.7, "wave_size": 1.6, "prism": 0.40, "omen": 1},
	# 最上位 RUSH: 長い闇に神の眼が開き、黒い宇宙に神と虹が現れる
	&"top": {"color": Color(1.0, 0.86, 0.50), "color2": Color(1.0, 1.0, 0.96), "wave": Color(1.0, 0.95, 0.80),
		"words": [["GOD'S", 0, 0.70], ["DOMAIN", 1, 0.90]], "word_motion": &"descend", "word_gap": 0.05,
		"gather": 1.0, "shards": 1.0, "ribbons": 1.0, "rain": 1.0, "crack": 1.0, "shatter": true, "sky": 2,
		"dolly": 0.20, "pull": 0.16, "shake": 1.3, "flash": 1.0, "rays": 1.0, "wave_size": 1.9, "rainbow": 0.75, "grain_rainbow": 0.25, "sky_rainbow": 0.30, "sky_void": 1.0, "prism": 0.15, "fountain": 1.0, "veil": 0.60, "omen": 2, "hide_enemy": true},
}
## 光の集まる点（ワールド）。リールの中心の手前。
@export var focus: Vector3 = Vector3(0.0, 1.62, 1.05)
## 古代文字の並び（筐体の前面の左右の柱と、梁の上）。x の半幅、柱の下端と上端、梁の高さ、手前への距離。
@export var glyph_side_x: float = 1.08
@export var glyph_low: float = 1.10
@export var glyph_high: float = 1.84
@export var glyph_top: float = 2.12
@export var glyph_z: float = 1.16
@export var glyph_size: float = 0.21
## 題字の 1 行目・2 行目の高さと、手前への距離。
@export var word_y: PackedFloat32Array = PackedFloat32Array([2.90, 2.50])
@export var word_z: float = 1.55
## 粒の数（品質 高のとき。中は 65%、低は 30%）
@export var gather_count: int = 320
@export var shard_count: int = 260
@export var ribbon_count: int = 110
@export var rain_count: int = 2400
@export var coin_count: int = 1500


func look(tier: StringName) -> Dictionary:
	# 書いていない項目は「なし」
	var out := {"tint": Color.WHITE, "tint_amount": 0.0, "word_motion": &"slam", "word_size": 1.0, "word_drop": 0.0, "word_gap": 0.0,
		"gather": 0.0, "shards": 0.0, "ribbons": 0.0, "rain": 0.0, "rain_speed": 1.0, "crack": 0.0, "shatter": false, "sky": 0, "sky_cold": 0.0, "sky_void": 0.0,
		"dolly": 0.0, "pull": 0.0, "shake": 0.0, "flash": 0.0, "rays": 0.0, "wave_size": 0.0, "dim": 0.9,
		"rainbow": 0.0, "prism": 0.0, "fountain": 0.0, "veil": 0.0, "omen": 0, "hide_enemy": false, "burst": true}
	out.merge(looks.get(tier, looks[&"normal"]), true)
	out.merge({"grain_rainbow": out.rainbow, "sky_rainbow": out.rainbow})
	return out
