class_name BattleLcdOverlay
extends Control
## 上部液晶に重ねる情報（敵の名前・HP・次の行動、自分の HP とブロック）。1280×720 で描き、画面ではおよそ半分の大きさで見える。

signal redraw_needed

const ICONS := "res://assets/art/symbols/%s.png"

var _name := ""
var _hp := 0.0
var _hp_shown := 0.0
var _hp_max := 1
var _block := 0
var _intent := ""
var _intent_sub := ""
var _intent_icon: Texture2D
var _intent_color := GameTheme.BAD
var _player_hp := 0
var _player_max := 1
var _player_block := 0
var _shield: Texture2D = load(ICONS % &"shield")
var _tween: Tween


## 行動予告の見せ方 { icon, text, color }。液晶と全画面の戦闘で同じものを使う。
static func intent_view(battle: Battle) -> Dictionary:
	var i := battle.enemy_intent()
	var charge := Color(1.0, 0.72, 0.30)
	var guard := Color(0.50, 0.72, 1.0)
	var bad := Color(0.78, 0.58, 0.98)
	match i.kind:
		&"attack": return {"icon": &"sword", "text": "%s　%d" % [i.label, i.damage], "color": GameTheme.BAD}
		&"multi_attack": return {"icon": &"sword", "text": "%s　%d×%d" % [i.label, i.damage, i.hits], "color": GameTheme.BAD}
		&"charge": return {"icon": &"bolt", "text": "力をためている（次は%s）" % (i.next_label if i.next_label != "" else "大技"), "color": charge}
		&"guard": return {"icon": &"shield", "text": "%s　+%d" % [i.label, i.value], "color": guard}
		&"buff": return {"icon": &"gem", "text": "%s　攻撃 +%d%%" % [i.label, i.value], "color": charge}
		&"poison": return {"icon": &"skull", "text": "%s　毒 %d" % [i.label, i.value], "color": bad}
		&"jam": return {"icon": &"skull", "text": "%s　回転 −%d" % [i.label, i.value], "color": bad}
	return {"icon": &"blank", "text": str(i.label), "color": guard}


## hold_player が真なら、自分の HP は更新しない（敵の攻撃が届くまで待つとき）。
func sync(battle: Battle, hold_player: bool = false) -> void:
	_name = battle.enemy_name
	_hp_max = battle.enemy_max_hp
	_block = battle.enemy_block
	var v := intent_view(battle)
	_intent = v.text
	_intent_color = v.color
	_intent_icon = load(ICONS % v.icon)
	_intent_sub = "攻撃力 +%d%%" % battle.enemy_strength_percent if battle.enemy_strength_percent > 0 else ""
	if not hold_player:
		_player_hp = battle.player_hp
		_player_max = battle.player_max_hp
		_player_block = battle.player_block
	if _tween:
		_tween.kill()
	if _hp_shown <= 0.0 or battle.enemy_hp > _hp_shown:
		_hp_shown = battle.enemy_hp
	_hp = battle.enemy_hp
	if _hp_shown > _hp:
		_tween = create_tween().set_ignore_time_scale(true)
		_tween.tween_interval(0.25)
		_tween.tween_method(func(x: float) -> void:
			_hp_shown = x
			_refresh(), _hp_shown, _hp, 0.35)
	_refresh()


func _refresh() -> void:
	queue_redraw()
	redraw_needed.emit()


func _draw() -> void:
	var serif := GameTheme.serif()
	var sans := GameTheme.sans(true)
	# 上: 敵の名前と HP
	_shade(Rect2(0, 0, size.x, 150), true)
	_text(serif, Vector2(40, 62), _name, 50, GameTheme.HILITE)
	if _intent_sub != "":
		_text(sans, Vector2(56 + serif.get_string_size(_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x, 60), _intent_sub, 34, Color(1.0, 0.72, 0.30))
	_bar(Rect2(40, 84, size.x - 80, 40), _hp / _hp_max, _hp_shown / _hp_max, Color(0.88, 0.27, 0.22))
	var hp := "%d / %d" % [int(_hp), _hp_max]
	_text(sans, Vector2(size.x * 0.5 - sans.get_string_size(hp, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x * 0.5, 117), hp, 36, Color.WHITE)
	if _block > 0:
		var b := "ブロック %d" % _block
		_text(sans, Vector2(size.x - 40 - sans.get_string_size(b, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x, 62), b, 40, Color(0.62, 0.80, 1.0))
	# 下: 次の行動（左）と自分の HP（右）
	_shade(Rect2(0, size.y - 128, size.x, 128), false)
	if _intent_icon != null:
		_icon(_intent_icon, Vector2(72, size.y - 58), 40)
	_text(sans, Vector2(126, size.y - 40), _intent, 46, _intent_color.lightened(0.2))
	var p := "HP %d / %d" % [_player_hp, _player_max]
	var w := sans.get_string_size(p, HORIZONTAL_ALIGNMENT_LEFT, -1, 38).x
	var x := size.x - 40 - w
	_text(sans, Vector2(x, size.y - 52), p, 38, Color(0.72, 1.0, 0.80))
	_bar(Rect2(x, size.y - 38, w, 14), float(_player_hp) / _player_max, 0.0, Color(0.36, 0.82, 0.58))
	if _player_block > 0:
		_icon(_shield, Vector2(x - 122, size.y - 60), 32)
		_text(sans, Vector2(x - 84, size.y - 46), str(_player_block), 42, Color(0.70, 0.86, 1.0))


## 濃い色の絵柄でも読めるよう、リールの紙の色の丸に載せる。
func _icon(tex: Texture2D, at: Vector2, r: float) -> void:
	draw_circle(at, r, Color(0.90, 0.84, 0.68))
	draw_arc(at, r, 0, TAU, 36, GameTheme.GOLD, 4.0)
	draw_texture_rect(tex, Rect2(at - Vector2(r, r) * 0.92, Vector2(r, r) * 1.84), false)


func _shade(r: Rect2, from_top: bool) -> void:
	var a := Color(0.02, 0.07, 0.08, 0.82)
	var b := Color(0.02, 0.07, 0.08, 0.0)
	var c := PackedColorArray([a, a, b, b] if from_top else [b, b, a, a])
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), c)


func _bar(r: Rect2, ratio: float, lag: float, color: Color) -> void:
	draw_rect(r.grow(4), Color(0.80, 0.66, 0.38))
	draw_rect(r, Color(0.05, 0.08, 0.09))
	if lag > ratio:
		draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(lag, 0, 1), r.size.y)), Color(1.0, 0.86, 0.62))
	var f := Rect2(r.position, Vector2(r.size.x * clampf(ratio, 0, 1), r.size.y))
	draw_rect(f, color)
	draw_rect(Rect2(f.position, Vector2(f.size.x, f.size.y * 0.35)), Color(1, 1, 1, 0.22))


func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 12, Color(0.02, 0.05, 0.06, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
