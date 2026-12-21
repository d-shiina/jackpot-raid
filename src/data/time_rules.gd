class_name TimeRules
extends Resource
## 時間干渉のゲーム効果（ASSIST_SLOW・FATE REVERSAL・DIVINE INTERVENTION）の調整値。結果に効く値。
## 演出の時間減速（VISUAL_SLOW）は表示側の値で、ここには置かない。
## 仕様: docs/FATE_SYSTEM.md

@export_group("ASSIST_SLOW（リールの実速度を下げる目押し補助）")
## 段階ごとのリール速度（%）。
@export var assist_levels: Dictionary = {&"light": 80, &"medium": 60, &"strong": 40, &"special": 25}
## 告知済みのフラグを持ち越している回転（「狙え！」）で、全リールを減速する基本確率（bp）。0 なら装備・レリック頼み。
@export var assist_on_prompt_bp: int = 0
@export var assist_on_prompt_level: StringName = &"light"
## 第 2 停止でボーナス絵柄のリーチになったとき、残りのリールを減速する基本確率（bp）。フラグの有無は見ない（情報を漏らさない）。
@export var assist_on_reach_bp: int = 0
@export var assist_on_reach_level: StringName = &"medium"
## 減速が続く回転数（「狙え！」の減速）。時空のレバーなどで延びる。
@export var assist_duration_spins: int = 1

@export_group("FATE REVERSAL（目押し失敗後の運命逆転）")
## フラグを持っていてリーチだったのに外したとき、最後のリールを揃う位置まで戻す基本確率（bp）。0 なら装備・レリック頼み。
@export var reversal_base_bp: int = 0
## 逆転の見せ方（表示側が演出を選ぶ名前）。
@export var reversal_patterns: Array[StringName] = [&"mol_strike", &"reverse_spin", &"auto_lever", &"button_relight", &"enemy_freeze", &"circuit_reboot"]
## 逆転で戻せる最大コマ数（逆回転の長さ）。この範囲で揃う位置が無ければ逆転しない。
@export var reversal_max_koma: int = 21

@export_group("DIVINE INTERVENTION（神域干渉）")
## 通常時（RUSH 外）・フラグなしの回転で発生する確率（ppm）。内部抽選と同じ 1 回の乱数の「外れ」の末尾を使うので、
## ボーナスの確率は変わらない。
@export var divine_ppm: int = 15
## 突入する RUSH のランク（1 = HEAVEN'S GATE）。
@export var divine_rank: int = 1


func level_percent(level: StringName) -> int:
	return int(assist_levels.get(level, 100))
