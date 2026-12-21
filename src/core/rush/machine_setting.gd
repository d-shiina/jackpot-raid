class_name MachineSetting
extends RefCounted
## プレイヤーの筐体の「設定」（1〜6）。ラン開始時に setting_start へ戻し、ラン終了でリセットする。
## 変更の入口は change() だけ。出どころ（レリック・魔導基板・ショップ・特殊イベント・ボス報酬）を必ず添える。

const SOURCES: Array[StringName] = [&"relic", &"board", &"shop", &"event", &"boss_reward", &"debug"]

var rules: RushRules
## 固定値（0 = 固定なし）。裏モードのレリックなど。
var fixed: int = 0
## 最大設定に一度でも到達したか（天国への扉の「初めて」の判定）。
var reached_max: bool = false
## 変更の履歴。[{ "source", "delta", "from", "to" }]
var history: Array[Dictionary] = []

var _base: int = 1


func _init(p_rules: RushRules) -> void:
	rules = p_rules
	reset()


func reset() -> void:
	_base = clampi(rules.setting_start, rules.setting_min, rules.setting_max)
	fixed = 0
	reached_max = false
	history.clear()


## 現在の設定。
func value() -> int:
	return clampi(fixed, rules.setting_min, rules.setting_max) if fixed != 0 else _base


## 設定を delta だけ動かす。戻り値は出来事の配列（変化がなければ空）。
## 最大設定に初めて達したら { "type": &"setting_max_reached" } を足す。
func change(delta: int, source: StringName) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var before := value()
	_base = clampi(_base + delta, rules.setting_min, rules.setting_max)
	var after := value()
	history.append({"source": source, "delta": delta, "from": before, "to": after})
	if after != before:
		events.append({"type": &"setting_changed", "from": before, "to": after, "source": source})
	_check_max(events)
	return events


## 設定を固定する（0 で解除）。
func set_fixed(p_fixed: int, source: StringName) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var before := value()
	fixed = p_fixed
	var after := value()
	history.append({"source": source, "delta": 0, "from": before, "to": after, "fixed": p_fixed})
	if after != before:
		events.append({"type": &"setting_changed", "from": before, "to": after, "source": source})
	_check_max(events)
	return events


func _check_max(events: Array[Dictionary]) -> void:
	if not reached_max and value() >= rules.setting_max:
		reached_max = true
		events.append({"type": &"setting_max_reached", "setting": value()})
