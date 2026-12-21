class_name BattleCameraConfig
extends Resource
## 戦闘カメラの構図と切り替え時間（見た目だけの調整値）。結果には影響しない。
## shots の値は { "pos": Vector3, "target": Vector3, "fov": float, "dof": float（0 で無効）, "focus": float }。

## 通常の切り替え時間（秒）。仕様の暫定 0.25〜0.45。
@export_range(0.0, 2.0, 0.01) var transition_time: float = 0.35
## 登場演出の長さ（秒）。
@export_range(0.0, 6.0, 0.1) var intro_time: float = 2.2
## 敵ターンの構図を保つ長さ（秒）。レバーを引けばすぐ操作の構図へ戻る。
@export_range(0.0, 4.0, 0.05) var enemy_hold: float = 1.15
## 高倍率の攻撃で敵を映す長さ（秒）。
@export_range(0.0, 4.0, 0.05) var attack_hold: float = 0.9

@export var shots: Dictionary = {
	# 登場: フィールド全体と敵の全身
	&"BATTLE_INTRO": {"pos": Vector3(3.2, 4.6, 12.0), "target": Vector3(0.0, 3.6, -2.5), "fov": 50.0, "dof": 0.0, "focus": 0.0},
	# 敵の行動予告: 筐体越しに敵を見上げる
	&"ENEMY_INTENT": {"pos": Vector3(0.0, 3.9, 6.6), "target": Vector3(0.0, 4.3, -3.6), "fov": 48.0, "dof": 0.0, "focus": 0.0},
	# 操作中: 筐体が主役。背景だけ軽くぼかす（リールは焦点より手前なのでぼけない）
	&"PLAYER_SPIN": {"pos": Vector3(0.0, 1.86, 4.4), "target": Vector3(0.0, 1.60, 0.0), "fov": 40.0, "dof": 0.06, "focus": 7.0},
	# 高倍率の攻撃・大当たり: 筐体の肩越しに敵
	&"PLAYER_ATTACK": {"pos": Vector3(1.1, 3.0, 6.6), "target": Vector3(0.0, 4.0, -3.6), "fov": 50.0, "dof": 0.0, "focus": 0.0},
	# 敵ターン: 敵の全身。筐体が敵を隠さない高さ
	&"ENEMY_ATTACK": {"pos": Vector3(0.0, 4.0, 6.9), "target": Vector3(0.0, 4.2, -3.6), "fov": 50.0, "dof": 0.0, "focus": 0.0},
	# 観戦: 筐体を斜めからしっかり映す
	&"SPECTATING": {"pos": Vector3(2.9, 2.5, 4.6), "target": Vector3(0.1, 1.5, 0.1), "fov": 42.0, "dof": 0.05, "focus": 8.0},
	&"JACKPOT": {"pos": Vector3(-1.0, 2.6, 6.4), "target": Vector3(0.0, 3.6, -3.0), "fov": 54.0, "dof": 0.0, "focus": 0.0},
	# 覚醒: 筐体を下から見上げる
	&"AWAKENING": {"pos": Vector3(1.6, 1.0, 4.2), "target": Vector3(0.0, 1.9, 0.0), "fov": 46.0, "dof": 0.08, "focus": 7.0},
	&"VICTORY": {"pos": Vector3(0.8, 3.2, 5.2), "target": Vector3(0.0, 3.4, -3.6), "fov": 46.0, "dof": 0.0, "focus": 0.0},
	&"DEFEAT": {"pos": Vector3(0.0, 5.2, 9.5), "target": Vector3(0.0, 2.2, -1.0), "fov": 50.0, "dof": 0.0, "focus": 0.0},
}
