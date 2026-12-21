extends Node
## 通常のゲーム画面（Phase 1A: 3D スロット筐体単体）。
## SPACE レバーオン / J・K・L 停止 / F1 デバッグ表示 / F2 演出テストへ

const FX_TEST_SCENE := "res://scenes/fx_test_3d.tscn"

@onready var stage: SlotStage3D = $SlotStage

var _debug: DebugPanel


func _ready() -> void:
	var hud := CanvasLayer.new()
	hud.layer = 10
	add_child(hud)
	var hint := Label.new()
	hint.text = "SPACE：レバーオン　　J / K / L：左・中・右リール停止　　F1：デバッグ　　F2：演出テスト"
	hint.add_theme_font_size_override("font_size", 22)
	hint.add_theme_color_override("font_color", Color(0.94, 0.90, 0.78, 0.75))
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hint.add_theme_constant_override("outline_size", 6)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.position.y -= 14
	hud.add_child(hint)
	_debug = DebugPanel.new()
	_debug.cabinet = stage.cabinet
	_debug.position = Vector2(20, 20)
	_debug.visible = false
	hud.add_child(_debug)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		_debug.visible = not _debug.visible
	elif event.is_action_pressed(&"toggle_fx_test"):
		AudioManager.stop_loop(&"reel_loop")
		get_tree().change_scene_to_file(FX_TEST_SCENE)
