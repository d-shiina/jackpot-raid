class_name AimGuide3D
extends Node3D
## 目押しガイド: 中段の判定ラインに常設する照準（docs/FATE_RELEASE.md 2 章）。
##
## リールの円筒と同じ半径・同じ角度の計算で面に沿って作るので、線の位置は ReelModel の「コマの中心」と一致する。
## 光り方は常に一定。絵柄が来たことや内部成立を知らせる変化は付けない。

var config: AimGuideConfig = preload("res://data/aim_guide.tres")

var _mesh: MeshInstance3D


## reels: 各リールの Reel3D。early_mk / late_mk: 押してよい範囲（絵柄の中心がラインの手前・通過後にある距離）。
func build(reels: Array[Reel3D], early_mk: int, late_mk: int) -> void:
	if _mesh == null:
		_mesh = MeshInstance3D.new()
		_mesh.name = "AimGuideMesh"
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.render_priority = 1
		_mesh.material_override = m
		add_child(_mesh)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in reels.size():
		_build_reel(st, reels[i], early_mk, late_mk)
	_mesh.mesh = st.commit()


func _build_reel(st: SurfaceTool, reel: Reel3D, early_mk: int, late_mk: int) -> void:
	var c := config
	var o := reel.position
	var half := reel.width * 0.5
	var koma := reel.koma_angle()
	# 絵柄は上から来る。手前（まだ来ていない）側が上
	var top := koma * early_mk / 1000.0
	var bottom := -koma * late_mk / 1000.0
	var inner := half - c.arrow_size * 1.15
	if top - bottom > 0.0:
		_patch(st, o, reel.radius, -inner, inner, bottom, top, c.zone_color)
	# 判定ライン。絵柄の中心が分かるよう、真ん中を少しだけ空ける
	var la := c.line_half / reel.radius
	var gap := half * 0.10
	_patch(st, o, reel.radius, -inner, -gap, -la, la, c.line_color)
	_patch(st, o, reel.radius, gap, inner, -la, la, c.line_color)
	# 範囲の端の目盛り（左右だけ。絵柄に重ねない）
	var ta := c.tick_half / reel.radius
	for a: float in [top, bottom]:
		if absf(a) < 0.001:
			continue
		_patch(st, o, reel.radius, -half, -half + c.tick_length, a - ta, a + ta, c.tick_color)
		_patch(st, o, reel.radius, half - c.tick_length, half, a - ta, a + ta, c.tick_color)
	# 内向きの三角形
	for side: float in [-1.0, 1.0]:
		_arrow(st, o, reel.radius, side, half, c.arrow_size * 1.28, c.arrow_edge_color, 0.0)
		_arrow(st, o, reel.radius, side, half, c.arrow_size, c.arrow_color, 0.001)


func _point(o: Vector3, r: float, x: float, a: float, extra: float = 0.0) -> Vector3:
	var rr := r + config.lift + extra
	return o + Vector3(x, sin(a) * rr, cos(a) * rr)


## 円筒の面に沿った四角。
func _patch(st: SurfaceTool, o: Vector3, r: float, x0: float, x1: float, a0: float, a1: float, color: Color) -> void:
	var steps := maxi(int(ceilf(absf(a1 - a0) / 0.05)), 1)
	st.set_color(color)
	for i in steps:
		var b0 := lerpf(a0, a1, float(i) / steps)
		var b1 := lerpf(a0, a1, float(i + 1) / steps)
		var q := [_point(o, r, x0, b0), _point(o, r, x0, b1), _point(o, r, x1, b0), _point(o, r, x1, b1)]
		for idx: int in [0, 1, 2, 2, 1, 3]:
			st.add_vertex(q[idx])


func _arrow(st: SurfaceTool, o: Vector3, r: float, side: float, half: float, size: float, color: Color, extra: float) -> void:
	var a := size * 0.62 / r
	st.set_color(color)
	st.add_vertex(_point(o, r, side * half, a, extra))
	st.add_vertex(_point(o, r, side * half, -a, extra))
	st.add_vertex(_point(o, r, side * (half - size), 0.0, extra))
