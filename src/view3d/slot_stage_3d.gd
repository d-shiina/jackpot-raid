class_name SlotStage3D
extends Node3D
## 3D のスロット1台ぶんの舞台一式（環境・照明・背景・筐体・カメラ・演出の進行役）。
## 通常のゲーム画面と演出テストシーンの両方がこれをインスタンスして使う。

## カメラの定位置。プレイヤーが筐体の前に座った視点。
@export var camera_position: Vector3 = Vector3(0.0, 1.86, 4.4)
@export var camera_target: Vector3 = Vector3(0.0, 1.60, 0.0)
@export var camera_fov: float = 40.0
## 筐体の大きさ（ディーラーや背景との釣り合いをここで決める）。
@export var cabinet_scale: float = 1.30

var cabinet: Cabinet3D
var camera: CameraRig3D
var director: FxDirector3D
var flash: FlashOverlay
var backdrop: Backdrop3D
var fx_layer: Node3D
var hud_fx: CanvasLayer
var key_light: DirectionalLight3D
var sky_fill: DirectionalLight3D
var environment: Environment
var boss: Boss3D
var battle_camera: BattleCameraController

const CAMERA_CONFIG := preload("res://data/battle_camera.tres")
## 敵（3D の番人）の位置。筐体の向こうに浮かぶ。
@export var boss_position: Vector3 = Vector3(0.0, 1.5, -3.6)


func _ready() -> void:
	var env := Environment.new()
	environment = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.47, 0.67, 0.89)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.80, 0.95)
	env.ambient_light_energy = 0.70
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.25
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	# 日差し: 左上手前からの暖かい光。木漏れ日のような影を落とす。
	key_light = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	key_light.light_color = Color(1.0, 0.93, 0.78)
	key_light.light_energy = 0.66
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = 14.0
	add_child(key_light)
	# 空からの照り返し（影の側を青く持ち上げる）
	sky_fill = DirectionalLight3D.new()
	sky_fill.rotation_degrees = Vector3(-30.0, -150.0, 0.0)
	sky_fill.light_color = Color(0.62, 0.78, 1.0)
	sky_fill.light_energy = 0.25
	add_child(sky_fill)

	backdrop = Backdrop3D.new()
	backdrop.sun = key_light
	backdrop.sun_energy = key_light.light_energy
	add_child(backdrop)

	cabinet = Cabinet3D.new()
	cabinet.scale = Vector3.ONE * cabinet_scale
	cabinet.position = Vector3(0.0, 0.0, 0.0)
	add_child(cabinet)

	# 敵は 3D の番人。以前の 1 枚絵のディーラーは隠す（素材は残してある）。
	boss = Boss3D.new()
	boss.position = boss_position
	add_child(boss)
	if backdrop.dealer:
		backdrop.dealer.visible = false

	fx_layer = Node3D.new()
	add_child(fx_layer)

	camera = CameraRig3D.new()
	add_child(camera)
	camera.setup(camera_position, camera_target, camera_fov)
	camera.make_current()
	battle_camera = BattleCameraController.new()
	add_child(battle_camera)
	battle_camera.setup(camera, CAMERA_CONFIG)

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
