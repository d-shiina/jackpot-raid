class_name SlotStage
extends Node2D
## スロット1台ぶんの舞台一式（背景・カメラ・筐体・演出の進行役）。
## 通常のゲーム画面と演出テストシーンの両方がこれをインスタンスして使う。
## 原点が筐体のリール窓の中心。

const BG_SHADER := preload("res://shaders/background.gdshader")

## カメラの注視点（筐体全体が画面中央に来るよう、少し下げている）。
@export var camera_offset: Vector2 = Vector2(0.0, 48.0)

var cabinet: SlotCabinet
var camera: ScreenShake
var director: FxDirector
var flash: FlashOverlay
var fx_layer: Node2D

var _bg_mat: ShaderMaterial
var _time := 0.0


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -10
	add_child(bg_layer)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_mat = ShaderMaterial.new()
	_bg_mat.shader = BG_SHADER
	bg.material = _bg_mat
	_bg_mat.set_shader_parameter("linear_out", RenderInfo.linear_canvas(get_viewport()))
	bg_layer.add_child(bg)

	camera = ScreenShake.new()
	camera.position = camera_offset
	add_child(camera)
	camera.make_current()

	cabinet = SlotCabinet.new()
	add_child(cabinet)

	fx_layer = Node2D.new()
	fx_layer.z_index = 20
	add_child(fx_layer)

	flash = FlashOverlay.new()
	add_child(flash)

	director = FxDirector.new()
	add_child(director)
	director.bind(cabinet, camera, flash, fx_layer)


func _process(delta: float) -> void:
	_time += delta
	_bg_mat.set_shader_parameter("time_sec", _time)
