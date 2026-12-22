class_name RareCutIn
extends Control
## レア敵が乱入したときのカットイン。斜めの帯が画面を横切り、敵の名前と特徴を出して消える。押しても何も起きない（入力を止めない）。

const TINT := Color(1.0, 0.72, 0.20)
const BAND := 210.0
const HOLD := 1.45

var _name := ""
var _text := ""
var _t := 0.0


static func create(data: EnemyData) -> RareCutIn:
	var c := RareCutIn.new()
	c._name = data.display_name
	c._text = data.trait_text if data.trait_text != "" else data.lore
	return c


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_t += delta / maxf(Engine.time_scale, 0.01)
	if _t > HOLD + 0.6:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var open := ease(clampf(_t / 0.22, 0.0, 1.0), 0.25)
	var shut := ease(clampf((_t - HOLD) / 0.35, 0.0, 1.0), 3.0)
	var h := BAND * open * (1.0 - shut)
	if h < 1.0:
		return
	var a := 1.0 - shut
	var w := size.x + 400.0
	draw_set_transform(Vector2(size.x * 0.5, size.y * 0.66), deg_to_rad(-4.0))
	draw_rect(Rect2(-w * 0.5, -h * 0.5, w, h), Color(0.03, 0.025, 0.05, 0.88 * a))
	# 帯の中を流れる光の筋
	for i in 16:
		var y := -h * 0.5 + h * fposmod(i * 0.381, 1.0)
		var x := fposmod(i * 317.0 + _t * (900.0 + 120.0 * (i % 5)), w + 500.0) - w * 0.5 - 500.0
		draw_line(Vector2(x, y), Vector2(x + 260.0 + 40.0 * (i % 4), y), Color(TINT, 0.14 * a), 2.0)
	for s: float in [-1.0, 1.0]:
		draw_line(Vector2(-w * 0.5, s * h * 0.5), Vector2(w * 0.5, s * h * 0.5), Color(TINT, 0.95 * a), 4.0, true)
		draw_line(Vector2(-w * 0.5, s * (h * 0.5 - 10.0)), Vector2(w * 0.5, s * (h * 0.5 - 10.0)), Color(TINT, 0.40 * a), 1.5, true)
	var slide := 90.0 * (1.0 - ease(clampf((_t - 0.08) / 0.35, 0.0, 1.0), 0.2))
	var ink := clampf((_t - 0.10) / 0.14, 0.0, 1.0) * a
	var sans := GameTheme.sans(true)
	var serif := GameTheme.serif()
	_centered(sans, "乱入 ─ 運命の輪から外れた者", 26, Vector2(-slide * 2.0, -52), Color(TINT, ink))
	_centered(serif, _name, 76, Vector2(slide * 2.0, 28), Color(1.0, 0.96, 0.86, ink))
	_centered(sans, _text, OrnateDraw.fit(sans, _text, 24, size.x * 0.82), Vector2(-slide, 76), Color(0.90, 0.88, 0.82, ink))


func _centered(font: Font, s: String, px: int, at: Vector2, color: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	OrnateDraw.text(self, font, at - Vector2(w * 0.5, 0), s, px, color)
