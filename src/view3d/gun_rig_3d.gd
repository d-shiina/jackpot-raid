class_name GunRig3D
extends SkeletonModifier3D
## 銃を両手で構えさせる。構え（銃の位置と向き）を決め、両腕をそこへ届かせる。体の動き（BattleMoves）はそのままで、腕だけを上書きする。見た目だけ。

## 構えの名前 → [胸から見た握りの位置, 銃口の上げ下げ（度、正で上）, 左右（度、正で左）, 銃の傾き（度）]。全高 1.0 が基準。
const POSES := {
	&"low": [Vector3(-0.085, -0.115, 0.185), -24.0, 30.0, -8.0],
	&"aim": [Vector3(-0.070, -0.020, 0.150), 0.0, 0.0, 0.0],
	&"up": [Vector3(-0.135, -0.120, 0.165), 58.0, -22.0, 0.0],
	&"block": [Vector3(-0.075, -0.030, 0.200), 26.0, 58.0, 0.0],
}
## 手首から手のひらの中心までの長さ
const PALM := 0.045
## 構えを替える速さ（大きいほど速い）
const EASE := 16.0

## 動きの速さ（PlayerCharacter3D.time_scale と同じ。0 なら止まる）。
var rate := 1.0
var muzzle_at := Vector3.ZERO
var fore := Vector3.ZERO
var _pose: StringName = &"low"
var _at := Vector3.ZERO
var _turn := Quaternion.IDENTITY
var _fresh := true
var _kick := 0.0
var _shots: Array[float] = []   # これから反動が来るまでの秒


func setup(gun: Dictionary) -> void:
	fore = _to_gun(gun.fore)
	muzzle_at = _to_gun(gun.muzzle)
	active = true


## 構えを替える。shots: 反動の来る時刻（秒）。
func play(pose: StringName, shots: Array[float] = [], instant: bool = false) -> void:
	_pose = pose
	_shots = shots
	_fresh = _fresh or instant


## 1 発ぶんの反動。
func kick(power: float = 1.0) -> void:
	_kick = minf(_kick + power, 1.6)


## 武器のモデルの座標（+Y が銃口、+Z が下）→ 銃の座標（+Z が銃口、+Y が上）。
static func _to_gun(v: Vector3) -> Vector3:
	return Vector3(v.x, -v.z, v.y)


## 右手の骨から見た、武器のモデルの置き場所。
static func in_hand(sk: Skeleton3D) -> Transform3D:
	var hand := Transform3D(_right_hand(sk), Vector3.ZERO)
	hand.origin = -hand.basis.y * PALM
	return hand.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3.ZERO)


## 銃の座標での手の向き。基本の姿（下ろした手）を、指が前を向くまで起こす。左手はさらに手のひらを上へ返す。
static func _right_hand(sk: Skeleton3D) -> Basis:
	return Basis(Vector3.RIGHT, deg_to_rad(-62.0)) * sk.get_bone_global_rest(sk.find_bone("RightHand")).basis.orthonormalized()


static func _left_hand(sk: Skeleton3D) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(-34.0)) * Basis(Vector3.BACK, deg_to_rad(-62.0)) * Basis(Vector3.RIGHT, deg_to_rad(-84.0)) * sk.get_bone_global_rest(sk.find_bone("LeftHand")).basis.orthonormalized()


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var chest := sk.find_bone("Chest")
	if chest < 0:
		return
	var dt := delta * rate
	for i in range(_shots.size() - 1, -1, -1):
		_shots[i] -= dt
		if _shots[i] <= 0.0:
			_shots.remove_at(i)
			kick()
	_kick = _kick * exp(-dt * 13.0)
	var p: Array = POSES[_pose]
	var turn := Basis.from_euler(Vector3(deg_to_rad(-p[1]), deg_to_rad(p[2]), deg_to_rad(p[3]))).get_rotation_quaternion()
	var w := 1.0 if _fresh else 1.0 - exp(-dt * EASE)
	_fresh = false
	_at = _at.lerp(p[0], w)
	_turn = _turn.slerp(turn, w)
	# 体のひねりには半分だけ付いていく（銃口が敵から大きく外れないように）
	var body := sk.get_bone_global_pose(chest)
	var lean := Quaternion.IDENTITY.slerp((body.basis.orthonormalized() * sk.get_bone_global_rest(chest).basis.orthonormalized().inverse()).get_rotation_quaternion(), 0.25)
	var up := sk.get_bone_global_rest(chest).origin.distance_to(sk.get_bone_global_rest(sk.find_bone("RightUpperArm")).origin * Vector3(0, 1, 1))
	var gun := Transform3D(Basis(lean * _turn) * Basis(Vector3.RIGHT, -0.10 * _kick), body * (Vector3(0, up, 0)) + lean * (_at + _turn * Vector3(0, 0, -0.030 * _kick)))
	_reach(sk, "Right", gun * Vector3.ZERO, gun.basis * _right_hand(sk), Vector3(-0.55, -1.0, -0.10))
	_reach(sk, "Left", gun * fore, gun.basis * _left_hand(sk), Vector3(0.50, -1.0, 0.0))


## 手のひらが at に来るように、腕を 2 本の棒として曲げる。pole: ひじの逃げる向き。
func _reach(sk: Skeleton3D, side: String, at: Vector3, hand_basis: Basis, pole: Vector3) -> void:
	var upper := sk.find_bone(side + "UpperArm")
	var lower := sk.find_bone(side + "LowerArm")
	var hand := sk.find_bone(side + "Hand")
	if upper < 0 or lower < 0 or hand < 0:
		return
	var from := sk.get_bone_global_pose(upper).origin
	var a := sk.get_bone_rest(lower).origin.length()
	var b := sk.get_bone_rest(hand).origin.length()
	var goal := at - hand_basis.y * PALM
	var way := goal - from
	var far := clampf(way.length(), absf(a - b) + 0.01, (a + b) * 0.998)
	way = way.normalized()
	var bend := acos(clampf((a * a + far * far - b * b) / (2.0 * a * far), -1.0, 1.0))
	var out := pole.slide(way).normalized()
	var elbow := from + way * cos(bend) * a + out * sin(bend) * a
	var wrist := from + way * far
	_point(sk, upper, elbow - from)
	_point(sk, lower, wrist - elbow)
	_set_global(sk, hand, hand_basis)


## 骨の +Y を along へ向ける（ひねりは、いまの姿からいちばん近いもの）。
static func _point(sk: Skeleton3D, bone: int, along: Vector3) -> void:
	var rest := sk.get_bone_global_rest(bone).basis.orthonormalized()
	_set_global(sk, bone, Basis(Quaternion(rest.y, along.normalized())) * rest)


static func _set_global(sk: Skeleton3D, bone: int, to: Basis) -> void:
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.orthonormalized()
	sk.set_bone_pose_rotation(bone, (parent.inverse() * to).get_rotation_quaternion())
