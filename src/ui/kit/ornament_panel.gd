class_name OrnamentPanel
extends PanelContainer
## 装飾パネル（NinePatch: 柔らかい影、グラデーション、細い金の縁、内側のハイライト）。
## style は &"panel"（内側の線と四隅の菱形つき）/ &"chip"（小さな板）/ &"card" 系。
## blur を true にすると、パネルの背後だけをぼかす。

var style: StringName = &"panel"
var blur := false
var content := Vector2(28, 22)

var _blur_rect: ColorRect

const STYLES := {
	&"panel": [18, 24], &"chip": [14, 12], &"card": [18, 20], &"card_selected": [18, 20], &"card_disabled": [18, 20],
}


static func make(p_style: StringName = &"panel", p_content: Vector2 = Vector2(28, 22), p_blur: bool = false) -> OrnamentPanel:
	var p := OrnamentPanel.new()
	p.style = p_style
	p.content = p_content
	p.blur = p_blur
	return p


func _ready() -> void:
	set_style(style)
	if blur:
		_blur_rect = ColorRect.new()
		_blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_blur_rect.show_behind_parent = true
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/ui_blur.gdshader")
		_blur_rect.material = mat
		add_child(_blur_rect, false, Node.INTERNAL_MODE_BACK)
		_blur_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		resized.connect(_fit_blur)
		_fit_blur()


func _fit_blur() -> void:
	if _blur_rect:
		_blur_rect.position = Vector2.ZERO
		_blur_rect.size = size


func set_style(p_style: StringName) -> void:
	style = p_style
	var def: Array = STYLES.get(style, STYLES[&"panel"])
	add_theme_stylebox_override("panel", GameTheme.patch(String(style), def[0], def[1], content))


## 表示のアニメーション（200ms。下から少し上がりながら現れる）。
func appear(delay: float = 0.0) -> void:
	modulate.a = 0.0
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(self, "modulate:a", 1.0, GameTheme.PANEL_TIME)
