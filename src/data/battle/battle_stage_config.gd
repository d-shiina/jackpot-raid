class_name BattleStageConfig
extends Resource
## 3D 戦場の並び・カメラの構図・液晶の設定（見た目だけの調整値）。結果には影響しない。
## 位置はすべて戦場の中の座標（広場の中央が原点、敵側が -Z、味方側が +Z）。

@export_group("並び")
## 味方の立ち位置（先頭から。最大 4 人ぶん）。
@export var ally_positions: Array[Vector3] = [Vector3(-1.7, 0.0, 3.6), Vector3(-3.7, 0.0, 4.5), Vector3(1.7, 0.0, 2.9), Vector3(3.4, 0.0, 4.4)]
## 敵の立ち位置。敵の数 → 位置の並び。
@export var enemy_positions: Dictionary = {
	1: [Vector3(0.9, 0.35, -4.2)],
	2: [Vector3(-0.8, 0.35, -5.0), Vector3(4.6, 0.35, -1.9)],
	3: [Vector3(-3.6, 0.35, -4.8), Vector3(0.6, 0.35, -5.6), Vector3(4.9, 0.35, -2.0)],
}
## 敵の数ごとの大きさ（1 体・2 体・3 体）。
@export var crowd_scale: PackedFloat32Array = PackedFloat32Array([1.0, 0.86, 0.76])
## 中心にしている敵に合わせて動かす構図。
@export var enemy_shots: Array[StringName] = [&"IMPACT", &"ENEMY", &"ENEMY_LOW", &"SLASH_L", &"SLASH_LOW", &"SKY", &"HEAVY_LOW", &"FINISH", &"AIR", &"BEHIND", &"BOSS", &"BOSS_FACE"]
@export var ally_height: float = 1.75
@export var enemy_height: float = 4.6

@export_group("カメラ")
## 構図。{ pos, target, fov }。SLOT は筐体の画面の背景、WIDE は突入して最初に見える全体（背景の映像も突入の間に SLOT から WIDE へ動く）。
@export var shots: Dictionary = {
	# 筐体の画面の背景。主人公を左の手前に、敵をリールの右の空いた場所に大きく見せる。複数の敵がいるときは高めから見下ろし、ほかの敵をリールの上に並べる。
	# 画角と、映す範囲のずらしは、敵の大きさと数に合わせて BattleField3D.slot_shot が決める（fov は出発点）
	&"SLOT": {"pos": Vector3(1.7, 1.6, 6.9), "target": Vector3(1.7, 1.6, -4.0), "fov": 46.0},
	&"SLOT_CROWD": {"pos": Vector3(1.6, 4.3, 9.0), "target": Vector3(1.6, 2.6, -3.0), "fov": 48.0},
	&"WIDE": {"pos": Vector3(4.6, 3.1, 9.4), "target": Vector3(-0.1, 1.9, -1.6), "fov": 42.0},
	&"ALLY": {"pos": Vector3(-3.9, 1.9, 7.4), "target": Vector3(-0.2, 1.7, -1.8), "fov": 46.0},
	&"IMPACT": {"pos": Vector3(4.9, 2.2, 3.6), "target": Vector3(-0.1, 2.0, -3.2), "fov": 46.0},
	&"ENEMY": {"pos": Vector3(-2.9, 1.3, 3.0), "target": Vector3(0.7, 2.3, -4.2), "fov": 50.0},
	&"HIT": {"pos": Vector3(2.6, 2.0, 7.6), "target": Vector3(-1.4, 1.3, 2.4), "fov": 44.0},
	# 筐体の力を受け取る（背中ごしに見上げ、奥に敵）
	&"BESTOW": {"pos": Vector3(-3.1, 0.75, 6.5), "target": Vector3(-1.15, 1.55, 1.2), "fov": 46.0},
	# 攻撃ごとの構図（AttackPresentation から名前で選ぶ）
	&"SLASH_L": {"pos": Vector3(-4.4, 1.7, 1.8), "target": Vector3(0.5, 2.0, -3.4), "fov": 48.0},
	&"SLASH_LOW": {"pos": Vector3(2.6, 0.5, 2.2), "target": Vector3(0.4, 2.3, -3.6), "fov": 56.0},
	&"CAST": {"pos": Vector3(-0.2, 0.9, 0.6), "target": Vector3(-1.6, 1.15, 3.6), "fov": 44.0},
	&"SKY": {"pos": Vector3(-3.0, 8.2, 4.4), "target": Vector3(0.7, 1.2, -3.6), "fov": 48.0},
	&"HEAVY_LOW": {"pos": Vector3(-2.6, 0.45, 1.2), "target": Vector3(0.6, 2.5, -3.8), "fov": 58.0},
	# 必殺技（顔 → 横 → 背後 → 着弾）
	&"FACE": {"pos": Vector3(-0.98, 1.30, 2.26), "target": Vector3(-1.7, 1.30, 3.6), "fov": 34.0},
	&"SIDE": {"pos": Vector3(-4.5, 0.55, 2.3), "target": Vector3(-1.35, 0.95, 3.2), "fov": 40.0},
	&"BEHIND": {"pos": Vector3(-2.9, 1.25, 6.3), "target": Vector3(0.4, 2.1, -4.2), "fov": 46.0},
	&"FINISH": {"pos": Vector3(3.6, 0.7, 1.4), "target": Vector3(0.3, 2.3, -3.4), "fov": 58.0},
	# キャラクターの必殺技: 跳び上がりを見上げる / 空中の連続斬り / 詠唱を足元の陣ごと見せる / 空の陣を見上げる
	&"LEAP": {"pos": Vector3(-4.6, 0.6, 5.6), "target": Vector3(-0.8, 3.1, 0.6), "fov": 60.0},
	&"AIR": {"pos": Vector3(-3.9, 4.6, 2.2), "target": Vector3(0.6, 2.7, -3.6), "fov":  47.0},
	&"CHANT": {"pos": Vector3(0.0, 2.3, 0.9), "target": Vector3(-1.6, 0.95, 3.6), "fov": 50.0},
	&"METEOR": {"pos": Vector3(-3.4, 0.7, 6.2), "target": Vector3(1.6, 7.4, -5.4), "fov": 64.0},
	# 敵の大技は見上げる
	&"ENEMY_LOW": {"pos": Vector3(-1.4, 0.5, 1.6), "target": Vector3(0.9, 2.9, -4.2), "fov": 58.0},
	# ボスの登場は足元から見上げ、段階が変わる・部位が壊れるときは正面へ寄る
	&"BOSS": {"pos": Vector3(-0.7, 0.3, -0.2), "target": Vector3(0.9, 3.0, -4.2), "fov": 60.0},
	&"BOSS_FACE": {"pos": Vector3(3.3, 1.9, 2.4), "target": Vector3(0.75, 2.95, -4.2), "fov": 45.0},
	&"VICTORY": {"pos": Vector3(-3.0, 1.3, 0.2), "target": Vector3(-1.5, 1.05, 3.6), "fov": 40.0},
	# 協力: 全員の同時攻撃 / 全員が受ける / 全員の勝利
	&"PARTY": {"pos": Vector3(-0.9, 3.3, 10.6), "target": Vector3(0.1, 1.75, -2.4), "fov": 45.0},
	&"PARTY_HIT": {"pos": Vector3(0.5, 2.1, -1.0), "target": Vector3(-0.1, 0.95, 4.4), "fov": 52.0},
	&"PARTY_WIN": {"pos": Vector3(0.2, 1.5, -1.6), "target": Vector3(-0.2, 0.95, 4.2), "fov": 56.0},
	&"DEFEAT": {"pos": Vector3(3.4, 6.4, 10.5), "target": Vector3(-0.6, 0.6, 0.6), "fov": 46.0},
}

@export_group("光（薄暗い遺跡。青緑の弱い光に、灯火と結晶）")
## 筐体と戦場で共通の平行光（月明かり）と、影の側の照り返し。
@export var moon_color: Color = Color(0.62, 0.86, 0.96)
@export var moon_energy: float = 0.24
@export var fill_color: Color = Color(0.40, 0.62, 0.86)
@export var fill_energy: float = 0.14
@export var ambient_color: Color = Color(0.46, 0.64, 0.74)
@export var ambient_energy: float = 0.30
## 背景の絵に掛ける色（筐体の画面と戦場の空）。
@export var backdrop_tint: Color = Color(0.10, 0.17, 0.21)
@export var fog_color: Color = Color(0.030, 0.085, 0.105)
## 戦場だけの、影の側の明るさ（筐体の ambient_energy に掛ける割合）。低いほど光源の当たる所と影の差が開く。
@export_range(0.0, 1.0) var field_ambient: float = 0.6
## 戦場の奥の空気の色。
@export var haze_color: Color = Color(0.022, 0.070, 0.088)
## 天井の穴から、敵の後ろ上を通って広場へ落ちる月の光。敵の縁を光らせ、影を手前へ伸ばす。
@export var beam_color: Color = Color(0.74, 0.80, 1.0)
@export var beam_energy: float = 2.6
@export var beam_from: Vector3 = Vector3(6.0, 14.0, -12.5)
@export var beam_to: Vector3 = Vector3(-0.5, 0.0, -0.4)
@export var beam_angle: float = 23.0
## 月の光の筋（目に見える帯）。
@export var beam_shaft_color: Color = Color(0.60, 0.76, 0.95, 0.26)
## 大歯車の後ろから壁を照らす光（歯車を影絵にする）。
@export var gear_back_energy: float = 2.6
## 灯火の色と明るさ。位置は戦場の座標。
@export var lamp_color: Color = Color(1.0, 0.66, 0.34)
@export var lamp_energy: float = 3.0
@export var lamp_range: float = 6.2
@export var lamp_positions: Array[Vector3] = [Vector3(-4.3, 0.0, -5.6), Vector3(5.3, 0.0, -5.2), Vector3(-5.6, 0.0, 3.4), Vector3(7.4, 0.0, 4.6)]
## 結晶の照り返し。
@export var crystal_color: Color = Color(0.30, 0.95, 0.85)
@export var crystal_energy: float = 1.1
## 天井の穴から落ちる光の筋。
@export var shaft_color: Color = Color(0.42, 0.72, 0.84, 0.13)
## 筐体を手前から照らす灯り（リールと石の質感を沈ませない）。
@export var cabinet_lamp_energy: float = 0.75

@export_group("時間（秒）")
## 液晶へ飛び込むまで / 突き抜けたあと最初の構図に落ち着くまで。合計が突入の長さ。
@export var dive_time: float = 0.30
@export var emerge_time: float = 0.22
## 筐体の力が主人公へ渡る長さ（PowerTransfer）: 役の光が起動核へ集まる / 核から主人公へ伸びる / 戦場で受け取って武器に宿る。
@export var power_gather_time: float = 0.50
@export var power_pour_time: float = 0.78
@export var power_receive_time: float = 1.10
## 短い版（最初のターンでも、組み合わせの成立したターンでもないとき）の長さの割合。
@export_range(0.2, 1.0) var power_brief: float = 0.45
## 大当たりのターンだけの突入: 静寂 / 祭壇の目覚め / 図柄が中央で重なる / 飛び込みの長さの倍率。
@export var jackpot_hush_time: float = 0.26
@export var jackpot_awake_time: float = 0.62
@export var jackpot_merge_time: float = 0.34
@export var jackpot_dive_stretch: float = 1.7
## 筐体へ戻る長さ（戦場側 / 液晶から離れる側）。
@export var return_in_time: float = 0.14
@export var return_out_time: float = 0.30
## 構図の切り替え。
@export var cut_time: float = 0.20
## 全体の速さの倍率。
@export var speed: float = 1.0
## 設定「戦闘の演出」ごとの速さ（CINEMATIC / STANDARD / FAST / MINIMAL）。ふだんの攻撃と、必殺技・決着。
@export var tempo_rates: PackedFloat32Array = [1.0, 1.35, 2.0, 3.2]
@export var tempo_special_rates: PackedFloat32Array = [1.0, 1.0, 1.5, 3.2]

@export_group("大ダメージの虹色の数字（DamageTally）")
## このターンに与えたダメージの合計が、敵の最大 HP のこの割合を超えたら出す。ふつうのターンの約 2 倍（docs/reports/RUN_SIM_REPORT.md の平均ターン数から）。
@export var tally_share: Dictionary = {&"normal": 0.60, &"elite": 0.40, &"boss": 0.28}
## HP の低い敵でも、これより小さい合計では出さない。
@export var tally_floor: int = 50
## 線の何倍で、2 段目・3 段目へ上がるか。
@export var tally_steps: PackedFloat32Array = [1.8, 3.2]
## 段階ごとの、数え上げの長さ（秒）と字の大きさ。
@export var tally_count_time: PackedFloat32Array = [0.55, 0.75, 1.0]
@export var tally_size: PackedFloat32Array = [0.85, 1.08, 1.35]
## 数え終えてから消え始めるまで。
@export var tally_hold: float = 0.8
## 画面の右下の角から、数字の中心まで。
@export var tally_offset: Vector2 = Vector2(400.0, 290.0)

@export_group("筐体の画面の背景")
## 敵を収める範囲（画面に対する割合）。上の端は、敵の名前と予告の下。複数いるときは頭上の札のぶん下げる。
@export_range(0.0, 0.5) var slot_top: float = 0.18
@export_range(0.0, 0.5) var slot_top_crowd: float = 0.225
## リールの右に立つ敵（1 体のとき、または並びの最後の 1 体）の足元と右端。左端はリールの枠のすぐ右。
@export_range(0.4, 0.9) var slot_side_feet: float = 0.685
@export_range(0.7, 1.0) var slot_side_right: float = 0.955
## ほかの敵を並べる左端（主人公と「このターンの役」のぶんを空ける）。足元はリールの枠の上。
@export_range(0.0, 0.5) var slot_crowd_left: float = 0.20
## 画角の下限と上限（小さい敵へ寄りすぎない・大きい敵から引きすぎない）。
@export var slot_fov: Vector2 = Vector2(42.0, 74.0)
## 主人公が立つ横の位置（画面に対する割合）と、それに合わせてカメラを横へずらしてよい範囲（メートル）。
@export_range(0.0, 0.5) var slot_ally_x: float = 0.17
@export var slot_camera_x: Vector2 = Vector2(0.4, 4.2)
@export var slot_follow: float = 9.0   # 敵の顔ぶれが変わったときに構図が移る速さ
@export var reel_frame: float = 0.035   # リールの窓の上に出ている枠の厚み（メートル）
## リールと祭壇の後ろを落ち着かせる量（0〜1）。
@export var slot_shade: float = 0.75
## 背景の映像を描き直す間隔（コマ）。
@export var lcd_update_every: int = 2
## 映像らしさ。走査線・画素の並び・端の色ずれ・下りる光の帯・ざらつき・ガラスの映り込み・合図の瞬間の乱れ。0 で消える。
@export_range(0.0, 0.5) var lcd_scanline: float = 0.04
@export_range(0.0, 0.5) var lcd_grid: float = 0.44
## 後ろから光る面らしさ（明るい所のにじみ・鮮やかさ・黒の浮き・縁の漏れ光）と、外枠の幅（画面の高さに対する割合）。
@export_range(0.0, 1.5) var lcd_backlight: float = 1.15
@export_range(0.0, 0.05) var lcd_bezel: float = 0.016
@export_range(0.0, 0.01) var lcd_fringe: float = 0.0010
@export_range(0.0, 0.3) var lcd_sweep: float = 0.05
@export_range(0.0, 0.2) var lcd_grain: float = 0.006
@export_range(0.0, 0.3) var lcd_glass: float = 0.14
@export_range(0.0, 2.0) var lcd_glitch: float = 0.8
## レア敵の乱入の前ぶれで足す乱れ。
@export_range(0.0, 6.0) var lcd_disturb: float = 2.6


func enemy_points(count: int) -> Array:
	return enemy_positions.get(clampi(count, 1, 3), [Vector3.ZERO])


func shot(name: StringName) -> Dictionary:
	return shots.get(name, shots[&"WIDE"])
