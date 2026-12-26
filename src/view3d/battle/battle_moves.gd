class_name BattleMoves
extends RefCounted
## 戦闘用の体の動き（骨の角度の表 → AnimationLibrary）。主人公 2 人は同じ骨組みなので、表は共通。
## 角度は度。x: 前へ倒す（腕と脚は負で前へ振る）、y: 横へ開閉、z: ひねり（正で左へ）。腰の移動は (右, 上, 前)、全高 1.0 が基準。
## 1 つの動きは { hit: 当たる時刻, keys: [[時刻, 姿勢, 腰, つなぎ方], …] }。つなぎ方: out = ため、in = 振り抜き、soft = 戻り、hold = 止め。

const FPS := 60
## 胴が先、腕と手首が後から付いてくる（しなり）。秒。
const LEAD := {&"Hips": 0.022, &"Spine": 0.016, &"Chest": 0.010, &"RightLowerArm": -0.012, &"RightHand": -0.020, &"LeftLowerArm": -0.012, &"Head": -0.010}

static var _moves: Dictionary = {}


static func hit_time(move: StringName) -> float:
	return float(moves()[move].hit) if moves().has(move) else 0.17


static func moves() -> Dictionary:
	if not _moves.is_empty():
		return _moves
	var O := Vector3.ZERO
	# 剣を下段に構えた待機
	var stance := _p({"Hips": [4, 0, -14], "Spine": [5, 0, -6], "Chest": [4, 0, -12], "Head": [-7, 0, 28],
		"RightUpperArm": [14, -26, 0], "RightLowerArm": [-42, 0, 0], "RightHand": [22, 0, 0], "LeftUpperArm": [-24, 24, 0], "LeftLowerArm": [-62, 0, 0],
		"LeftUpperLeg": [-24, 6, 0], "LeftLowerLeg": [30, 0, 0], "LeftFoot": [-8, 0, 0], "RightUpperLeg": [16, -8, 0], "RightLowerLeg": [22, 0, 0], "RightFoot": [-16, 0, 0]})
	var stance_in := _with(stance, {"Spine": [8, 0, -6], "Chest": [1, 0, -11], "RightUpperArm": [17, -25, 0], "LeftUpperArm": [-21, 23, 0]})
	# 右上へ振りかぶる → 左下へ斬り下ろす
	var wind_a := _p({"Hips": [-4, 0, -30], "Spine": [-8, 0, -18], "Chest": [-10, 0, -34], "Head": [4, 0, 58],
		"RightUpperArm": [-158, -34, 0], "RightLowerArm": [-72, 0, 0], "RightHand": [-26, 0, 0], "LeftUpperArm": [-66, 10, 0], "LeftLowerArm": [-36, 0, 0],
		"LeftUpperLeg": [-46, 4, 0], "LeftLowerLeg": [52, 0, 0], "RightUpperLeg": [14, -8, 0], "RightLowerLeg": [34, 0, 0], "RightFoot": [-16, 0, 0]})
	var cut_a := _p({"Hips": [16, 0, 26], "Spine": [16, 0, 16], "Chest": [18, 0, 34], "Head": [-26, 0, -44],
		"RightUpperArm": [-62, 34, 0], "RightLowerArm": [-8, 0, 0], "RightHand": [48, 0, 0], "LeftUpperArm": [52, 36, 0], "LeftLowerArm": [-46, 0, 0],
		"LeftUpperLeg": [-64, 6, 0], "LeftLowerLeg": [62, 0, 0], "LeftFoot": [2, 0, 0], "RightUpperLeg": [40, -8, 0], "RightLowerLeg": [8, 0, 0], "RightFoot": [22, 0, 0]})
	var through_a := _with(cut_a, {"Chest": [22, 0, 46], "Spine": [18, 0, 22], "RightUpperArm": [-26, 58, 0], "RightLowerArm": [-22, 0, 0], "Head": [-28, 0, -58]})
	# 左の腰だめ → 右へ薙ぐ
	var wind_b := _p({"Hips": [10, 0, 34], "Spine": [10, 0, 22], "Chest": [10, 0, 44], "Head": [-14, 0, -72],
		"RightUpperArm": [-48, 62, 0], "RightLowerArm": [-78, 0, 0], "RightHand": [10, 0, 0], "LeftUpperArm": [28, 30, 0], "LeftLowerArm": [-70, 0, 0],
		"LeftUpperLeg": [-52, 4, 0], "LeftLowerLeg": [66, 0, 0], "RightUpperLeg": [28, -6, 0], "RightLowerLeg": [26, 0, 0], "RightFoot": [8, 0, 0]})
	var cut_b := _p({"Hips": [6, 0, -34], "Spine": [4, 0, -22], "Chest": [-4, 0, -46], "Head": [-6, 0, 76],
		"RightUpperArm": [-84, -52, 0], "RightLowerArm": [-6, 0, 0], "RightHand": [30, 0, 0], "LeftUpperArm": [-18, 58, 0], "LeftLowerArm": [-30, 0, 0],
		"LeftUpperLeg": [-34, 16, 0], "LeftLowerLeg": [46, 0, 0], "RightUpperLeg": [-10, -22, 0], "RightLowerLeg": [36, 0, 0], "RightFoot": [-20, 0, 0]})
	var through_b := _with(cut_b, {"Chest": [-8, 0, -60], "RightUpperArm": [-88, -88, 0], "RightLowerArm": [-18, 0, 0]})
	# 跳んで、頭上から叩き割る
	var dip := _p({"Hips": [16, 0, 0], "Spine": [16, 0, 0], "Chest": [12, 0, -10], "Head": [-34, 0, 8],
		"RightUpperArm": [40, -20, 0], "RightLowerArm": [-60, 0, 0], "LeftUpperArm": [44, 20, 0], "LeftLowerArm": [-50, 0, 0],
		"LeftUpperLeg": [-72, 4, 0], "LeftLowerLeg": [104, 0, 0], "LeftFoot": [-28, 0, 0], "RightUpperLeg": [-58, -4, 0], "RightLowerLeg": [102, 0, 0], "RightFoot": [-32, 0, 0]})
	var air := _p({"Hips": [-10, 0, 0], "Spine": [-9, 0, 0], "Chest": [-9, 0, 0], "Head": [22, 0, 0],
		"RightUpperArm": [-184, -6, 0], "RightLowerArm": [-62, 0, 0], "RightHand": [-22, 0, 0], "LeftUpperArm": [-176, 2, 0], "LeftLowerArm": [-66, 0, 0],
		"LeftUpperLeg": [-34, 4, 0], "LeftLowerLeg": [92, 0, 0], "LeftFoot": [24, 0, 0], "RightUpperLeg": [18, -4, 0], "RightLowerLeg": [84, 0, 0], "RightFoot": [28, 0, 0]})
	var slam := _p({"Hips": [28, 0, 0], "Spine": [26, 0, 0], "Chest": [24, 0, 4], "Head": [-44, 0, 0],
		"RightUpperArm": [-58, 12, 0], "RightLowerArm": [-10, 0, 0], "RightHand": [44, 0, 0], "LeftUpperArm": [-56, -16, 0], "LeftLowerArm": [-26, 0, 0],
		"LeftUpperLeg": [-92, 10, 0], "LeftLowerLeg": [98, 0, 0], "LeftFoot": [-6, 0, 0], "RightUpperLeg": [4, -14, 0], "RightLowerLeg": [84, 0, 0], "RightFoot": [34, 0, 0]})
	# 突き
	var coil := _p({"Hips": [6, 0, -40], "Spine": [6, 0, -20], "Chest": [4, 0, -30], "Head": [-10, 0, 74],
		"RightUpperArm": [52, -20, 0], "RightLowerArm": [-112, 0, 0], "RightHand": [58, 0, 0], "LeftUpperArm": [-82, 8, 0], "LeftLowerArm": [-10, 0, 0],
		"LeftUpperLeg": [-44, 4, 0], "LeftLowerLeg": [58, 0, 0], "RightUpperLeg": [20, -8, 0], "RightLowerLeg": [44, 0, 0], "RightFoot": [-20, 0, 0]})
	var stab := _p({"Hips": [18, 0, 30], "Spine": [12, 0, 16], "Chest": [8, 0, 28], "Head": [-28, 0, -58],
		"RightUpperArm": [-92, 6, 0], "RightLowerArm": [-2, 0, 0], "RightHand": [70, 0, 0], "LeftUpperArm": [60, 40, 0], "LeftLowerArm": [-20, 0, 0],
		"LeftUpperLeg": [-76, 4, 0], "LeftLowerLeg": [66, 0, 0], "LeftFoot": [6, 0, 0], "RightUpperLeg": [48, -6, 0], "RightLowerLeg": [6, 0, 0], "RightFoot": [28, 0, 0]})
	# 唱える: 武器を体の横へ立ててため、天へ掲げる → 敵へ振り下ろして指す
	var gather := _p({"Hips": [8, 0, -8], "Spine": [12, 0, -6], "Chest": [10, 0, -8], "Head": [-4, 0, 10],
		"RightUpperArm": [-14, -30, 0], "RightLowerArm": [-84, 0, 0], "RightHand": [4, 0, 0], "LeftUpperArm": [-50, -20, 0], "LeftLowerArm": [-88, 0, 0],
		"LeftUpperLeg": [-26, 6, 0], "LeftLowerLeg": [40, 0, 0], "RightUpperLeg": [4, -8, 0], "RightLowerLeg": [34, 0, 0], "RightFoot": [-20, 0, 0]})
	var raise := _p({"Hips": [-6, 0, -10], "Spine": [-10, 0, -6], "Chest": [-14, 0, -10], "Head": [-14, 0, 10],
		"RightUpperArm": [-176, -14, 0], "RightLowerArm": [-6, 0, 0], "RightHand": [64, 0, 0], "LeftUpperArm": [16, 44, 0], "LeftLowerArm": [-28, 0, 0],
		"LeftUpperLeg": [-18, 8, 0], "LeftLowerLeg": [16, 0, 0], "RightUpperLeg": [12, -10, 0], "RightLowerLeg": [10, 0, 0], "RightFoot": [-8, 0, 0]})
	var call_down := _with(cut_a, {"RightUpperArm": [-94, 10, 0], "RightHand": [70, 0, 0], "RightLowerArm": [-4, 0, 0]})
	# 沈んで、剣を体の前へ構えてためる（刃が体を横切って見えないように） → 駆け抜けざまに斬り上げる
	var iai := _p({"Hips": [26, 0, 20], "Spine": [14, 0, 10], "Chest": [10, 0, 18], "Head": [-40, 0, -46],
		"RightUpperArm": [-72, 20, 0], "RightLowerArm": [-34, 0, 0], "RightHand": [20, 0, 0], "LeftUpperArm": [30, 26, 0], "LeftLowerArm": [-50, 0, 0],
		"LeftUpperLeg": [-88, 2, 0], "LeftLowerLeg": [92, 0, 0], "LeftFoot": [-4, 0, 0], "RightUpperLeg": [34, -8, 0], "RightLowerLeg": [64, 0, 0], "RightFoot": [14, 0, 0]})
	var iai_low := _with(iai, {"Spine": [19, 0, 12], "Chest": [14, 0, 21]})
	var sweep := _p({"Hips": [4, 0, -42], "Spine": [-6, 0, -26], "Chest": [-16, 0, -50], "Head": [2, 0, 80],
		"RightUpperArm": [-138, -64, 0], "RightLowerArm": [-4, 0, 0], "RightHand": [40, 0, 0], "LeftUpperArm": [30, 56, 0], "LeftLowerArm": [-24, 0, 0],
		"LeftUpperLeg": [-66, 10, 0], "LeftLowerLeg": [62, 0, 0], "RightUpperLeg": [40, -16, 0], "RightLowerLeg": [14, 0, 0], "RightFoot": [22, 0, 0]})
	# 守り
	var brace := _p({"Hips": [14, 0, -12], "Spine": [10, 0, -6], "Chest": [8, 0, -10], "Head": [-20, 0, 20],
		"RightUpperArm": [-72, 26, 0], "RightLowerArm": [-74, 0, 0], "RightHand": [-10, 0, 0], "LeftUpperArm": [-74, -22, 0], "LeftLowerArm": [-70, 0, 0],
		"LeftUpperLeg": [-52, 8, 0], "LeftLowerLeg": [70, 0, 0], "RightUpperLeg": [8, -10, 0], "RightLowerLeg": [48, 0, 0], "RightFoot": [-24, 0, 0]})
	var blown := _p({"Hips": [-12, 0, 8], "Spine": [-9, 0, 6], "Chest": [-10, 0, 16], "Head": [26, 0, -20],
		"RightUpperArm": [16, -34, 0], "RightLowerArm": [-34, 0, 0], "RightHand": [30, 0, 0], "LeftUpperArm": [-62, 44, 0], "LeftLowerArm": [-46, 0, 0],
		"LeftUpperLeg": [-40, 6, 0], "LeftLowerLeg": [28, 0, 0], "RightUpperLeg": [6, -10, 0], "RightLowerLeg": [58, 0, 0], "RightFoot": [-20, 0, 0]})
	# 杖: 立てて構える → 突き出す / 払う。詠唱は天へ掲げたまま、落とす瞬間に振り下ろす
	var staff := _p({"Hips": [0, 0, -16], "Spine": [3, 0, -6], "Chest": [2, 0, -10], "Head": [-3, 0, 28],
		"RightUpperArm": [-2, -22, 0], "RightLowerArm": [-78, 0, 0], "RightHand": [4, 0, 0], "LeftUpperArm": [-14, 20, 0], "LeftLowerArm": [-48, 0, 0],
		"LeftUpperLeg": [-12, 5, 0], "LeftLowerLeg": [14, 0, 0], "RightUpperLeg": [8, -7, 0], "RightLowerLeg": [10, 0, 0], "RightFoot": [-8, 0, 0]})
	var staff_in := _with(staff, {"Spine": [6, 0, -6], "Chest": [-1, 0, -9], "RightUpperArm": [1, -21, 0], "LeftUpperArm": [-11, 19, 0]})
	var shoot := _with(stab, {"Hips": [10, 0, 24], "RightHand": [76, 0, 0], "LeftUpperLeg": [-48, 4, 0], "LeftLowerLeg": [44, 0, 0], "RightUpperLeg": [30, -6, 0], "RightLowerLeg": [8, 0, 0], "RightFoot": [18, 0, 0]})
	# 払う前のため。杖は長いので、体の前で立てておく
	var wind_staff := _with(wind_b, {"RightUpperArm": [-66, 30, 0], "RightLowerArm": [-52, 0, 0], "RightHand": [-10, 0, 0]})
	var chant := _with(raise, {"Head": [10, 0, 8], "LeftUpperArm": [-128, 34, 0], "LeftLowerArm": [-30, 0, 0], "RightHand": [84, 0, 0]})
	# 空中: 跳び上がって、脚をたたんだまま斬る
	var tuck := {"LeftUpperLeg": [-62, 4, 0], "LeftLowerLeg": [98, 0, 0], "LeftFoot": [24, 0, 0], "RightUpperLeg": [6, -6, 0], "RightLowerLeg": [88, 0, 0], "RightFoot": [28, 0, 0]}
	var soar := _with(sweep, {"Head": [16, 0, 60], "LeftUpperLeg": [-20, 4, 0], "LeftLowerLeg": [48, 0, 0], "RightUpperLeg": [16, -4, 0], "RightLowerLeg": [30, 0, 0], "RightFoot": [30, 0, 0]})
	# 銃（腕は GunRig3D が上書きするので、体と脚だけ）: 左肩を少し前に出して構える → 撃つ反動でのけぞる
	var gun := _p({"Hips": [3, 0, -16], "Spine": [4, 0, -6], "Chest": [4, 0, -10], "Head": [-6, 0, 28],
		"LeftUpperLeg": [-20, 7, 0], "LeftLowerLeg": [24, 0, 0], "LeftFoot": [-4, 0, 0], "RightUpperLeg": [14, -9, 0], "RightLowerLeg": [18, 0, 0], "RightFoot": [-12, 0, 0]})
	var gun_in := _with(gun, {"Spine": [6, 0, -6], "Chest": [2, 0, -10]})
	var sight := _with(gun, {"Hips": [8, 0, -20], "Spine": [8, 0, -8], "Chest": [6, 0, -12], "Head": [-14, 0, 36],
		"LeftUpperLeg": [-36, 8, 0], "LeftLowerLeg": [40, 0, 0], "RightUpperLeg": [24, -10, 0], "RightLowerLeg": [20, 0, 0], "RightFoot": [-2, 0, 0]})
	var recoil := _with(sight, {"Spine": [2, 0, -10], "Chest": [-2, 0, -16], "Head": [-8, 0, 42]})
	var boast := _with(gun, {"Hips": [-3, 0, -10], "Spine": [-4, 0, -4], "Chest": [-6, 0, -6], "Head": [4, 0, 16]})
	_moves = {
		&"gun_stance": {"hit": 0.0, "loop": true, "keys": [[0.0, gun, Vector3(0, -0.012, 0), ""], [1.0, gun_in, Vector3(0, -0.020, 0), "soft"], [2.0, gun, Vector3(0, -0.012, 0), "soft"]]},
		&"gun_aim": {"hit": 0.0, "stay": true, "keys": [[0.0, gun, Vector3(0, -0.012, 0), ""], [0.14, sight, Vector3(0, -0.040, 0.02), "out"], [1.2, sight, Vector3(0, -0.046, 0.02), "soft"]]},
		&"gun_fire": {"hit": 0.16, "keys": [[0.0, gun, Vector3(0, -0.012, 0), ""], [0.12, sight, Vector3(0, -0.040, 0.02), "out"], [0.16, sight, Vector3(0, -0.040, 0.02), "hold"], [0.20, recoil, Vector3(0, -0.036, -0.015), "in"],
			[0.42, sight, Vector3(0, -0.040, 0.01), "soft"], [0.62, sight, Vector3(0, -0.040, 0.01), "hold"], [0.90, gun, Vector3(0, -0.012, 0), "soft"]]},
		&"gun_up": {"hit": 0.0, "stay": true, "keys": [[0.0, gun, Vector3(0, -0.012, 0), ""], [0.20, boast, Vector3(0, 0.0, 0), "out"], [1.4, _with(boast, {"Chest": [-9, 0, -6]}), Vector3(0, 0.006, 0), "soft"]]},
		&"staff": {"hit": 0.0, "loop": true, "keys": [[0.0, staff, Vector3(0, -0.006, 0), ""], [1.1, staff_in, Vector3(0, -0.014, 0), "soft"], [2.2, staff, Vector3(0, -0.006, 0), "soft"]]},
		&"spell_a": {"hit": 0.22, "keys": [[0.0, staff, Vector3(0, -0.006, 0), ""], [0.13, _with(coil, {"LeftUpperLeg": [-24, 4, 0], "LeftLowerLeg": [30, 0, 0]}), Vector3(0, -0.02, -0.05), "out"], [0.17, _with(coil, {"LeftUpperLeg": [-24, 4, 0], "LeftLowerLeg": [30, 0, 0]}), Vector3(0, -0.022, -0.055), "hold"],
			[0.22, shoot, Vector3(0, -0.05, 0.10), "in"], [0.38, shoot, Vector3(0, -0.05, 0.10), "hold"], [0.66, staff, Vector3(0, -0.006, 0), "soft"]]},
		&"spell_b": {"hit": 0.24, "keys": [[0.0, staff, Vector3(0, -0.006, 0), ""], [0.14, wind_staff, Vector3(0, -0.04, 0.0), "out"], [0.18, wind_staff, Vector3(0, -0.045, -0.01), "hold"],
			[0.24, cut_b, Vector3(0, -0.03, 0.08), "in"], [0.40, through_b, Vector3(0, -0.03, 0.09), "out"], [0.70, staff, Vector3(0, -0.006, 0), "soft"]]},
		&"chant": {"hit": 0.0, "stay": true, "keys": [[0.0, staff, Vector3(0, -0.006, 0), ""], [0.16, gather, Vector3(0, -0.05, 0), "out"], [0.42, chant, Vector3(0, 0.02, 0), "out"], [1.2, _with(chant, {"Chest": [-20, 0, -8]}), Vector3(0, 0.045, 0), "soft"], [2.4, chant, Vector3(0, 0.03, 0), "soft"]]},
		&"call_star": {"hit": 0.14, "stay": true, "keys": [[0.0, chant, Vector3(0, 0.03, 0), ""], [0.07, _with(chant, {"Chest": [-18, 0, -10], "Spine": [-12, 0, -6]}), Vector3(0, 0.05, -0.02), "out"], [0.14, call_down, Vector3(0, -0.07, 0.10), "in"], [1.2, call_down, Vector3(0, -0.075, 0.10), "soft"]]},
		&"rise": {"hit": 0.0, "stay": true, "keys": [[0.0, dip, Vector3(0, -0.18, 0), ""], [0.07, soar, Vector3(0, 0, 0), "in"], [0.6, soar, Vector3(0, 0, 0), "soft"]]},
		&"air_a": {"hit": 0.06, "stay": true, "keys": [[0.0, _with(wind_a, tuck), Vector3.ZERO, ""], [0.06, _with(cut_a, tuck), Vector3.ZERO, "in"], [0.4, _with(through_a, tuck), Vector3.ZERO, "out"]]},
		&"air_b": {"hit": 0.06, "stay": true, "keys": [[0.0, _with(wind_b, tuck), Vector3.ZERO, ""], [0.06, _with(cut_b, tuck), Vector3.ZERO, "in"], [0.4, _with(through_b, tuck), Vector3.ZERO, "out"]]},
		&"dive": {"hit": 0.0, "stay": true, "keys": [[0.0, air, Vector3.ZERO, ""], [0.4, air, Vector3.ZERO, "hold"]]},
		&"land": {"hit": 0.0, "stay": true, "keys": [[0.0, slam, Vector3(0, -0.19, 0.10), ""], [1.2, slam, Vector3(0, -0.21, 0.10), "soft"]]},
		&"stance": {"hit": 0.0, "loop": true, "keys": [[0.0, stance, Vector3(0, -0.022, 0), ""], [0.9, stance_in, Vector3(0, -0.032, 0), "soft"], [1.8, stance, Vector3(0, -0.022, 0), "soft"]]},
		&"slash_a": {"hit": 0.20, "keys": [[0.0, stance, Vector3(0, -0.02, 0), ""], [0.10, wind_a, Vector3(0, -0.005, -0.05), "out"], [0.165, _with(wind_a, {"Chest": [-14, 0, -40]}), Vector3(0, 0.0, -0.06), "hold"],
			[0.205, cut_a, Vector3(0, -0.085, 0.12), "in"], [0.27, through_a, Vector3(0, -0.095, 0.14), "out"], [0.42, through_a, Vector3(0, -0.095, 0.14), "hold"], [0.68, stance, Vector3(0, -0.02, 0), "soft"]]},
		&"slash_b": {"hit": 0.17, "keys": [[0.0, through_a, Vector3(0, -0.09, 0.12), ""], [0.10, wind_b, Vector3(0, -0.075, 0.06), "out"], [0.135, wind_b, Vector3(0, -0.08, 0.05), "hold"],
			[0.175, cut_b, Vector3(0, -0.055, 0.14), "in"], [0.24, through_b, Vector3(0, -0.05, 0.15), "out"], [0.38, through_b, Vector3(0, -0.05, 0.15), "hold"], [0.64, stance, Vector3(0, -0.02, 0), "soft"]]},
		&"slash_c": {"hit": 0.36, "keys": [[0.0, stance, Vector3(0, -0.02, 0), ""], [0.09, dip, Vector3(0, -0.17, 0), "out"], [0.22, air, Vector3(0, 0.62, 0.06), "out"], [0.31, _with(air, {"Chest": [-14, 0, 0]}), Vector3(0, 0.70, 0.10), "soft"],
			[0.365, slam, Vector3(0, -0.19, 0.22), "in"], [0.60, slam, Vector3(0, -0.20, 0.22), "hold"], [0.90, stance, Vector3(0, -0.02, 0), "soft"]]},
		&"thrust": {"hit": 0.17, "keys": [[0.0, stance, Vector3(0, -0.02, 0), ""], [0.10, coil, Vector3(0, -0.05, -0.06), "out"], [0.135, coil, Vector3(0, -0.055, -0.07), "hold"],
			[0.17, stab, Vector3(0, -0.10, 0.20), "in"], [0.32, stab, Vector3(0, -0.10, 0.20), "hold"], [0.58, stance, Vector3(0, -0.02, 0), "soft"]]},
		&"cast": {"hit": 0.62, "keys": [[0.0, stance, Vector3(0, -0.02, 0), ""], [0.14, gather, Vector3(0, -0.05, 0), "out"], [0.22, gather, Vector3(0, -0.055, 0), "hold"], [0.34, raise, Vector3(0, 0.03, 0), "out"],
			[0.54, _with(raise, {"Chest": [-18, 0, -12]}), Vector3(0, 0.035, 0), "hold"], [0.62, call_down, Vector3(0, -0.07, 0.10), "in"], [0.95, call_down, Vector3(0, -0.075, 0.10), "hold"], [1.2, stance, Vector3(0, -0.02, 0), "soft"]]},
		&"smash": {"hit": 0.50, "keys": [[0.0, stance, Vector3(0, -0.02, 0), ""], [0.14, dip, Vector3(0, -0.18, 0), "out"], [0.18, dip, Vector3(0, -0.19, 0), "hold"], [0.34, air, Vector3(0, 0.95, 0.05), "out"],
			[0.45, _with(air, {"Chest": [-14, 0, 0], "Spine": [-12, 0, 0]}), Vector3(0, 1.05, 0.10), "soft"], [0.505, slam, Vector3(0, -0.20, 0.24), "in"], [0.85, slam, Vector3(0, -0.21, 0.24), "hold"], [1.15, stance, Vector3(0, -0.02, 0), "soft"]]},
		&"iai_ready": {"hit": 0.0, "stay": true, "keys": [[0.0, stance, Vector3(0, -0.02, 0), ""], [0.20, iai, Vector3(0, -0.15, 0), "out"], [0.55, iai_low, Vector3(0, -0.165, 0), "soft"]]},
		&"iai_cut": {"hit": 0.05, "stay": true, "keys": [[0.0, iai, Vector3(0, -0.16, 0), ""], [0.055, sweep, Vector3(0, -0.09, 0.20), "in"], [0.16, _with(sweep, {"Chest": [-20, 0, -58]}), Vector3(0, -0.09, 0.22), "out"], [0.9, sweep, Vector3(0, -0.085, 0.22), "soft"]]},
		&"guard": {"hit": 0.08, "keys": [[0.0, stance, Vector3(0, -0.02, 0), ""], [0.08, brace, Vector3(0, -0.10, -0.02), "out"], [0.55, brace, Vector3(0, -0.11, -0.03), "hold"], [0.80, stance, Vector3(0, -0.02, 0), "soft"]]},
		&"blown": {"hit": 0.05, "keys": [[0.0, stance, Vector3(0, -0.02, 0), ""], [0.06, blown, Vector3(0, 0.02, -0.16), "out"], [0.22, blown, Vector3(0, -0.05, -0.26), "soft"], [0.36, dip, Vector3(0, -0.15, -0.24), "soft"], [0.62, stance, Vector3(0, -0.02, 0), "soft"]]},
	}
	return _moves


static func _p(d: Dictionary) -> Dictionary:
	return d


static func _with(base: Dictionary, over: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(over, true)
	return d


## 骨組みに合わせて動きを焼く。
static func library(sk: Skeleton3D, path: NodePath) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	for id: StringName in moves():
		lib.add_animation(id, _bake(sk, path, moves()[id]))
	return lib


static func _bake(sk: Skeleton3D, path: NodePath, move: Dictionary) -> Animation:
	var a := Animation.new()
	var keys: Array = move.keys
	a.length = keys.back()[0]
	a.loop_mode = Animation.LOOP_LINEAR if move.get("loop", false) else Animation.LOOP_NONE
	var frames := int(ceil(a.length * FPS)) + 1
	for b in sk.get_bone_count():
		var name := sk.get_bone_name(b)
		if name == "Root":
			continue
		var track := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(track, NodePath("%s:%s" % [path, name]))
		var rest := sk.get_bone_rest(b).basis.get_rotation_quaternion()
		var world := sk.get_bone_global_rest(b).basis.orthonormalized()
		var qs: Array[Quaternion] = []
		for k: Array in keys:
			qs.append(rest * Quaternion((world.inverse() * _turn((k[1] as Dictionary).get(name, [0, 0, 0])) * world).orthonormalized()))
		var lead: float = LEAD.get(StringName(name), 0.0)
		for f in frames:
			var t := minf(float(f) / FPS, a.length)
			var s := _segment(keys, clampf(t + lead, 0.0, a.length))
			a.rotation_track_insert_key(track, t, qs[s[0]].slerp(qs[s[1]], s[2]))
	var hips := sk.find_bone("Hips")
	var mover := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(mover, NodePath("%s:Hips" % path))
	for f in frames:
		var t := minf(float(f) / FPS, a.length)
		var s := _segment(keys, t)
		a.position_track_insert_key(mover, t, sk.get_bone_rest(hips).origin + (keys[s[0]][2] as Vector3).lerp(keys[s[1]][2], s[2]))
	return a


static func _turn(e: Array) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(e[2])) * Basis(Vector3.FORWARD, deg_to_rad(e[1])) * Basis(Vector3.RIGHT, deg_to_rad(e[0]))


## 時刻 t の、前の鍵・次の鍵・その間の割合。
static func _segment(keys: Array, t: float) -> Array:
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			var w: float = (t - keys[i - 1][0]) / maxf(keys[i][0] - keys[i - 1][0], 0.0001)
			match String(keys[i][3]):
				"out": w = 1.0 - pow(1.0 - w, 3.0)
				"in": w = w * w
				"soft": w = smoothstep(0.0, 1.0, w)
			return [i - 1, i, w]
	return [keys.size() - 1, keys.size() - 1, 0.0]
