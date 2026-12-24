class_name BattleCameraConfig
extends Resource
## 筐体の画面のカメラの構図と切り替え時間（見た目だけの調整値）。結果には影響しない。3D 戦場の構図は BattleStageConfig。
## shots の値は { "pos": Vector3, "target": Vector3, "fov": float, "dof": float（0 で無効）, "focus": float }。

## 通常の切り替え時間（秒）。仕様の暫定 0.25〜0.45。
@export_range(0.0, 2.0, 0.01) var transition_time: float = 0.35
@export var shots: Dictionary = {
	# 操作中: 祭壇を画面の下に収め、上は戦場の映像に空ける。背景は映像なのでぼかさない
	&"PLAYER_SPIN": {"pos": Vector3(0.0, 1.86, 4.4), "target": Vector3(0.0, 1.92, 0.0), "fov": 40.0, "dof": 0.0, "focus": 0.0},
	# 観戦: 筐体を斜めからしっかり映す
	&"SPECTATING": {"pos": Vector3(2.9, 2.5, 4.6), "target": Vector3(0.1, 1.5, 0.1), "fov": 42.0, "dof": 0.05, "focus": 8.0},
	# 神域干渉: 筐体の全体と、その上の空
	&"JACKPOT": {"pos": Vector3(-0.8, 2.2, 6.2), "target": Vector3(0.0, 2.3, -1.0), "fov": 50.0, "dof": 0.0, "focus": 0.0},
	# 真覚醒: 祭壇と起動核へ少し寄る（液晶の映像がずれないよう、正面のまま）
	&"AWAKENING": {"pos": Vector3(-0.30, 1.72, 3.75), "target": Vector3(-0.22, 1.74, 0.0), "fov": 40.0, "dof": 0.0, "focus": 0.0},
}
