class_name SecretPassword
extends RefCounted
## パスワードの入力中の文字（D-124）。カナを 1 文字ずつ足すか、ローマ字で打つ。合っているかもここで見る。画面は PasswordScreen。

const ANSWER := "キボウ"
const MAX := 8
const VOWELS := "aiueo"
## 五十音の列。空白は文字の無い場所。
const COLUMNS: Array[String] = ["アイウエオ", "カキクケコ", "サシスセソ", "タチツテト", "ナニヌネノ", "ハヒフヘホ", "マミムメモ", "ヤ　ユ　ヨ",
	"ラリルレロ", "ワ　ヲ　ン", "ガギグゲゴ", "ザジズゼゾ", "ダヂヅデド", "バビブベボ", "パピプペポ"]
const HEADS: Array[String] = ["", "k", "s", "t", "n", "h", "m", "y", "r", "w", "g", "z", "d", "b", "p"]
const EXTRA := {"shi": "シ", "chi": "チ", "tsu": "ツ", "fu": "フ", "ji": "ジ", "wo": "ヲ", "nn": "ン", "-": "ー"}

var text := ""
## 打ちかけのローマ字（「b」まで打ったところ、など）。
var pending := ""

static var _roman: Dictionary = {}


static func roman() -> Dictionary:
	if _roman.is_empty():
		for c in COLUMNS.size():
			for v in VOWELS.length():
				if COLUMNS[c][v] != "　" and HEADS[c] != "w":
					_roman[HEADS[c] + VOWELS[v]] = COLUMNS[c][v]
		_roman["wa"] = "ワ"
		_roman.merge(EXTRA, true)
	return _roman


## カナを 1 文字足す。いっぱいなら偽。
func add(kana: String) -> bool:
	pending = ""
	if text.length() >= MAX:
		return false
	text += kana
	return true


## ローマ字を 1 つ打つ（小文字か「-」）。カナになったら真。
func type(letter: String) -> bool:
	if text.length() >= MAX:
		return false
	var table := roman()
	pending += letter
	if not table.has(pending) and not _starts(pending):
		# 「ん」は、次の子音が来たところで決まる
		if pending[0] == "n" and pending.length() == 2:
			add("ン")
		pending = letter
	if table.has(pending):
		return add(table[pending])
	if not _starts(pending):
		pending = ""
	return false


func _starts(s: String) -> bool:
	for k: String in roman():
		if k.begins_with(s):
			return true
	return false


## 1 文字けす。けすものが無ければ偽。
func erase() -> bool:
	if pending != "":
		pending = pending.left(-1)
		return true
	if text == "":
		return false
	text = text.left(-1)
	return true


func clear() -> void:
	text = ""
	pending = ""


func correct() -> bool:
	return text == ANSWER and pending == ""
