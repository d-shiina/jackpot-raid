class_name Reel3D
extends Node3D
## 3D の円筒リール1本。実際にメッシュが回転する。
##
## 表示角度 = (ロジックの位置 + 演出の上乗せ) × 360°/コマ数。
## ロジックの位置（ReelModel）・表示角度（このノード）・内部成立役（Phase 1B）は別々に持ち、
## このノードは「渡された位置を描く」だけで結果には関与しない。物理エンジンは使わない。
## コマ数が変わっても rebuild_strip() で 1コマの角度を計算し直す。

const REEL_SHADER := preload("res://shaders/reel_3d.gdshader")
const SEGMENTS := 96

const PAPER_TEX := "res://assets/art/textures/reel_paper.png"

var strip: ReelStrip
var fx: ReelFxConfig
var radius: float = 0.6
var width: float = 0.3
## 円筒1周ぶんのコマ数。0 なら配列のコマ数（1コマ = 360°/コマ数）。
## 筐体に収まる小さな円筒にしたいとき、配列より少ない数にする（裏側は見えないので絵柄は正面基準で貼る）。
var drum_koma: int = 0
## 演出による位置の上乗せ（コマ）。逆回転などが動かす。
var visual_offset: float = 0.0
var blur_scale: float = 1.0
## バックライト量（上段・中段・下段）。
var backlight: Vector3 = Vector3.ONE:
	set(v):
		backlight = v
		if _mat:
			_mat.set_shader_parameter("backlight", v)

var _mat: ShaderMaterial
var _drum: MeshInstance3D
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
var _base_pos := Vector3.ZERO


func setup(p_strip: ReelStrip, symbol_set: SymbolSet, atlas: SymbolAtlas, p_fx: ReelFxConfig, p_radius: float, p_width: float) -> void:
	strip = p_strip
	fx = p_fx
	radius = p_radius
	width = p_width
	_symbol_set = symbol_set
	_base_pos = position
	_drum = MeshInstance3D.new()
	_drum.mesh = _build_cylinder()
	_drum.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_drum)
	_mat = ShaderMaterial.new()
	_mat.shader = REEL_SHADER
	_drum.material_override = _mat
	_mat.set_shader_parameter("symbol_atlas", atlas.texture)
	_mat.set_shader_parameter("atlas_grid", atlas.grid)
	_mat.set_shader_parameter("backlight", backlight)
	rebuild_strip()
	apply_fx_config()


## 1コマあたりの回転角（ラジアン）。コマ数から毎回求める。
func koma_angle() -> float:
	return TAU / float(drum_len())


## 円筒1周ぶんのコマ数。
func drum_len() -> int:
	return drum_koma if drum_koma > 0 else strip.length()


## 配列が変わったとき（絵柄の追加・削除など）に呼ぶ。
func rebuild_strip() -> void:
	var n := strip.length()
	_glow.resize(n)
	_dim.resize(n)
	_strip_image = Image.create(n, 1, false, Image.FORMAT_RGBA8)
	_strip_tex = null
	_write_strip_image()
	_mat.set_shader_parameter("strip_len", n)
	# コマの高さ = 円周 / コマ数
	_mat.set_shader_parameter("drum_len", drum_len())
	_mat.set_shader_parameter("aspect", width / (TAU * radius / float(drum_len())))
	# 1コマあたりの陰影の付き方を、円筒の大きさによらず同じにする
	_mat.set_shader_parameter("shade_curve", 1.75 * float(drum_len()) / float(n))


func apply_fx_config() -> void:
	_mat.set_shader_parameter("symbol_scale", fx.symbol_scale)
	if ResourceLoader.exists(PAPER_TEX):
		_mat.set_shader_parameter("paper_tex", load(PAPER_TEX))
		_mat.set_shader_parameter("paper_tex_mix", 1.0)
		_mat.set_shader_parameter("paper_gain", 1.12)
		_mat.set_shader_parameter("paper_color", Vector3(1.0, 0.97, 0.90))
		_mat.set_shader_parameter("backlight_color", Vector3(1.0, 0.99, 0.96))
	_mat.set_shader_parameter("edge_shadow", fx.edge_shadow)
	_mat.set_shader_parameter("paper_color", Vector3(fx.paper_color.r, fx.paper_color.g, fx.paper_color.b))
	_mat.set_shader_parameter("backlight_color", Vector3(fx.backlight_color.r, fx.backlight_color.g, fx.backlight_color.b))
	_mat.set_shader_parameter("backlight_strength", fx.backlight_strength)


func display(pos_koma: float, vel_koma_per_sec: float) -> void:
	_logic_pos = pos_koma
	_logic_vel = vel_koma_per_sec


func play_start_kick() -> void:
	_kick_t = 0.0


func play_stop_bounce(intensity: float = 1.0) -> void:
	_bounce_t = 0.0
	_bounce_scale = intensity
	play_shake(intensity)


func play_shake(intensity: float = 1.0) -> void:
	_shake_t = 0.0
	_shake_scale = intensity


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


## 段（-1 上段, 0 中段, 1 下段）の中心のローカル座標。
func row_position(row: int) -> Vector3:
	var a := -float(row) * koma_angle()
	return Vector3(0.0, radius * sin(a), radius * cos(a))


func _process(delta: float) -> void:
	if _mat == null:
		return
	_time += delta
	if _strip_dirty:
		_write_strip_image()
	var extra := visual_offset
	if _kick_t >= 0.0:
		_kick_t += delta
		var k := _kick_t / fx.kick_time
		if k >= 1.0:
			_kick_t = -1.0
		else:
			extra -= fx.kick_back * sin(k * PI)
	if _bounce_t >= 0.0:
		_bounce_t += delta
		var env := exp(-fx.bounce_decay * _bounce_t)
		if env < 0.004:
			_bounce_t = -1.0
		else:
			extra += fx.bounce_amplitude * _bounce_scale * env * sin(TAU * fx.bounce_frequency * _bounce_t)
	var shake := Vector3.ZERO
	if _shake_t >= 0.0:
		_shake_t += delta
		var s := 1.0 - _shake_t / fx.stop_shake_time
		if s <= 0.0:
			_shake_t = -1.0
		else:
			# ピクセル指定の振動量を、おおよそのメートルに換算する（1px ≒ 1.2mm）
			var amp := FxSettings.shake_amount(fx.stop_shake_px) * 0.0012 * _shake_scale * s * s
			shake = Vector3(FxSettings.rng.randf_range(-0.3, 0.3), FxSettings.rng.randf_range(-1.0, 1.0), 0.0) * amp
	position = _base_pos + shake

	var offset_vel := (visual_offset - _prev_offset) / maxf(delta, 0.0001)
	_prev_offset = visual_offset
	var n := float(strip.length())
	var shown := fposmod(_logic_pos + extra, n)
	# 正の回転で正面の絵柄が下へ動く
	_drum.rotation.x = shown * koma_angle()
	_mat.set_shader_parameter("pos", shown)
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


## 軸が X の、ふたのない円筒。UV.x = 幅方向、UV.y = 円周方向（正面 +Z が 0、上へ向かって増える）。
func _build_cylinder() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in SEGMENTS + 1:
		var v := float(j) / SEGMENTS
		var a := v * TAU
		var nrm := Vector3(0.0, sin(a), cos(a))
		for side in 2:
			verts.append(Vector3((float(side) - 0.5) * width, nrm.y * radius, nrm.z * radius))
			normals.append(nrm)
			uvs.append(Vector2(float(side), v))
	for j in SEGMENTS:
		var i := j * 2
		indices.append_array([i, i + 2, i + 1, i + 1, i + 2, i + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
