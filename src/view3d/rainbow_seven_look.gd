class_name RainbowSevenLook
extends RefCounted
## 虹 7 の絵柄だけの見た目を、リールの材質へ渡す（shaders/rainbow_seven.gdshaderinc、data/rainbow_seven.tres）。見た目だけ。

const CONFIG := preload("res://data/rainbow_seven.tres")
const SIZE := 128
const RANGE := 0.25

static var _shape: ImageTexture
static var _shape_of: Texture2D


static func apply(mat: ShaderMaterial, symbol_set: SymbolSet, atlas: SymbolAtlas) -> void:
	var index := symbol_set.index_of(CONFIG.symbol)
	mat.set_shader_parameter("rb7_index", index)
	if index < 0:
		return
	var c := CONFIG
	mat.set_shader_parameter("rb7_shape", _shape_texture(atlas, index))
	mat.set_shader_parameter("rb7_shape_range", RANGE)
	mat.set_shader_parameter("rb7_flow", Vector2(c.flow_speed, c.flow_bands))
	mat.set_shader_parameter("rb7_rim", Vector4(c.rim_width, c.rim_brightness, c.glint_speed, c.glint_strength))
	mat.set_shader_parameter("rb7_back", Vector4(c.spin_blur, c.outline_width, c.halo_still, c.halo_spin))
	mat.set_shader_parameter("rb7_win", Vector2(c.win_brightness, c.win_speed))


## 絵柄の縁から内側への距離の図（L8。0 = 縁か外、1 = RANGE 以上内側）。3 本のリールで使い回す。
## 縁の白金と中の虹を、画像の色ではなく形で塗り分けるので、画像を差し替えても効く。
static func _shape_texture(atlas: SymbolAtlas, index: int) -> ImageTexture:
	if _shape != null and _shape_of == atlas.texture:
		return _shape
	var n := SIZE
	var cell := SymbolAtlas.CELL
	var img := atlas.texture.get_image().get_region(Rect2i((index % atlas.grid.x) * cell, (index / atlas.grid.x) * cell, cell, cell))
	img.clear_mipmaps()
	img.resize(n, n, Image.INTERPOLATE_BILINEAR)
	var bytes := img.get_data()
	var d := PackedFloat32Array()
	d.resize(n * n)
	for i in n * n:
		d[i] = float(n) if bytes[i * 4 + 3] > 127 else 0.0
	for y in range(1, n - 1):
		for x in range(1, n - 1):
			var i := y * n + x
			d[i] = minf(d[i], minf(minf(d[i - 1], d[i - n]) + 1.0, minf(d[i - n - 1], d[i - n + 1]) + 1.4142))
	for y in range(n - 2, 0, -1):
		for x in range(n - 2, 0, -1):
			var i := y * n + x
			d[i] = minf(d[i], minf(minf(d[i + 1], d[i + n]) + 1.0, minf(d[i + n + 1], d[i + n - 1]) + 1.4142))
	var out := PackedByteArray()
	out.resize(n * n)
	for i in n * n:
		out[i] = int(clampf(d[i] / (n * RANGE), 0.0, 1.0) * 255.0)
	_shape = ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_L8, out))
	_shape_of = atlas.texture
	return _shape
