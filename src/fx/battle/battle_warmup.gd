class_name BattleWarmup
extends SubViewport
## 戦闘の VFX・武器・音を、ゲームの起動直後（タイトルが出ている間）に 1 回ずつ使っておく。
## はじめて出す瞬間は、描画の準備（シェーダーとパイプライン）や読み込みで画面が引っかかるため。
## 画面には出ない小さな画面に描き、終わると自分で消える。見た目だけで、結果には関与しない。

const WEAPONS: Array[String] = ["wind_sword", "astral_staff", "skull_hammer", "m4a1"]
## 先に読んでおく音（名前の先頭）。
const SOUNDS: Array[String] = ["battle_", "power_", "magic_", "impact", "overkill", "fate_enter", "glow", "perfect_", "cue_"]
## 出した VFX が消えるまで待つ秒数。
const SECONDS := 1.6

static var _done := false

var _steps: Array[Callable] = []
var _field: Node3D
var _left := SECONDS


## 1 回だけ動かす。画面のない起動（--headless）では何もしない。
static func start(presenter: BattlePresenter) -> void:
	if _done or DisplayServer.get_name() == "headless":
		return
	_done = true
	var w := BattleWarmup.new()
	w.name = "BattleWarmup"
	presenter.add_child(w)
	w._build(presenter)


func _build(presenter: BattlePresenter) -> void:
	size = Vector2i(96, 54)
	own_world_3d = true
	SceneView3D.apply_quality(self)   # パイプラインは縁の設定ごとに別なので、本番と同じにする
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var cam := Camera3D.new()
	cam.environment = presenter.stage.field.environment
	cam.position = Vector3(0, 3.0, 14.0)
	add_child(cam)
	cam.make_current()
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	add_child(sun)
	_field = Node3D.new()
	add_child(_field)
	# 1 コマに 1 つずつ。まとめて出すと、その 1 コマが長く止まる
	var at := Vector3(0, 2.0, 0)
	var c := Color(0.2, 0.5, 0.45)
	_steps = [
		func() -> void: BattleVfx.slash(_field, at, Vector3.FORWARD, 2.0, 20.0, c, 0.3),
		func() -> void: RainbowSevenFx.spawn(_field, at),
		func() -> void: BattleVfx.star(_field, at, 1.0, c),
		func() -> void: BattleVfx.crack(_field, at, 1.0, c, 0.3),
		func() -> void: BattleVfx.column(_field, at, 0.5, 2.0, c, 0.3),
		func() -> void: BattleVfx.bolt(_field, at, at + Vector3.UP, 0.2, c, 0.2, 1),
		func() -> void: BattleVfx.sparks(_field, at, Vector3.UP, 4, 2.0, c),
		func() -> void: BattleVfx.motes(_field, at, 0.4, 4, c, 0.4),
		func() -> void: BattleVfx.gather(_field, at, 0.5, 4, c, 0.3),
		func() -> void: BattleVfx.dust(_field, at, 0.4, 3, c, 0.4),
		func() -> void: BattleVfx.debris(_field, at, Vector3.UP, 3, 2.0, 0.1, 0.4),
		func() -> void: BattleVfx.pillars(_field, at, 3, 0.4, 0.3),
		func() -> void: BattleVfx.light(_field, at, c, 1.0, 4.0, 0.2),
		func() -> void: BattleRing3D.circle(_field, at, 1.0, c, 0.3),
		func() -> void: UltimateFx.sigil(_field, at, 1.0, c, 0.3),
		func() -> void: UltimateFx.meteor(_field, at + Vector3.UP * 2.0, at, 0.5, 0.2),
		func() -> void: UltimateFx.shot(_field, at + Vector3.LEFT, at, c, 0.15),
		func() -> void: GunFx.muzzle(_field, at, Vector3.RIGHT, Vector3.UP),
		func() -> void: GunFx.tracer(_field, at + Vector3.LEFT, at, c, 0.15),
		_trail,
		_stream,
		_slab,
		_barrier,
		_aim_lights,
		func() -> void: presenter.fx.screen.punch(Vector2.ZERO, 0.0, 0.0, Color.WHITE, 0.1),   # 強さ 0 なので見えない
	]
	for w in WEAPONS:
		_steps.append(_weapon.bind(w))
	for symbol: StringName in BattlePresenter.ROLE_COLOR:
		if symbol != &"basic" and symbol != &"reflect":
			_steps.append(func() -> void: BattleVfx.phantom(_field, at, 1.0, presenter._symbol_texture(symbol), c, 0.2))
	for id: StringName in AudioManager.sounds:
		if SOUNDS.any(func(s: String) -> bool: return String(id).begins_with(s)):
			_steps.append(func() -> void: AudioManager.get_stream(id))


func _process(delta: float) -> void:
	if not _steps.is_empty():
		(_steps.pop_front() as Callable).call()
		return
	_left -= delta
	if _left <= 0.0:
		queue_free()


## 武器と、当たった瞬間に体へ重ねる光。
func _weapon(id: String) -> void:
	var w: Node3D = WeaponLook.spawn(id)
	w.position = Vector3(0, 2.0, 0)
	_field.add_child(w)
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://shaders/battle/hit_flash.gdshader")
	for mi: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = glow


## 武器の軌跡は、頂点の並びが 2 点以上そろってはじめて描かれるので、動かしながら出す。
func _trail() -> void:
	var holder := Node3D.new()
	holder.position = Vector3(0, 2.0, 0)
	_field.add_child(holder)
	var trail := WeaponTrail3D.new()
	_field.add_child(trail)
	trail.follow(holder)
	trail.on = true
	create_tween().tween_property(holder, "position:x", 1.0, 0.4)


## 筐体から主人公へ流れる力の帯。
func _stream() -> void:
	var s := PowerStream3D.new()
	_field.add_child(s)
	s.from = func() -> Vector3: return Vector3(-1, 2, 0)
	s.to = func() -> Vector3: return Vector3(1, 2, 0)
	s.colors = [Color(0.2, 0.5, 0.45)]
	s.head = 1.0
	s.step(0.0)


## 大当たりの延べ板（金属の材質）。
func _slab() -> void:
	RuinProps.add(_field, RuinProps.bevel_box(Vector3.ONE, 0.09), RuinProps.toon(Color(0.52, 0.30, 0.08), {"metal": 0.85, "emission": Color(0.9, 0.45, 0.10), "emission_energy": 0.10}), Vector3(0, 2.0, 0))


## 目押しの補助と PERFECT の、判定ラインの光（AimAssist・PerfectLine3D）。
func _aim_lights() -> void:
	for shader: Shader in [AimAssist.GATE, PerfectLine3D.SHADER]:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("near", 0.5)
		mat.set_shader_parameter("level", Vector3.ONE * 0.2)
		var mesh := MeshInstance3D.new()
		mesh.mesh = QuadMesh.new()
		mesh.material_override = mat
		mesh.position = Vector3(0, 2.0, 0)
		_field.add_child(mesh)


func _barrier() -> void:
	var b := Barrier3D.new()
	_field.add_child(b)
	b.position = Vector3(0, 2.0, 0)
	b.play(&"guard")
