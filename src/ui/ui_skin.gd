class_name UiSkin
extends RefCounted
## 画面の枠・札・ボタンの見た目をまとめる（古代の賭場: 深緑の石、真鍮、ターコイズ、刻印文字）。
## 素材は tools/art/build_ui_skin.py が assets/art/ui/ へ作る。見た目だけで、結果には関わらない。

const INK := Color(0.96, 0.93, 0.82)
const INK_DIM := Color(0.74, 0.80, 0.72)
const GOLD := Color(0.86, 0.70, 0.36)
const GOLD_LIGHT := Color(1.0, 0.88, 0.55)
const TURQUOISE := Color(0.36, 0.90, 0.82)
const ENGRAVE := Color(0.16, 0.10, 0.04)
const GOOD := Color(0.55, 0.95, 0.80)
const BAD := Color(1.0, 0.55, 0.45)

const DIR := "res://assets/art/ui/"


static func _tex(name: String) -> Texture2D:
	return load(DIR + name + ".png") as Texture2D


static func _patch(name: String, edge: int, content: int, tile: bool = true) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = _tex(name)
	sb.set_texture_margin_all(edge)
	sb.set_content_margin_all(content)
	if tile:
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return sb


## 大きな板（画面いっぱいの石板）。
static func panel(content: int = 44) -> StyleBoxTexture:
	return _patch("panel", 40, content)


## 選択肢の札。
static func card(enabled: bool = true, content: int = 18) -> StyleBoxTexture:
	return _patch("card" if enabled else "card_dim", 14, content, false)


## 戦闘 HUD の小さな下地。
static func plate(content: int = 12) -> StyleBoxTexture:
	return _patch("hud_plate", 14, content, false)


## 真鍮のボタン。
static func style_button(b: Button, margin: int = 14) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := _patch("button_" + state, 12, margin, false)
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", ENGRAVE)
	b.add_theme_color_override("font_hover_color", Color(0.10, 0.06, 0.02))
	b.add_theme_color_override("font_pressed_color", Color(0.98, 0.94, 0.80))
	b.add_theme_color_override("font_disabled_color", Color(0.62, 0.52, 0.36, 0.75))
	b.add_theme_color_override("font_focus_color", ENGRAVE)


## 架空文字の帯（横に繰り返す。素材の高さは 30）。
static func glyph_strip(alpha: float = 0.5) -> TextureRect:
	var t := TextureRect.new()
	t.texture = _tex("glyph_strip")
	t.stretch_mode = TextureRect.STRETCH_TILE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.custom_minimum_size.y = 30
	t.modulate = Color(1, 1, 1, alpha)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## 見出しの下に入れる罫線（真鍮の線＋中央のターコイズ）。
static func rule() -> Control:
	var r := UiRule.new()
	r.custom_minimum_size.y = 14
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
