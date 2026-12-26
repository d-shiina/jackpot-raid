class_name UpdatePanel
extends Control
## タイトルの「新しい版に更新」の窓。変わったところ → ダウンロード → 確認 → 再起動 を 1 枚で見せる。
## 仕事は Updater がする。キーとゲームパッドは TitleScreen から受け取る（Enter で主なボタン、Esc で閉じる・やめる）。

signal closed

const WIDTH := 1040.0
const BAR_HEIGHT := 14.0

var _head: Label
var _body: Label
var _bar: Control
var _status: Label
var _main_button: FantasyButton
var _page_button: FantasyButton
var _close_button: FantasyButton


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(GameTheme.BG, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := OrnamentPanel.make(&"panel", Vector2(48, 36))
	panel.custom_minimum_size.x = WIDTH
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	panel.add_child(column)
	_head = GameTheme.label("", &"title", GameTheme.HILITE)
	column.add_child(_head)
	_body = GameTheme.label("", &"body", GameTheme.TEXT)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = WIDTH - 96
	column.add_child(_body)
	_bar = Control.new()
	_bar.custom_minimum_size.y = BAR_HEIGHT
	_bar.draw.connect(_draw_bar)
	column.add_child(_bar)
	_status = GameTheme.label("", &"body", GameTheme.SUB)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = WIDTH - 96
	column.add_child(_status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	_page_button = _button(row, "配布ページを開く", Updater.open_page, false)
	_close_button = _button(row, "あとで", cancel, false)
	_main_button = _button(row, "更新する", accept, true)
	Updater.changed.connect(refresh)


## キーは TitleScreen が渡すので、ボタンはフォーカスを取らない（Enter が二重に効かないように）。
func _button(row: Container, caption: String, action: Callable, primary: bool) -> FantasyButton:
	var b := FantasyButton.make(caption, action, primary)
	row.add_child(b)
	b.focus_mode = Control.FOCUS_NONE
	return b


func open() -> void:
	if not Updater.has_update():
		return
	visible = true
	refresh()


func accept() -> void:
	if not visible or Updater.busy():
		return
	AudioManager.play(&"ui_select")
	Updater.start()


## ダウンロード中ならやめる。そうでなければ閉じる。再起動の間は何もしない。
func cancel() -> void:
	if not visible or Updater.state in [Updater.State.VERIFYING, Updater.State.RESTARTING]:
		return
	var was_loading: bool = Updater.state == Updater.State.DOWNLOADING
	Updater.cancel()
	if not was_loading:
		visible = false
		closed.emit()


func _process(_delta: float) -> void:
	if visible and Updater.state == Updater.State.DOWNLOADING:
		_show_progress()


func refresh() -> void:
	if not visible or not Updater.has_update():
		return
	var s: int = Updater.state
	var info: UpdateInfo = Updater.info
	_head.text = "ver %s が出ています" % info.version
	_body.text = info.notes
	_body.visible = info.notes != ""
	_bar.visible = Updater.busy()
	_status.add_theme_color_override("font_color", GameTheme.BAD if s == Updater.State.FAILED else GameTheme.SUB)
	_main_button.visible = not Updater.busy()
	_main_button.text = "もう一度" if s == Updater.State.FAILED else "更新する"
	_page_button.visible = s == Updater.State.FAILED
	_close_button.visible = not (s in [Updater.State.VERIFYING, Updater.State.RESTARTING])
	_close_button.text = {Updater.State.DOWNLOADING: "やめる", Updater.State.FAILED: "閉じる"}.get(s, "あとで")
	match s:
		Updater.State.DOWNLOADING: _show_progress()
		Updater.State.VERIFYING: _status.text = "届いたファイルを確かめています"
		Updater.State.RESTARTING: _status.text = "ゲームを閉じて入れ替えます。少し待つと、新しい版が開きます"
		Updater.State.FAILED: _status.text = Updater.error
		_: _status.text = "いまは ver %s。ダウンロードは約 %d MB。終わると自動で開き直します（セーブはそのまま）" % [Updater.version(), UpdateInfo.megabytes(info.size)]
	_bar.queue_redraw()


func _show_progress() -> void:
	var left: int = Updater.seconds_left()
	var tail := "" if left < 0 else "　　残り 約 %d 分" % ((left + 59) / 60) if left > 90 else "　　残り 約 %d 秒" % left
	_status.text = "ダウンロードしています　%d / %d MB%s" % [Updater.downloaded() / 1_000_000, UpdateInfo.megabytes(Updater.info.size), tail]
	_bar.queue_redraw()


func _draw_bar() -> void:
	var r := Rect2(Vector2.ZERO, _bar.size)
	_bar.draw_rect(r, Color(GameTheme.BG, 0.9))
	var p: float = Updater.progress() if Updater.state == Updater.State.DOWNLOADING else 1.0
	_bar.draw_rect(Rect2(0, 0, r.size.x * p, r.size.y), GameTheme.GOLD)
	_bar.draw_rect(r, Color(GameTheme.GOLD, 0.6), false, 1.5)


## 開いている間は、どのキーも後ろのメニューへ通さない。
func press_key(code: Key) -> void:
	match code:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: accept()
		KEY_ESCAPE, KEY_BACKSPACE: cancel()


func press_pad(button: JoyButton) -> void:
	match button:
		JOY_BUTTON_A: accept()
		JOY_BUTTON_B: cancel()
