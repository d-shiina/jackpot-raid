extends Control
## 試作の一覧。1・2・3 で選ぶ。

const ITEMS := [
	["1", "運命の奔流", "奥から流れてくる物を、3 本の道で 1 つずつ掴む。掴んだ物は、その道の敵へ飛ぶ。", "res://lab/torrent.tscn"],
	["2", "運命の檻", "敵を囲んで回る 3 つの輪を止める。主人公から敵への射線に並んだ物が、そのまま撃ち込まれる。", "res://lab/cage.tscn"],
	["3", "運命の坩堝", "手持ちの物がすべて見える輪から 3 つ掴む。3 つは融合して 1 つの武器になり、敵を撃つ。", "res://lab/crucible.tscn"],
]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.06, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 120
	box.offset_top = 90
	box.offset_right = -120
	box.add_theme_constant_override("separation", 26)
	add_child(box)
	var t := Label.new()
	t.text = "3D ならではのスロット  ─  操作できる試作"
	t.add_theme_font_size_override("font_size", 52)
	t.add_theme_color_override("font_color", Color(0.95, 0.74, 0.30))
	box.add_child(t)
	var s := Label.new()
	s.text = "数字キーで選ぶ。どの試作でも  1 リーチ / 2 大当たり / 3 RUSH / 4 上位 RUSH / 5 RUSH 終了 / 0 自動プレイ / Esc でここへ戻る"
	s.add_theme_font_size_override("font_size", 22)
	s.add_theme_color_override("font_color", Color(0.7, 0.85, 0.8))
	box.add_child(s)
	for it in ITEMS:
		var b := Button.new()
		b.text = "  %s   %s\n        %s" % [it[0], it[1], it[2]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 30)
		b.custom_minimum_size.y = 130
		var path: String = it[3]
		b.pressed.connect(func() -> void: get_tree().change_scene_to_file(path))
		box.add_child(b)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_1: get_tree().change_scene_to_file(ITEMS[0][3])
			KEY_2: get_tree().change_scene_to_file(ITEMS[1][3])
			KEY_3: get_tree().change_scene_to_file(ITEMS[2][3])
			KEY_ESCAPE: get_tree().quit()
