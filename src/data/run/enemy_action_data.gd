class_name EnemyActionData
extends Resource
## 敵の行動 1 つ。EnemyData.actions に並べ、順に繰り返す（docs/RUN_SYSTEM.md 4 章）。

## attack = 1 回のダメージ / multi_attack = value × hits 回 / charge = 大技の準備（何もしない。次の行動を予告する）
## guard = 敵がブロックを得る / buff = 以後の攻撃力 +value% / poison = 毒を value 与える（ターン終了時に毒の量だけダメージ、毎ターン 1 減る）
## jam = 次のターンの回転権 −value（最低 1）。目押しの視認性・入力精度には触れない（CLAUDE.md 決まり 9）。
@export var kind: StringName = &"attack"
@export var value: int = 0
@export var hits: int = 1
## 予告に出す名前。空なら種類の既定名。
@export var label: String = ""


static func make(p_kind: StringName, p_value: int, p_hits: int = 1, p_label: String = "") -> EnemyActionData:
	var a := EnemyActionData.new()
	a.kind = p_kind
	a.value = p_value
	a.hits = p_hits
	a.label = p_label
	return a


func is_attack() -> bool:
	return kind == &"attack" or kind == &"multi_attack"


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
	return String(kind)
