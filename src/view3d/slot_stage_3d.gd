class_name SlotStage3D
extends Node3D
## 3D のスロット1台ぶんの舞台一式（環境・照明・背景・筐体・カメラ・演出の進行役）。
## 通常のゲーム画面と演出テストシーンの両方がこれをインスタンスして使う。

## カメラの定位置。プレイヤーが筐体の前に座った視点。
@export var camera_position: Vector3 = Vector3(0.0, 1.86, 4.4)
@export var camera_target: Vector3 = Vector3(0.0, 1.92, 0.0)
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
## いま中心にしている敵（BattleField3D.focus）。
var boss: Boss3D:
	get: return field.enemy if field != null else null
var battle_camera: BattleCameraController

const CAMERA_CONFIG := preload("res://data/battle_camera.tres")
## 突入で祭壇が沈む深さ。
const DIVE_DEPTH := 1.9
const BATTLE_CONFIG: BattleStageConfig = preload("res://data/battle_stage.tres")
## 筐体の向こうの空で、RUSH の輪や魔法陣を置く基準の位置。
@export var boss_position: Vector3 = Vector3(0.0, 1.5, -3.6)
## 3D の戦場。筐体のカメラからは見えない離れた場所に置く（同じ World3D なので光と敵は 1 つで済む）。
@export var field_position: Vector3 = Vector3(0.0, 0.0, 600.0)
var field: BattleField3D
## 背景いっぱいの戦場の映像と、左上（このターンの役）・右上（まとめ）の小さな表示。
var lcd: BattleLcd3D
var stock_panel: StockPanel
var forecast_panel: ForecastPanel
var _front_ui: CanvasLayer
var _front: Array[Node3D] = []


func _ready() -> void:
	var env := Environment.new()
	environment = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = BATTLE_CONFIG.fog_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = BATTLE_CONFIG.ambient_color
	env.ambient_light_energy = BATTLE_CONFIG.ambient_energy
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.25
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	# 筐体（約 5m）より奥は、闇へ沈める
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = BATTLE_CONFIG.fog_color
	env.fog_depth_begin = 7.5
	env.fog_depth_end = 26.0
	env.fog_density = 0.85
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	# 月明かり: 左上手前からの青緑の弱い光。主役は灯火と結晶（光の値は BattleStageConfig）。
	key_light = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	key_light.light_color = BATTLE_CONFIG.moon_color
	key_light.light_energy = BATTLE_CONFIG.moon_energy
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = 40.0
	key_light.light_cull_mask &= ~RuinHall.LAYER
	add_child(key_light)
	# 空からの照り返し（影の側を青く持ち上げる）
	sky_fill = DirectionalLight3D.new()
	sky_fill.rotation_degrees = Vector3(-30.0, -150.0, 0.0)
	sky_fill.light_color = BATTLE_CONFIG.fill_color
	sky_fill.light_energy = BATTLE_CONFIG.fill_energy
	sky_fill.light_cull_mask &= ~RuinHall.LAYER
	add_child(sky_fill)

	backdrop = Backdrop3D.new()
	backdrop.screen_only = true
	backdrop.sun = key_light
	backdrop.sun_energy = key_light.light_energy
	backdrop.base_tint = BATTLE_CONFIG.backdrop_tint
	add_child(backdrop)

	cabinet = Cabinet3D.new()
	cabinet.scale = Vector3.ONE * cabinet_scale
	cabinet.position = Vector3(0.0, 0.0, 0.0)
	add_child(cabinet)

	# 敵と味方は 3D の戦場にいる。筐体の画面では背景に映る。
	field = BattleField3D.new()
	field.position = field_position
	add_child(field)
	field.setup(BATTLE_CONFIG, env)
	_build_cabinet_front()
	# 筐体を手前の左右から照らす灯り
	for s: float in [-1.0, 1.0]:
		var lamp := OmniLight3D.new()
		lamp.light_color = BATTLE_CONFIG.lamp_color
		lamp.light_energy = BATTLE_CONFIG.cabinet_lamp_energy
		lamp.omni_range = 5.0
		lamp.position = Vector3(2.0 * s, 2.7, 2.6)
		add_child(lamp)
		_front.append(lamp)

	fx_layer = Node3D.new()
	add_child(fx_layer)

	camera = CameraRig3D.new()
	camera.cull_mask &= ~(BattleLcd3D.INSIDE_LAYER | BattleLcd3D.FRONT_LAYER)
	add_child(camera)
	camera.setup(camera_position, camera_target, camera_fov)
	camera.make_current()
	battle_camera = BattleCameraController.new()
	add_child(battle_camera)
	battle_camera.setup(camera, CAMERA_CONFIG)

	flash = FlashOverlay.new()
	add_child(flash)
	flash.use_lcd(lcd)
	hud_fx = CanvasLayer.new()
	hud_fx.layer = 5
	add_child(hud_fx)

	director = FxDirector3D.new()
	director.backdrop = backdrop
	director.hud_fx = hud_fx
	add_child(director)
	director.bind(cabinet, camera, flash, fx_layer)


## 背景の映像と、左右の上の小さな表示。
func _build_cabinet_front() -> void:
	lcd = BattleLcd3D.new()
	lcd.name = "Lcd"
	add_child(lcd)
	lcd.backdrop = backdrop
	lcd.blend_changed.connect(_on_dive)
	lcd.setup(field, BATTLE_CONFIG)
	lcd.add_window(cabinet)
	lcd.show_inside(cabinet.engine.halo())
	cabinet.inside_fx = lcd.inside_fx()
	_front_ui = CanvasLayer.new()
	_front_ui.name = "FrontUi"
	_front_ui.layer = 3
	add_child(_front_ui)
	stock_panel = StockPanel.new()
	stock_panel.atlas = cabinet.symbol_atlas
	stock_panel.symbol_set = cabinet.symbol_set
	_front_ui.add_child(stock_panel)
	stock_panel.position = Vector2(28.0, 28.0)
	forecast_panel = ForecastPanel.new()
	_front_ui.add_child(forecast_panel)
	forecast_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
	forecast_panel.position += Vector2(-28.0, 28.0)


## 画面全体の 2D の演出は、リールが回っている間だけリールの上を避ける（止まったあとは上も通る。D-079）。
func _process(_delta: float) -> void:
	var shown := cabinet.visible and not cabinet.folding() and not get_viewport().disable_3d and cabinet.spinning()
	ReelCutout.put(ReelCutout.area(cabinet, camera, BATTLE_CONFIG.reel_frame) if shown else Vector4.ZERO)


func _exit_tree() -> void:
	ReelCutout.put(Vector4.ZERO)


## 突入: 祭壇が沈み、左右の表示が薄れる（0 操作の画面 〜 1 戦場だけ）。
func _on_dive(v: float) -> void:
	cabinet.position.y = -DIVE_DEPTH * v
	cabinet.set_fold(smoothstep(0.02, 0.18, v))
	for p: Control in [stock_panel, forecast_panel]:
		if p != null:
			p.modulate.a = 1.0 - v


## 画面の表示（Control）の中の点を、祭壇の前の空間の点にする。光を飛ばす始点と終点。
func panel_point(panel: Control, uv: Vector2) -> Vector3:
	var at := panel.get_global_transform_with_canvas() * (uv * panel.size)
	return camera.project_position(at, 2.6)


## 操作台の刻印盤の面の上の点（左上 0,0、右下 1,1）が、画面のどこに見えるか。
func marking_point(uv: Vector2) -> Vector2:
	var at := AltarLib.deck_transform(lerpf(0.700, 1.344, uv.x), lerpf(-0.088, 0.088, uv.y)).origin
	return camera.unproject_position(cabinet.to_global(at))


## 筐体の画面の部品（戦闘を全画面で見せている間は隠す）。
func set_cabinet_visible(on: bool) -> void:
	for n: Node3D in [cabinet, backdrop, lcd]:
		n.visible = on
	_front_ui.visible = on
	for n in _front:
		n.visible = on
