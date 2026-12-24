class_name Boss3D
extends Node3D

## 攻撃・防御などの動きが終わり、待機の姿へ戻った。進行役はこれを待って次へ進む。
signal action_finished

## 演出用の時間の倍率（VISUAL_SLOW）。待機の揺れと動きの速さに掛かる。結果や入力には関与しない。
var time_scale: float = 1.0
## 3D の敵。専用のモデルがある敵は EnemyRig3D（骨と動き付き）、まだ無い敵は石の番人で見せる（set_model）。
## 石の番人は骨を使わず、切り分けた部品（胴体・両腕・光輪）を動かして待機・攻撃・防御・被弾を見せる。
## 見せ方だけで、戦闘の結果には関与しない。動きは実時間で進み、入力を待たせない。

const MODEL := "res://assets/models/boss_stone_guardian.glb"

## 全高（メートル）。モデルは高さ約 1。
@export var height: float = 5.0
## 待機中の上下の揺れ幅。
@export var bob: float = 0.12

var body: Node3D
var arm_l: Node3D
var arm_r: Node3D
var halo: Node3D
var eye_light: OmniLight3D

var _time := 0.0
var _base_y := 0.0
var _base_z := 0.0
var _busy := false
var _tween: Tween
var _eye := 1.0
var _down := false
var _model: Node3D
var _bounds := AABB()
var _bounds_of: Node3D
var _tint_mat: StandardMaterial3D
var _tint := Color.WHITE
var _flash_mat: ShaderMaterial
var _flash_tween: Tween
var _shake := 0.0
## 敵ごとの大きさ（set_look）。
var look_scale := 1.0
## ブレイクして崩れているか（前のめりにうなだれ、目が暗くなる）。
var slumped := false
var _shake_left := 0.0
var _stone: Node3D
var _rig: EnemyRig3D
var _regalia: BossRegalia3D
## 発光の強さに掛ける、目の光の強さ（専用モデルは体の質感を飛ばさないよう弱める）。
var _light := 1.0


func _ready() -> void:
	var scene := load(MODEL) as PackedScene
	if scene == null:
		push_warning("Boss3D: モデルがありません: " + MODEL)
		return
	var model: Node3D = scene.instantiate()
	model.scale = Vector3.ONE * height
	add_child(model)
	_model = model
	_stone = model
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, FigureLook.make(mi.mesh.surface_get_material(i)))
	body = model.find_child("Body", true, false)
	arm_l = model.find_child("Arm_L", true, false)
	arm_r = model.find_child("Arm_R", true, false)
	halo = model.find_child("Halo", true, false)
	# 目のコアの光（モデル基準で顔の中央あたり）
	eye_light = OmniLight3D.new()
	eye_light.light_color = Color(0.4, 1.0, 0.9)
	eye_light.omni_range = 0.9 * height
	eye_light.light_energy = 1.2
	eye_light.shadow_enabled = false
	eye_light.position = Vector3(0.0, 0.72, 0.30) * height
	add_child(eye_light)
	_base_y = position.y
	_base_z = position.z


func _process(delta: float) -> void:
	if body == null:
		return
	# 当たった瞬間の細かい震え（動きが止まっている間も震える）
	if _shake_left > 0.0:
		_shake_left -= delta / maxf(Engine.time_scale, 0.01)
		var k := _shake * clampf(_shake_left / 0.12, 0.0, 1.0)
		_model.position = Vector3(sin(_shake_left * 210.0), sin(_shake_left * 163.0) * 0.5, 0.0) * k if _shake_left > 0.0 else Vector3.ZERO
	delta *= time_scale
	if _tween and _tween.is_valid():
		_tween.set_speed_scale(maxf(time_scale, 0.001))
	_time += delta
	if halo:
		halo.rotation.z += delta * (0.25 if not _down else 0.02)
	eye_light.light_energy = _eye * _light * (1.2 + 0.35 * sin(_time * 2.3))
	if _rig != null:
		var real := delta / maxf(Engine.time_scale, 0.01) if _busy or _down else delta   # 動きの最中は、当たりの一瞬の停止に巻き込まれない
		_rig.advance(real, _eye)
	if _busy or _down:
		return
	var ease_in := 1.0 - exp(-delta * 7.0)
	if _rig != null:   # 待機と崩れた姿は、モデルの動きに含まれている
		_eye = lerpf(_eye, 0.25 if slumped else 1.0, ease_in)
		_rig.rest(slumped)
		return
	# 待機: ゆっくり浮き沈みし、腕がわずかに揺れる
	rotation.x = lerpf(rotation.x, 0.30 if slumped else 0.0, ease_in)
	_eye = lerpf(_eye, 0.12 if slumped else 1.0, ease_in)
	position.y = lerpf(position.y, _base_y + (-0.35 if slumped else bob * sin(_time * 1.1)), ease_in)
	arm_l.rotation.x = 0.05 * sin(_time * 0.9) - (0.25 if slumped else 0.0)
	arm_r.rotation.x = 0.05 * sin(_time * 0.9 + 1.3) - (0.25 if slumped else 0.0)
	arm_l.rotation.z = -0.03 * (1.0 + sin(_time * 0.7))
	arm_r.rotation.z = 0.03 * (1.0 + sin(_time * 0.7))


## 敵のモデルを替える。専用のモデルが無い id なら石の番人にする。set_look より先に呼ぶ。
func set_model(id: StringName) -> void:
	if _stone == null or (_rig != null and _rig.id == id):
		return
	if _rig == null and not EnemyRig3D.exists(id):
		return
	if _flash_tween:
		_flash_tween.kill()
	_swap_rig(id)
	_stone.visible = _rig == null
	_model = _rig if _rig != null else _stone
	_light = 0.45 if _rig != null else 1.0


func _swap_rig(id: StringName) -> void:
	if _rig != null:
		remove_child(_rig)
		_rig.queue_free()
		_rig = null
	if EnemyRig3D.exists(id):
		_rig = EnemyRig3D.create(id)
		add_child(_rig)


## 同じ敵の別の姿（第 2 形態・正体）に替える。大きさ・色・いまの動きは引き継ぐ。替えたら true。
func change_form(id: StringName) -> bool:
	if _rig == null or _rig.id == id or not EnemyRig3D.exists(id):
		return false
	if _flash_tween:
		_flash_tween.kill()
	var clip := _rig.player.assigned_animation
	var at := _rig.player.current_animation_position if _rig.player.is_playing() else 0.0
	_swap_rig(id)
	_model = _rig
	_rig.scale = Vector3.ONE * height * look_scale
	_paint()
	if clip != "":
		_rig.play(clip, 0.0)
		_rig.player.advance(at)
	return true


## 立っている姿のおおよその範囲（この敵の足元が原点）。構図を合わせるのに使う。
func bounds() -> AABB:
	if _model == null:
		return AABB(Vector3(-0.3, 0.0, -0.3) * height, Vector3(0.6, 1.0, 0.6) * height)
	if _bounds_of != _model:
		_bounds_of = _model
		_bounds = _measure(_model, Transform3D.IDENTITY)
	return AABB(_bounds.position * _model.scale, _bounds.size * _model.scale)


func _measure(node: Node, at: Transform3D) -> AABB:
	var box := AABB()
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		box = at * (node as MeshInstance3D).get_aabb()
	for c in node.get_children():
		if c is Node3D:
			var b := _measure(c, at * (c as Node3D).transform)
			if b.has_volume():
				box = box.merge(b) if box.has_volume() else b
	return box


## 幕の主の飾り（BossRegalia3D）。飾りの無い敵では外す。set_look より先に呼ぶ。
func set_regalia(enemy_id: StringName) -> void:
	if _regalia != null and _regalia.id != enemy_id:
		_regalia.queue_free()
		_regalia = null
	if _regalia == null and BossRegalia3D.exists(enemy_id):
		_regalia = BossRegalia3D.create(enemy_id)
		add_child(_regalia)


func set_regalia_state(state: Dictionary) -> void:
	if _regalia != null:
		_regalia.set_state(state)


## いまの姿（専用のモデルが無い敵では空）。
func form() -> StringName:
	return _rig.id if _rig != null else &""


## 敵ごとの固有の動きと合図（EnemyRig3D.set_state / cue）。専用のモデルが無い敵では何もしない。
func set_state(state: Dictionary) -> void:
	if _rig != null:
		_rig.set_state(state)


func cue(kind: StringName) -> void:
	if _rig != null:
		_rig.cue(kind)


## 口や腹のリールを回して、face の絵柄で止める。
func roll_reels(face: Array) -> void:
	if _rig != null and _rig.reels != null:
		_rig.reels.roll(face)


## 擬態している敵が正体を現す。煙の中で姿が替わる。
func _unmask() -> void:
	if _rig == null:
		return
	for id: StringName in EnemyRig3D.DISGUISE:
		if EnemyRig3D.DISGUISE[id] == _rig.id and change_form(id):
			BattleVfx.dust(get_parent(), position + Vector3(0, height * look_scale * 0.4, 0.3), 1.6, 26)
			return


## 専用のモデルで見せているか。
func has_own_model() -> bool:
	return _rig != null


## 蓄積・満腹度など、溜まり具合（0〜1）。専用のモデルだけが姿で見せる。
func set_charge(rate: float) -> void:
	if _rig != null:
		_rig.set_charge(rate)


## 敵ごとの見た目（EnemyData の tint・scale・glow）。石の番人で代用している敵は、色・大きさ・目の光で区別する。
func set_look(tint: Color, size: float, glow: Color) -> void:
	if _model == null:
		return
	# データの大きさの差は半分に縮めて使う（1.6 倍をそのまま掛けると画面からはみ出して顔が HP バーに隠れる）
	var k := clampf(1.0 + (size - 1.0) * 0.5, 0.7, 1.3)
	look_scale = k
	_model.scale = Vector3.ONE * height * k
	if _regalia != null:
		_regalia.scale = _model.scale
	eye_light.position = (Vector3(0.0, 0.72, 0.30) if _rig == null else Vector3(0.0, 0.45, 0.80)) * height * k
	eye_light.light_color = Color(glow.r, glow.g, glow.b) if glow.a > 0.01 else Color(0.4, 1.0, 0.9)
	if _rig != null:   # 体の色を染めない
		eye_light.light_color = eye_light.light_color.lerp(Color(1.0, 0.95, 0.88), 0.7)
	_tint = tint
	_paint()


## 体の色を重ねる。
func _paint() -> void:
	var tint := _tint
	var plain := tint.is_equal_approx(Color.WHITE)
	if _tint_mat == null:
		_tint_mat = StandardMaterial3D.new()
		_tint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_tint_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	_tint_mat.albedo_color = Color(tint.r, tint.g, tint.b, 1.0)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = null if plain else _tint_mat


## 体の縁から光が走る（当たった瞬間）。
func flash(color: Color, amount: float, seconds: float) -> void:
	if _model == null:
		return
	if _flash_mat == null:
		_flash_mat = ShaderMaterial.new()
		_flash_mat.shader = preload("res://shaders/battle/hit_flash.gdshader")
	_flash_mat.set_shader_parameter("tint", Vector3(color.r, color.g, color.b))
	var parts := _model.find_children("*", "MeshInstance3D", true, false)
	for mi: MeshInstance3D in parts:
		if mi.material_overlay == _tint_mat and _tint_mat != null:
			_tint_mat.next_pass = _flash_mat
		else:
			mi.material_overlay = _flash_mat
	if _flash_tween:
		_flash_tween.kill()
	_flash_tween = create_tween().set_ignore_time_scale(true)
	_flash_tween.tween_method(func(v: float) -> void: _flash_mat.set_shader_parameter("amount", v), FxSettings.flash_amount(amount), 0.0, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_flash_tween.tween_callback(func() -> void:
		if _tint_mat != null:
			_tint_mat.next_pass = null
		for mi: MeshInstance3D in parts:
			if mi.material_overlay == _flash_mat:
				mi.material_overlay = null)


## 細かく震える。amount はメートル。
func jolt(amount: float, seconds: float) -> void:
	_shake = amount
	_shake_left = seconds


## 登場: 上から降りてきて、目が点く。
func play_intro(duration: float = 1.6) -> void:
	if body == null:
		return
	var tw := _begin()
	position.y = _base_y + 5.0
	_eye = 0.0
	if _rig != null:
		_rig.play(&"idle")
	tw.tween_property(self, "position:y", _base_y, duration * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "_eye", 2.5, duration * 0.15)
	tw.tween_property(self, "_eye", 1.0, duration * 0.15)
	tw.tween_callback(_end)


## 攻撃。kind: attack（片腕の振り下ろし）/ heavy（溜めてから両腕）。impact は腕が届いた瞬間に呼ぶ。
func play_attack(kind: StringName = &"attack", impact: Callable = Callable()) -> void:
	if body == null:
		if impact.is_valid():
			impact.call()
		action_finished.emit.call_deferred()
		return
	var tw := _begin()
	var heavy := kind == &"heavy"
	_unmask()
	if _rig != null:
		var clip := &"heavy" if heavy else &"attack"
		_rig.play(clip)
		var hit_at: float = EnemyRig3D.IMPACT[clip]
		tw.tween_property(self, "_eye", 2.0 if heavy else 1.4, hit_at)
		if impact.is_valid():
			tw.tween_callback(impact)
		tw.tween_property(self, "_eye", 1.0, _rig.length(clip) - hit_at)
		tw.tween_callback(_end)
		return
	var wind := 0.45 if heavy else 0.28
	# 予備動作: 腕を後ろへ引き上げる（x の正の回転で後ろ、負で手前）
	tw.set_parallel(true)
	tw.tween_property(arm_r, "rotation:x", 0.9, wind).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if heavy:
		tw.tween_property(arm_l, "rotation:x", 0.9, wind).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "_eye", 3.0, wind)
	tw.tween_property(self, "rotation:x", -0.06, wind)
	tw.set_parallel(false)
	tw.tween_interval(0.10 if not heavy else 0.25)
	# 振り下ろし
	tw.set_parallel(true)
	tw.tween_property(arm_r, "rotation:x", -1.25, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if heavy:
		tw.tween_property(arm_l, "rotation:x", -1.25, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "rotation:x", 0.10, 0.11)
	tw.tween_property(self, "position:z", position.z + 0.5, 0.11)
	tw.set_parallel(false)
	if impact.is_valid():
		tw.tween_callback(impact)
	tw.tween_interval(0.16)
	# 戻る
	tw.set_parallel(true)
	tw.tween_property(arm_r, "rotation:x", 0.0, 0.4).set_trans(Tween.TRANS_SINE)
	tw.tween_property(arm_l, "rotation:x", 0.0, 0.4).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "rotation:x", 0.0, 0.4)
	tw.tween_property(self, "position:z", position.z, 0.4)
	tw.tween_property(self, "_eye", 1.0, 0.4)
	tw.set_parallel(false)
	tw.tween_callback(_end)


## 防御: 両腕を前で交差して固める。
func play_guard() -> void:
	if body == null:
		action_finished.emit.call_deferred()
		return
	var tw := _begin()
	if _rig != null:
		_rig.play(&"guard")
		tw.tween_interval(_rig.length(&"guard"))
		tw.tween_callback(_end)
		return
	tw.set_parallel(true)
	tw.tween_property(arm_r, "rotation:x", -0.9, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(arm_l, "rotation:x", -0.9, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(arm_r, "rotation:z", -0.45, 0.22)
	tw.tween_property(arm_l, "rotation:z", 0.45, 0.22)
	tw.set_parallel(false)
	tw.tween_interval(0.6)
	tw.set_parallel(true)
	for arm: Node3D in [arm_l, arm_r]:
		tw.tween_property(arm, "rotation:x", 0.0, 0.35)
		tw.tween_property(arm, "rotation:z", 0.0, 0.35)
	tw.set_parallel(false)
	tw.tween_callback(_end)


## 被弾: のけぞって、目が点滅する。strength 0..1。twist: 体がねじれる向き（-1 左 / 1 右 / 0 まっすぐ後ろ）。
func play_hit(strength: float = 0.5, twist: float = 0.0) -> void:
	if body == null or _down:
		return
	var tw := _begin()
	var s := clampf(strength, 0.1, 1.0)
	_unmask()
	if _rig != null:
		_rig.play(&"hit", 0.03)   # 体のつぶれはモデルの動き、のけぞりとひねりは下で強さに応じて足す
	tw.set_parallel(true)
	tw.tween_property(self, "rotation", Vector3(-0.12 - 0.26 * s, twist * (0.16 + 0.34 * s), -twist * (0.05 + 0.12 * s)), 0.07).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position:z", _base_z - 0.30 - 0.75 * s, 0.09).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "_eye", 0.1, 0.06)
	for arm: Node3D in [arm_l, arm_r]:   # 腕は勢いで跳ね上がる
		tw.tween_property(arm, "rotation:x", -0.35 - 0.55 * s, 0.09).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(arm, "rotation:z", (-0.25 if arm == arm_l else 0.25) * (0.4 + s), 0.09)
	tw.set_parallel(false)
	for i in 2:
		tw.tween_property(self, "_eye", 2.2, 0.05)
		tw.tween_property(self, "_eye", 0.2, 0.05)
	tw.set_parallel(true)
	tw.tween_property(self, "rotation", Vector3.ZERO, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position:z", _base_z, 0.42).set_trans(Tween.TRANS_SINE)
	for arm: Node3D in [arm_l, arm_r]:
		tw.tween_property(arm, "rotation", Vector3.ZERO, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "_eye", 1.0, 0.3)
	tw.set_parallel(false)
	tw.tween_callback(_end)


## 撃破: 目が消えて、傾きながら沈む。
func play_down() -> void:
	if body == null:
		return
	var tw := _begin()
	_down = true
	if _rig != null:
		_rig.play(&"down")
		_rig.spill()
		tw.tween_property(self, "_eye", 1.8, 0.25)
		tw.tween_property(self, "_eye", 0.0, 0.7)
		return
	tw.tween_property(self, "_eye", 0.0, 0.3)
	tw.set_parallel(true)
	tw.tween_property(self, "rotation:z", 0.22, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "position:y", _base_y - 1.4, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(arm_l, "rotation:x", -0.3, 1.2)
	tw.tween_property(arm_r, "rotation:x", -0.5, 1.2)


func is_down() -> bool:
	return _down


## 待機の姿に戻す（やり直し用）。
func reset_pose() -> void:
	if body == null:
		return
	if _tween:
		_tween.kill()
	_down = false
	_busy = false
	slumped = false
	visible = true
	_eye = 1.0
	rotation = Vector3.ZERO
	position.y = _base_y
	position.z = _base_z
	_shake_left = 0.0
	_model.position = Vector3.ZERO
	if _rig != null:
		_rig.reset()
		_rig.play(&"idle", 0.0)
	for arm: Node3D in [arm_l, arm_r]:
		arm.rotation = Vector3.ZERO


func _begin() -> Tween:
	if _tween:
		_tween.kill()
	# 途中で別の動きに切り替わっても姿勢が崩れないよう、基準へ戻してから始める
	rotation = Vector3.ZERO
	position.y = _base_y
	position.z = _base_z
	_busy = true
	_tween = create_tween().set_ignore_time_scale(true)
	return _tween


func _end() -> void:
	_busy = false
	action_finished.emit()
