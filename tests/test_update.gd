extends SceneTree
## 更新のロジックのテスト: 版の比べ方、latest.json の読み取り、実行ファイルの入れ替えと後戻り。
## 使い方: godot --headless --path . -s tests/test_update.gd

var _count := 0
var _fail := 0


func _init() -> void:
	_versions()
	_parse()
	_swap()
	print("test_update: %d checks, %d failed" % [_count, _fail])
	quit(_fail)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		print("FAIL ", what)


func _versions() -> void:
	for c: Array in [["0.6.0", "0.5.0", true], ["0.10.0", "0.9.9", true], ["1.0", "0.99.99", true], ["0.6.0.1", "0.6.0", true],
			["0.6.0", "0.6.0", false], ["0.6", "0.6.0", false], ["0.5.9", "0.6.0", false], ["", "0.6.0", false], ["abc", "0.6.0", false],
			["0.7.0-beta", "0.6.0", false], ["0.7.0", "", false]]:
		_check(UpdateInfo.is_newer(c[0], c[1]) == c[2], "%s は %s より新しい = %s" % c)


func _parse() -> void:
	var good := {"version": "0.7.0", "file": "SlotTheSpire2-v0.7.0.exe", "size": 450000000, "sha256": "AB".repeat(32), "notes": " 直した "}
	var info := UpdateInfo.parse(JSON.stringify(good))
	_check(info != null and info.version == "0.7.0" and info.size == 450000000 and info.sha256 == "ab".repeat(32) and info.notes == "直した", "正しい知らせを読む")
	for bad: Dictionary in [{"version": "../1"}, {"file": "../../x.exe"}, {"file": "a/b.exe"}, {"file": ""}, {"size": 0}, {"size": "9"}, {"size": 1e13},
			{"sha256": "ab"}, {"sha256": "zz".repeat(32)}]:
		_check(UpdateInfo.parse(JSON.stringify(good.merged(bad, true))) == null, "捨てる: %s" % bad)
	for text: String in ["", "[]", "null", "<html>Not Found</html>"]:
		_check(UpdateInfo.parse(text) == null, "知らせでないものを捨てる: %s" % text)


func _swap() -> void:
	var dir := OS.get_cache_dir().path_join("slot_update_test %d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	var source := dir.path_join("new.exe")
	var target := dir.path_join("ゲーム.exe")
	_put(source, "新しい中身")
	_put(target, "古い中身")
	_put(target + ".new", "前回の残り")
	_check(UpdateSwap.new().run(source, target, 0) == "" and FileAccess.get_file_as_string(target) == "新しい中身", "入れ替わる")
	_check(not FileAccess.file_exists(target + ".new") and not FileAccess.file_exists(target + ".old"), "途中のファイルを残さない")
	_put(target, "古い中身")
	_check(UpdateSwap.new().run(dir.path_join("無い.exe"), target, 0) != "" and FileAccess.get_file_as_string(target) == "古い中身", "写せなければ、元のまま")
	_check(UpdateSwap.new().run(source, dir.path_join("別.exe"), 0) != "", "元のゲームが無ければ何もしない")
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
