class_name Contribution
extends RefCounted
## 協力の貢献度。戦闘の出来事（与えたダメージ・回復・防いだダメージなど）を人ごとに数えるだけで、戦闘の計算には使わない。
## 攻撃以外の役割も同じ重さで見えるように、項目ごとの割合で「いちばん光った役割」を選ぶ。

const KEYS: Array[StringName] = [&"damage", &"heal", &"guard", &"assist", &"break", &"status", &"rescue"]
const NAMES := {&"damage": "与ダメージ", &"heal": "回復", &"guard": "防いだダメージ", &"assist": "追加ダメージ", &"break": "ブレイク", &"status": "状態異常", &"rescue": "救援"}
const TITLES := {&"damage": "主砲", &"heal": "命綱", &"guard": "守りの要", &"assist": "導火線", &"break": "崩し屋", &"status": "呪い手", &"rescue": "救い手"}
## 役割を選ぶときの、項目ごとの分母の下限（ごくわずかな回数で選ばれないように）。
const FLOOR := {&"damage": 1, &"heal": 20, &"guard": 25, &"assist": 40, &"break": 30, &"status": 4, &"rescue": 1}

## { 番号: { 項目: 量 } }
var by_member: Dictionary = {}


func add(member: int, key: StringName, amount: int) -> void:
	if member < 0 or amount <= 0:
		return
	if not by_member.has(member):
		by_member[member] = {}
	by_member[member][key] = int(by_member[member].get(key, 0)) + amount


func value(member: int, key: StringName) -> int:
	return int((by_member.get(member, {}) as Dictionary).get(key, 0))


## 出来事を数える。links: 成立した連携（追撃を、組んだ人で分ける）。
func tally(events: Array, links: Array = []) -> void:
	var who := {}
	for l: Dictionary in links:
		who[l.id] = l.members
	for e: Dictionary in events:
		var m := int(e.get("member", 0))
		match e.type:
			&"damage_enemy":
				if e.has("link"):
					var team: Array = who.get(e.link, [])
					for x: int in team:
						add(x, &"assist", int(e.amount) / team.size())
				else:
					add(m, &"damage", int(e.amount))
			&"heal": add(int(e.get("from", m)), &"heal", int(e.amount))
			&"break_gain": add(m, &"break", int(e.amount))
			&"enemy_status": add(m, &"status", 1)
			&"rescue": add(int(e.by), &"rescue", 1)
			&"damage_player":
				if not e.get("self", false):
					var lent := mini(int(e.get("lent", 0)), int(e.blocked))
					add(int(e.get("lent_by", -1)), &"guard", lent)
					add(m, &"guard", int(e.blocked) - lent)


## この人がいちばん光った役割（まだ何もしていなければ &""）。
func best(member: int) -> StringName:
	var out: StringName = &""
	var top := 0
	for k in KEYS:
		var sum := int(FLOOR[k])
		for m: int in by_member:
			sum += value(m, k)
		var share := value(member, k) * 1000 / sum
		if share > top:
			top = share
			out = k
	return out


func title(member: int) -> String:
	return TITLES.get(best(member), "")
