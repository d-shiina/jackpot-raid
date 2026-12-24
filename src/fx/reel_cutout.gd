class_name ReelCutout
## リールと枠が画面のどこにあるかを、2D の演出のシェーダーへ渡す（shaders/reel_cutout.gdshaderinc）。
## 画面全体に重ねる 2D の演出は、ここの材質を付けるか、シェーダーで outside_reels() を掛けて、リールの上に重ねない。

const PARAM := &"reel_cutout"
const SHADER := preload("res://shaders/reel_cutout.gdshader")

static var _material: ShaderMaterial


## 自前のシェーダーを持たない Control に付ける材質。
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	return _material


## リールと枠の範囲（画面に対する割合。左上と右下）。
static func area(cabinet: Cabinet3D, camera: Camera3D, frame: float) -> Vector4:
	var view := camera.get_viewport().get_visible_rect().size
	var x := Cabinet3D.LCD_PITCH + Cabinet3D.LCD_WINDOW.x + frame
	var y := Cabinet3D.LCD_WINDOW.y + frame
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var at := camera.unproject_position(cabinet.to_global(Vector3(x * s.x, Cabinet3D.LCD_Y + y * s.y, Cabinet3D.LCD_Z))) / view
		lo = lo.min(at)
		hi = hi.max(at)
	return Vector4(lo.x, lo.y, hi.x, hi.y)


static func put(value: Vector4) -> void:
	RenderingServer.global_shader_parameter_set(PARAM, value)
