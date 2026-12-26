class_name AimFeedback
extends RefCounted
## 目押しの結果を「プレイヤーの入力がどれだけずれたか」として説明する。
## 評価と同じ、狙った絵柄の中心とのずれ（SlotGame.judge_press の error_mk）をそのまま使うので、評価と食い違わない。
## 狙った絵柄が決まっていないときは向きを出さない（direction = &""）。

## 狙った絵柄とみなす最大の距離（mk）。これより遠ければ、狙っていなかったと考えて向きを出さない。
const INTENT_RANGE_MK := 2500


## aim: SlotGame.reel_aimed の情報。
## 戻り値: { grade, grade_name, direction（&"early" / &"late" / &""）, known, far, error_mk（+ = 早い、- = 遅い）, error_usec, passed_koma }
## passed_koma: 狙ったコマが中段から何コマ下に止まったか（滑りのぶんを含む。評価とは別の情報）。far: 狙った絵柄が遠すぎた。
static func describe(aim: Dictionary) -> Dictionary:
	var err := int(aim.error_mk)
	var out := {"grade": int(aim.grade), "grade_name": str(aim.grade_name), "direction": &"", "known": false, "error_mk": 0, "error_usec": 0,
		"far": aim.aim_symbol != &"" and absi(err) > INTENT_RANGE_MK, "passed_koma": int(aim.get("passed_koma", 0))}
	if aim.aim_symbol == &"" or absi(err) > INTENT_RANGE_MK:
		return out
	out.known = true
	out.error_mk = err
	out.error_usec = err * 1000000 / maxi(int(aim.cruise_speed), 1)
	if int(aim.grade) != 0:
		out.direction = &"late" if err < 0 else &"early"
	return out


## 画面に出す文。判定の名前に続ける 1 行目と、狙った絵柄がどこに止まったかの 2 行目（出すものが無ければ空）。
## PERFECT の符号は + = 遅い、- = 早い。detail: ミリ秒と 2 行目を出すか。
static func texts(fb: Dictionary, detail: bool) -> PackedStringArray:
	if fb.is_empty():
		return PackedStringArray(["", ""])
	if fb.far:
		return PackedStringArray(["刻印から遠い" if detail else "", ""])
	if not fb.known:
		return PackedStringArray(["", ""])
	var ms := roundi(-int(fb.error_usec) / 1000.0)
	var word: String = {&"early": "早い", &"late": "遅い"}.get(fb.direction, "")
	if not detail:
		return PackedStringArray([word, ""])
	var first := "%+dms" % ms if word == "" else "%dms %s" % [absi(ms), word]
	var p := int(fb.passed_koma)
	var second := "刻印は枠の外に停止"
	if absi(p) <= 1:
		second = "刻印は%sに停止" % ["上段", "中段", "下段"][p + 1]
	return PackedStringArray([first, second])


## 押した位置から、いちばん近い絵柄 symbol の中心が判定ラインに来るまでの距離（+ = まだ来ていない = 早い）。
## also も同じ絵柄として数える（狙った絵柄の代わりになるワイルド）。見つからなければ配列の長さぶんの大きな値。
static func nearest_error_mk(strip: ReelStrip, symbol: StringName, press_pos_mk: int, also: StringName = &"") -> int:
	var span := strip.length() * ReelModel.MK
	var best := span
	for i in strip.length():
		if strip.symbols[i] != symbol and (also == &"" or strip.symbols[i] != also):
			continue
		var d := posmod(i * ReelModel.MK - press_pos_mk, span)
		if d > span / 2:
			d -= span
		if absi(d) < absi(best):
			best = d
	return best
