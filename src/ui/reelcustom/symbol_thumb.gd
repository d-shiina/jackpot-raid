class_name SymbolThumb
extends RefCounted
## 絵柄の画像の縮小版（元は 1024px で縮小用の段階画像を持たないため、小さく描くとぎらつく）。1 度作って使い回す。

const SIZE := 192

static var _cache: Dictionary = {}


static func of(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	if not _cache.has(tex):
		var img := tex.get_image()
		if img == null:
			return tex
		if img.is_compressed():
			img.decompress()
		img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		img.generate_mipmaps()
		_cache[tex] = ImageTexture.create_from_image(img)
	return _cache[tex]


static func rect(tex: Texture2D, side: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = of(tex)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.custom_minimum_size = Vector2(side, side)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t
