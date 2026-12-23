class_name GameTheme
extends RefCounted
## UI のデザインシステム（docs/UI_DESIGN.md）。色・文字サイズ・書体をここだけで決める。
## コンセプトは「古代文明と精密な魔導機械の融合」。見た目だけで、結果には関わらない。

const BG := Color("0C1920")
const PANEL := Color("102B30")
const GOLD := Color("D8B56A")
const HILITE := Color("FFE5A0")
const TEXT := Color("F3EFE3")
const SUB := Color("AAB9BD")
const MANA := Color("4DE3CF")
const GOOD := Color("7FE0A0")
const BAD := Color("FF8A78")
const INK := Color("1A1408")

## 1920×1080 基準の文字サイズ。
const SIZE_TITLE := 40
const SIZE_HEADING := 30
const SIZE_BODY := 22
const SIZE_NOTE := 18
const SIZE_BUTTON := 24

## アニメーションの時間（秒）と倍率。
const HOVER_TIME := 0.12
const HOVER_SCALE := 1.03
const PRESS_TIME := 0.07
const PRESS_SCALE := 0.97
const PANEL_TIME := 0.20
const SCREEN_TIME := 0.30

const DIR := "res://assets/ui/"

static var _serif: Font
static var _sans: Font
static var _sans_bold: Font


## タイトル用の明朝体。
static func serif() -> Font:
	if _serif == null:
		_serif = load("res://assets/fonts/ShipporiMincho-ExtraBold.ttf")
	return _serif


## 説明文・数値用のゴシック体。
static func sans(bold: bool = false) -> Font:
	if _sans == null:
		_sans = _with_fallback("res://assets/fonts/ZenKakuGothicNew-Medium.ttf")
		_sans_bold = _with_fallback("res://assets/fonts/ZenKakuGothicNew-Bold.ttf")
	return _sans_bold if bold else _sans


static func _with_fallback(path: String) -> Font:
	var v := FontVariation.new()
	v.base_font = load(path)
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Hiragino Sans", "Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	v.fallbacks = [sys]
	return v


static func texture(name: String) -> Texture2D:
	return load(DIR + name + ".png") as Texture2D


static func icon(name: String) -> Texture2D:
	return load(DIR + "icons/" + name + ".svg") as Texture2D


## NinePatch 相当の StyleBox（edge = 伸ばさない縁、pad = 画像の外側にある影の幅、content = 中身の余白）。
static func patch(name: String, edge: int, pad: int, content: Vector2) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = texture(name)
	sb.set_texture_margin_all(edge + pad)
	sb.set_expand_margin_all(pad)
	sb.content_margin_left = content.x
	sb.content_margin_right = content.x
	sb.content_margin_top = content.y
	sb.content_margin_bottom = content.y
	return sb


## ラベル。kind は &"title" / &"heading" / &"body" / &"note" / &"number"。
static func label(text: String, kind: StringName = &"body", color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	var size: int = {&"title": SIZE_TITLE, &"heading": SIZE_HEADING, &"body": SIZE_BODY, &"note": SIZE_NOTE, &"number": SIZE_HEADING}.get(kind, SIZE_BODY)
	l.add_theme_font_override("font", serif() if (kind == &"title" or kind == &"heading") else sans(kind == &"number"))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0.02, 0.05, 0.06, 0.7))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 3 if size >= SIZE_HEADING else 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 次のフレームで操作の焦点を当てる。その間に画面が描き直されて部品が外れていたら何もしない
## （ツリーの外の部品に grab_focus するとエラーになるため）。
static func focus_later(c: Control) -> void:
	if c == null:
		return
	(func() -> void:
		if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree() and c.focus_mode != Control.FOCUS_NONE:
			c.grab_focus()).call_deferred()
