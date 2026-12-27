class_name PerfectLine3D
extends Node3D
## PERFECT の瞬間に、判定ラインが光る（D-136）。光るのは止めたリールの上だけで、まだ回っているリールには重ねない。
## 3 本続くと、光が左から右へつながって 3 本を 1 本の線にする。見た目だけで、何も待たせない。

const SHADER := preload("res://shaders/perfect_line.gdshader")
const STEPS := 24

var _mat: ShaderMaterial
var _mesh: MeshInstance3D
var _level := Vector3.ZERO
var _tweens: Array[Tween] = [null, null, null]


func setup(cabinet: Cabinet3D) -> void:
	cabinet.add_child(self)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var half := 0.026
	for i in STEPS + 1:
		var u := float(i) / STEPS
		var x := (u - 0.5) * Cabinet3D.WIN_W
		for v: float in [-1.0, 1.0]:
			st.set_uv(Vector2(u, v * 0.5 + 0.5))
			st.add_vertex(cabinet._on_drum(Vector2(x, v * half)) + Vector3(0.0, 0.0, 0.004))
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = 3
	_mesh = MeshInstance3D.new()
	_mesh.mesh = st.commit()
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.visible = false
	add_child(_mesh)


## step: この回転で何本目の連続 PERFECT か（1〜3）。
func hit(reel: int, step: int) -> void:
	var cfg := AimAssist.config
	_mesh.visible = true
	_mat.set_shader_parameter("link", 1.0 if step == 3 else 0.0)
	if step < 3:
		_flash(reel, cfg.hit_line[step - 1], 0.0, cfg.hit_time)
		return
	for r in 3:
		_flash(r, cfg.hit_line[2], cfg.link_time * r / 2.0, cfg.hit_time * 1.5)


func clear() -> void:
	for t in _tweens:
		if t:
			t.kill()
	_level = Vector3.ZERO
	if _mesh:
		_mesh.visible = false


func _flash(reel: int, power: float, delay: float, time: float) -> void:
	if _tweens[reel]:
		_tweens[reel].kill()
	var t := create_tween().set_ignore_time_scale(true)
	_tweens[reel] = t
	t.tween_method(_set_level.bind(reel), 0.0, FxSettings.flash_amount(power), 0.03).set_delay(delay)
	t.tween_method(_set_level.bind(reel), FxSettings.flash_amount(power), 0.0, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func _set_level(v: float, reel: int) -> void:
	_level[reel] = v
	_mat.set_shader_parameter("level", _level)
	_mesh.visible = _level != Vector3.ZERO
