class_name BattleLcd3D
extends Node3D
## 筐体の画面の背景いっぱいに広がる戦場の映像。3D の戦場（BattleField3D）を SubViewport で撮り、いちばん奥に画面の座標でそのまま貼る。
## 祭壇とリールの隙間にも、同じ戦闘の続きが見える、リールはこの液晶に開いた窓の奥に埋まって見える（add_window）。
## 戦闘へ入るときは、祭壇が沈みながらこの映像のカメラが全体の構図へ動き、同じ構図の戦場のカメラへ引き継ぐ（BattleCameraDirector）。
## 見せ方だけで、結果には関与しない。

const SHADER := preload("res://shaders/battle_lcd.gdshader")
const WINDOW_SHADER := preload("res://shaders/battle_lcd_window.gdshader")
## 液晶の映像の中にだけ映る物（空・羽・光輪）の層。筐体のカメラには直接は写らない（show_inside）。
const INSIDE_LAYER := 1 << 18
## 画質の設定ごとの、映像の高さの上限（画素）。
const HEIGHTS := [720, 900, 1080]

## 全体の構図へ寄っている量が変わった（0 操作の画面 〜 1 戦場の構図）。
signal blend_changed(v: float)

## 演出が世界を暗くする・染めるときの色（Backdrop3D の tint と灯りをそのまま使う）。
## 映像の乱れ（0〜1）。レア敵が乱入する前ぶれで使う。
var disturb := 0.0
var backdrop: Backdrop3D
var _config: BattleStageConfig
var _field: BattleField3D
var _view: SubViewport
var _cam: Camera3D
var _mat: ShaderMaterial
## 同じ映像を出す材質すべて（背景と、リールの窓のまわり）。
var _mats: Array[ShaderMaterial] = []
var _clock := 0.0
## 映像の中に映す物 → 後ろの戦場を隠す割合を返す関数（足し合わせるだけの物は空）。
var _inside := {}
var _inside_view: SubViewport
var _inside_cam: Camera3D
var _live := false
var _frames := 0
var _pulse := 0.0
## 映像だけを暗く沈める量（0〜1）。大当たりの突入で、手前の祭壇と図柄を浮かび上がらせる。
var hush := 0.0
var _blend := 0.0
var _tween: Tween


func setup(field: BattleField3D, config: BattleStageConfig) -> void:
	_field = field
	_config = config
	_view = SubViewport.new()
	_view.name = "FieldView"
	_view.msaa_3d = Viewport.MSAA_2X
	_view.positional_shadow_atlas_size = 0
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_view)
	_cam = Camera3D.new()
	_cam.environment = field.environment
	_view.add_child(_cam)
	_cam.make_current()
	_inside_view = SubViewport.new()
	_inside_view.name = "InsideView"
	_inside_view.positional_shadow_atlas_size = 0
	_inside_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_inside_view)
	_inside_cam = Camera3D.new()
	var black := Environment.new()
	black.background_mode = Environment.BG_COLOR
	black.background_color = Color.BLACK
	_inside_cam.environment = black
	_inside_cam.cull_mask = INSIDE_LAYER
	_inside_view.add_child(_inside_cam)
	_inside_cam.make_current()
	_mat = _material(SHADER)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var screen := MeshInstance3D.new()
	screen.name = "Screen"
	screen.mesh = quad
	screen.material_override = _mat
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))   # いつも描く
	add_child(screen)
	_fit()
	get_viewport().size_changed.connect(_fit)
	FxSettings.changed.connect(_fit)
	_set_blend(0.0)


func _material(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("screen", _view.get_texture())
	m.set_shader_parameter("inside", _inside_view.get_texture())
	m.set_shader_parameter("scanline", _config.lcd_scanline)
	m.set_shader_parameter("grid", _config.lcd_grid)
	m.set_shader_parameter("fringe", _config.lcd_fringe)
	m.set_shader_parameter("sweep", _config.lcd_sweep)
	m.set_shader_parameter("grain", _config.lcd_grain)
	m.set_shader_parameter("glass", _config.lcd_glass)
	_mats.append(m)
	return m


## リールの手前に液晶の面を張り、3 つの窓を開ける。筐体と一緒に動く。
func add_window(cabinet: Cabinet3D) -> void:
	var m := _material(WINDOW_SHADER)
	var half := Cabinet3D.LCD_WINDOW
	m.set_shader_parameter("window", Vector4(0.0, Cabinet3D.LCD_Y, half.x, half.y))
	m.set_shader_parameter("pitch", Cabinet3D.LCD_PITCH)
	var quad := QuadMesh.new()
	quad.size = Vector2(Cabinet3D.LCD_PITCH * 2.0 + half.x * 2.0 + 0.1, half.y * 2.0 + 0.1)
	quad.center_offset = Vector3(0.0, Cabinet3D.LCD_Y, 0.0)
	var mi := MeshInstance3D.new()
	mi.name = "LcdWindow"
	mi.mesh = quad
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.z = Cabinet3D.LCD_Z
	cabinet.add_child(mi)
	_set_blend(_blend)


## その物（と子）を、液晶の映像の中に映す。リールの後ろに広がる空や羽が、窓のふちで途切れず、走査線も一緒に掛かる。
## cover は func() -> float（0〜1）。画面いっぱいの空のように、後ろの戦場を隠す物だけ渡す。
func show_inside(node: Node3D, cover: Callable = Callable()) -> void:
	_inside[node] = cover
	var all: Array[Node] = node.find_children("*", "VisualInstance3D", true, false)
	all.append(node)
	for n in all:
		if n is VisualInstance3D:
			(n as VisualInstance3D).layers = INSIDE_LAYER


## 映す物があるときだけ、筐体のカメラと同じ位置から撮って重ねる。
func _update_inside() -> void:
	var cam := get_viewport().get_camera_3d()
	var on := false
	var through := 1.0
	for n: Node3D in _inside:
		if cam != null and n.is_visible_in_tree() and not get_viewport().disable_3d:
			on = true
			var cover: Callable = _inside[n]
			if cover.is_valid():
				through *= 1.0 - clampf(cover.call(), 0.0, 1.0)
	_put("inside_cover", 1.0 - through)
	_put("inside_amount", 1.0 if on else 0.0)
	_inside_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if on:
		_inside_cam.global_transform = cam.global_transform
		_inside_cam.fov = cam.fov
		_inside_cam.near = cam.near
		_inside_cam.far = cam.far
		_inside_cam.h_offset = cam.h_offset
		_inside_cam.v_offset = cam.v_offset


func _put(key: String, value: Variant) -> void:
	for m in _mats:
		m.set_shader_parameter(key, value)


## 映像の大きさを、窓の縦横比に合わせる。
func _fit() -> void:
	var win := Vector2(get_viewport().get_visible_rect().size)
	var h := mini(HEIGHTS[clampi(FxSettings.vfx_quality, 0, 2)], maxi(int(win.y), 360))
	_view.size = Vector2i(roundi(h * win.x / maxf(win.y, 1.0)), h)
	_inside_view.size = _view.size


## 光が飛んでいく先（画面の中の敵のあたり、ワールド座標）。
func screen_center() -> Vector3:
	return global_position + Vector3(0.62, 2.95, 0.4)


## 突入の直前のカメラの位置。操作の構図のまま動かさない（動くのは祭壇と、映像の中のカメラ）。
func dive_pose() -> Dictionary:
	var s: Dictionary = SlotStage3D.CAMERA_CONFIG.shots[&"PLAYER_SPIN"]
	return {"pos": s.pos, "target": s.target, "fov": BattleCameraController.fit_fov(get_viewport(), s.fov)}


## 戦場の点（ワールド座標）が、画面のどこに映っているか。
func project(world: Vector3) -> Vector2:
	return _cam.unproject_position(world) / Vector2(_view.size) * get_viewport().get_visible_rect().size


## 戦場を映しているカメラ。
func camera() -> Camera3D:
	return _cam


## 毎コマ更新するか（突入と復帰の間）。ふだんは lcd_update_every コマに 1 回。
func set_live(on: bool) -> void:
	_live = on
	if on:
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## 戦闘中（全画面）は映す必要がないので止める。
func set_running(on: bool) -> void:
	set_process(on)
	if not on:
		_inside_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE if on else SubViewport.UPDATE_DISABLED


## 祭壇を沈めて戦場の絵だけにする（突入）/ 戻す（復帰）。
func set_clear(on: bool, duration: float) -> void:
	if _tween:
		_tween.kill()
	var to := 1.0 if on else 0.0
	if duration <= 0.0:
		_set_blend(to)
		return
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_method(_set_blend, _blend, to, duration).set_trans(Tween.TRANS_CUBIC if on else Tween.TRANS_QUAD).set_ease(Tween.EASE_IN if on else Tween.EASE_OUT)


func _set_blend(v: float) -> void:
	_blend = v
	var a := _field.shot(&"SLOT")
	var b := _field.shot(&"WIDE")
	_cam.fov = lerpf(a.fov, b.fov, v)
	_cam.look_at_from_position((a.pos as Vector3).lerp(b.pos, v), (a.target as Vector3).lerp(b.target, v), Vector3.UP)
	_put("shade", _config.slot_shade * (1.0 - v))
	_put("video", 1.0 - smoothstep(0.15, 0.85, v))   # 液晶の中へ入りきると、映像ではなく本物の戦場になる
	blend_changed.emit(v)


## 画面の縁を光らせる（エネルギーが届いた、敵の行動が変わった）。
func pulse(amount: float) -> void:
	_pulse = maxf(_pulse, amount)


func _process(delta: float) -> void:
	_pulse = move_toward(_pulse, 0.0, delta * 2.2)
	_update_inside()
	_clock = fmod(_clock + delta, 600.0)
	_put("clock", _clock)
	_put("pulse", FxSettings.flash_amount(_pulse))
	_put("glitch", FxSettings.flash_amount(_pulse) * _config.lcd_glitch + disturb * (1.0 + 0.5 * sin(_clock * 41.0)) * _config.lcd_disturb)
	if backdrop != null:
		var k := backdrop.shade_level()
		_put("tint", Vector3(backdrop.tint.r, backdrop.tint.g, backdrop.tint.b) * k * (1.0 - hush))
	if not _live and not get_viewport().disable_3d:   # マップなどが画面をふさいでいる間は、映像も休む
		_frames += 1
		if _frames % maxi(_config.lcd_update_every, 1) == 0:
			_view.render_target_update_mode = SubViewport.UPDATE_ONCE
