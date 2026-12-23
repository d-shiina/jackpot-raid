class_name HeroRig3D
extends SkeletonModifier3D
## 主人公の足した骨（肩・指・裾）を、いつもの動きに合わせて動かす。
## 動きの表（BattleMoves）や GLB の動きには腕と脚しか入っていないので、再生された姿勢から毎フレーム決める。

const FINGERS := ["Index", "Middle", "Ring", "Little"]
## 裾の骨と、外へ向く角度（度、左が正）
const SKIRT := {"SkirtFrontLeft": 32.0, "SkirtFrontRight": -32.0, "SkirtLeft": 95.0, "SkirtRight": -95.0, "SkirtBackLeft": 148.0, "SkirtBackRight": -148.0}
## 指の曲げ（度）: つけ根・中・先
const FIST := [78.0, 92.0, 50.0]
const FIST_THUMB := [30.0, 34.0, 40.0]

## 握り具合。0 = 素体のまま開いた手、1 = 握りこぶし
@export_range(0.0, 1.0) var grip_left := 0.28
@export_range(0.0, 1.0) var grip_right := 0.28
## 腕を上げたとき、肩が付いていく割合
@export_range(0.0, 1.0) var shoulder_follow := 0.28
## 脚を上げたとき、裾が付いていく割合
@export_range(0.0, 1.5) var skirt_follow := 0.92


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for side: String in ["Left", "Right"]:
		_shoulder(sk, side)
		_hand(sk, side, grip_left if side == "Left" else grip_right)
	_skirt(sk)


func _shoulder(sk: Skeleton3D, side: String) -> void:
	var b := sk.find_bone(side + "Shoulder")
	var arm := sk.find_bone(side + "UpperArm")
	if b < 0 or arm < 0:
		return
	# 腕の向きが、基本の姿からどれだけ振れたか（胸から見て）
	var from := sk.get_bone_rest(arm).basis.orthonormalized().y
	var pose := sk.get_bone_pose_rotation(arm)
	var to := (Basis(pose).y).normalized()
	if from.cross(to).length_squared() < 0.000001:
		return
	# 下ろした腕では動かさず、上げるほど付いていく
	var lift := smoothstep(-0.55, 0.75, to.y)
	var swing := Quaternion(from, to)
	var angle := minf(swing.get_angle() * shoulder_follow * lift, deg_to_rad(32.0))
	var q := Quaternion(from.cross(to).normalized(), angle)
	sk.set_bone_pose_rotation(b, sk.get_bone_rest(b).basis.get_rotation_quaternion() * q)
	sk.set_bone_pose_rotation(arm, q.inverse() * pose)


func _hand(sk: Skeleton3D, side: String, grip: float) -> void:
	for f: String in FINGERS:
		for k in 3:
			_bend(sk, side + f + str(k + 1), FIST[k] * grip)
	for k in 3:
		_bend(sk, side + "Thumb" + str(k + 1), FIST_THUMB[k] * grip)


func _skirt(sk: Skeleton3D) -> void:
	var legs: Array[Vector3] = []
	for side: String in ["Left", "Right"]:
		var b := sk.find_bone(side + "UpperLeg")
		if b < 0:
			return
		legs.append(Basis(sk.get_bone_pose_rotation(b)).y.normalized())
	for name: String in SKIRT:
		var a := deg_to_rad(SKIRT[name])
		var out := Vector3(sin(a), 0.0, cos(a))
		var near := 0 if a > 0.0 else 1
		var tilt := maxf(_tilt(legs[near], out), 0.45 * _tilt(legs[1 - near], out))
		_bend(sk, name, rad_to_deg(tilt) * skirt_follow)


## 脚が out の向きへ、真下から何ラジアン倒れているか（基本の姿の開きは引く）
static func _tilt(leg: Vector3, out: Vector3) -> float:
	return clampf(atan2(leg.dot(out), maxf(-leg.y, 0.0) + 0.05) - 0.18, 0.0, 1.75)


static func _bend(sk: Skeleton3D, bone: String, degrees: float) -> void:
	var b := sk.find_bone(bone)
	if b >= 0:
		sk.set_bone_pose_rotation(b, sk.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, deg_to_rad(degrees)))
