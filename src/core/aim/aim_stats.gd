class_name AimStats
extends RefCounted
## 練習モードの記録。SlotGame.reel_aimed の情報を 1 回の停止ごとに足し、割合・平均のずれ・早い遅いの傾向を出す。
## 評価は SlotGame が付けたものをそのまま数える（ここでは判定し直さない）。例外は、別の幅だったらどうなったかの比較（grades_with）。

const RECENT := 30
## 入力の補正を勧めるのに必要な、刻印を狙った停止の数。
const SUGGEST_MIN := 20
## 勧める値の刻み（ミリ秒）。設定のつまみに合わせる。
const SUGGEST_STEP := 5
const SUGGEST_LIMIT := 100

## 1 回の停止。{ grade, late_usec（+ = 遅い）, known（刻印を狙った停止で、ずれが分かる）, distance_mk, free（刻印なし）,
## spin（何回転目）, reel, laps（止めるまでに見送った周、-1 = 測っていない）, spin_usec（レバーから 3 本目までの時間、最後の停止にだけ入る） }
var records: Array[Dictionary] = []
var streak := 0
var best_streak := 0


func add(aim: Dictionary) -> void:
	var fb := AimFeedback.describe(aim)
	records.append({"spin": int(aim.get("spin", 0)), "reel": int(aim.get("reel", 0)), "laps": float(aim.get("laps", -1.0)), "spin_usec": int(aim.get("spin_usec", -1)), "grade": int(aim.grade), "late_usec": -int(fb.error_usec), "known": bool(fb.known),
		"distance_mk": int(aim.distance_mk), "free": aim.aim_symbol == &""})
	streak = streak + 1 if int(aim.grade) == 0 else 0
	best_streak = maxi(best_streak, streak)


func count() -> int:
	return records.size()


func recent() -> Array[Dictionary]:
	return records.slice(maxi(records.size() - RECENT, 0))


## 評価ごとの回数 [PERFECT, GREAT, GOOD, MISS]。
static func grades(list: Array[Dictionary]) -> PackedInt32Array:
	var out := PackedInt32Array([0, 0, 0, 0])
	for r in list:
		out[clampi(int(r.grade), 0, 3)] += 1
	return out


## 同じ停止を、別の判定の幅で評価したときの回数。押し直さずに幅を比べるため。
static func grades_with(list: Array[Dictionary], rules: GameRules, percent: int) -> PackedInt32Array:
	var out := PackedInt32Array([0, 0, 0, 0])
	for r in list:
		out[rules.aim_grade(int(r.distance_mk), bool(r.free), percent)] += 1
	return out


## ずれの平均の大きさ（マイクロ秒）。ずれの分かる停止が無ければ -1。
static func mean_abs_usec(list: Array[Dictionary]) -> int:
	var sum := 0
	var n := 0
	for r in list:
		if r.known:
			sum += absi(r.late_usec)
			n += 1
	return sum / n if n > 0 else -1


## 早い遅いの傾向: ずれの中央値（マイクロ秒、+ = 遅い）。たまの大外しに引っぱられないよう、平均ではなく中央値を使う。
static func tendency_usec(list: Array[Dictionary]) -> int:
	var v := _lates(list)
	if v.is_empty():
		return 0
	return v[v.size() / 2] if v.size() % 2 == 1 else (v[v.size() / 2 - 1] + v[v.size() / 2]) / 2


static func _lates(list: Array[Dictionary]) -> PackedInt64Array:
	var v := PackedInt64Array()
	for r in list:
		if r.known:
			v.append(r.late_usec)
	v.sort()
	return v


## ずれの標準偏差（マイクロ秒）。2 回に満たなければ -1。
static func sd_usec(list: Array[Dictionary]) -> int:
	var v := _lates(list)
	if v.size() < 2:
		return -1
	var mean := 0.0
	for x in v:
		mean += x
	mean /= v.size()
	var sum := 0.0
	for x in v:
		sum += (x - mean) * (x - mean)
	return roundi(sqrt(sum / (v.size() - 1)))


## [PERFECT でなく早かった, PERFECT でなく遅かった] 回数。刻印から遠い停止は入れない。
static func missed_sides(list: Array[Dictionary]) -> PackedInt32Array:
	return early_late(list.filter(func(r: Dictionary) -> bool: return r.grade != 0))


## 3 本とも自分で止めた回転の [ALL PERFECT, 回転数]。
static func all_perfect(list: Array[Dictionary]) -> PackedInt32Array:
	var spins := {}
	for r in list:
		if not spins.has(r.spin):
			spins[r.spin] = []
		spins[r.spin].append(int(r.grade))
	var out := PackedInt32Array([0, 0])
	for g: Array in spins.values():
		if g.size() == 3:
			out[1] += 1
			out[0] += 1 if g == [0, 0, 0] else 0
	return out


## key（laps = 止めるまでに見送った周、spin_usec = 1 回転の操作の時間）の平均。記録が無ければ -1。
static func mean_of(list: Array[Dictionary], key: String) -> float:
	var sum := 0.0
	var n := 0
	for r in list:
		if float(r[key]) >= 0.0:
			sum += r[key]
			n += 1
	return sum / n if n > 0 else -1.0


## 早かった回数と遅かった回数 [早い, 遅い]。
static func early_late(list: Array[Dictionary]) -> PackedInt32Array:
	var out := PackedInt32Array([0, 0])
	for r in list:
		if r.known and r.late_usec != 0:
			out[1 if r.late_usec > 0 else 0] += 1
	return out


## 記録から勧める入力の補正（ミリ秒）。current: 記録したときの補正。
## まだ数が足りない・かたよりが押し方のばらつきに埋もれている（標準誤差の 2 倍以内）なら current のまま。
## 本人の実際のずれだけから出す。決まった値を足すことはしない。
func suggested_offset_ms(current: int) -> int:
	var lates := _lates(records)
	if lates.size() < SUGGEST_MIN:
		return current
	var tendency := tendency_usec(records)
	var spread := 0.0
	for v in lates:
		spread += absf(v - tendency)
	# 中央値の標準誤差 ≒ 1.25 × 標準偏差 / √n、標準偏差 ≒ 1.25 × ずれの平均の大きさ（正規分布として）
	if absf(tendency) < 2.0 * 1.57 * spread / lates.size() / sqrt(lates.size()):
		return current
	var ms := current + tendency / 1000.0
	return clampi(roundi(ms / SUGGEST_STEP) * SUGGEST_STEP, -SUGGEST_LIMIT, SUGGEST_LIMIT)
