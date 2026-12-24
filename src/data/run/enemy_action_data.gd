class_name EnemyActionData
extends Resource
## 敵の行動 1 つ。EnemyData.actions に並べ、順に繰り返す（docs/RUN_SYSTEM.md 4 章）。

## attack = 1 回のダメージ / multi_attack = value × hits 回 / charge = 大技の準備（何もしない。次の行動を予告する）
## guard = 敵がブロックを得る / buff = 以後の攻撃力 +value% / poison = 毒を value 与える（ターン終了時に毒の量だけダメージ、毎ターン 1 減る）
## jam = 次のターンの回転権 −value（最低 1）。目押しの視認性・入力精度には触れない（CLAUDE.md 決まり 9）。
## 固有能力の行動: gaze = 次のターン、リール 1 本を value% 速くする / shell = 殻にこもる / heal_ally = いちばん傷ついた仲間を最大 HP の value% 回復
## steal = 次のターンの回転 −value（ブレイクで阻止でき、阻止すると追加スピン）/ mimic = 最後に成立した役をまねる
## counter = 次のターンに受けたダメージの value% を返す構え / count = 大技までのカウント / devour = 満腹の大技 / rest = 何もしない
@export var kind: StringName = &"attack"
@export var value: int = 0
@export var hits: int = 1
## 予告に出す名前。空なら種類の既定名。
@export var label: String = ""

## 当たったときに与える状態異常と、その強さ・ターン数。
@export var status: StringName = &""
@export var status_stacks: int = 1
@export var status_turns: int = 2
## weighted の敵だけ: 出やすさ、使ったあとに休むターン数、使える HP の上限（%）。
@export var weight: int = 1
@export var cooldown: int = 0
@export var hp_below_percent: int = 100


static func make(p_kind: StringName, p_value: int, p_hits: int = 1, p_label: String = "") -> EnemyActionData:
	var a := EnemyActionData.new()
	a.kind = p_kind
	a.value = p_value
	a.hits = p_hits
	a.label = p_label
	return a


func is_attack() -> bool:
	return kind == &"attack" or kind == &"multi_attack" or kind == &"devour"


func default_label() -> String:
	if label != "":
		return label
	match kind:
		&"attack":
			return "攻撃"
		&"multi_attack":
			return "連撃"
		&"charge":
			return "力を溜めている"
		&"guard":
			return "防御"
		&"buff":
			return "強化"
		&"poison":
			return "毒"
		&"jam":
			return "回転妨害"
		&"gaze":
			return "視覚干渉"
		&"shell":
			return "殻にこもる"
		&"heal_ally":
			return "癒やしの灯"
		&"steal":
			return "時間窃盗"
		&"mimic":
			return "模倣"
		&"counter":
			return "反撃の構え"
		&"count":
			return "刻限"
		&"devour":
			return "暴食"
		&"rest":
			return "動けない"
	return String(kind)
