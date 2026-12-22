class_name CabinetWing3D
extends Node3D
## 筐体の左右に立つ石板（翼）。2D の Control を SubViewport で描いて、石と真鍮の枠の中へ貼る。
## 中身が変わったときだけ描き直す。

var panel: Control
var _view: SubViewport
var _size: Vector2


## size: 画面部分の大きさ（メートル）。p_panel は redraw_needed シグナルを持つ Control。
func setup(size: Vector2, p_panel: Control, pixels: Vector2i) -> void:
	_size = size
	panel = p_panel
	_view = SubViewport.new()
	_view.size = pixels
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_view)
	panel.size = Vector2(pixels)
	_view.add_child(panel)
	panel.connect(&"redraw_needed", func() -> void: _view.render_target_update_mode = SubViewport.UPDATE_ONCE)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _view.get_texture()
	var quad := QuadMesh.new()
	quad.size = size
	RuinProps.add(self, quad, mat, Vector3.ZERO).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var stone := RuinProps.stone(Color(0.50, 0.44, 0.38), 0.42, false)
	var brass := RuinProps.brass(Color(0.78, 0.72, 0.56))
	RuinProps.add(self, RuinProps.frame_mesh(size, [Vector2(0, -0.01), Vector2(0, 0.014), Vector2(0.010, 0.022), Vector2(0.024, 0.022), Vector2(0.028, 0.0)]), brass, Vector3.ZERO)
	RuinProps.add(self, RuinProps.frame_mesh(size, [Vector2(0.026, 0.006), Vector2(0.034, 0.030), Vector2(0.074, 0.036), Vector2(0.094, 0.012), Vector2(0.10, -0.14)]), stone, Vector3.ZERO)
	# 土台の石と、上の飾り
	RuinProps.add(self, RuinProps.bevel_box(Vector3(size.x + 0.30, 0.16, 0.30), 0.02), stone, Vector3(0, -size.y * 0.5 - 0.17, -0.05))
	RuinProps.add(self, RuinProps.bevel_box(Vector3(size.x + 0.26, 0.10, 0.24), 0.02), stone, Vector3(0, size.y * 0.5 + 0.14, -0.05))
	RuinProps.add(self, RuinProps.gear_mesh(0.10, 0.06, 12, 0.018, 0.05), brass, Vector3(0, size.y * 0.5 + 0.16, 0.08))
	Prim3D.ball(self, 0.040, RuinProps.glow(Color(0.30, 0.95, 0.85), 0.7), Vector3(0, size.y * 0.5 + 0.16, 0.09))


## パネルの中の位置（0..1）をワールド座標へ。
func uv_position(uv: Vector2) -> Vector3:
	return to_global(Vector3((uv.x - 0.5) * _size.x, (0.5 - uv.y) * _size.y, 0.03))
