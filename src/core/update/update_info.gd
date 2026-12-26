class_name UpdateInfo
extends RefCounted
## 配布されている新しい版の知らせ（Release に置く latest.json）を読む。通信もファイルの入れ替えもしない（Updater が行う）。
## 中身は外から届くものなので、決まった形でなければ全部捨てる。

const MAX_SIZE := 4 * 1024 * 1024 * 1024
const MAX_NOTES := 2000

var version := ""
## 入れ替える exe のファイル名（Release の添付）。
var file := ""
var size := 0
var sha256 := ""
var notes := ""


## 読めなければ null。
static func parse(text: String) -> UpdateInfo:
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return null
	var d: Dictionary = json.data
	var out := UpdateInfo.new()
	out.version = str(d.get("version", ""))
	out.file = str(d.get("file", ""))
	out.sha256 = str(d.get("sha256", "")).to_lower()
	out.notes = str(d.get("notes", "")).strip_edges().left(MAX_NOTES)
	var raw: Variant = d.get("size", 0)
	out.size = int(raw) if raw is float or raw is int else 0
	if numbers(out.version).is_empty() or out.size <= 0 or out.size > MAX_SIZE:
		return null
	if not _matches("^[0-9A-Za-z][0-9A-Za-z._-]*$", out.file) or not _matches("^[0-9a-f]{64}$", out.sha256):
		return null
	return out


## 「0.10.2」→ [0, 10, 2]。数字と点だけでなければ空。
static func numbers(v: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	if not _matches("^[0-9]{1,6}(\\.[0-9]{1,6}){0,3}$", v):
		return out
	for part in v.split("."):
		out.append(part.to_int())
	return out


## a が b より新しいか。どちらかが読めない版なら、新しいとはみなさない。
static func is_newer(a: String, b: String) -> bool:
	var x := numbers(a)
	var y := numbers(b)
	if x.is_empty() or y.is_empty():
		return false
	for i in maxi(x.size(), y.size()):
		var p := x[i] if i < x.size() else 0
		var q := y[i] if i < y.size() else 0
		if p != q:
			return p > q
	return false


static func megabytes(bytes: int) -> int:
	return (bytes + 999_999) / 1_000_000


static func _matches(pattern: String, s: String) -> bool:
	return RegEx.create_from_string(pattern).search(s) != null
