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
## 武器の握りの太さ、握りを指のつけ根の並びへ寄せる割合、指・手のひらの肉の厚み（体の高さ 1 のときの半径）
const GRIP_RADIUS := 0.0100
const LEAN := 0.5
const FINGER_RADIUS := 0.0050
const PALM_DEPTH := 0.0060
## 握るときに曲げられる限り（度）: つけ根・中・先
const REACH := [96.0, 104.0, 70.0]
const REACH_THUMB := [50.0, 55.0, 60.0]

## 握り具合。0 = 素体のまま開いた手、1 = 握りこぶし
@export_range(0.0, 1.0) var grip_left := 0.28
@export_range(0.0, 1.0) var grip_right := 0.28
## 右手が握っている棒に合わせた、指の曲げ { 骨の名前: 度 }。空なら grip_right を使う
var grasp: Dictionary[String, float] = {}
## 武器を持つ間だけ足す、右の手首の向き
var wrist := Quaternion.IDENTITY
## 腕を上げたとき、肩が付いていく割合
@export_range(0.0, 1.0) var shoulder_follow := 0.28
## 顔が水平より上を向いてよい限り（度）。上を向くと顎の下が正面に出て、輪郭が崩れて見える
@export_range(0.0, 45.0) var look_up_limit := 3.0
## 脚を上げたとき、裾が付いていく割合
@export_range(0.0, 1.5) var skirt_follow := 1.0


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_level_head(sk)
	for side: String in ["Left", "Right"]:
		_shoulder(sk, side)
		if side == "Right" and not grasp.is_empty():
			var hand := sk.find_bone("RightHand")
			sk.set_bone_pose_rotation(hand, sk.get_bone_pose_rotation(hand) * wrist)
			for bone in grasp:
				_bend(sk, bone, grasp[bone])
		else:
			_hand(sk, side, grip_left if side == "Left" else grip_right)
	_skirt(sk)


## 胸を反らせる動きでも、顔は上を向きすぎないようにする。限りに近づくほどゆっくり止める。
func _level_head(sk: Skeleton3D) -> void:
	var b := sk.find_bone("Head")
	if b < 0:
		return
	var pose := sk.get_bone_global_pose(b).basis.orthonormalized()
	var up := asin(clampf(pose.z.y, -1.0, 1.0))
	var axis := pose.z.cross(Vector3.UP)
	if up <= 0.0 or axis.length_squared() < 0.0001:
		return
	var limit := maxf(deg_to_rad(look_up_limit), 0.001)
	var down := up - limit * (1.0 - exp(-up / limit))
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(b)).basis.orthonormalized()
	sk.set_bone_pose_rotation(b, (parent.inverse() * Basis(axis.normalized(), -down) * pose).get_rotation_quaternion())


## 握りの中心と、手のひらの向く方向（基本の姿、骨組みの座標）。指のつけ根の並びの、手のひら側。
static func palm(sk: Skeleton3D) -> Transform3D:
	var at := Vector3.ZERO
	var out := Vector3.ZERO
	for f: String in FINGERS:
		var rest := sk.get_bone_global_rest(sk.find_bone("Right" + f + "1"))
		at += rest.origin / 4.0
		out += rest.basis.z.normalized() / 4.0
	out = out.normalized()
	var row := sk.get_bone_global_rest(sk.find_bone("RightIndex1")).origin - sk.get_bone_global_rest(sk.find_bone("RightLittle1")).origin
	row = row.slide(out).normalized()
	return Transform3D(Basis(row.cross(out), row, out), at + out * (GRIP_RADIUS + PALM_DEPTH))


## 手のひらに自然に収まる棒の向き。along を手のひらに沿わせ、指のつけ根の並び（小指 → 人差し指）の方へ寄せる。
static func settle(hand: Transform3D, along: Vector3) -> Vector3:
	return along.slide(hand.basis.z).normalized().slerp(hand.basis.y, LEAN).normalized()


## at を通り along へ伸びる棒を握る。つけ根の関節から順に、指が棒の表面に触れるまで曲げる。
func grasp_rod(sk: Skeleton3D, at: Vector3, along: Vector3) -> void:
	grasp.clear()
	for f: String in ["Thumb"] + FINGERS:
		var bones: Array[int] = []
		for k in 3:
			bones.append(sk.find_bone("Right" + f + str(k + 1)))
		if bones.has(-1):
			grasp.clear()
			return
		var pose := sk.get_bone_global_rest(sk.get_bone_parent(bones[0]))
		for k in 3:
			var rest := pose * sk.get_bone_rest(bones[k])
			var length := sk.get_bone_rest(bones[mini(k + 1, 2)]).origin.length()
			var limit: float = (REACH_THUMB if f == "Thumb" else REACH)[k]
			var angle := 0.0
			while angle < limit:
				pose = rest * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(angle)), Vector3.ZERO)
				# 骨の中ほどから先が棒に触れたら止める
				if _gap(pose.origin + pose.basis.y * length * 0.6, at, along) < 0.0 or _gap(pose.origin + pose.basis.y * length, at, along) < 0.0:
					break
				angle += 1.0
			grasp["Right" + f + str(k + 1)] = angle


static func _gap(p: Vector3, at: Vector3, along: Vector3) -> float:
	return (p - at).slide(along).length() - GRIP_RADIUS - FINGER_RADIUS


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
		var tilt := maxf(_tilt(legs[near], out), 0.6 * _tilt(legs[1 - near], out))
		_bend(sk, name, rad_to_deg(tilt) * skirt_follow)


## 脚が out の向きへ、真下から何ラジアン倒れているか（基本の姿の開きは引く）
static func _tilt(leg: Vector3, out: Vector3) -> float:
	return clampf(atan2(leg.dot(out), maxf(-leg.y, 0.0) + 0.05) - 0.10, 0.0, 1.75)


static func _bend(sk: Skeleton3D, bone: String, degrees: float) -> void:
	var b := sk.find_bone(bone)
	if b >= 0:
		sk.set_bone_pose_rotation(b, sk.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, deg_to_rad(degrees)))
