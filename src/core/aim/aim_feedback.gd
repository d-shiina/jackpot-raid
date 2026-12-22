class_name AimFeedback
extends RefCounted
## 目押しの結果を「プレイヤーの入力がどれだけずれたか」として説明する。評価（PERFECT など）は変えない。
##
## 評価は「押した位置」と「止まった絵柄」の距離なので、リール制御の滑りが混ざる。
## ここでは滑りを除き、「押した位置」と「狙った絵柄が判定ラインに来る位置」の差だけを測る。
## 狙った絵柄が分からないときは向きを出さない（direction = &""）。

## 狙った絵柄とみなす最大の距離（mk）。これより遠ければ、狙っていなかったと考えて向きを出さない。
const INTENT_RANGE_MK := 1500


## aim: SlotGame.reel_aimed の情報。target: 狙っている絵柄（マーキング・「狙え！」。なければ &""）。
## 戻り値: { grade, grade_name, direction（&"early" / &"late" / &""）, known, error_mk（+ = 早い、- = 遅い）, error_usec, slip, slipped }
## slipped: 入力は PERFECT の幅に入っていたのに、滑りで評価が下がった。
static func describe(aim: Dictionary, strip: ReelStrip, target: StringName, rules: GameRules) -> Dictionary:
	var out := {"grade": int(aim.grade), "grade_name": str(aim.grade_name), "direction": &"", "known": false,
		"error_mk": 0, "error_usec": 0, "slip": int(aim.slip), "slipped": false}
	if target == &"":
		return out
	var err := nearest_error_mk(strip, target, int(aim.press_pos_mk))
	if absi(err) > INTENT_RANGE_MK:
		return out
	out.known = true
	out.error_mk = err
	out.error_usec = err * 1000000 / maxi(int(aim.get("cruise_speed", 28000)), 1)
	if int(aim.grade) == 0:
		return out
	if err >= 0 and err <= rules.aim_window_mk[0] and int(aim.slip) > 0:
		out.slipped = true
		return out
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
