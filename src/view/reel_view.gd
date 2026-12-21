class_name ReelView
extends Control
## リール1本の表示。ロジック（ReelModel）から渡された位置・速度を描くだけで、
## 結果には関与しない。バウンド・振動・発光・バックライトなど演出用の状態は
## すべてこのノードの中で完結し、リールごとに独立して制御できる。

const REEL_SHADER := preload("res://shaders/reel.gdshader")

var strip: ReelStrip
var fx: ReelFxConfig
## 演出による位置の上乗せ（コマ）。逆回転などの始動演出が動かす。
var visual_offset: float = 0.0
## 演出によるブラー量の倍率（テストシーンから調整）。
var blur_scale: float = 1.0
## バックライト量（上段・中段・下段）。
var backlight: Vector3 = Vector3.ONE:
	set(v):
		backlight = v
		if _mat:
			_mat.set_shader_parameter("backlight", v)

var _mat: ShaderMaterial
var _rect: ColorRect
var _strip_image: Image
var _strip_tex: ImageTexture
var _symbol_set: SymbolSet
var _glow: PackedFloat32Array
var _dim: PackedFloat32Array
var _strip_dirty := false
var _time := 0.0
var _logic_pos := 0.0
var _logic_vel := 0.0
var _prev_offset := 0.0
var _bounce_t := -1.0
var _bounce_scale := 1.0
var _kick_t := -1.0
var _shake_t := -1.0
var _shake_scale := 1.0
var _base_pos := Vector2.ZERO
var _base_pos_set := false


func setup(p_strip: ReelStrip, symbol_set: SymbolSet, atlas: SymbolAtlas, p_fx: ReelFxConfig) -> void:
	strip = p_strip
	fx = p_fx
	_symbol_set = symbol_set
	clip_contents = true
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	_mat = ShaderMaterial.new()
	_mat.shader = REEL_SHADER
	_rect.material = _mat
	_mat.set_shader_parameter("symbol_atlas", atlas.texture)
	_mat.set_shader_parameter("atlas_grid", atlas.grid)
	_mat.set_shader_parameter("backlight", backlight)
	var hdr := RenderInfo.linear_canvas(get_viewport())
	_mat.set_shader_parameter("hdr_boost", 1.35 if hdr else 1.0)
	_mat.set_shader_parameter("linear_out", hdr)
	rebuild_strip()
	apply_fx_config()


## 配列が変わったとき（リール改造など）に呼ぶ。
func rebuild_strip() -> void:
	var n := strip.length()
	_glow.resize(n)
	_dim.resize(n)
	_strip_image = Image.create(n, 1, false, Image.FORMAT_RGBA8)
	_strip_tex = null
	_write_strip_image()
	_mat.set_shader_parameter("strip_len", n)


## ReelFxConfig の値をシェーダーへ反映する（調整UIから値を変えたあとに呼ぶ）。
func apply_fx_config() -> void:
	_mat.set_shader_parameter("curvature", fx.curvature)
	_mat.set_shader_parameter("visible_rows", fx.visible_rows)
	_mat.set_shader_parameter("symbol_scale", fx.symbol_scale)
	_mat.set_shader_parameter("edge_shadow", fx.edge_shadow)
	_mat.set_shader_parameter("paper_color", Vector3(fx.paper_color.r, fx.paper_color.g, fx.paper_color.b))
	_mat.set_shader_parameter("backlight_color", Vector3(fx.backlight_color.r, fx.backlight_color.g, fx.backlight_color.b))
	_mat.set_shader_parameter("backlight_strength", fx.backlight_strength)
	_update_aspect()


## 毎フレーム、ロジック上の位置（コマ）と速度（コマ/秒）を渡す。
func display(pos_koma: float, vel_koma_per_sec: float) -> void:
	_logic_pos = pos_koma
	_logic_vel = vel_koma_per_sec


## 回転開始の合図。わずかに逆方向へ沈んでから回り出す。
func play_start_kick() -> void:
	_kick_t = 0.0


## 停止の合図。バウンドと枠の微振動を始める。
func play_stop_bounce(intensity: float = 1.0) -> void:
	_bounce_t = 0.0
	_bounce_scale = intensity
	play_shake(intensity)


func play_shake(intensity: float = 1.0) -> void:
	_shake_t = 0.0
	_shake_scale = intensity


## 配列上の index 番目の絵柄を光らせる（0 で消灯）。
func set_symbol_glow(index: int, amount: float) -> void:
	_glow[posmod(index, _glow.size())] = clampf(amount, 0.0, 1.0)
	_strip_dirty = true


func set_symbol_dim(index: int, amount: float) -> void:
	_dim[posmod(index, _dim.size())] = clampf(amount, 0.0, 1.0)
	_strip_dirty = true


func clear_highlights() -> void:
	_glow.fill(0.0)
	_dim.fill(0.0)
	_strip_dirty = true


## 段（-1 上段, 0 中段, 1 下段）の中心の y 座標（このコントロール内）。
func row_center_y(row: int) -> float:
	var half := size.y * 0.5
	var rows_half := fx.visible_rows * 0.5
	if fx.curvature <= 0.001:
		return half + half * float(row) / rows_half
	return half + half * sin(fx.curvature * float(row) / rows_half) / sin(fx.curvature)


## コマ1つぶんの見かけの高さ（中段付近、ピクセル）。
func koma_height() -> float:
	return row_center_y(1) - row_center_y(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _mat:
		_update_aspect()


func _update_aspect() -> void:
	if size.y <= 0.0:
		return
	# コマの高さ（平面換算）に対するリール幅の比
	var koma_h := size.y / fx.visible_rows
	if fx.curvature > 0.001:
		koma_h *= fx.curvature / sin(fx.curvature)
	_mat.set_shader_parameter("aspect", size.x / koma_h)


func _process(delta: float) -> void:
	if _mat == null:
		return
	_time += delta
	if not _base_pos_set:
		_base_pos = position
		_base_pos_set = true
	if _strip_dirty:
		_write_strip_image()

	var extra := visual_offset
	# 始動時の沈み込み
	if _kick_t >= 0.0:
		_kick_t += delta
		var k := _kick_t / fx.kick_time
		if k >= 1.0:
			_kick_t = -1.0
		else:
			extra -= fx.kick_back * sin(k * PI)
	# 停止時のバウンド（行き過ぎてから戻る減衰振動）
	if _bounce_t >= 0.0:
		_bounce_t += delta
		var env := exp(-fx.bounce_decay * _bounce_t)
		if env < 0.004:
			_bounce_t = -1.0
		else:
			extra += fx.bounce_amplitude * _bounce_scale * env * sin(TAU * fx.bounce_frequency * _bounce_t)
	# 枠の微細な振動
	var shake := Vector2.ZERO
	if _shake_t >= 0.0:
		_shake_t += delta
		var s := 1.0 - _shake_t / fx.stop_shake_time
		if s <= 0.0:
			_shake_t = -1.0
		else:
			var amp := FxSettings.shake_amount(fx.stop_shake_px) * _shake_scale * s * s
			shake = Vector2(FxSettings.rng.randf_range(-0.35, 0.35), FxSettings.rng.randf_range(-1.0, 1.0)) * amp
	position = _base_pos + shake

	var offset_vel := (visual_offset - _prev_offset) / maxf(delta, 0.0001)
	_prev_offset = visual_offset
	var n := float(strip.length())
	_mat.set_shader_parameter("pos", fposmod(_logic_pos + extra, n))
	_mat.set_shader_parameter("velocity", _logic_vel + offset_vel)
	_mat.set_shader_parameter("blur_strength", FxSettings.blur_amount(fx.blur_strength) * blur_scale)
	_mat.set_shader_parameter("time_sec", _time)


func _write_strip_image() -> void:
	for i in strip.length():
		var sym := maxi(_symbol_set.index_of(strip.symbols[i]), 0)
		_strip_image.set_pixel(i, 0, Color(sym / 255.0, _glow[i], _dim[i], 1.0))
	if _strip_tex == null:
		_strip_tex = ImageTexture.create_from_image(_strip_image)
		_mat.set_shader_parameter("strip_tex", _strip_tex)
	else:
		_strip_tex.update(_strip_image)
	_strip_dirty = false
