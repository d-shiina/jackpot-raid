class_name SlotStage3D
extends Node3D
## 3D のスロット1台ぶんの舞台一式（環境・照明・背景・筐体・カメラ・演出の進行役）。
## 通常のゲーム画面と演出テストシーンの両方がこれをインスタンスして使う。

## カメラの定位置。プレイヤーが筐体の前に座った視点。
@export var camera_position: Vector3 = Vector3(0.0, 1.60, 3.0)
@export var camera_target: Vector3 = Vector3(0.0, 0.98, 0.4)
@export var camera_fov: float = 37.0

var cabinet: Cabinet3D
var camera: CameraRig3D
var director: FxDirector3D
var flash: FlashOverlay
var backdrop: Backdrop3D
var fx_layer: Node3D
var hud_fx: CanvasLayer
var key_light: DirectionalLight3D


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.045, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.52, 0.52)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.22, 0.24)
	env.fog_density = 0.035
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	# 主光源: 左上手前からの暖かい光。影で立体感を出す。
	key_light = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
	key_light.light_color = Color(1.0, 0.90, 0.74)
	key_light.light_energy = 1.0
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = 12.0
	add_child(key_light)
	# 補助光: 奥からの青緑の縁取り
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20.0, 160.0, 0.0)
	rim.light_color = Color(0.3, 0.95, 0.9)
	rim.light_energy = 0.5
	add_child(rim)

	backdrop = Backdrop3D.new()
	add_child(backdrop)

	cabinet = Cabinet3D.new()
	cabinet.position = Vector3(0.0, 0.0, 0.0)
	add_child(cabinet)

	fx_layer = Node3D.new()
	add_child(fx_layer)

	camera = CameraRig3D.new()
	add_child(camera)
	camera.setup(camera_position, camera_target, camera_fov)
	camera.make_current()

	flash = FlashOverlay.new()
	add_child(flash)
	hud_fx = CanvasLayer.new()
	hud_fx.layer = 5
	add_child(hud_fx)

	director = FxDirector3D.new()
	director.backdrop = backdrop
	director.hud_fx = hud_fx
	add_child(director)
	director.bind(cabinet, camera, flash, fx_layer)
