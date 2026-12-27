class_name Reel3D
extends Node3D
## 3D の円筒リール1本。実際にメッシュが回転する。
##
## 表示角度 = (ロジックの位置 + 演出の上乗せ) × 360°/コマ数。
## ロジックの位置（ReelModel）・表示角度（このノード）・内部成立役（Phase 1B）は別々に持ち、
## このノードは「渡された位置を描く」だけで結果には関与しない。物理エンジンは使わない。
## コマ数が変わっても rebuild_strip() で 1コマの角度を計算し直す。

const REEL_SHADER := preload("res://shaders/reel_3d.gdshader")
const BRASS_SHADER := preload("res://shaders/reel_brass.gdshader")
const SEGMENTS := 96
## 石板 1 枚の、回転方向の分割数（丸みを出す）。
const SLAB_STEPS := 5

const PAPER_TEX := "res://assets/art/textures/reel_paper.png"
const SURFACE_TEX := "res://assets/art/props/stone_detail.png"   # 遺跡の小物と同じ筆むら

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
## 描く範囲（リールの中心からの、下と上の端の高さ、m）。ZERO なら円筒を全部描く。
var clip_range := Vector2.ZERO
## バックライト量（上段・中段・下段）。
var backlight: Vector3 = Vector3.ONE:
	set(v):
		backlight = v
		if _mat:
			_mat.set_shader_parameter("backlight", v)

## リールの灯り（1 で普通、0 で消灯）。祝福演出の暗転だけが使う。停止後にしか変えない。
var lamp: float = 1.0:
	set(v):
		if v == lamp:
			return
		lamp = v
		if _mat:
			_mat.set_shader_parameter("lamp_power", v)

var _mat: ShaderMaterial
var _drum: MeshInstance3D
var _strip_image: Image
var _strip_tex: ImageTexture
var _upgrade_image: Image
var _upgrade_tex: ImageTexture
var _brass: MeshInstance3D
var _brass_mat: ShaderMaterial
var _sink_t := -1.0
var _symbol_set: SymbolSet
var _glow: PackedFloat32Array
var _dim: PackedFloat32Array
var _strip_dirty := false
## マーキング（見た目だけ。docs/SYMBOL_MARKING.md）
var marking_config: SymbolMarkingConfig
var _marks: Array[StringName] = []
var _mark_target := 0.0
var _mark_mix := 0.0
var _mark_still := 1.0
var _mark_spin := 0.0
var _time := 0.0
var _logic_pos := 0.0
var _logic_vel := 0.0
var _prev_offset := 0.0
var _bounce_t := -1.0
var _bounce_scale := 1.0
var _kick_t := -1.0
var _shake_t := -1.0
var _snap_t := 1.0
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
	_drum.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_drum)
	# 境界の溝と真鍮の縁（石板と一緒に回る別オブジェクト）
	_brass = MeshInstance3D.new()
	_brass.name = "Brass"
	_brass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drum.add_child(_brass)
	_brass_mat = ShaderMaterial.new()
	_brass_mat.shader = BRASS_SHADER
	_brass.material_override = _brass_mat
	_mat = ShaderMaterial.new()
	_mat.shader = REEL_SHADER
	_drum.material_override = _mat
	_mat.set_shader_parameter("symbol_atlas", atlas.texture)
	_mat.set_shader_parameter("rainbow_index", _symbol_set.index_of(&"rainbow_seven"))
	_mat.set_shader_parameter("bar_index", _symbol_set.index_of(&"bar"))
	_mat.set_shader_parameter("atlas_grid", atlas.grid)
	RainbowSevenLook.apply(_mat, symbol_set, atlas)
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
	_upgrade_image = Image.create(n, 1, false, Image.FORMAT_RGBA8)
	_upgrade_image.fill(Color(0, 0, 0, 0))
	_upgrade_tex = ImageTexture.create_from_image(_upgrade_image)
	_mat.set_shader_parameter("upgrade_tex", _upgrade_tex)
	_write_strip_image()
	_rebuild_mesh()
	_mat.set_shader_parameter("strip_len", n)
	# コマの高さ = 円周 / コマ数
	_mat.set_shader_parameter("drum_len", drum_len())
	_mat.set_shader_parameter("aspect", width / (TAU * radius / float(drum_len())))


## 円筒のメッシュを作り直す。石板は円筒1周ぶんのコマ数（drum_len）だけ並べ、配列の長さ（15〜30 コマ）が
## 変わっても枚数は変えない。裏へ回った石板の絵柄をシェーダーが差し替えるので、同じ石板を使い回せる。
func _rebuild_mesh() -> void:
	if fx.stone_slabs:
		_drum.mesh = _build_slabs()
		_brass.mesh = _build_brass()
		_brass.visible = true
	else:
		_drum.mesh = _build_cylinder()
		_brass.visible = false


## コマ（配列上の位置）ごとの強化の見た目を設定する。level 0〜3、color は系統の色。見た目だけ。
## stage: 進化の段階（0〜2）。石板の左右に、系譜の色の帯と段階の数の菱形を彫る。
func set_symbol_upgrade(index: int, level: int, color: Color = Color(0.55, 0.9, 1.0), stage: int = 0) -> void:
	if _upgrade_image == null:
		return
	_upgrade_image.set_pixel(posmod(index, strip.length()), 0, Color(color.r, color.g, color.b, (clampi(level, 0, 3) + 4 * clampi(stage, 0, 2)) / 15.0))
	_upgrade_tex.update(_upgrade_image)


func apply_fx_config() -> void:
	_mat.set_shader_parameter("symbol_scale", fx.symbol_scale)
	_mat.set_shader_parameter("symbol_wide", fx.symbol_wide)
	_mat.set_shader_parameter("stone", 1.0 if fx.stone_slabs else 0.0)
	_mat.set_shader_parameter("slab_gap", fx.slab_gap)
	_mat.set_shader_parameter("slab_bevel", fx.slab_bevel)
	_mat.set_shader_parameter("rim_uv", fx.rim_width / maxf(width, 0.001))
	_mat.set_shader_parameter("engrave", fx.engrave)
	_brass_mat.set_shader_parameter("brass", Vector3(fx.brass_color.r, fx.brass_color.g, fx.brass_color.b))
	_brass_mat.set_shader_parameter("seam", Vector3(fx.seam_color.r, fx.seam_color.g, fx.seam_color.b))
	_brass_mat.set_shader_parameter("rim_uv", fx.rim_width / maxf(width, 0.001))
	_rebuild_mesh()
	if fx.paper_texture > 0.0:
		_mat.set_shader_parameter("paper_tex", load(PAPER_TEX))
	_mat.set_shader_parameter("paper_tex_mix", fx.paper_texture)
	_mat.set_shader_parameter("drum_shade", Vector3(fx.drum_round, fx.drum_edge, fx.side_shadow))
	_mat.set_shader_parameter("cell_line", fx.cell_line)
	var base := fx.stone_color if fx.stone_slabs else fx.paper_color
	_mat.set_shader_parameter("paper_color", Vector3(base.r, base.g, base.b))
	_mat.set_shader_parameter("backlight_color", Vector3(fx.backlight_color.r, fx.backlight_color.g, fx.backlight_color.b))
	_mat.set_shader_parameter("backlight_strength", fx.backlight_strength)
	_mat.set_shader_parameter("symbol_light", fx.symbol_light)
	_mat.set_shader_parameter("surface", fx.surface)
	if fx.surface != ReelFxConfig.Surface.PLAIN:
		var c := fx.surface_colors[fx.surface]
		_mat.set_shader_parameter("surface_tex", load(SURFACE_TEX))
		_mat.set_shader_parameter("surface_color", Vector3(c.r, c.g, c.b))
		_mat.set_shader_parameter("surface_level", fx.surface_levels[fx.surface])


func display(pos_koma: float, vel_koma_per_sec: float) -> void:
	_logic_pos = pos_koma
	_logic_vel = vel_koma_per_sec


func play_start_kick() -> void:
	_kick_t = 0.0


func play_stop_bounce(intensity: float = 1.0) -> void:
	_bounce_t = 0.0
	_bounce_scale = intensity
	_sink_t = 0.0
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


## マーキングの見た目の設定を反映する。マテリアルはリールごとに別なので、ほかのリールや絵柄には影響しない。
func apply_marking_config(cfg: SymbolMarkingConfig, atlas: SymbolAtlas) -> void:
	marking_config = cfg
	_mat.set_shader_parameter("mark_sdf", atlas.distance_texture())
	_mat.set_shader_parameter("mark_sdf_range", SymbolAtlas.SDF_RANGE)
	_mat.set_shader_parameter("mark_color", Vector3(cfg.outline_color.r, cfg.outline_color.g, cfg.outline_color.b))
	_mat.set_shader_parameter("mark_ink", Vector3(cfg.ink_color.r, cfg.ink_color.g, cfg.ink_color.b))
	_mat.set_shader_parameter("mark_width", Vector4(cfg.outline_width, cfg.ink_width, cfg.frame_width, cfg.frame_gap))
	_mat.set_shader_parameter("mark_level", Vector4(cfg.glow_strength, cfg.frame_glow, cfg.background_tint, cfg.corner_strength))
	_mat.set_shader_parameter("mark_symbol_gain", cfg.symbol_brightness)
	_mat.set_shader_parameter("mark_other", Vector2(cfg.other_brightness, cfg.other_saturation))
	_mat.set_shader_parameter("mark_blur", cfg.spin_blur)
	_mat.set_shader_parameter("mark_plate", Vector3(cfg.plate_color.r, cfg.plate_color.g, cfg.plate_color.b))
	_mat.set_shader_parameter("mark_platinum", Vector3(cfg.platinum_color.r, cfg.platinum_color.g, cfg.platinum_color.b))
	_mat.set_shader_parameter("mark_line", Vector4(cfg.line_width, cfg.halo_strength, cfg.halo_falloff, cfg.rim_width))
	set_mark_style(FxSettings.mark_style)
	_mat.set_shader_parameter("mark_back", Vector3(cfg.background_color.r, cfg.background_color.g, cfg.background_color.b))


## 刻印の見せ方（FxSettings.MarkStyle）。いつでもすぐ変わる。
func set_mark_style(style: int) -> void:
	_mat.set_shader_parameter("mark_style", style)


## 目で追う補助（AimAssist）。null なら無し。回転中だけ見える。
func set_aim_assist(cfg: AimAssistConfig) -> void:
	_mat.set_shader_parameter("aim_assist", Vector4(cfg.close_in, cfg.close_glow, cfg.trail_strength, cfg.trail_length) if cfg != null else Vector4.ZERO)
	if marking_config != null:
		_mat.set_shader_parameter("mark_other", Vector2(cfg.other_brightness, cfg.other_saturation) if cfg != null
				else Vector2(marking_config.other_brightness, marking_config.other_saturation))


## 配列上の位置 index のコマが、いま刻印されているか。
func is_marked(index: int) -> bool:
	return _mark_target > 0.0 and _marks.has(strip.symbol_at(index))


## PERFECT で止まったコマの光（輪が絵柄へ集まり、輪郭が鋭く光って消える）。見た目だけ。
func play_snap(index: int) -> void:
	_snap_t = 0.0
	_mat.set_shader_parameter("snap_cell", float(posmod(index, strip.length())))
	_mat.set_shader_parameter("snap_level", FxSettings.flash_amount(1.0) if not FxSettings.reduce_flashing else 0.5)


## 役が揃ったコマの見た目の設定（見た目だけ。data/win_line.tres）。
func apply_win_config(cfg: WinLineConfig) -> void:
	var colors := PackedVector3Array()
	for s in _symbol_set.symbols:
		var c := cfg.color_of(s.id)
		colors.append(Vector3(c.r, c.g, c.b))
	colors.resize(32)
	_mat.set_shader_parameter("win_colors", colors)
	_mat.set_shader_parameter("win_level", Vector3(cfg.cell_darken, cfg.ray_strength, cfg.ignite_flash))


## 強調する絵柄。空なら通常の表示に戻る。同じ絵柄は、この帯のすべての位置が対象になる。
func set_marks(symbols: Array[StringName]) -> void:
	_mark_target = 0.0 if symbols.is_empty() else 1.0
	if not symbols.is_empty():
		# 解除のときは、薄れて消えるまで前の対象を残す（_process で消す）
		_marks = symbols.duplicate()
		_strip_dirty = true


## 段（-1 上段, 0 中段, 1 下段）の中心のローカル座標。
func row_position(row: int) -> Vector3:
	var a := -float(row) * koma_angle()
	return Vector3(0.0, radius * sin(a), radius * cos(a))


func _process(delta: float) -> void:
	if _mat == null:
		return
	_time += delta
	_update_marking(delta)
	if _strip_dirty:
		_write_strip_image()
	if _snap_t < 1.0:
		_snap_t = minf(_snap_t + delta / fx.snap_time, 1.0)
		_mat.set_shader_parameter("snap_t", _snap_t)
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
	# 停止の瞬間に石板が奥へ沈んで戻る（機械的な反動）
	if _sink_t >= 0.0:
		_sink_t += delta
		var se := exp(-18.0 * _sink_t)
		if se < 0.01:
			_sink_t = -1.0
			_drum.position.z = 0.0
		else:
			_drum.position.z = -fx.stop_sink * _bounce_scale * se

	if clip_range != Vector2.ZERO:
		var up := global_basis.get_scale().y
		for m: ShaderMaterial in [_mat, _brass_mat]:
			m.set_shader_parameter("clip_origin", global_position + global_basis.y * (clip_range.x + clip_range.y) * 0.5)
			m.set_shader_parameter("clip_up", global_basis.y.normalized())
			m.set_shader_parameter("clip_half", (clip_range.y - clip_range.x) * 0.5 * up)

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
	_mat.set_shader_parameter("win_flash_on", 0.0 if FxSettings.reduce_flashing else 1.0)


func _update_marking(delta: float) -> void:
	if marking_config == null or (_mark_mix == 0.0 and _mark_target == 0.0):
		return
	_mark_mix = move_toward(_mark_mix, _mark_target, delta / maxf(marking_config.fade_time, 0.001))
	if _mark_mix == 0.0:
		_marks.clear()
		_strip_dirty = true
	# 呼吸は止まっているときだけ。回り出したら一定の明るさへ戻す
	var still := _logic_vel == 0.0 and not FxSettings.reduce_flashing
	_mark_still = move_toward(_mark_still, 1.0 if still else 0.0, delta / (0.6 if still else 0.15))
	var wave := 0.5 - 0.5 * cos(_time * TAU / marking_config.breath_period)
	# 対象外のコマを沈めるのは回転中だけ。止まったら元の色へ戻す
	_mark_spin = move_toward(_mark_spin, 1.0 if _logic_vel != 0.0 else 0.0, delta / 0.12)
	_mat.set_shader_parameter("mark_spin", _mark_spin)
	_mat.set_shader_parameter("mark_mix", _mark_mix)
	_mat.set_shader_parameter("mark_breath", 1.0 - marking_config.breath_depth * wave * _mark_still)


func _write_strip_image() -> void:
	for i in strip.length():
		var sym := maxi(_symbol_set.index_of(strip.symbols[i]), 0)
		_strip_image.set_pixel(i, 0, Color(sym / 255.0, _glow[i], _dim[i], 1.0 if _marks.has(strip.symbols[i]) else 0.0))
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


## 石板を並べた円筒。1 枚ごとに面取りと厚みを持つ。UV は円筒と同じ（絵柄はシェーダーが貼る）。
func _build_slabs() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := drum_len()
	var half := 0.5 - fx.slab_gap * 0.5
	var bevel := minf(fx.slab_bevel, half * 0.5)
	# 回転方向の断面: (コマ単位の位置, 半径の引き込み量)
	var prof: Array[Vector2] = [Vector2(-half, fx.slab_thickness), Vector2(-half, fx.slab_bevel_depth)]
	for i in SLAB_STEPS + 1:
		prof.append(Vector2(lerpf(-half + bevel, half - bevel, float(i) / SLAB_STEPS), 0.0))
	prof.append(Vector2(half, fx.slab_bevel_depth))
	prof.append(Vector2(half, fx.slab_thickness))
	# 幅方向の断面: (x, 半径の引き込み量)
	var xw := width * 0.5 - fx.rim_width
	var bx := bevel * TAU * radius / float(n)
	var xs: Array[Vector2] = [Vector2(-xw, fx.slab_bevel_depth), Vector2(-xw + bx, 0.0), Vector2(xw - bx, 0.0), Vector2(xw, fx.slab_bevel_depth)]
	for j in n:
		for a in prof.size() - 1:
			for b in xs.size() - 1:
				var quad: Array[Vector3] = []
				var uv: Array[Vector2] = []
				for corner: Vector2i in [Vector2i(a, b), Vector2i(a + 1, b), Vector2i(a, b + 1), Vector2i(a + 1, b + 1)]:
					var pp := prof[corner.x]
					var xx := xs[corner.y]
					var v := (float(j) + pp.x) / float(n)
					var ang := v * TAU
					var r := radius - maxf(pp.y, xx.y)
					quad.append(Vector3(xx.x, sin(ang) * r, cos(ang) * r))
					uv.append(Vector2(xx.x / width + 0.5, v))
				for idx: int in [0, 2, 1, 1, 2, 3]:
					st.set_uv(uv[idx])
					st.add_vertex(quad[idx])
	st.generate_normals()
	return st.commit()


## 石板の間の溝の底（薄い影の色）と、左右の真鍮の縁。溝の底は、奥や隣が透けて見えないようにふさぐ役も持つ。
func _build_brass() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := drum_len()
	var xw := width * 0.5 - fx.rim_width
	var r_gap := radius - fx.slab_bevel_depth * 1.3
	var hg := fx.slab_gap * 0.5 + 0.01
	for j in n:
		var a0 := (float(j) + 0.5 - hg) / float(n) * TAU
		var a1 := (float(j) + 0.5 + hg) / float(n) * TAU
		_band(st, -xw, xw, a0, a1, r_gap)
	# 左右の縁（石板より少し高い輪）
	var r_rim := radius + 0.004
	for j in SEGMENTS:
		var a0 := float(j) / SEGMENTS * TAU
		var a1 := float(j + 1) / SEGMENTS * TAU
		_band(st, -width * 0.5, -xw, a0, a1, r_rim)
		_band(st, xw, width * 0.5, a0, a1, r_rim)
		# 縁の内側の壁。石板は縁より低いので、無いと斜めから見たときに円筒の中の暗がりが点線のように覗く
		for x: float in [-xw, xw]:
			_wall(st, x, a0, a1, radius - fx.slab_thickness, r_rim)
	return st.commit()


## x の位置に立つ、輪の側面（r0 から r1 まで）。
func _wall(st: SurfaceTool, x: float, a0: float, a1: float, r0: float, r1: float) -> void:
	var pts := [[r0, a0], [r0, a1], [r1, a0], [r1, a1]]
	for idx: int in [0, 1, 2, 2, 1, 3]:
		var r: float = pts[idx][0]
		var a: float = pts[idx][1]
		st.set_normal(Vector3(-signf(x), 0.0, 0.0))
		st.set_uv(Vector2(x / width + 0.5, a / TAU))
		st.add_vertex(Vector3(x, sin(a) * r, cos(a) * r))


func _band(st: SurfaceTool, x0: float, x1: float, a0: float, a1: float, r: float) -> void:
	var pts := [[x0, a0], [x0, a1], [x1, a0], [x1, a1]]
	for idx: int in [0, 1, 2, 2, 1, 3]:
		var x: float = pts[idx][0]
		var a: float = pts[idx][1]
		st.set_normal(Vector3(0.0, sin(a), cos(a)))
		st.set_uv(Vector2((x / width + 0.5), a / TAU))
		st.add_vertex(Vector3(x, sin(a) * r, cos(a) * r))
