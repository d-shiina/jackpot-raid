class_name AltarAscension3D
extends Node3D
## 上位 RUSH の間だけ、祭壇そのものが変形する（見た目だけ。docs/FATE_ENGINE.md）。
## 天の門（rank 1）: 石の面が白い大理石へ入れ替わり、リールの肩から羽根の刃が扇に開き、中央に冠が立つ。
## 神域（rank 2）: 石の面が星の浮かぶ藍へ変わり、刃が増え、リールの後ろで大きな歯車の輪が組み上がって回る。
## 装備の真覚醒とは別の仕組みで、同時に出ても互いの状態を変えない。リールの窓の前には何も出さない。

const SHADER := preload("res://shaders/altar_ascend.gdshader")
const STONES: PackedStringArray = ["a_stone", "a_armor", "a_obsid", "a_steel"]
const SHOULDER := Vector3(0.712, 1.618, 0.436)
const SPIRE_AT := Vector3(0.0, 1.608, 0.446)
const RING_AT := Vector3(0.0, 1.129, -0.30)
const ARCS := 8

## 変形の進み（0 もとの祭壇 〜 1 変わりきった）。
var progress := 0.0
## いま見せている姿（1 天の門 / 2 神域）。たたみ切るまで前の姿のまま。
var form := 0
var _want := 0
var _config: AltarFxConfig
var _root: Node3D
var _blades: Array[Dictionary] = []      # { pivot, side, slot }
var _joints: Array[MeshInstance3D] = []
var _spire: MeshInstance3D
var _ring: Node3D
var _arcs: Array[MeshInstance3D] = []
var _skins: Array[ShaderMaterial] = []   # 石の面に重ねる質感（部品ごと）
var _bases: Array[Material] = []         # 重ねる相手の石の材質（_skins と同じ並び）
var _pearl: ShaderMaterial               # 刃と冠の白い面
var _time := 0.0


func build(config: AltarFxConfig) -> void:
	_config = config
	_root = Node3D.new()
	_root.name = "Parts"
	_root.visible = false
	add_child(_root)
	for side: float in [-1.0, 1.0]:
		for slot in config.ascend_blade_deg.size():
			var pivot := Node3D.new()
			_root.add_child(pivot)
			pivot.position = Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z - 0.012 * slot)
			_own(AltarLib.place(pivot, "Blade", "ascend_blade"))
			_blades.append({"pivot": pivot, "side": side, "slot": slot})
		_joints.append(AltarLib.place(_root, "Joint", "ascend_joint", Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z + 0.014)))
	_spire = AltarLib.place(_root, "Spire", "ascend_spire", SPIRE_AT)
	_own(_spire)
	_ring = Node3D.new()
	_ring.name = "GearRing"
	_ring.position = RING_AT
	_root.add_child(_ring)
	for i in ARCS:
		var a := AltarLib.place(_ring, "Arc%d" % i, "ascend_arc")
		_own(a)
		_arcs.append(a)
	for n: GeometryInstance3D in _root.find_children("*", "GeometryInstance3D", true, false):
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 白い面は 1 つの材質を分け合い、神域では同じ星の質感を重ねる。
func _own(mi: MeshInstance3D) -> void:
	if _pearl == null:
		_pearl = AltarLib.material("ascend").duplicate() as ShaderMaterial
		var over := ShaderMaterial.new()
		over.shader = SHADER
		over.set_shader_parameter("kind", 1.0)
		_pearl.next_pass = over
	for i in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(i) == AltarLib.material("ascend"):
			mi.set_surface_override_material(i, _pearl)


## 装備の見た目が変わったら呼ぶ。石の面を持つ部品へ、重ねる質感を付け直す。
func cover(targets: Array[MeshInstance3D]) -> void:
	_skins.clear()
	_bases.clear()
	for mi in targets:
		for i in mi.mesh.get_surface_count():
			for key in STONES:
				if mi.mesh.surface_get_material(i) != AltarLib.material(key):
					continue
				var base := mi.get_surface_override_material(i)
				if base == null:
					base = AltarLib.material(key).duplicate()
					mi.set_surface_override_material(i, base)
				var m := ShaderMaterial.new()
				m.shader = SHADER
				m.set_shader_parameter("origin_x", mi.transform.origin.x)
				_skins.append(m)
				_bases.append(base)
				base.next_pass = m if _root.visible else null
	_apply()


## 見せたい姿（0 もとへ戻す / 1 天の門 / 2 神域）。毎コマ呼んでよい。
func want(rank: int) -> void:
	_want = clampi(rank, 0, 2)


## 途中の動きを飛ばして、すぐその姿にする。
func snap(rank: int) -> void:
	_want = clampi(rank, 0, 2)
	form = _want
	progress = 1.0 if _want > 0 else 0.0
	_apply()


## 0〜1 の区間の進み（溜めてから勢いよく出て、少し行き過ぎて止まる）。
func _part(from: float, to: float) -> float:
	var k := clampf((progress - from) / (to - from), 0.0, 1.0)
	if k <= 0.0 or k >= 1.0:
		return k
	var c := 1.4
	return 1.0 + (c + 1.0) * pow(k - 1.0, 3.0) + c * pow(k - 1.0, 2.0)


func step(real: float) -> void:
	_time += real
	var target := 0.0
	if _want > 0 and (form == _want or progress <= 0.0):
		form = _want
		target = 1.0
	if progress <= 0.0 and target <= 0.0:
		if _root.visible:
			_apply()
		return
	progress = move_toward(progress, target, real / (_config.ascend_time if target > 0.0 else _config.ascend_fold_time))
	_apply()


func _apply() -> void:
	var on := progress > 0.0
	if _root.visible != on:
		_root.visible = on
		for i in _bases.size():
			_bases[i].next_pass = _skins[i] if on else null
	if not on:
		return
	var god := form >= 2
	var skin := clampf(progress / 0.55, 0.0, 1.0)
	for m in _skins:
		m.set_shader_parameter("amount", skin)
		m.set_shader_parameter("kind", 1.0 if god else 0.0)
		m.set_shader_parameter("detail", 0.0 if FxSettings.vfx_quality == 0 else 1.0)
	(_pearl.next_pass as ShaderMaterial).set_shader_parameter("amount", 1.0 if god else 0.0)
	var joint := _part(0.22, 0.42)
	for i in _joints.size():
		_joints[i].scale = Vector3.ONE * maxf(joint, 0.001)
		_joints[i].rotation.z = (1.0 if i == 0 else -1.0) * (TAU * joint + _time * (0.5 if god else 0.0))
	var count := _config.ascend_blade_deg.size()
	for b in _blades:
		var slot: int = b.slot
		var pivot: Node3D = b.pivot
		pivot.visible = joint > 0.01 and (god or slot < count - 1)
		# まとまって起き上がり、そこから順に扇へ開く
		var rise := _part(0.30, 0.50)
		var fan := _part(0.46 + 0.05 * slot, 0.78 + 0.05 * slot)
		var deg := lerpf(8.0, _config.ascend_blade_deg[slot], fan) + 1.2 * sin(_time * 1.3 + slot * 0.7) * fan
		pivot.rotation.z = -float(b.side) * deg_to_rad(deg)
		var size := _config.ascend_blade_size[slot]
		pivot.scale = Vector3(size, maxf(size * rise, 0.001), size)
	var spire := _part(0.55, 0.80)
	_spire.scale = Vector3(lerpf(0.5, 1.0, spire), maxf(spire, 0.001), 1.0) * (1.15 if god else 1.0)
	_ring.visible = god
	if god:
		_ring.rotation.z = -_time * _config.ascend_ring_speed
		for i in ARCS:
			# 外から 1 枚ずつ飛んできて輪に収まる
			var k := _part(0.50 + 0.035 * i, 0.72 + 0.035 * i)
			var turn := TAU * i / ARCS
			_arcs[i].rotation.z = turn
			_arcs[i].position = Vector3(-sin(turn), cos(turn), 0.0) * 0.9 * (1.0 - k)
			_arcs[i].scale = Vector3.ONE * maxf(k, 0.001)
