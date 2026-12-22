class_name BattleLcd3D
extends Node3D
## 筐体の上部液晶。3D の戦場（BattleField3D）を SubViewport で映し、敵の名前・HP・次の行動・自分の HP を重ねる。
## 戦闘へ入るときはカメラがこの画面へ飛び込み、映っている構図と同じ位置の戦場のカメラへ引き継ぐ（BattleCameraDirector）。
## 見せ方だけで、結果には関与しない。

const SHADER := preload("res://shaders/battle_lcd.gdshader")

## 画面の高さ（メートル）。幅は 16:9。
@export var screen_height: float = 0.80

var overlay: BattleLcdOverlay
var _config: BattleStageConfig
var _field: BattleField3D
var _view: SubViewport
var _overlay_view: SubViewport
var _mat: ShaderMaterial
var _inlay: ShaderMaterial
var _live := false
var _frames := 0
var _pulse := 0.0
var _tween: Tween


func setup(field: BattleField3D, config: BattleStageConfig) -> void:
	_field = field
	_config = config
	_view = SubViewport.new()
	_view.name = "FieldView"
	_view.size = config.lcd_size
	_view.msaa_3d = Viewport.MSAA_2X
	_view.positional_shadow_atlas_size = 0
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_view)
	var cam := Camera3D.new()
	var s := field.shot(&"WIDE")
	cam.fov = s.fov
	cam.environment = field.environment
	_view.add_child(cam)
	cam.look_at_from_position(s.pos, s.target, Vector3.UP)
	cam.make_current()
	_overlay_view = SubViewport.new()
	_overlay_view.name = "OverlayView"
	_overlay_view.size = Vector2i(1280, 720)
	_overlay_view.transparent_bg = true
	_overlay_view.disable_3d = true
	_overlay_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_overlay_view)
	overlay = BattleLcdOverlay.new()
	overlay.size = Vector2(1280, 720)
	_overlay_view.add_child(overlay)
	overlay.redraw_needed.connect(func() -> void: _overlay_view.render_target_update_mode = SubViewport.UPDATE_ONCE)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("screen", _view.get_texture())
	_mat.set_shader_parameter("overlay_tex", _overlay_view.get_texture())
	var quad := QuadMesh.new()
	quad.size = Vector2(screen_height * 16.0 / 9.0, screen_height)
	var screen := RuinProps.add(self, quad, _mat, Vector3.ZERO)
	screen.name = "Screen"
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_frame(quad.size)


## 真鍮の内枠 → 光る溝 → 苔むした石の外枠。上に運命機関の歯車、四隅に留め具。
func _build_frame(size: Vector2) -> void:
	var stone := RuinProps.stone(Color(0.50, 0.44, 0.38), 0.42, false)
	var brass := RuinProps.brass(Color(0.78, 0.72, 0.56))
	_inlay = RuinProps.glow(Color(0.30, 0.95, 0.85), 0.55)
	RuinProps.add(self, RuinProps.frame_mesh(size, [Vector2(0, -0.02), Vector2(0, 0.012), Vector2(0.012, 0.028), Vector2(0.034, 0.028), Vector2(0.040, 0.010)]), brass, Vector3.ZERO).name = "InnerFrame"
	RuinProps.add(self, RuinProps.frame_mesh(size, [Vector2(0.036, 0.012), Vector2(0.050, 0.012)]), _inlay, Vector3.ZERO).name = "Inlay"
	RuinProps.add(self, RuinProps.frame_mesh(size, [Vector2(0.048, 0.008), Vector2(0.056, 0.040), Vector2(0.105, 0.048), Vector2(0.128, 0.020), Vector2(0.135, -0.16)]), stone, Vector3.ZERO).name = "OuterFrame"
	var back := RuinProps.add(self, RuinProps.bevel_box(Vector3(size.x + 0.2, size.y + 0.2, 0.12), 0.02), stone, Vector3(0, 0, -0.09))
	back.name = "Back"
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var at := Vector3(sx * (size.x * 0.5 + 0.085), sy * (size.y * 0.5 + 0.085), 0.045)
			RuinProps.add(self, RuinProps.gear_mesh(0.060, 0.030, 8, 0.012, 0.030), brass, at)
			Prim3D.ball(self, 0.027, _inlay, at)
	# 上の飾り: 半分だけ見える歯車と結晶
	var crest := Node3D.new()
	crest.name = "Crest"
	crest.position = Vector3(0, size.y * 0.5 + 0.19, 0.0)
	add_child(crest)
	RuinProps.add(crest, RuinProps.gear_mesh(0.15, 0.095, 14, 0.025, 0.05), brass, Vector3.ZERO)
	RuinProps.add(crest, RuinProps.gear_mesh(0.095, 0.055, 0, 0.0, 0.07), stone, Vector3.ZERO)
	Prim3D.ball(crest, 0.05, _inlay, Vector3(0, 0, 0.01))


## 画面の中心（ワールド座標）。
func screen_center() -> Vector3:
	return global_position


## 画面の縦がちょうど視野いっぱいになるカメラの位置。画角は液晶に映る構図と同じ。
func dive_pose() -> Dictionary:
	var fov: float = _field.shot(&"WIDE").fov
	var h := screen_height * global_basis.get_scale().y
	var dist := h * 0.5 / tan(deg_to_rad(fov) * 0.5)
	return {"pos": global_position + global_basis.z.normalized() * dist, "target": global_position, "fov": fov}


## 毎コマ更新するか（突入と復帰の間）。ふだんは lcd_update_every コマに 1 回。
func set_live(on: bool) -> void:
	_live = on
	if on:
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## 戦闘中（全画面）は映す必要がないので止める。
func set_running(on: bool) -> void:
	set_process(on)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE if on else SubViewport.UPDATE_DISABLED


## 重ねた情報と画面の質感を消して、戦場の絵だけにする（突入）/ 戻す（復帰）。
func set_clear(on: bool, duration: float) -> void:
	if _tween:
		_tween.kill()
	var from: float = _mat.get_shader_parameter("crt") if _mat.get_shader_parameter("crt") != null else 1.0
	var to := 0.0 if on else 1.0
	var apply := func(v: float) -> void:
		_mat.set_shader_parameter("crt", v)
		_mat.set_shader_parameter("overlay", v)
	if duration <= 0.0:
		apply.call(to)
		return
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_method(apply, from, to, duration)


## 縁を光らせる（エネルギーが届いた、敵の行動が変わった）。
func pulse(amount: float) -> void:
	_pulse = maxf(_pulse, amount)


func _process(delta: float) -> void:
	_pulse = move_toward(_pulse, 0.0, delta * 2.2)
	_mat.set_shader_parameter("pulse", FxSettings.flash_amount(_pulse))
	_inlay.set_shader_parameter("emission_energy", 0.55 + 1.6 * _pulse)
	if not _live:
		_frames += 1
		if _frames % maxi(_config.lcd_update_every, 1) == 0:
			_view.render_target_update_mode = SubViewport.UPDATE_ONCE
