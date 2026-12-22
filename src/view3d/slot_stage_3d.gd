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
const BATTLE_CONFIG: BattleStageConfig = preload("res://data/battle_stage.tres")
## 筐体の向こうの空で、RUSH の輪や魔法陣を置く基準の位置。
@export var boss_position: Vector3 = Vector3(0.0, 1.5, -3.6)
## 3D の戦場。筐体のカメラからは見えない離れた場所に置く（同じ World3D なので光と敵は 1 つで済む）。
@export var field_position: Vector3 = Vector3(0.0, 0.0, 600.0)
var field: BattleField3D
## 筐体の上部液晶と、左右の石板（左 = このターンの役、右 = まとめ）。
var lcd: BattleLcd3D
var wing_left: CabinetWing3D
var wing_right: CabinetWing3D
var stock_panel: StockPanel
var forecast_panel: ForecastPanel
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
	add_child(key_light)
	# 空からの照り返し（影の側を青く持ち上げる）
	sky_fill = DirectionalLight3D.new()
	sky_fill.rotation_degrees = Vector3(-30.0, -150.0, 0.0)
	sky_fill.light_color = BATTLE_CONFIG.fill_color
	sky_fill.light_energy = BATTLE_CONFIG.fill_energy
	add_child(sky_fill)

	backdrop = Backdrop3D.new()
	backdrop.sun = key_light
	backdrop.sun_energy = key_light.light_energy
	backdrop.base_tint = BATTLE_CONFIG.backdrop_tint
	add_child(backdrop)

	cabinet = Cabinet3D.new()
	cabinet.scale = Vector3.ONE * cabinet_scale
	cabinet.position = Vector3(0.0, 0.0, 0.0)
	add_child(cabinet)

	if backdrop.dealer:
		backdrop.dealer.visible = false
	# 敵と味方は 3D の戦場にいる。筐体の画面では上部液晶に映る。
	field = BattleField3D.new()
	field.position = field_position
	add_child(field)
	field.setup(BATTLE_CONFIG, env)
	boss = field.enemy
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


## 筐体を画面いっぱいに見せるための、上部液晶と左右の石板。リールの見える大きさと位置は変えない。
func _build_cabinet_front() -> void:
	lcd = BattleLcd3D.new()
	lcd.name = "Lcd"
	add_child(lcd)
	lcd.position = Vector3(0.0, 2.43, 1.0)
	lcd.rotation_degrees.x = 4.0
	lcd.setup(field, BATTLE_CONFIG)
	stock_panel = StockPanel.new()
	stock_panel.atlas = cabinet.symbol_atlas
	stock_panel.symbol_set = cabinet.symbol_set
	wing_left = _wing(Vector3(-2.02, 1.71, 0.42), Vector2(0.80, 1.52), stock_panel, 14.0)
	forecast_panel = ForecastPanel.new()
	wing_right = _wing(Vector3(2.10, 1.71, 0.24), Vector2(0.62, 1.52), forecast_panel, -14.0)
	# 石板と液晶をつなぐ真鍮の導管。役のエネルギーが通る道
	var brass := RuinProps.brass(Color(0.78, 0.72, 0.56))
	var core := RuinProps.glow(Color(0.30, 0.95, 0.85), 0.6)
	for s: float in [-1.0, 1.0]:
		for y: float in [2.36, 2.22]:
			var from := Vector3((1.52 if s < 0.0 else 1.60) * s, y, 0.52)
			var to := Vector3(0.80 * s, y + 0.02, 0.96)
			_pipe(from, to, 0.026, brass)
			_pipe(from.lerp(to, 0.42), from.lerp(to, 0.58), 0.031, core)


func _pipe(from: Vector3, to: Vector3, radius: float, mat: Material) -> void:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = from.distance_to(to)
	c.radial_segments = 14
	var mi := RuinProps.add(self, c, mat, (from + to) * 0.5)
	var y := (to - from).normalized()
	var x := y.cross(Vector3.FORWARD).normalized()
	mi.basis = Basis(x, y, x.cross(y))
	_front.append(mi)


func _wing(at: Vector3, size: Vector2, panel: Control, yaw: float) -> CabinetWing3D:
	var w := CabinetWing3D.new()
	add_child(w)
	w.position = at
	w.rotation_degrees.y = yaw
	w.setup(size, panel, Vector2i(roundi(size.x * 560.0), roundi(size.y * 560.0)))
	return w


## 筐体の画面の部品（戦闘を全画面で見せている間は隠す）。
func set_cabinet_visible(on: bool) -> void:
	for n: Node3D in [cabinet, backdrop, lcd, wing_left, wing_right]:
		n.visible = on
	for n in _front:
		n.visible = on
