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
## 映像の手前に、不透明のまま重ねる物（題字）の層（show_front）。
const FRONT_LAYER := 1 << 17
const BASE_SHADER := preload("res://shaders/battle_lcd_base.gdshader")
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
var _inside_fx: Node3D
var _inside_view: SubViewport
var _inside_cam: Camera3D
## 題字を撮るカメラと、映像・題字・画面全体の 2D の効果を重ねる画面（使っている間だけ動く）。
var _front: Array[Node3D] = []
var _front_view: SubViewport
var _front_cam: Camera3D
var _mix_view: SubViewport
var _mix_mat: ShaderMaterial
var _overlays: Array[CanvasItem] = []
var _live := false
## 毎コマ描き直す残り時間（秒）。
var _awake := 0.0
var _frames := 0
var _pulse := 0.0
## 映像だけを暗く沈める量（0〜1）。大当たりの突入で、手前の祭壇と図柄を浮かび上がらせる。
var hush := 0.0
var _blend := 0.0
var _tween: Tween
## 筐体の画面の構図。敵が替わると、少しかけて移る。
var _slot := {}
## リールの枠の右上の角（ワールド座標。祭壇がせり上がった位置）。
var _reel_corner := Vector3(0.95, 1.98, 0.56)


func setup(field: BattleField3D, config: BattleStageConfig) -> void:
	_field = field
	_config = config
	_view = SubViewport.new()
	_view.name = "FieldView"
	SceneView3D.apply_quality(_view)   # 敵は小さく映るので、輪郭と模様のざらつきが目立つ
	_view.positional_shadow_atlas_size = 2048   # 広場へ落ちる月の光の影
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
	_build_mix()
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
	m.set_shader_parameter("composed", _mix_view.get_texture())
	m.set_shader_parameter("scanline", _config.lcd_scanline)
	m.set_shader_parameter("grid", _config.lcd_grid)
	m.set_shader_parameter("fringe", _config.lcd_fringe)
	m.set_shader_parameter("sweep", _config.lcd_sweep)
	m.set_shader_parameter("grain", _config.lcd_grain)
	m.set_shader_parameter("glass", _config.lcd_glass)
	m.set_shader_parameter("backlight", _config.lcd_backlight)
	m.set_shader_parameter("bezel", _config.lcd_bezel)
	_mats.append(m)
	return m


## リールの手前に液晶の面を張り、3 本のリールの前を抜く。リールの間には液晶の映像を残す。筐体と一緒に動く。
func add_window(cabinet: Cabinet3D) -> void:
	var m := _material(WINDOW_SHADER)
	var half := Cabinet3D.LCD_WINDOW
	m.set_shader_parameter("window", Vector4(0.0, Cabinet3D.LCD_Y, Cabinet3D.LCD_PITCH + half.x, half.y))
	m.set_shader_parameter("pitch", Cabinet3D.LCD_PITCH)
	m.set_shader_parameter("half_width", half.x)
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
	_reel_corner = cabinet.to_global(Vector3(Cabinet3D.LCD_PITCH + half.x + _config.reel_frame, Cabinet3D.LCD_Y + half.y + _config.reel_frame, Cabinet3D.LCD_Z))
	_slot.clear()
	_set_blend(_blend)


## その物（と子）を、液晶の映像の中に映す。リールの後ろに広がる空や羽が、窓のふちで途切れず、走査線も一緒に掛かる。
## cover は func() -> float（0〜1）。画面いっぱいの空のように、後ろの戦場を隠す物だけ渡す。
func show_inside(node: Node3D, cover: Callable = Callable()) -> void:
	_inside[node] = cover
	_to_inside(node)


## 短い演出（粒・文字など）を映像の中に出すための節。ここへ足した物は、消えるまで映像の中にだけ映る。
func inside_fx() -> Node3D:
	if _inside_fx == null:
		_inside_fx = Node3D.new()
		_inside_fx.name = "InsideFx"
		_inside_fx.visible = false
		add_child(_inside_fx)
		show_inside(_inside_fx)
		_inside_fx.child_entered_tree.connect(func(n: Node) -> void:
			_inside_fx.visible = true
			_to_inside.call_deferred(n))
	return _inside_fx


func _to_inside(node: Node) -> void:
	if not is_instance_valid(node):
		return
	var all: Array[Node] = node.find_children("*", "VisualInstance3D", true, false)
	all.append(node)
	for n in all:
		if n is VisualInstance3D:
			(n as VisualInstance3D).layers = INSIDE_LAYER


func _build_mix() -> void:
	_front_view = SubViewport.new()
	_front_view.name = "FrontView"
	_front_view.transparent_bg = true
	_front_view.msaa_3d = Viewport.MSAA_2X
	_front_view.positional_shadow_atlas_size = 0
	_front_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_front_view)
	_front_cam = Camera3D.new()
	_front_cam.cull_mask = FRONT_LAYER
	_front_view.add_child(_front_cam)
	_front_cam.make_current()
	_mix_view = SubViewport.new()
	_mix_view.name = "MixView"
	_mix_view.disable_3d = true
	_mix_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_mix_view)
	var base := ColorRect.new()
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mix_mat = ShaderMaterial.new()
	_mix_mat.shader = BASE_SHADER
	_mix_mat.set_shader_parameter("field", _view.get_texture())
	_mix_mat.set_shader_parameter("inside", _inside_view.get_texture())
	_mix_mat.set_shader_parameter("front", _front_view.get_texture())
	base.material = _mix_mat
	_mix_view.add_child(base)


## その物（と子）を、映像の手前に不透明のまま重ねる（題字など）。リールと祭壇よりは後ろ。
func show_front(node: Node3D) -> void:
	_front.append(node)
	for n in node.find_children("*", "VisualInstance3D", true, false) + [node]:
		if n is VisualInstance3D:
			(n as VisualInstance3D).layers = FRONT_LAYER


## 画面全体に掛ける 2D の効果（衝撃波・暗転など）を、映像の中だけに掛ける。リールと祭壇には重ならない。
## 効果の中の hint_screen_texture は、下に重なった映像になる。visible の間だけ動く。
func add_overlay(node: CanvasItem) -> void:
	_overlays.append(node)
	_mix_view.add_child(node)


## いまの映像の写し（大きさは映像の画素数）。
func picture() -> Image:
	return _view.get_texture().get_image()


func overlay_size() -> Vector2:
	return Vector2(_mix_view.size)


func _update_mix() -> void:
	var cam := get_viewport().get_camera_3d()
	var shown := func(n: Node) -> bool: return n.is_visible_in_tree()
	var asleep := cam == null or get_viewport().disable_3d
	var words := not asleep and _front.any(shown)
	var on := not asleep and (words or _overlays.any(shown))
	_front_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if words else SubViewport.UPDATE_DISABLED
	_mix_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_mix_mat.set_shader_parameter("front_amount", 1.0 if words else 0.0)
	if words:
		_copy_camera(cam, _front_cam)
	_put("composed_amount", 1.0 if on else 0.0)


func _copy_camera(from: Camera3D, to: Camera3D) -> void:
	to.global_transform = from.global_transform
	to.fov = from.fov
	to.near = from.near
	to.far = from.far
	to.h_offset = from.h_offset
	to.v_offset = from.v_offset


## 映す物があるときだけ、筐体のカメラと同じ位置から撮って重ねる。
func _update_inside() -> void:
	if _inside_fx != null:
		_inside_fx.visible = _inside_fx.get_child_count() > 0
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
		_copy_camera(cam, _inside_cam)


func _put(key: String, value: Variant) -> void:
	for m in _mats:
		m.set_shader_parameter(key, value)
	if key in ["inside_cover", "inside_amount", "tint"]:
		_mix_mat.set_shader_parameter(key, value)


## 映像の大きさを、窓の縦横比に合わせる。
func _fit() -> void:
	var win := Vector2(get_viewport().get_visible_rect().size)
	var h := mini(HEIGHTS[clampi(FxSettings.vfx_quality, 0, 2)], maxi(int(win.y), 360))
	_view.size = Vector2i(roundi(h * win.x / maxf(win.y, 1.0)), h)
	_inside_view.size = _view.size
	_front_view.size = _view.size
	_mix_view.size = _view.size


## 光が飛んでいく先（画面の中の敵のあたり、ワールド座標）。
func screen_center() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return global_position + Vector3(1.2, 2.4, 0.4)
	return cam.project_position(project(_field.enemy_center()), 4.0)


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
		for v: SubViewport in [_inside_view, _front_view, _mix_view]:
			v.render_target_update_mode = SubViewport.UPDATE_DISABLED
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
	if _slot.is_empty():
		_slot = _slot_goal()
	var a := _slot
	var b := _field.shot(&"WIDE")
	_aim((a.pos as Vector3).lerp(b.pos, v), (a.target as Vector3).lerp(b.target, v), lerpf(a.fov, b.fov, v), (a.shift as Vector2).lerp(Vector2.ZERO, v))
	_put("shade", _config.slot_shade * (1.0 - v))
	_put("video", 1.0 - smoothstep(0.15, 0.85, v))   # 液晶の中へ入りきると、映像ではなく本物の戦場になる
	blend_changed.emit(v)


## リールの枠が画面のどこにあるかを測り、それを避けて敵が収まる構図を求める。
func _slot_goal() -> Dictionary:
	var p := dive_pose()
	var from: Vector3 = p.pos
	var q := Basis.looking_at((p.target as Vector3) - from, Vector3.UP).inverse() * (_reel_corner - from)
	var aspect := float(_view.size.x) / _view.size.y
	var t := 2.0 * tan(deg_to_rad(p.fov) * 0.5)
	return _field.slot_shot(Vector2(0.5 + q.x / -q.z / (t * aspect), 0.5 - q.y / -q.z / t), aspect)


## 敵の顔ぶれや大きさが変わったら、構図を寄せる。突入と復帰の間は動かさない。
func _follow_slot(delta: float) -> void:
	if _blend > 0.0:
		return
	var goal := _slot_goal()
	var k := 1.0 - exp(-delta * _config.slot_follow)
	_slot.pos = (_slot.pos as Vector3).lerp(goal.pos, k)
	_slot.target = (_slot.target as Vector3).lerp(goal.target, k)
	_slot.fov = lerpf(_slot.fov, goal.fov, k)
	_slot.shift = (_slot.shift as Vector2).lerp(goal.shift, k)
	_aim(_slot.pos, _slot.target, _slot.fov, _slot.shift)


## 映像のカメラを向ける。shift は映す範囲のずらし（正面からの傾き。x は右、y は上が正）。
func _aim(pos: Vector3, target: Vector3, fov: float, shift: Vector2) -> void:
	_cam.look_at_from_position(pos, target, Vector3.UP)
	_cam.set_frustum(2.0 * _cam.near * tan(deg_to_rad(fov) * 0.5), shift * _cam.near, _cam.near, _cam.far)


## しばらくの間、映像を毎コマ描き直す（演出の間だけ）。
func keep_live(seconds: float) -> void:
	_awake = maxf(_awake, seconds)


## 映像の演出（MonitorRoleFx）の値を渡す。
func put_role(key: String, value: Variant) -> void:
	_put("role_" + key, value)


## 画面の縁を光らせる（エネルギーが届いた、敵の行動が変わった）。
func pulse(amount: float) -> void:
	_pulse = maxf(_pulse, amount)


func _process(delta: float) -> void:
	_pulse = move_toward(_pulse, 0.0, delta * 2.2)
	_update_inside()
	_update_mix()
	_follow_slot(delta)
	_clock = fmod(_clock + delta, 600.0)
	_put("clock", _clock)
	_put("pulse", FxSettings.flash_amount(_pulse))
	_put("glitch", FxSettings.flash_amount(_pulse) * _config.lcd_glitch + disturb * (1.0 + 0.5 * sin(_clock * 41.0)) * _config.lcd_disturb)
	if backdrop != null:
		var k := backdrop.shade_level()
		_put("tint", Vector3(backdrop.tint.r, backdrop.tint.g, backdrop.tint.b) * k * (1.0 - hush))
	_awake = maxf(_awake - delta, 0.0)
	if not _live and not get_viewport().disable_3d:   # マップなどが画面をふさいでいる間は、映像も休む
		_frames += 1
		if _awake > 0.0 or _frames % maxi(_config.lcd_update_every, 1) == 0:
			_view.render_target_update_mode = SubViewport.UPDATE_ONCE
