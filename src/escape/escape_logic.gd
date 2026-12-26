class_name EscapeLogic
extends RefCounted
## 隠し脱出ゲームの謎の進み具合（描画なし）。画面は EscapeRoom、部屋は EscapeStage3D。docs/ESCAPE_ROOM.md。
## 3 つの謎を解くとメダルが 1 枚ずつ手に入り、3 枚を扉に入れて名前を刻むと外へ出られる。

enum Lantern { SHELF, DARK, LIT }

## 謎とメダルの順（ヒントもこの順に、まだ解いていないものを出す）。
const DIALS := &"dials"
const CHEST := &"chest"
const CRYSTALS := &"crystals"
const DOOR := &"door"
const TASKS: Array[StringName] = [DIALS, CHEST, CRYSTALS, DOOR]

const HERO_NAME := "坂井孝信"
const NAME_ANSWER: Array[int] = [0, 1, 2, 3]

## 石碑: 朝は剣、昼は盾、夜は心。機械の窓は、夜・朝・昼の順に並んでいる。
const DIAL_LABELS: Array[String] = ["夜", "朝", "昼"]
const DIAL_SYMBOLS: Array[StringName] = [&"sword", &"shield", &"heart", &"bolt", &"skull", &"gem"]
const DIAL_ANSWER: Array[int] = [2, 0, 1]
const DIAL_START: Array[int] = [3, 5, 4]

## メモの順に部屋の物を数えた数。部屋に置く数（EscapeStage3D）もここから取る。
const COUNT_ORDER: Array[StringName] = [&"vase", &"crate", &"barrel", &"gear"]
const COUNT_NAMES := {&"vase": "壺", &"crate": "木箱", &"barrel": "樽", &"gear": "歯車"}
const COUNTS := {&"vase": 3, &"crate": 5, &"barrel": 2, &"gear": 4}

## 壁画の男がたどった順。水晶は左から月・星・日・雲。
const CRYSTAL_NAMES: Array[String] = ["月", "星", "日", "雲"]
const CRYSTAL_ANSWER: Array[int] = [3, 0, 1, 2]

## 扉の文字盤の、はじめの並び。
const NAME_START: Array[int] = [3, 1, 0, 2]

const HINTS := {
	DIALS: ["石碑の詩を読んでみよう。朝・昼・夜に、それぞれ何かが出てくる。",
		"機械の窓は「夜・朝・昼」の順に並んでいる。詩の順とは違う。",
		"夜は心、朝は剣、昼は盾。左からハート・剣・盾にして、レバーを引こう。"],
	CHEST: ["台の上のメモを読んでみよう。順番が書いてある。",
		"部屋にある「壺・木箱・樽・歯車」の数を、その順に入れる。",
		"壺は3、木箱は5、樽は2、歯車は4。答えは3524。"],
	CRYSTALS: ["左の壁の絵は、暗くて見えない。明かりになる物を探そう。",
		"消えたランタンを拾って、かがり火で火をつけ、壁画を照らそう。",
		"壁画の順は、雲→月→星→日。その順に水晶に触れよう。"],
	DOOR: ["メダルが3枚そろった。扉を調べよう。",
		"扉がたずねているのは「汝の名」。画面の左上に、答えがある。",
		"左から、坂・井・孝・信。"],
}

var solved: Dictionary[StringName, bool] = {}
var lantern := Lantern.SHELF
var mural_lit := false
var medals_in := false
## 正しい順で触れた水晶の数。
var crystal_step := 0
var hints_used := 0
var seconds := 0.0

var _hint_level: Dictionary[StringName, int] = {}


func medals() -> int:
	return [DIALS, CHEST, CRYSTALS].filter(func(t: StringName) -> bool: return is_solved(t)).size()


func is_solved(task: StringName) -> bool:
	return solved.get(task, false)


func try_dials(values: Array[int]) -> bool:
	return _try(DIALS, values == DIAL_ANSWER)


func try_code(values: Array[int]) -> bool:
	return _try(CHEST, values == code())


static func code() -> Array[int]:
	var out: Array[int] = []
	for k in COUNT_ORDER:
		out.append(COUNTS[k])
	return out


## 水晶に触れる。1 = 合っている、2 = 4 つそろった、0 = 順番が違うので最初から、-1 = もう解けている。
func touch_crystal(i: int) -> int:
	if is_solved(CRYSTALS):
		return -1
	if CRYSTAL_ANSWER[crystal_step] != i:
		crystal_step = 0
		return 0
	crystal_step += 1
	if crystal_step < CRYSTAL_ANSWER.size():
		return 1
	solved[CRYSTALS] = true
	return 2


## メダルをはめる。3 枚そろっていなければ false。
func insert_medals() -> bool:
	if medals() < 3:
		return false
	medals_in = true
	return true


func try_name(values: Array[int]) -> bool:
	return _try(DOOR, medals_in and values == NAME_ANSWER)


func take_lantern() -> bool:
	if lantern != Lantern.SHELF:
		return false
	lantern = Lantern.DARK
	return true


func light_lantern() -> bool:
	if lantern != Lantern.DARK:
		return false
	lantern = Lantern.LIT
	return true


func light_mural() -> bool:
	if lantern == Lantern.LIT:
		mural_lit = true
	return mural_lit


## いま解くべき謎のヒント。押すたびに 1 段ずつくわしくなり、最後は答え。同じヒントの出し直しは数えない。
func hint() -> String:
	for task in TASKS:
		if is_solved(task):
			continue
		var lv: int = _hint_level.get(task, 0)
		var list: Array = HINTS[task]
		if lv < list.size():
			_hint_level[task] = lv + 1
			hints_used += 1
		return list[mini(lv, list.size() - 1)]
	return ""


func time_text() -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func _try(task: StringName, ok: bool) -> bool:
	if ok:
		solved[task] = true
	return ok
