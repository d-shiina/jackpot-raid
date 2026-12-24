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

## 武器がよける体の形: 骨の名前、骨から見た線分の両端、太さの半分（服と髪を含む）
const BODY := [
	["Head", Vector3(0.0, 0.10, 0.02), Vector3(0.0, 0.15, 0.01), 0.135],
	["Chest", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.10, 0.0), 0.105],
	["Hips", Vector3(0.0, -0.02, 0.01), Vector3(0.0, 0.08, 0.01), 0.110],
	["SkirtRight", Vector3.ZERO, Vector3(0.0, 0.10, 0.0), 0.062],
	["SkirtFrontRight", Vector3.ZERO, Vector3(0.0, 0.10, 0.0), 0.062],
	["SkirtBackRight", Vector3.ZERO, Vector3(0.0, 0.10, 0.0), 0.062],
	["SkirtFrontLeft", Vector3.ZERO, Vector3(0.0, 0.10, 0.0), 0.062],
	["RightUpperLeg", Vector3.ZERO, Vector3(0.0, 0.18, 0.0), 0.080],
	["RightLowerLeg", Vector3.ZERO, Vector3(0.0, 0.16, 0.0), 0.055],
	["LeftUpperLeg", Vector3.ZERO, Vector3(0.0, 0.18, 0.0), 0.070],
	["LeftLowerLeg", Vector3.ZERO, Vector3(0.0, 0.16, 0.0), 0.055],
	["RightFoot", Vector3.ZERO, Vector3(0.0, 0.10, 0.0), 0.055],
	["LeftFoot", Vector3.ZERO, Vector3(0.0, 0.10, 0.0), 0.055],
	["LeftLowerArm", Vector3.ZERO, Vector3(0.0, 0.14, 0.0), 0.040],
]
## 長い衣と、つばの広い帽子のぶん（魔法使い）
const ROBE := [
	["SkirtRight", Vector3.ZERO, Vector3(0.0, 0.17, 0.0), 0.062],
	["SkirtFrontRight", Vector3.ZERO, Vector3(0.0, 0.17, 0.0), 0.062],
	["SkirtBackRight", Vector3.ZERO, Vector3(0.0, 0.17, 0.0), 0.062],
	["SkirtFrontLeft", Vector3.ZERO, Vector3(0.0, 0.17, 0.0), 0.062],
	["SkirtBackLeft", Vector3.ZERO, Vector3(0.0, 0.17, 0.0), 0.062],
	["Head", Vector3(-0.21, 0.15, 0.0), Vector3(0.21, 0.17, 0.0), 0.060],
	["Head", Vector3(-0.10, 0.18, 0.14), Vector3(0.10, 0.18, 0.14), 0.060],
	["Head", Vector3(-0.09, 0.02, 0.0), Vector3(0.09, 0.02, 0.0), 0.080],
]
## 1 コマで押し出す回数の上限
const CLEAR_STEPS := 10
## 避けた分がなじむまでの時間（秒）
const EASE := 0.016
## 下ろした手を、腰の芯からこれだけ外へ離す（持った武器が裾と脚に当たらないように）
const HAND_ROOM := 0.27

## 握り具合。0 = 素体のまま開いた手、1 = 握りこぶし
@export_range(0.0, 1.0) var grip_left := 0.28
@export_range(0.0, 1.0) var grip_right := 0.28
## 右手が握っている棒に合わせた、指の曲げ { 骨の名前: 度 }。空なら grip_right を使う
var grasp: Dictionary[String, float] = {}
## 武器を持つ間だけ足す、右の手首の向き
var wrist := Quaternion.IDENTITY
## 持っている武器の芯（右手の骨から見た線分）。[始点, 終点, 太さの半分] の並び。空なら何も避けない
var weapon: Array[Array] = []
## 長い衣と帽子もよける（魔法使い）
var robed := false
var _arm_off := Quaternion.IDENTITY
var _hand_off := Quaternion.IDENTITY
## 腕を上げたとき、肩が付いていく割合
@export_range(0.0, 1.0) var shoulder_follow := 0.28
## 顔が水平より上を向いてよい限り（度）。上を向くと顎の下が正面に出て、輪郭が崩れて見える
@export_range(0.0, 45.0) var look_up_limit := 3.0
## 脚を上げたとき、裾が付いていく割合
@export_range(0.0, 1.5) var skirt_follow := 1.0


func _process_modification_with_delta(delta: float) -> void:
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
	if not weapon.is_empty():
		_ease_clear(sk, delta)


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


## 避けた分を前のコマからなめらかにつなぐ（避ける向きが入れ替わる瞬間に、武器が飛ばないように）。
func _ease_clear(sk: Skeleton3D, delta: float) -> void:
	var arm := sk.find_bone("RightUpperArm")
	var hand := sk.find_bone("RightHand")
	if arm < 0 or hand < 0:
		return
	var arm_was := sk.get_bone_pose_rotation(arm)
	var hand_was := sk.get_bone_pose_rotation(hand)
	_open_arm(sk, arm, hand)
	_keep_clear(sk)
	var ease := 1.0 - exp(-delta / EASE)
	_arm_off = _arm_off.slerp((arm_was.inverse() * sk.get_bone_pose_rotation(arm)).normalized(), ease)
	_hand_off = _hand_off.slerp((hand_was.inverse() * sk.get_bone_pose_rotation(hand)).normalized(), ease)
	sk.set_bone_pose_rotation(arm, arm_was * _arm_off)
	sk.set_bone_pose_rotation(hand, hand_was * _hand_off)


## 腕を下ろしている間は、脇を少し開いて武器の通り道を空ける。
func _open_arm(sk: Skeleton3D, arm: int, hand: int) -> void:
	var hips := sk.get_bone_global_pose(sk.find_bone("Hips"))
	var at := sk.get_bone_global_pose(hand).origin
	var side := hips.basis.x.normalized()
	var off := at - hips.origin
	var out := -off.dot(side)
	var low := 1.0 - smoothstep(0.04, 0.16, off.y)
	if low <= 0.0 or out <= 0.0 or out >= HAND_ROOM:
		return
	var lever := at - sk.get_bone_global_pose(arm).origin
	_turn(sk, arm, lever, -side, (HAND_ROOM - out) * low * smoothstep(0.0, 0.10, out))


## 武器が体に刺さらないように、いちばん深く入った所から順に、手首と肩を少しずつ曲げて押し出す。
func _keep_clear(sk: Skeleton3D) -> void:
	var hand := sk.find_bone("RightHand")
	var arm := sk.find_bone("RightUpperArm")
	if hand < 0 or arm < 0:
		return
	var body: Array[Array] = []
	for c in (BODY + ROBE if robed else BODY):
		var a := sk.find_bone(c[0])
		if a >= 0:
			var at := sk.get_bone_global_pose(a)
			body.append([at * (c[1] as Vector3), at * (c[2] as Vector3), c[3]])
	for step in CLEAR_STEPS:
		var pose := sk.get_bone_global_pose(hand)
		var deep := 0.002
		var on := Vector3.ZERO
		var out := Vector3.ZERO
		for w in weapon:
			var from: Vector3 = pose * (w[0] as Vector3)
			var to: Vector3 = pose * (w[1] as Vector3)
			# 床（y = 0）より下へは入れない
			for end: Vector3 in [from, to]:
				if w[2] * 0.5 - end.y > deep:
					deep = w[2] * 0.5 - end.y
					on = end
					out = Vector3.UP
			for c in body:
				var near := Geometry3D.get_closest_points_between_segments(from, to, c[0], c[1])
				var gap := near[0] - near[1]
				var d: float = w[2] + c[2] - gap.length()
				if d > deep and gap.length_squared() > 0.000001:
					deep = d
					on = near[0]
					out = gap.normalized()
		if out == Vector3.ZERO:
			return
		# 手から遠い所は手首で、近い所は腕ごと逃がす
		var lever := on - pose.origin
		var by_wrist := smoothstep(0.05, 0.30, lever.slide(out).length())
		_turn(sk, arm, pose.origin - sk.get_bone_global_pose(arm).origin, out, deep * (1.0 - by_wrist))
		_turn(sk, hand, lever, out, deep * by_wrist)


## 骨を回して、骨から lever の所にある点を out の向きへ amount だけ動かす。
static func _turn(sk: Skeleton3D, bone: int, lever: Vector3, out: Vector3, amount: float) -> void:
	var axis := lever.cross(out)
	if amount <= 0.0 or axis.length_squared() < 0.000001:
		return
	var angle := minf(atan2(amount, axis.length()), deg_to_rad(30.0))
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.orthonormalized()
	var pose := sk.get_bone_global_pose(bone).basis.orthonormalized()
	sk.set_bone_pose_rotation(bone, (parent.inverse() * Basis(axis.normalized(), angle) * pose).get_rotation_quaternion())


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
