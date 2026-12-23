class_name LineGlow3D
extends Node3D
## 有効ラインの発光表示（3D）。ラインは SlotConfig.paylines のデータから作る。
## 通常時は消えていて、役が揃ったときだけ、光が左から右へ走ってラインを描く（shaders/win_line.gdshader）。
## 光はリールの上には重ねず、液晶の映像の中（リールの後ろ）を走る（BattleLcd3D.show_inside に ribbons を渡す）。
## リールの上で見せるのは、通った絵柄の点火だけ。
## 光が絵柄の位置を通るたびに on_node を呼ぶので、コマの点火（Reel3D）と時刻がそろう。

const LINE_SHADER := preload("res://shaders/win_line.gdshader")
const MAX_NODES := 8

var config: WinLineConfig = preload("res://data/win_line.tres")
var color: Color = Color(0.25, 1.0, 0.85)

## 光の帯を入れる節。光っている間だけ visible（液晶の映像は、見えている物があるときだけ撮るため）。
var ribbons := Node3D.new()
var _lines: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _strength: PackedFloat32Array
var _head: PackedFloat32Array
var _node_u: PackedFloat32Array
var _tweens: Array[Tween] = []
var _time := 0.0


## points_per_line: ラインごとの通過点（ローカル座標、左から右へ）。
## node_x: 各リールの絵柄の中心の x。node_half: 絵柄の半分の幅（m）。
func build(points_per_line: Array, node_x: PackedFloat32Array, node_half: float) -> void:
	if ribbons.get_parent() == null:
		ribbons.name = "Ribbons"
		ribbons.visible = false
		add_child(ribbons)
	for c in ribbons.get_children():
		c.queue_free()
	_lines.clear()
	_mats.clear()
	_strength.resize(points_per_line.size())
	_strength.fill(0.0)
	_head.resize(points_per_line.size())
	_head.fill(2.0)
	for pts: PackedVector3Array in points_per_line:
		var x0 := pts[0].x
		var length := pts[pts.size() - 1].x - x0
		_node_u.resize(node_x.size())
		for i in node_x.size():
			_node_u[i] = (node_x[i] - x0) / length
		var mi := MeshInstance3D.new()
		mi.mesh = _ribbon(pts, config.half_width)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = LINE_SHADER
		m.render_priority = 2   # 照準（1）より手前
		var padded := _node_u.duplicate()
		padded.resize(MAX_NODES)
		m.set_shader_parameter("nodes", padded)
		m.set_shader_parameter("node_count", mini(node_x.size(), MAX_NODES))
		m.set_shader_parameter("node_half", node_half)
		m.set_shader_parameter("width_m", length)
		m.set_shader_parameter("over_symbol", config.over_symbol)
		mi.material_override = m
		mi.visible = false
		ribbons.add_child(mi)
		_lines.append(mi)
		_mats.append(m)
		_set_color(_mats.size() - 1, color)


func line_count() -> int:
	return _lines.size()


## 1本を強調する。duration 秒かけて消える。
func highlight(line: int, intensity: float = 1.0, duration: float = 1.2) -> void:
	if line < 0 or line >= _lines.size():
		return
	_head[line] = 2.0
	_strength[line] = intensity
	var tw := _tween()
	tw.tween_method(func(v: float) -> void: _strength[line] = v, intensity, 0.0, duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


## 揃ったラインを順に描き、最後に全部を強く光らせてから薄れさせる。
## colors: ラインごとの色（空なら color）。on_node: func(line_order, reel) 光が絵柄を通ったとき。
func play_sequence(lines: Array, intensity: float = 1.0, time_scale: float = 1.0, hold_scale: float = 1.0,
		colors: Array[Color] = [], on_node: Callable = Callable()) -> void:
	clear()
	var level := intensity * (1.0 + config.multi_gain * (lines.size() - 1))
	var sweep := config.sweep_time * time_scale
	var step := config.line_step * time_scale
	for i in lines.size():
		var line: int = lines[i]
		_set_color(line, colors[i] if i < colors.size() else color)
		_head[line] = 0.0
		var tw := _tween()
		tw.tween_interval(step * i + 0.001)
		tw.tween_callback(func() -> void: _strength[line] = intensity)
		tw.tween_method(func(v: float) -> void: _head[line] = v, 0.0, 1.0, sweep)
		tw.tween_callback(func() -> void: _head[line] = 2.0)
		if on_node.is_valid():
			for r in _node_u.size():
				var nt := _tween()
				nt.tween_interval(step * i + sweep * _node_u[r] + 0.001)
				nt.tween_callback(on_node.bind(i, r))
	var all := _tween()
	all.tween_interval(step * (lines.size() - 1) + sweep + 0.02)
	var set_all := func(v: float) -> void:
		for line: int in lines:
			_strength[line] = v
	all.tween_method(set_all, level * 1.7, level, 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	all.tween_interval(config.hold_time * hold_scale)
	all.tween_method(set_all, level, 0.0, config.fade_time)


## 演出の途中でも片付ける（レバーを引いたときなど）。コマの点火の予約もここで消える。
func clear() -> void:
	for tw in _tweens:
		if tw and tw.is_valid():
			tw.kill()
	_tweens.clear()
	_strength.fill(0.0)


## clear() で一緒に止まる Tween。
func track_tween() -> Tween:
	return _tween()


## いちばん強く光っているラインの強さ（宝石の明るさなどに使う）。
func peak() -> float:
	var p := 0.0
	for s in _strength:
		p = maxf(p, s)
	return p


func _process(delta: float) -> void:
	_time += delta
	ribbons.visible = peak() > 0.01
	for i in _lines.size():
		var s := _strength[i]
		_lines[i].visible = s > 0.01
		if s > 0.01:
			_mats[i].set_shader_parameter("strength", s)
			_mats[i].set_shader_parameter("head", _head[i])
			_mats[i].set_shader_parameter("time_sec", _time)


func _set_color(line: int, c: Color) -> void:
	_mats[line].set_shader_parameter("color", Vector3(c.r, c.g, c.b))


func _tween() -> Tween:
	var tw := create_tween()
	_tweens.append(tw)
	return tw


## 点列に沿った帯（正面 +Z を向く）。角で切れないよう、前後の向きの平均で幅を取る。
func _ribbon(pts: PackedVector3Array, half: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := pts[0].x
	var length := pts[pts.size() - 1].x - x0
	for i in pts.size():
		var dir := pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
		var n := Vector3(-dir.y, dir.x, 0.0).normalized() * half
		var u := (pts[i].x - x0) / length
		st.set_uv(Vector2(u, -1.0))
		st.add_vertex(pts[i] - n)
		st.set_uv(Vector2(u, 1.0))
		st.add_vertex(pts[i] + n)
	for i in pts.size() - 1:
		for k: int in [0, 1, 3, 0, 3, 2]:
			st.add_index(i * 2 + k)
	return st.commit()
