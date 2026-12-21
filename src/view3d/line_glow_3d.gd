class_name LineGlow3D
extends Node3D
## 有効ラインの発光表示（3D）。ラインは SlotConfig.paylines のデータから作る。
## 通常時は消えていて、成立時だけ魔力の光として点く。
## 複数成立時は play_sequence() で順番に点灯し、最後に全ラインを同時に光らせる。

var color: Color = Color(0.25, 1.0, 0.85)

var _lines: Array[MeshInstance3D] = []
var _mats: Array[StandardMaterial3D] = []
var _strength: PackedFloat32Array
var _tweens: Array[Tween] = []
var _time := 0.0


## points_per_line: ラインごとの通過点（ローカル座標）。左端・各リールの絵柄中心・右端。
func build(points_per_line: Array) -> void:
	for c in get_children():
		c.queue_free()
	_lines.clear()
	_mats.clear()
	_strength.resize(points_per_line.size())
	_strength.fill(0.0)
	for pts: PackedVector3Array in points_per_line:
		var mi := MeshInstance3D.new()
		mi.mesh = _ribbon(pts, 0.011)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(0, 0, 0)
		mi.material_override = m
		mi.visible = false
		add_child(mi)
		_lines.append(mi)
		_mats.append(m)


func line_count() -> int:
	return _lines.size()


## 1本を強調する。duration 秒かけて消える。
func highlight(line: int, intensity: float = 1.0, duration: float = 1.2) -> void:
	if line < 0 or line >= _lines.size():
		return
	_strength[line] = intensity
	var tw := _tween()
	tw.tween_method(func(v: float) -> void: _strength[line] = v, intensity, 0.0, duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


## 複数成立の演出: 1本ずつ順に点灯 → 最後に全部を同時発光。
func play_sequence(lines: Array, intensity: float = 1.0, step: float = 0.28, hold: float = 1.1) -> void:
	clear()
	var tw := _tween()
	for line: int in lines:
		tw.tween_callback(func() -> void: _strength[line] = intensity * 1.2)
		tw.tween_method(func(v: float) -> void: _strength[line] = v, intensity * 1.2, intensity * 0.25, step)
	tw.tween_interval(0.08)
	tw.tween_method(func(v: float) -> void:
		for line: int in lines:
			_strength[line] = v, intensity * 1.6, intensity, 0.18)
	tw.tween_interval(hold)
	tw.tween_method(func(v: float) -> void:
		for line: int in lines:
			_strength[line] = v, intensity, 0.0, 0.5)


func clear() -> void:
	for tw in _tweens:
		if tw and tw.is_valid():
			tw.kill()
	_tweens.clear()
	_strength.fill(0.0)


## いちばん強く光っているラインの強さ（宝石の明るさなどに使う）。
func peak() -> float:
	var p := 0.0
	for s in _strength:
		p = maxf(p, s)
	return p


func _process(delta: float) -> void:
	_time += delta
	var pulse := 1.0 if FxSettings.reduce_flashing else 0.85 + 0.15 * sin(_time * 20.0)
	for i in _lines.size():
		var s := _strength[i]
		_lines[i].visible = s > 0.01
		if s > 0.01:
			var e := s * pulse * 2.2
			_mats[i].albedo_color = Color(color.r * e, color.g * e, color.b * e)


func _tween() -> Tween:
	var tw := create_tween()
	_tweens.append(tw)
	return tw


## 点列に沿った帯（正面 +Z を向く）。芯と、その外側の淡い光の2重。
func _ribbon(pts: PackedVector3Array, half: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 2:
		var h := half * (1.0 if layer == 0 else 3.2)
		var c := Color(1, 1, 1) if layer == 0 else Color(0.22, 0.22, 0.22)
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var dir := (b - a)
			dir.z = 0.0
			var n := Vector3(-dir.y, dir.x, 0.0).normalized() * h
			var quad := [a - n, a + n, b + n, b - n]
			for idx: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(c)
				st.add_vertex(quad[idx] + Vector3(0, 0, 0.001 * layer))
	var mesh := st.commit()
	return mesh
