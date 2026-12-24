class_name RuinHall
extends RefCounted
## 暗い遺跡の広間の壁（見た目だけ）。戦場は円い広間でまわりを囲み、筐体の画面は背後の弧だけを同じ部品で作る。
## アーチの奥は暗がり。灯火・結晶・天井の穴からの光だけが形を浮かび上がらせる（2026-12-22 の指示「戦闘シーンも暗い遺跡内」）。

## 戦場の壁と床の描画の層。筐体と共通の平行光はこの層を照らさない（SlotStage3D）。どこも同じ明るさにならず、月の光と灯火の当たる所だけが浮かぶ。
const LAYER := 1 << 9


## 円弧に沿ってアーチを 2 段並べ、間に太い柱と旗を立てる。center: 弧の中心、angle: 度（-90 が奥の正面）。
static func arcade(parent: Node3D, center: Vector3, radius: float, from_deg: float, to_deg: float, count: int, tiers: int = 2, banners: bool = true) -> void:
	var step := (to_deg - from_deg) / count
	var size := 2.0 * radius * tan(deg_to_rad(absf(step)) * 0.5) / 5.0
	for i in count:
		var a := deg_to_rad(from_deg + step * (i + 0.5))
		var dir := Vector3(cos(a), 0, sin(a))
		var yaw := rad_to_deg(atan2(-dir.x, -dir.z))
		for tier in tiers:
			var at := center + dir * (radius + 0.35 * tier) + Vector3(0, 5.55 * size * tier, 0)
			_quiet(PropLib.place(parent, &"wall_arch", at, yaw, size))
	for i in count + 1:
		if i == count and is_equal_approx(to_deg - from_deg, 360.0):
			break
		var a := deg_to_rad(from_deg + step * i)
		var dir := Vector3(cos(a), 0, sin(a))
		var yaw := rad_to_deg(atan2(-dir.x, -dir.z))
		var at := center + dir * (radius - 0.55)
		var tall := i % 2 == 0
		_quiet(PropLib.place(parent, &"pillar_glyph" if tall else &"pillar", at, yaw, Vector3(1.25, 1.9 if tall else 1.12, 1.25) * size))
		if banners and i % 4 == 2:
			_quiet(PropLib.place(parent, &"banner", at - dir * 0.95 + Vector3(0, 6.2 * size, 0), yaw, 1.25 * size))
		elif i % 2 == 1:
			_quiet(PropLib.place(parent, &"ivy", at - dir * 0.5 + Vector3(0, 5.4 * size, 0), yaw, 1.5 * size))


## アーチの奥をふさぐ暗い石の壁と、闇に消える天井（内側だけを描く円筒）。
static func shell(parent: Node3D, radius: float, height: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 48
	for i in sides:
		var p := []
		for k in 2:
			var a := TAU * (i + k) / sides
			p.append(Vector3(cos(a), 0, sin(a)) * radius)
		var up := Vector3(0, height, 0)
		var low := Vector3(0, -4.0, 0)   # 床の縁との間から外が見えないように、床より下まで伸ばす
		for v: Vector3 in [p[0] + low, p[0] + up, p[1] + up, p[0] + low, p[1] + up, p[1] + low]:
			st.set_normal(-Vector3(v.x, 0, v.z).normalized())
			st.add_vertex(v)
	var mat := RuinProps.stone(Color(0.34, 0.44, 0.46), 0.22)
	var mi := RuinProps.add(parent, st.commit(), mat, Vector3.ZERO)
	mi.name = "Shell"
	_quiet(mi)


static func _quiet(mi: MeshInstance3D) -> void:
	# 壁は平行光をさえぎらない（広間の半分が真っ暗になるのを防ぐ）
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
