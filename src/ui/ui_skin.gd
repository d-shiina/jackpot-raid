class_name UiSkin
extends RefCounted
## 以前の画面が使う枠・札・ボタンの窓口。見た目は新しいデザインシステム（GameTheme、docs/UI_DESIGN.md）に統一してある。見た目だけで、結果には関わらない。

const INK := GameTheme.TEXT
const INK_DIM := GameTheme.SUB
const GOLD := GameTheme.GOLD
const GOLD_LIGHT := GameTheme.HILITE
const TURQUOISE := GameTheme.MANA
const ENGRAVE := GameTheme.TEXT
const GOOD := GameTheme.GOOD
const BAD := GameTheme.BAD

const DIR := "res://assets/art/ui/"


static func _tex(name: String) -> Texture2D:
	return load(DIR + name + ".png") as Texture2D


## 大きな板。新しい部品（OrnamentPanel）と同じ素材を使う。
static func panel(content: int = 44) -> StyleBoxTexture:
	return GameTheme.patch("panel", 18, 24, Vector2(content, content))


## 選択肢の札。
static func card(enabled: bool = true, content: int = 18) -> StyleBoxTexture:
	return GameTheme.patch("card" if enabled else "card_disabled", 18, 20, Vector2(content + 4, content))


## HUD の小さな下地。
static func plate(content: int = 12) -> StyleBoxTexture:
	return GameTheme.patch("chip", 14, 12, Vector2(content + 4, content))


## ボタン（FantasyButton と同じ見た目。濃い青緑の面に細い金の縁）。
static func style_button(b: Button, margin: int = 14) -> void:
	var states := {"normal": "button_normal", "hover": "button_hover", "pressed": "button_pressed",
		"disabled": "button_disabled", "focus": "button_hover"}
	for state: String in states:
		b.add_theme_stylebox_override(state, GameTheme.patch(states[state], 14, 12, Vector2(margin + 10, margin - 4)))
	b.add_theme_font_override("font", GameTheme.sans(true))
	b.add_theme_color_override("font_color", GameTheme.TEXT)
	b.add_theme_color_override("font_hover_color", GameTheme.HILITE)
	b.add_theme_color_override("font_pressed_color", GameTheme.TEXT)
	b.add_theme_color_override("font_focus_color", GameTheme.HILITE)
	b.add_theme_color_override("font_disabled_color", Color(GameTheme.SUB, 0.55))


## 以前は架空文字の帯。新しいデザインでは使わないので、細い余白だけを返す。
static func glyph_strip(_alpha: float = 0.5) -> Control:
	var t := Control.new()
	t.custom_minimum_size.y = 6
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## 見出しの下に入れる罫線（真鍮の線＋中央のターコイズ）。
static func rule() -> Control:
	var r := UiRule.new()
	r.custom_minimum_size.y = 14
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
