class_name OnlineHud
extends Control
## オンライン協力の重ね表示。戦闘の外では仲間のいる場所と票、戦闘では待たせている残り時間、それと知らせの一言。
## 見せるだけで、入力は受けない。

const CHIP := Vector2(300.0, 58.0)
const SAY_TIME := 4.0

var online: OnlineRun
## 全員を待っている間の一言。空なら出さない。
var waiting := ""

var _says: Array[Dictionary] = []   # { text, color, age }
var _clock := 0.0
## 顔の絵を持ち続ける（描くたびに読むと、ほかで使っていない絵は描く前に消えて、ただの四角になる）。
static var _portraits := {}


static func portrait_of(character: String) -> Texture2D:
	if not _portraits.has(character):
		_portraits[character] = (load("res://data/characters/%s.tres" % character) as CharacterData).portrait
	return _portraits[character]


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func say(text: String, color: Color) -> void:
	_says.append({"text": text, "color": color, "age": 0.0})
	if _says.size() > 4:
		_says.pop_front()
	AudioManager.play(&"ui_select", -8.0)


func _process(delta: float) -> void:
	_clock += delta
	for s in _says:
		s.age += delta
	_says = _says.filter(func(s: Dictionary) -> bool: return s.age < SAY_TIME)
	visible = online.active() or not _says.is_empty()
	if visible:
		queue_redraw()


func _draw() -> void:
	var sans := GameTheme.sans(true)
	if online.active():
		if not online.main.is_in_battle():
			_members()
		elif online.waited > OnlineRun.TURN_LIMIT - OnlineRun.TURN_WARN:
			var left := ceili(maxf(OnlineRun.TURN_LIMIT - online.waited, 0.0))
			_banner("みんなが待っている　あと %d 秒" % left, 206.0, GameTheme.BAD if left <= 15 else GameTheme.HILITE)
		if waiting != "":
			_banner(waiting + "…", size.y * 0.5, GameTheme.HILITE)
	for i in _says.size():
		var s := _says[i]
		var a := clampf((SAY_TIME - s.age) * 2.0, 0.0, 1.0) * clampf(s.age * 6.0, 0.0, 1.0)
		var w := sans.get_string_size(s.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var r := Rect2((size.x - w) * 0.5 - 22.0, 262.0 + i * 52.0, w + 44.0, 44.0)
		draw_rect(r, Color(OrnateDraw.BACK, 0.85 * a))
		draw_rect(Rect2(r.position, Vector2(4, r.size.y)), Color(s.color, a))
		OrnateDraw.text(self, sans, r.position + Vector2(22, 31), s.text, 24, Color(GameTheme.TEXT, a))


func _banner(text: String, y: float, color: Color) -> void:
	var f := GameTheme.serif()
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	var r := Rect2((size.x - w) * 0.5 - 34.0, y - 26.0, w + 68.0, 52.0)
	OrnateDraw.frame(self, r)
	OrnateDraw.text(self, f, Vector2(r.position.x + 34.0, y + 10.0), text, 28, color)


## 仲間の札。左上の見出しの下に積む（下の札や操作の説明には重ねない）。
func _members() -> void:
	var seats: Array = online.session.roster.keys()
	seats.sort()
	var sans := GameTheme.sans(true)
	var y := 196.0
	for s: int in seats:
		var who: Dictionary = online.session.roster[s]
		var r := Rect2(Vector2(28.0, y), CHIP)
		y += CHIP.y + 6.0
		var voted: bool = online.session.votes.has(s)
		var dim := 1.0 if who.here else 0.45
		draw_rect(r, Color(OrnateDraw.BACK, 0.9 * dim))
		draw_rect(r, Color(GameTheme.MANA if voted else GameTheme.GOLD, (0.8 if voted else 0.4) * dim), false, 1.5)
		draw_rect(Rect2(r.position + Vector2(CHIP.x - 14.0, 8.0), Vector2(6.0, CHIP.y - 16.0)), Color(MapInk.ink_of(s), dim))   # マップの線の色
		draw_texture_rect(portrait_of(who.character), Rect2(r.position + Vector2(5, 5), Vector2(48, 48)), false, NetParty.seat_tint(s) * Color(dim, dim, dim))
		var title := str(who.name) + ("（あなた）" if s == online.session.my_seat else "")
		OrnateDraw.text(self, GameTheme.serif(), r.position + Vector2(64, 25), title, OrnateDraw.fit(GameTheme.serif(), title, 19, CHIP.x - 72), Color(GameTheme.TEXT, dim))
		var line: String = "部屋を出た" if not who.here else ("%sへ行きたい" % online.main.run_overlay.node_text(online.session.votes[s]) if voted else str(who.where))
		OrnateDraw.text(self, sans, r.position + Vector2(64, 48), line, OrnateDraw.fit(sans, line, 17, CHIP.x - 72), Color(GameTheme.MANA if voted else GameTheme.SUB, dim))
