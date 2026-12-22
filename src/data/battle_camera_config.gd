class_name BattleCameraConfig
extends Resource
## 筐体の画面のカメラの構図と切り替え時間（見た目だけの調整値）。結果には影響しない。3D 戦場の構図は BattleStageConfig。
## shots の値は { "pos": Vector3, "target": Vector3, "fov": float, "dof": float（0 で無効）, "focus": float }。

## 通常の切り替え時間（秒）。仕様の暫定 0.25〜0.45。
@export_range(0.0, 2.0, 0.01) var transition_time: float = 0.35
@export var shots: Dictionary = {
	# 操作中: 筐体が主役。背景だけ軽くぼかす（リールは焦点より手前なのでぼけない）
	&"PLAYER_SPIN": {"pos": Vector3(0.0, 1.86, 4.4), "target": Vector3(0.0, 1.60, 0.0), "fov": 40.0, "dof": 0.06, "focus": 7.0},
	# 観戦: 筐体を斜めからしっかり映す
	&"SPECTATING": {"pos": Vector3(2.9, 2.5, 4.6), "target": Vector3(0.1, 1.5, 0.1), "fov": 42.0, "dof": 0.05, "focus": 8.0},
	# 神域干渉: 筐体の全体と、その上の空
	&"JACKPOT": {"pos": Vector3(-0.8, 2.2, 6.2), "target": Vector3(0.0, 2.3, -1.0), "fov": 50.0, "dof": 0.0, "focus": 0.0},
	# 覚醒: 筐体を下から見上げる
	&"AWAKENING": {"pos": Vector3(1.6, 1.0, 4.2), "target": Vector3(0.0, 1.9, 0.0), "fov": 46.0, "dof": 0.08, "focus": 7.0},
}
