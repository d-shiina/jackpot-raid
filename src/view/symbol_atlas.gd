class_name SymbolAtlas
extends RefCounted
## SymbolSet の絵柄テクスチャを1枚のアトラス（ミップマップ付き）にまとめる。
## リールシェーダーはこのアトラスと配列テクスチャから帯を描く。

const CELL := 256
const ART_DIR := "res://assets/art/symbols/"

var texture: ImageTexture
var grid: Vector2i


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
