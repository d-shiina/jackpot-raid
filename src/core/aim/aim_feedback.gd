class_name AimFeedback
extends RefCounted
## 目押しの結果を「プレイヤーの入力がどれだけずれたか」として説明する。
## 評価と同じ、狙った絵柄の中心とのずれ（SlotGame.judge_press の error_mk）をそのまま使うので、評価と食い違わない。
## 狙った絵柄が決まっていないときは向きを出さない（direction = &""）。

## 狙った絵柄とみなす最大の距離（mk）。これより遠ければ、狙っていなかったと考えて向きを出さない。
const INTENT_RANGE_MK := 1500


## aim: SlotGame.reel_aimed の情報。
## 戻り値: { grade, grade_name, direction（&"early" / &"late" / &""）, known, error_mk（+ = 早い、- = 遅い）, error_usec }
static func describe(aim: Dictionary) -> Dictionary:
	var err := int(aim.error_mk)
	var out := {"grade": int(aim.grade), "grade_name": str(aim.grade_name), "direction": &"", "known": false, "error_mk": 0, "error_usec": 0}
	if aim.aim_symbol == &"" or absi(err) > INTENT_RANGE_MK:
		return out
	out.known = true
	out.error_mk = err
	out.error_usec = err * 1000000 / maxi(int(aim.get("cruise_speed", 28000)), 1)
	if int(aim.grade) != 0:
		out.direction = &"late" if err < 0 else &"early"
	return out


## 押した位置から、いちばん近い絵柄 symbol の中心が判定ラインに来るまでの距離（+ = まだ来ていない = 早い）。
## 見つからなければ配列の長さぶんの大きな値。
static func nearest_error_mk(strip: ReelStrip, symbol: StringName, press_pos_mk: int) -> int:
	var span := strip.length() * ReelModel.MK
	var best := span
	for i in strip.length():
		if strip.symbols[i] != symbol:
			continue
		var d := posmod(i * ReelModel.MK - press_pos_mk, span)
		if d > span / 2:
			d -= span
		if absi(d) < absi(best):
			best = d
	return best
