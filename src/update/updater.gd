extends Node
## ゲームの中からの更新（autoload の Updater、D-122、docs/UPDATE.md）。書き出した Windows 版だけで動く。
## 流れ: 起動したら Release の latest.json を見る → タイトルに「新しい版に更新」が出る → 押すと exe を落として照合する
## → 落とした exe を「入れ替え役」として起動してゲームを終える → 入れ替え役が元の exe を置き換えて起動し直す。
## つながらない・公開されていないときは何も出さない。送るのは取りに行く要求だけで、遊んだ人の情報は送らない。
##
## 自動テスト用の引数（-- のあと）: --update-auto（見つけたら確認なしで更新）、--update-feed=http://127.0.0.1:ポート/（自分の PC だけ）

signal changed

enum State { IDLE, CHECKING, AVAILABLE, DOWNLOADING, VERIFYING, RESTARTING, FAILED }

const SITE := "https://github.com/d-shiina/jackpot-raid/releases/"
const LATEST := "latest/download/latest.json"
const DIR := "user://update"
const EXE := DIR + "/SlotTheSpire2.exe"
const PART := DIR + "/download.part"
const PENDING := DIR + "/pending.json"
const LOG := DIR + "/apply.log"
const CHECK_TIMEOUT := 12.0
## これだけ 1 バイトも進まなければ、切れたとみなす。
const STALL_SEC := 30.0
## 見に行く間隔（タイトルへ戻るたびに問い合わせない）。
const CHECK_EVERY_MSEC := 10 * 60 * 1000
const APPLY_ARG := "--update-apply="
const FEED_ARG := "--update-feed="
const AUTO_ARG := "--update-auto"

var state := State.IDLE
var info: UpdateInfo
var error := ""
## 起動時に 1 回だけ見せる知らせ（更新できた・できなかった）。
var notice := ""

var _site := SITE
var _auto := false
var _http: HTTPRequest
var _checked_at := -CHECK_EVERY_MSEC
var _started_at := 0
var _last_bytes := 0
var _stall := 0.0
var _hash_task := -1
var _hash := ""


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not enabled():
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with(APPLY_ARG):
			_apply(a.trim_prefix(APPLY_ARG))
			return
		if a == AUTO_ARG:
			_auto = true
		elif a.begins_with(FEED_ARG + "http://127.0.0.1:"):
			_site = a.trim_prefix(FEED_ARG)


func _ready() -> void:
	set_process(false)
	if not enabled():
		return
	_read_pending()
	_clean_later()
	check()


## 書き出した Windows 版か（開発中のエディターからの起動や Mac では、自分を置き換えない）。
static func enabled() -> bool:
	return OS.has_feature("template") and OS.has_feature("windows")


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## 新しい版があり、押せば更新できる（途中・失敗を含む）。
func has_update() -> bool:
	return info != null


func busy() -> bool:
	return state in [State.DOWNLOADING, State.VERIFYING, State.RESTARTING]


# ---------------------------------------------------------------- 見に行く

func check() -> void:
	if not enabled() or state != State.IDLE or Time.get_ticks_msec() - _checked_at < CHECK_EVERY_MSEC:
		return
	_checked_at = Time.get_ticks_msec()
	_set_state(State.CHECKING)
	_http = _request_node()
	_http.timeout = CHECK_TIMEOUT
	_http.body_size_limit = 64 * 1024
	_http.request_completed.connect(_on_checked)
	if _http.request(_site + LATEST) != OK:
		_on_checked(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())


func _on_checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_drop_http()
	var found: UpdateInfo = null
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		found = UpdateInfo.parse(body.get_string_from_utf8())
	print("更新: いま %s、配布中 %s（結果 %d、応答 %d）" % [version(), found.version if found else "不明", result, code])
	if found == null or not UpdateInfo.is_newer(found.version, version()):
		_set_state(State.IDLE)
		if _auto:
			get_tree().quit(1)
		return
	info = found
	_set_state(State.AVAILABLE)
	if _auto:
		start()


# ---------------------------------------------------------------- 落とす

func start() -> void:
	if info == null or busy():
		return
	error = ""
	DirAccess.make_dir_recursive_absolute(DIR)
	var why := _cannot_write()
	if why != "":
		_fail(why)
		return
	_started_at = Time.get_ticks_msec()
	_last_bytes = 0
	_stall = 0.0
	_http = _request_node()
	_http.download_file = PART
	_http.download_chunk_size = 1 << 18
	_http.use_threads = true
	_http.request_completed.connect(_on_downloaded)
	_set_state(State.DOWNLOADING)
	set_process(true)
	if _http.request("%sdownload/v%s/%s" % [_site, info.version, info.file]) != OK:
		_fail("ダウンロードを始められませんでした")


## 途中でやめる。落としかけは捨てる。
func cancel() -> void:
	if state == State.DOWNLOADING:
		_drop_http()
		DirAccess.remove_absolute(PART)
		_set_state(State.AVAILABLE)
	elif state == State.FAILED:
		_set_state(State.AVAILABLE)


func downloaded() -> int:
	return _http.get_downloaded_bytes() if _http != null else 0


## 0.0〜1.0
func progress() -> float:
	return clampf(float(downloaded()) / float(info.size), 0.0, 1.0) if info != null else 0.0


## 残りの秒数の見込み。まだ分からなければ -1。
func seconds_left() -> int:
	var got := downloaded()
	var spent := Time.get_ticks_msec() - _started_at
	if got <= 0 or spent < 2000:
		return -1
	return int(float(info.size - got) * float(spent) / float(got) / 1000.0)


func open_page() -> void:
	OS.shell_open(SITE + "latest")


func _process(delta: float) -> void:
	if state == State.DOWNLOADING:
		var got := downloaded()
		_stall = 0.0 if got != _last_bytes else _stall + delta
		_last_bytes = got
		if _stall > STALL_SEC:
			_fail("ダウンロードが止まりました。通信の状態を確かめてください")
		elif got > info.size:
			_fail("届いたファイルの大きさが違います")
	elif state == State.VERIFYING and WorkerThreadPool.is_task_completed(_hash_task):
		WorkerThreadPool.wait_for_task_completion(_hash_task)
		_hash_task = -1
		if _hash == info.sha256:
			_restart()
		else:
			_fail("届いたファイルが壊れていました。もう一度試してください")


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_drop_http()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		print("更新: ダウンロードの失敗（結果 %d、応答 %d）" % [result, code])
		_fail("ダウンロードできませんでした。通信の状態を確かめてください")
		return
	_set_state(State.VERIFYING)
	_hash_task = WorkerThreadPool.add_task(func() -> void: _hash = FileAccess.get_sha256(PART))


# ---------------------------------------------------------------- 入れ替える

## 落とした exe に入れ替えを任せて、このゲームを終える。
func _restart() -> void:
	if FileAccess.file_exists(EXE):
		DirAccess.remove_absolute(EXE)
	if DirAccess.rename_absolute(PART, EXE) != OK:
		_fail("新しいゲームを用意できませんでした")
		return
	var f := FileAccess.open(PENDING, FileAccess.WRITE)
	if f == null:
		_fail("新しいゲームを用意できませんでした")
		return
	f.store_string(JSON.stringify({"version": info.version}))
	f.close()
	var args := PackedStringArray(["--headless", "--", APPLY_ARG + OS.get_executable_path()])
	if _auto:
		args.append(AUTO_ARG)
	if OS.create_process(ProjectSettings.globalize_path(EXE), args) <= 0:
		DirAccess.remove_absolute(PENDING)
		_fail("新しいゲームを起動できませんでした")
		return
	_set_state(State.RESTARTING)
	set_process(false)
	# 「再起動します」を読める間だけ待つ。入れ替え役は、このゲームが終わるまで待っている
	await get_tree().create_timer(0.0 if _auto else 1.2).timeout
	get_tree().quit()


## 入れ替え役（落とした exe が --update-apply 付きで起動されたとき）。画面は出さず、終わったら自分も消える。
func _apply(target: String) -> void:
	var swap := UpdateSwap.new()
	swap.log_path = LOG
	var why := swap.run(OS.get_executable_path(), target)
	if why != "":
		swap._say("失敗: " + why)
	# 失敗しても元のゲームは残っているので、どちらでも起動し直す（結果は次の起動が PENDING と自分の版を比べて伝える）
	var test_run := AUTO_ARG in OS.get_cmdline_user_args()
	OS.create_process(target, PackedStringArray(["--headless", "--quit-after", "120"]) if test_run else PackedStringArray())
	OS.kill(OS.get_process_id())


func _read_pending() -> void:
	if not FileAccess.file_exists(PENDING):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PENDING))
	DirAccess.remove_absolute(PENDING)
	var want := str((d as Dictionary).get("version", "")) if d is Dictionary else ""
	if want == version():
		notice = "ver %s に更新しました" % want
	else:
		notice = "更新できませんでした。もう一度試すか、配布ページから入れ直してください"
	print("更新: ", notice)


## 使い終わった exe を消す。入れ替え役が終わりきるまで消せないので、少し待つ。
func _clean_later() -> void:
	await get_tree().create_timer(4.0).timeout
	if busy():
		return
	for path: String in [EXE, PART]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


## 書き込めない場所や、空きの足りない場所なら理由を返す。落とし始める前に確かめる。
func _cannot_write() -> String:
	var home := OS.get_executable_path().get_base_dir()
	var probe := home.path_join("update_check.tmp")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return "ゲームのフォルダに書き込めません。デスクトップなどへ移してから試してください"
	f.close()
	DirAccess.remove_absolute(probe)
	for place: String in [home, DIR]:
		var d := DirAccess.open(place)
		# 同じドライブなら、落とした分と写す分で 2 つ要る
		if d != null and d.get_space_left() < info.size * 2 + 100_000_000:
			return "ディスクの空きが足りません（約 %d MB 必要です）" % UpdateInfo.megabytes(info.size * 2 + 100_000_000)
	return ""


func _fail(why: String) -> void:
	_drop_http()
	DirAccess.remove_absolute(PART)
	set_process(false)
	error = why
	print("更新: 失敗: ", why)
	_set_state(State.FAILED)
	if _auto:
		get_tree().quit(1)


func _request_node() -> HTTPRequest:
	var h := HTTPRequest.new()
	h.accept_gzip = false
	add_child(h)
	return h


func _drop_http() -> void:
	if _http != null:
		_http.cancel_request()
		_http.queue_free()
		_http = null


func _set_state(s: State) -> void:
	state = s
	changed.emit()
