class_name SecretCommand
extends RefCounted
## 隠しコマンド（上上下下左右左右BA）の見張り。押された順だけを見て、時間は問わない。
## キーボードは矢印・B・A、ゲームパッドは十字キー・B・A。

enum { PASS, SWALLOW, DONE }

const STEPS: Array[StringName] = [&"up", &"up", &"down", &"down", &"left", &"right", &"left", &"right", &"b", &"a"]
## ここから先（B と A）は、画面のふだんの操作に渡さない。
const QUIET_FROM := 9

var _last: Array[StringName] = []


static func from_key(code: Key) -> StringName:
	return {KEY_UP: &"up", KEY_DOWN: &"down", KEY_LEFT: &"left", KEY_RIGHT: &"right", KEY_B: &"b", KEY_A: &"a"}.get(code, &"other")


static func from_pad(button: JoyButton) -> StringName:
	return {JOY_BUTTON_DPAD_UP: &"up", JOY_BUTTON_DPAD_DOWN: &"down", JOY_BUTTON_DPAD_LEFT: &"left", JOY_BUTTON_DPAD_RIGHT: &"right",
		JOY_BUTTON_B: &"b", JOY_BUTTON_A: &"a"}.get(button, &"other")


## 1 つ押された。PASS = ふだんの操作へ、SWALLOW = コマンドの途中なので操作しない、DONE = そろった。
func feed(step: StringName) -> int:
	_last.append(step)
	if _last.size() > STEPS.size():
		_last.pop_front()
	if _last == STEPS:
		_last.clear()
		return DONE
	return SWALLOW if _last.size() >= QUIET_FROM and _last.slice(-QUIET_FROM) == STEPS.slice(0, QUIET_FROM) else PASS
