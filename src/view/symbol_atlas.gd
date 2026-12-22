class_name SymbolAtlas
extends RefCounted
## SymbolSet の絵柄テクスチャを1枚のアトラス（ミップマップ付き）にまとめる。
## リールシェーダーはこのアトラスと配列テクスチャから帯を描く。

const CELL := 256
const ART_DIR := "res://assets/art/symbols/"

## 輪郭までの距離の図（マーキングの縁取り用）の 1 絵柄の解像度と、記録する距離の上限（絵柄の一辺に対する比）。
const SDF_CELL := 80
const SDF_RANGE := 0.25

var texture: ImageTexture
var grid: Vector2i

var _sdf: ImageTexture


static func build(symbol_set: SymbolSet) -> SymbolAtlas:
	var atlas := SymbolAtlas.new()
	var count := maxi(symbol_set.symbols.size(), 1)
	var cols := int(ceil(sqrt(float(count))))
	var rows := int(ceil(float(count) / cols))
	atlas.grid = Vector2i(cols, rows)
	var img := Image.create(cols * CELL, rows * CELL, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in symbol_set.symbols.size():
		var tex := symbol_set.symbols[i].texture
		# 本番の絵（assets/art/symbols/<id>.png）が置かれていれば仮素材より優先する。
		var art_path := "%s%s.png" % [ART_DIR, symbol_set.symbols[i].id]
		if ResourceLoader.exists(art_path):
			tex = load(art_path)
		if tex == null:
			continue
		var src := tex.get_image()
		if src == null:
			continue
		if src.is_compressed():
			src.decompress()
		src.convert(Image.FORMAT_RGBA8)
		if src.get_width() != CELL or src.get_height() != CELL:
			src.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
		img.blit_rect(src, Rect2i(0, 0, CELL, CELL), Vector2i((i % cols) * CELL, (i / cols) * CELL))
	img.generate_mipmaps()
	atlas.texture = ImageTexture.create_from_image(img)
	return atlas


## 絵柄の形からの距離の図（L8。0 = 絵柄の上、1 = SDF_RANGE 以上離れている）。並びは texture と同じ。初めて使うときに作る。
func distance_texture() -> ImageTexture:
	if _sdf != null:
		return _sdf
	var n := SDF_CELL
	var w := grid.x * n
	var src := texture.get_image()
	src.clear_mipmaps()
	src.resize(w, grid.y * n, Image.INTERPOLATE_LANCZOS)
	var bytes := src.get_data()
	var out := PackedByteArray()
	out.resize(w * grid.y * n)
	var far := float(n)
	var d := PackedFloat32Array()
	d.resize(n * n)
	for cell in grid.x * grid.y:
		var ox := (cell % grid.x) * n
		var oy := (cell / grid.x) * n
		for y in n:
			for x in n:
				var a := bytes[((oy + y) * w + ox + x) * 4 + 3] / 255.0
				d[y * n + x] = maxf(0.5 - a, 0.0) if a > 0.02 else far
		# 左上から・右下からの 2 回の走査で、いちばん近い絵柄までの距離を広げる
		for y in n:
			for x in n:
				var i := y * n + x
				var v := d[i]
				if v > 0.0:
					if x > 0: v = minf(v, d[i - 1] + 1.0)
					if y > 0:
						v = minf(v, d[i - n] + 1.0)
						if x > 0: v = minf(v, d[i - n - 1] + 1.4142)
						if x < n - 1: v = minf(v, d[i - n + 1] + 1.4142)
					d[i] = v
		for y in range(n - 1, -1, -1):
			for x in range(n - 1, -1, -1):
				var i := y * n + x
				var v := d[i]
				if v > 0.0:
					if x < n - 1: v = minf(v, d[i + 1] + 1.0)
					if y < n - 1:
						v = minf(v, d[i + n] + 1.0)
						if x > 0: v = minf(v, d[i + n - 1] + 1.4142)
						if x < n - 1: v = minf(v, d[i + n + 1] + 1.4142)
					d[i] = v
				out[(oy + y) * w + ox + x] = int(clampf(v / (n * SDF_RANGE), 0.0, 1.0) * 255.0)
	_sdf = ImageTexture.create_from_image(Image.create_from_data(w, grid.y * n, false, Image.FORMAT_L8, out))
	return _sdf
