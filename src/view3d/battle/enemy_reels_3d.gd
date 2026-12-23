class_name EnemyReels3D
extends Node3D
## 敵の体に付いている 3 本のリール（ミミックの口、モール第 2 形態の腹、擬態した筐体）。
## モデルに描かれたリールの絵の前に、絵柄が流れる曲面を重ねる。1 本ずつ別に回って止まる。見た目だけで、抽選とは関係しない。

const SHADER := preload("res://shaders/battle/enemy_reel.gdshader")
const ART := "res://assets/art/symbols/%s.png"
const DATA := "res://data/symbols/%s.tres"
## 回っている間に流れる絵柄。
const STRIP: Array[StringName] = [&"seven", &"sword", &"gem", &"heart"]
## 敵 → 付ける骨、軸の位置（モデルの座標。前は +Z）、間隔、1 本の幅、半径、見えている角度（度）、絵柄 1 つの角度（度）、はじめの絵柄、はじめから回っているか
const PLACE := {
	&"mimic": {"bone": &"Body_2", "at": Vector3(0.0, 0.545, 0.024), "gap": 0.162, "width": 0.146, "radius": 0.104, "arc": 92.0, "cell": 74.0, "face": [&"seven", &"gem", &"heart"], "spin": false},
	&"mimic_box": {"bone": &"Body_2", "at": Vector3(0.0, 0.545, 0.014), "gap": 0.200, "width": 0.170, "radius": 0.164, "arc": 74.0, "cell": 58.0, "face": [&"seven", &"gem", &"heart"], "spin": false},
	&"mol_second": {"bone": &"Reels", "at": Vector3(0.007, 0.4815, 0.118), "gap": 0.0935, "width": 0.070, "radius": 0.187, "arc": 40.0, "cell": 26.0, "face": [&"seven", &"seven", &"seven"], "spin": true},
}
const SPEED := 5.0          # 回っている間に 1 秒で流れる絵柄の数
const STOP_GAP := 0.16      # 1 本ずつ止まる間隔（秒）

var _spec: Dictionary
var _mats: Array[ShaderMaterial] = []
var _pos := PackedFloat32Array([0.0, 0.0, 0.0])
var _left := PackedFloat32Array([0.0, 0.0, 0.0])
var _face: Array[StringName] = []


## 敵の骨へ取り付ける。リールの無い敵なら null。
static func attach(skeleton: Skeleton3D, enemy_id: StringName) -> EnemyReels3D:
	if not PLACE.has(enemy_id):
		return null
	var me := EnemyReels3D.new()
	me._spec = PLACE[enemy_id]
	var hook := BoneAttachment3D.new()
	hook.bone_name = me._spec.bone
	skeleton.add_child(hook)
	me.position = skeleton.get_bone_global_rest(skeleton.find_bone(me._spec.bone)).affine_inverse() * (me._spec.at as Vector3)
	hook.add_child(me)
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = me._strip()
		mi.position.x = (i - 1) * float(me._spec.gap)
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		for k in 4:
			mat.set_shader_parameter("sym%d" % k, _picture(STRIP[k]))
		mi.set_surface_override_material(0, mat)
		me.add_child(mi)
		me._mats.append(mat)
	me.reset()
	return me


## 3 本とも回し、左から順に face で止める。
func roll(face: Array, seconds: float = 0.5) -> void:
	_face.assign(face)
	for i in 3:
		_left[i] = seconds + STOP_GAP * i


## はじめの絵柄に戻す。
func reset() -> void:
	_face.assign(_spec.face)
	for i in 3:
		_left[i] = 0.0
		_pos[i] = 0.0
		_mats[i].set_shader_parameter("face", _picture(_face[i]))
		_mats[i].set_shader_parameter("scroll", 0.0)


## glow: Boss3D の目の明るさ。暴れている間は回り続け、崩れると止まる。
func advance(delta: float, glow: float) -> void:
	for i in 3:
		if bool(_spec.spin):   # 3 本が別々の速さで回る。崩れると揃わないまま止まる
			_pos[i] = fposmod(_pos[i] + delta * (0.35 + 0.22 * i) * clampf(glow, 0.0, 1.0) * (1.0 + 7.0 * maxf(glow - 1.0, 0.0)) * (1.0 if glow > 0.4 else 0.0), 4.0)
		elif _left[i] > 0.0:
			_left[i] -= delta
			_pos[i] = _pos[i] + delta * SPEED
			if _left[i] <= 0.0:
				_pos[i] = 0.0
				_mats[i].set_shader_parameter("face", _picture(_face[i]))
		_mats[i].set_shader_parameter("scroll", _pos[i])
		_mats[i].set_shader_parameter("rolling", 1.0 if _left[i] > 0.0 else 0.0)
		_mats[i].set_shader_parameter("glow", 0.10 + 0.22 * glow)


static func _picture(symbol: StringName) -> Texture2D:
	var path := ART % symbol
	return load(path) if ResourceLoader.exists(path) else (load(DATA % symbol) as SymbolData).texture


## 円筒の前の部分。UV の y は絵柄の数（中央が 0）。
func _strip() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	var half := float(_spec.arc) * 0.5
	for i in n + 1:
		var deg := lerpf(half, -half, float(i) / n)
		var dir := Vector3(0, sin(deg_to_rad(deg)), cos(deg_to_rad(deg)))
		for side: float in [0.0, 1.0]:
			st.set_normal(dir)
			st.set_uv(Vector2(side, -deg / float(_spec.cell)))
			st.add_vertex(dir * float(_spec.radius) + Vector3((side - 0.5) * float(_spec.width), 0, 0))
	for i in n:
		var a := i * 2
		for k in [a, a + 1, a + 2, a + 1, a + 3, a + 2]:
			st.add_index(k)
	return st.commit()
