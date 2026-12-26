class_name UpdateSwap
extends RefCounted
## 実行ファイルの入れ替え。ダウンロードした新しい exe が、自分を元の場所へ写して起動し直す。
## 動いている exe は書き換えられないので、古いゲームが終わるのを待ってから行う。
## 途中で失敗したら元の exe へ戻す。元の exe が無くなる瞬間は、名前を付け替える間だけ。

const WAIT_MSEC := 60_000
const POLL_MSEC := 200

var log_path := ""


## target を source の中身に入れ替える。成功すれば空、失敗なら理由。
func run(source: String, target: String, wait_msec: int = WAIT_MSEC) -> String:
	_say("%s → %s" % [source, target])
	if not FileAccess.file_exists(target):
		return "元のゲームが見つかりません"
	if not _wait_free(target, wait_msec):
		return "元のゲームが終わりませんでした"
	var fresh := target + ".new"
	var old := target + ".old"
	for leftover: String in [fresh, old]:
		if FileAccess.file_exists(leftover):
			DirAccess.remove_absolute(leftover)
	var want := FileAccess.get_sha256(source)
	if DirAccess.copy_absolute(source, fresh) != OK or want == "" or FileAccess.get_sha256(fresh) != want:
		DirAccess.remove_absolute(fresh)
		return "新しいゲームを書き込めませんでした"
	if DirAccess.rename_absolute(target, old) != OK:
		DirAccess.remove_absolute(fresh)
		return "元のゲームを動かせませんでした"
	if DirAccess.rename_absolute(fresh, target) != OK:
		DirAccess.rename_absolute(old, target)
		DirAccess.remove_absolute(fresh)
		return "新しいゲームに入れ替えられませんでした"
	DirAccess.remove_absolute(old)
	_say("入れ替えました")
	return ""


## 書き込みで開けるようになるまで待つ（動いている exe は開けない）。
func _wait_free(path: String, wait_msec: int) -> bool:
	var until := Time.get_ticks_msec() + wait_msec
	while true:
		var f := FileAccess.open(path, FileAccess.READ_WRITE)
		if f != null:
			f.close()
			return true
		if Time.get_ticks_msec() >= until:
			return false
		OS.delay_msec(POLL_MSEC)
	return false


func _say(text: String) -> void:
	print("更新: ", text)
	if log_path == "":
		return
	var f := FileAccess.open(log_path, FileAccess.READ_WRITE if FileAccess.file_exists(log_path) else FileAccess.WRITE)
	if f != null:
		f.seek_end()
		f.store_line("%s %s" % [Time.get_datetime_string_from_system(), text])
		f.close()
