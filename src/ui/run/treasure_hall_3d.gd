class_name TreasureHall3D
extends SceneView3D
## 幕の主を倒したあとの大宝物庫（D-092）。報酬 1 つにつき宝箱 1 つを並べる。見た目だけで、報酬の中身は RunState が決める。
##   setup(rewards, act) → play_intro()（封印の扉が転がり、奥へ進む）→ open(i, 演出する)→ opened → focus(-1) で全体へ戻る。
## 箱の光は、開くまで中身を明かさない。震えるたびに色が上がり、最後の色が中身のいちばん高いレア度になる。

signal intro_finished
signal opened(index: int)

## 開封の色の段。左ほど低い（色あいは EncounterStrip.RARITY にそろえ、光なので濃くする）。
const RANKS: Array[String] = ["common", "uncommon", "rare", "epic", "legendary"]
const RANK_COLORS: Array[Color] = [Color("c2d3d4"), Color("2fe39b"), Color("3f9dff"), Color("b05cff"), Color("ffb81f")]
const BRAZIER := 1.7   # 火の灯りの強さ（白く飛ばさない。D-045）
const GLOW := 0.8       # 開いた箱の光の筋の強さ
const INTRO_TIME := 3.0
const HOME_POS := Vector3(0, 3.5, 11.4)
const HOME_LOOK := Vector3(0, 1.05, 0)
## 箱の色（報酬の種類ごと）と、選択画面の名前。
const KINDS := {
	&"relic_choice": {"name": "秘宝の箱", "tint": Vector3.ONE},
	&"relic": {"name": "秘宝の箱", "tint": Vector3.ONE},
	&"pick": {"name": "主の宝箱", "tint": Vector3.ONE},
	&"equipment": {"name": "武具の箱", "tint": Vector3(0.70, 0.95, 2.5)},
	&"reel": {"name": "機関の箱", "tint": Vector3(0.98, 0.62, 0.56)},
}
const DEFAULT_KIND := {"name": "宝箱", "tint": Vector3.ONE}

var busy := false   # 扉か箱の演出中
var in_intro := false

var _world: Node3D
var _cam: Camera3D
var _look := HOME_LOOK
var _door: Node3D
var _hero: PlayerCharacter3D
var _chests: Array[Dictionary] = []
var _lights: Array[OmniLight3D] = []
var _spin: Array[Node3D] = []
var _tween: Tween
var _cam_tween: Tween
var _opening := -1
var _at := -1   # いま寄っている箱
var _shake := 0.0
var _time := 0.0


static func chest_name(kind: StringName) -> String:
	return str(KINDS.get(kind, DEFAULT_KIND).name)


## 中身のいちばん高いレア度の段（RANKS の番号）。レア度の無いリールの改造は、レア改造なら rare とみなす。
static func rank_of(reward: Dictionary) -> int:
	var best := maxi(RANKS.find(str(reward.get("rarity", ""))), 0)
	for c: Dictionary in reward.get("choices", []):
		best = maxi(best, RANKS.find(str(c.get("rarity", ""))))
	return best


func setup(rewards: Array, act: int) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	setup_view()
	_world = Node3D.new()
	_vp.add_child(_world)
	_build_air()
	_build_room(act)
	_build_gold()
	for i in rewards.size():
		_build_chest(i, rewards)
	_hero = PlayerCharacter3D.create(1.9)
	_world.add_child(_hero)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_world.add_child(_cam)
	_cam.current = true
	skip_intro()


# ---- 部屋 ----

func _build_air() -> void:
	var env := Environment.new()
	PropLib.gloom(env, Color(0.44, 0.46, 0.62), Color(0.05, 0.07, 0.10), 0.72)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 14.0
	env.fog_depth_end = 46.0
	env.fog_density = 0.8
	env.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -28.0, 0.0)
	sun.light_color = Color(1.0, 0.84, 0.58)
	sun.light_energy = 0.32
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 34.0
	sun.shadow_blur = 1.5
	_world.add_child(sun)


func _build_room(act: int) -> void:
	var tiles: Array[Transform3D] = []
	for x in 3:
		for z in 5:
			tiles.append(PropLib.at(Vector3(-8.0 + 8.0 * x, 0, -8.0 + 8.0 * z)))
	PropLib.scatter(_world, &"floor_tile", tiles)
	# 左右の回廊。奥の壁は二段にして、天井の高い広間に見せる
	var walls: Array[Transform3D] = []
	for s: float in [-1.0, 1.0]:
		for i in 4:
			for level in 2:
				walls.append(PropLib.at(Vector3(9.4 * s, 5.4 * level, 10.0 - 5.0 * i), -90.0 * s))
	for i in 5:
		for level in 2:
			walls.append(PropLib.at(Vector3(-10.0 + 5.0 * i, 5.4 * level, -8.6)))
	PropLib.scatter(_world, &"wall_arch", walls)
	for s: float in [-1.0, 1.0]:
		for i in 3:
			PropLib.place(_world, &"pillar_glyph", Vector3(6.9 * s, 0, 6.4 - 5.4 * i), 0.0, 1.35)
			PropLib.place(_world, &"banner", Vector3(6.9 * s, 6.3, 7.4 - 5.4 * i), 0.0, 1.25)
			var p := Vector3(6.3 * s, 0, 4.4 - 5.0 * i)
			PropLib.place(_world, &"brazier", p, 0.0, 1.2)
			PropLib.flame(_world, p + Vector3(0, 1.46, 0), 1.0)
			_lights.append(PropLib.omni(_world, PropLib.WARM, BRAZIER, p + Vector3(-0.4 * s, 2.5, 0.4), 7.5))
	# 奥の主役: 金の大歯車と、幕ごとの印
	var back := PropLib.place(_world, &"gear_giant", Vector3(0, 5.4, -7.2), 0.0, 1.05)
	_spin.append(back)
	var accent := PropLib.TEAL
	match act:
		2:
			accent = Color(1.0, 0.66, 0.28)
			for s: float in [-1.0, 1.0]:
				var g := PropLib.place(_world, &"gear_a", Vector3(5.6 * s, 7.4, -7.0), 0.0, 1.9)
				g.set_meta(&"dir", -2.4)
				_spin.append(g)
		3:
			accent = Color(0.70, 0.44, 1.0)
			for s: float in [-1.0, 1.0]:
				PropLib.place(_world, &"crystal_purple", Vector3(5.6 * s, 0, -5.8), 30.0 * s, 3.0)
		_:
			for s: float in [-1.0, 1.0]:
				PropLib.place(_world, &"crystal_teal", Vector3(5.6 * s, 0, -5.8), 30.0 * s, 2.4)
	var circle := StandardMaterial3D.new()
	circle.albedo_texture = load("res://assets/art/textures/magic_circle.png")
	circle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	circle.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	circle.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	circle.disable_fog = true
	circle.albedo_color = Color(accent, 0.6)
	var q := QuadMesh.new()
	q.size = Vector2(8.4, 8.4)
	_spin.append(Prim3D.mesh(_world, q, circle, Vector3(0, 5.4, -6.2)))
	PropLib.omni(_world, accent, 2.0, Vector3(0, 6.0, -4.6), 10.0)
	PropLib.omni(_world, Color(1.0, 0.72, 0.36), 1.3, Vector3(0, 5.2, 5.0), 12.0)
	for i in 5:
		PropLib.sun_shaft(_world, Vector3(-6.0 + 3.0 * i, 6.0, -4.2 + 0.7 * (i % 3)), Vector2(1.3 + 0.4 * (i % 2), 13.0), -14.0 + 7.0 * i, Color(1.0, 0.78, 0.40, 0.13))
	PropLib.motes(_world, 90, Vector3(0, 2.8, 1.0), Vector3(7, 2.6, 5.0), Color(1.0, 0.80, 0.36, 0.8), 0.05)
	# 封印の扉（入ってきたところ）。演出のあとは視界の後ろになる
	PropLib.place(_world, &"seal_gate", Vector3(0, 0, 15.0))
	_door = PropLib.place(_world, &"seal_disc", Vector3(0, 3.6, 15.5), 0.0, 1.12)


## 金貨の山。硬貨 1 枚を山の表面へ敷き詰める（番号から決まる散らばり。乱数は使わない）。
func _build_gold() -> void:
	var heaps := [[Vector3(-6.4, 0, -4.4), 3.0, 2.3], [Vector3(6.4, 0, -4.4), 3.0, 2.3], [Vector3(0, 0, -5.0), 4.6, 3.0],
		[Vector3(-3.4, 0, -3.8), 2.4, 1.5], [Vector3(3.4, 0, -3.8), 2.4, 1.5], [Vector3(-7.2, 0, 1.6), 1.9, 1.1], [Vector3(7.2, 0, 1.6), 1.9, 1.1]]
	var coins: Array[Transform3D] = []
	for h in heaps.size():
		var at: Vector3 = heaps[h][0]
		var radius: float = heaps[h][1]
		var height: float = heaps[h][2]
		_mound(at, radius, height)
		var n := int(radius * radius * 62.0)
		for i in n:
			var r := sqrt((i + 0.5) / n) * 1.1
			var a := i * 2.39996 + h
			var j := fposmod(sin(i * 12.9898 + h) * 4375.85, 1.0)
			var p := at + Vector3(cos(a) * r * radius, _height(r, a) * height + 0.02, sin(a) * r * radius * 0.8)
			var tilt := Basis(Vector3(-sin(a), 0, cos(a)).normalized(), -0.62 * minf(r * 1.6, 1.0) + (j - 0.5) * 0.9)
			coins.append(Transform3D((tilt * Basis(Vector3.UP, j * TAU)).scaled(Vector3.ONE * (1.7 + 0.6 * j)), p))
	# 床に散った金貨
	for i in 260:
		var u := fposmod(sin(i * 78.233) * 2453.12, 1.0)
		var v := fposmod(sin(i * 39.425) * 1731.7, 1.0)
		var p := Vector3((u - 0.5) * 13.0, 0.04, 6.6 - v * 10.0)
		if absf(p.x) > 1.3 or p.z < 3.0:   # 歩いてくる道は空ける
			coins.append(Transform3D(Basis(Vector3.UP, u * 9.0).scaled(Vector3.ONE * 1.8), p))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _coin_mesh()
	mm.instance_count = coins.size()
	for i in coins.size():
		mm.set_instance_transform(i, coins[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(mmi)
	# 山に刺さった宝
	for e: Array in [[&"goblet", Vector3(-1.9, 2.0, -3.6), 2.2], [&"goblet", Vector3(4.4, 1.4, -3.0), 2.0], [&"goblet", Vector3(-6.9, 1.7, -2.9), 2.2],
			[&"vase_a", Vector3(-4.9, 0.7, -2.9), 1.5], [&"vase_b", Vector3(5.6, 0.7, -2.4), 1.5], [&"vase_b", Vector3(-7.4, 0.6, 2.4), 1.2], [&"vase_a", Vector3(7.3, 0.6, 2.5), 1.2],
			[&"crystal_shard", Vector3(2.0, 2.4, -3.7), 1.8], [&"crystal_shard", Vector3(-3.6, 1.6, -3.1), 1.5], [&"crystal_shard", Vector3(6.4, 2.3, -3.2), 1.6]]:
		var m := PropLib.place(_world, e[0], e[1], e[1].x * 47.0, e[2])
		m.rotation_degrees.z = 16.0 * signf(e[1].x)


static func _height(r: float, a: float) -> float:
	var q := maxf(1.0 - r, 0.0)
	return pow(q, 0.85) * (1.0 + 0.10 * sin(a * 3.0 + r * 5.0) + 0.05 * sin(a * 7.0))


## 硬貨の下地になる、なめらかな山。
func _mound(at: Vector3, radius: float, height: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rings := 9
	var seg := 28
	for k in rings:
		for i in seg:
			var c: Array[Vector3] = []
			for o: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0)]:
				var r := float(k + o.x) / rings
				var a := TAU * ((i + o.y) % seg) / seg
				c.append(Vector3(cos(a) * r * radius, _height(r, a) * height, sin(a) * r * radius * 0.8))
			for v: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(0.62, 0.42, 0.13))
				st.add_vertex(c[v])
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = PropLib.material("gold")
	mi.position = at
	_world.add_child(mi)


static func _coin_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var n := 10
	for i in n:
		var a := Vector3(cos(TAU * i / n), 0, sin(TAU * i / n)) * 0.078
		var b := Vector3(cos(TAU * (i + 1) / n), 0, sin(TAU * (i + 1) / n)) * 0.078
		var up := Vector3(0, 0.011, 0)
		var faces := [[up, a * 0.72 + up, b * 0.72 + up, Color(0.80, 0.56, 0.18)],
			[a * 0.72 + up, a + up, b + up, Color(1.0, 0.82, 0.40)], [a * 0.72 + up, b + up, b * 0.72 + up, Color(1.0, 0.82, 0.40)],
			[a + up, a - up, b - up, Color(0.74, 0.50, 0.16)], [a + up, b - up, b + up, Color(0.74, 0.50, 0.16)]]
		for f: Array in faces:
			for k in 3:
				st.set_color(f[3])
				st.add_vertex(f[k])
	st.generate_normals()
	st.set_material(PropLib.material("gold"))
	return st.commit()


# ---- 宝箱 ----

func _build_chest(i: int, rewards: Array) -> void:
	var n := rewards.size()
	var reward: Dictionary = rewards[i]
	var kind: Dictionary = KINDS.get(StringName(str(reward.get("kind", ""))), DEFAULT_KIND)
	var mid := (n - 1) * 0.5
	var off := i - mid
	var gap := 3.9 if n <= 3 else 9.6 / (n - 1)
	var main := n % 2 == 1 and i == int(mid)   # 中央の箱だけ、壇に載せて大きく
	var root := Node3D.new()
	root.position = Vector3(off * gap, 0.0, 0.2 if main else 1.2)
	root.rotation_degrees.y = -11.0 * off
	_world.add_child(root)
	var big := (1.75 if main else 1.35) * (1.0 if n <= 3 else 0.8)
	var dais := PropLib.place(root, &"dais", Vector3.ZERO, 0.0, Vector3(0.92, 1.0, 0.92) if main else Vector3(0.68, 0.7, 0.68) * (1.0 if n <= 3 else 0.75))
	var body := Node3D.new()
	body.position.y = 0.75 * dais.scale.y
	body.scale = Vector3.ONE * big
	root.add_child(body)
	var base := PropLib.place(body, &"chest_base", Vector3.ZERO)
	var lid := PropLib.place(body, &"chest_lid", Vector3(0, 0.80, -0.5))
	for part in [base, lid]:
		_recolor(part, kind.tint)
	# ふたの隙間から漏れる光
	var seam_mat := StandardMaterial3D.new()
	seam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	seam_mat.albedo_color = Color.BLACK
	seam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	seam_mat.disable_fog = true
	var bar := BoxMesh.new()
	bar.size = Vector3(1.72, 0.05, 1.12)
	var seam := Prim3D.mesh(body, bar, seam_mat, Vector3(0, 0.82, 0))
	seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 箱の口から広がる光の筋
	var rays := ShaderMaterial.new()
	rays.shader = preload("res://shaders/treasure_rays.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2(8.0, 8.0)
	var ray_mi := Prim3D.mesh(body, quad, rays, Vector3(0, 0.86, 0.05))   # 下半分は箱の前板に隠れる
	ray_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ray_mi.visible = false
	var light := PropLib.omni(root, Color(1.0, 0.80, 0.40), 0.55, body.position + Vector3(0, 1.3, 1.3) * big, 4.5 * big)
	var glitter := PropLib.motes(body, 22, Vector3(0, 0.9, 0.2), Vector3(0.95, 0.6, 0.7), Color(1.0, 0.82, 0.36), 0.05)
	_chests.append({"root": root, "body": body, "lid": lid, "seam": seam_mat, "rays": rays, "ray_mi": ray_mi, "light": light, "glitter": glitter,
		"rank": rank_of(reward), "big": big, "open": false, "home": body.position})
	if reward.get("taken", false):
		_set_open(i, true)
		set_taken(i)


## この箱の塗りだけに色を掛ける（材質は部品どうしで共有しているので、写してから変える）。
static func _recolor(part: MeshInstance3D, tint: Vector3) -> void:
	for i in part.mesh.get_surface_count():
		var m := part.mesh.surface_get_material(i) as ShaderMaterial
		if m != null and m.shader == PropLib.PAINT:
			m = m.duplicate()
			m.set_shader_parameter("tint", tint)
			part.set_surface_override_material(i, m)


## 開いた姿にする（演出なし）。
func _set_open(i: int, on: bool) -> void:
	var c := _chests[i]
	c.open = on
	c.body.position = c.home
	c.body.rotation = Vector3.ZERO
	c.lid.rotation_degrees.x = -72.0 if on else 0.0
	c.seam.albedo_color = Color.BLACK
	c.ray_mi.visible = on
	if on:
		_tint(i, RANK_COLORS[c.rank])
		c.rays.set_shader_parameter("power", GLOW)
		c.light.light_energy = 1.7


func _tint(i: int, color: Color) -> void:
	var c := _chests[i]
	c.light.light_color = color
	c.rays.set_shader_parameter("color", color)
	c.seam.albedo_color = Color.BLACK if c.open else Color(color.r, color.g, color.b) * 1.3


## 受け取った箱: ふたは開いたまま、光だけ静かに消える。
func set_taken(i: int) -> void:
	if i >= _chests.size() or _chests[i].has("taken"):
		return
	var c := _chests[i]
	c["taken"] = true
	if not c.open:
		_set_open(i, true)
	c.ray_mi.visible = false
	c.glitter.emitting = false
	c.light.light_color = Color(1.0, 0.80, 0.40)
	c.light.light_energy = 0.6


func is_open(i: int) -> bool:
	return i < _chests.size() and _chests[i].open


## 箱の画面上の範囲（この Control の座標）。
func chest_rect(i: int) -> Rect2:
	var c := _chests[i]
	var k := size / Vector2(_vp.size)
	var out := Rect2()
	for x: float in [-1.0, 1.0]:
		for y: float in [-0.15, 1.45]:
			var p: Vector3 = (c.root as Node3D).to_global(c.home + Vector3(x, y, 0.5) * float(c.big))
			var s := _cam.unproject_position(p) * k
			out = Rect2(s, Vector2.ZERO) if x < 0.0 and y < 0.0 else out.expand(s)
	return out


# ---- 演出 ----

func play_intro() -> void:
	_kill()
	busy = true
	in_intro = true
	_door.position = Vector3(0, 3.6, 15.5)
	_door.rotation = Vector3.ZERO
	_aim(Vector3(0, 3.3, 26.0), Vector3(0, 3.6, 15.0))
	_hero.position = Vector3(-0.9, 0, 13.0)
	_hero.rotation_degrees.y = 180.0
	AudioManager.play(&"battle_charge", -4.0)
	_tween = create_tween()
	# 封印の円盤が横へ転がり、金の光があふれる
	_tween.tween_interval(0.35)
	_tween.tween_property(_door, "position:x", 6.4, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_tween.parallel().tween_property(_door, "rotation:z", -6.4 / 2.46, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(func() -> void:
		AudioManager.play(&"altar_awaken")
		_hero.play_move(PlayerCharacter3D.RUN_SPEED))
	# 門をくぐって、部屋の全体が見える所まで
	_tween.tween_method(func(t: float) -> void:
		var e := smoothstep(0.0, 1.0, t)
		_aim(Vector3(0, 3.3, 26.0).lerp(HOME_POS, e), Vector3(0, 3.6, 15.0).lerp(HOME_LOOK, smoothstep(0.0, 0.8, t)))
		_hero.position = Vector3(-0.9, 0, 13.0).lerp(_hero_home(), smoothstep(0.0, 1.0, minf(t * 1.1, 1.0)))
		, 0.0, 1.0, INTRO_TIME - 1.45)
	_tween.tween_callback(func() -> void:
		skip_intro()
		intro_finished.emit())


## 扉の演出を終わった姿にする。
func skip_intro() -> void:
	_kill()
	busy = false
	in_intro = false
	_door.position.x = 6.4
	_hero.position = _hero_home()
	_hero.rotation_degrees.y = 168.0
	_hero.play_idle()
	_aim(HOME_POS, HOME_LOOK)


## 主人公の立つ所。箱に重ならない、手前の箱と箱の間。
func _hero_home() -> Vector3:
	return Vector3(-2.05 if _chests.size() % 2 == 1 else 0.0, 0, 4.1)


## i 番の箱へ寄る（-1 で全体へ戻る）。
func focus(i: int, instant: bool = false) -> void:
	if i == _at and not instant:
		return
	_at = i
	var pos := HOME_POS
	var look := HOME_LOOK
	if i >= 0 and i < _chests.size():
		var c := _chests[i]
		var at: Vector3 = c.root.position + c.home
		var back: Vector3 = c.root.basis * Vector3(0, 0, 1)
		pos = at + back * 6.4 * float(c.big) + Vector3(0, 1.5 * c.big, 0)
		look = at + Vector3(0, -0.15 * c.big, 0)   # 下半分にカードが来るので、箱は画面の上寄りに
	_hero.visible = i < 0   # 寄ると主人公がカメラをふさぐ
	if _cam_tween:
		_cam_tween.kill()
	if instant:
		_aim(pos, look)
		return
	var from := _cam.position
	var from_look := _look
	_cam_tween = create_tween()
	_cam_tween.tween_method(func(t: float) -> void: _aim(from.lerp(pos, t), from_look.lerp(look, t)), 0.0, 1.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 箱を開ける。3 回震え、そのたびに光の色が上がり、最後に開く。終わると opened。
func open(i: int, instant: bool = false) -> void:
	focus(i, instant)
	if _chests[i].open or instant:
		if not _chests[i].open:
			_set_open(i, true)
		opened.emit(i)
		return
	busy = true
	_opening = i
	var c := _chests[i]
	var lid: Node3D = c.lid
	_tween = create_tween()
	_tween.tween_interval(0.35)
	for k in 3:
		var rank := roundi(float(c.rank) * k / 2.0)
		_tween.tween_callback(func() -> void:
			_tint(i, RANK_COLORS[rank])
			c.light.light_energy = 0.9 + 0.5 * k
			_shake = 0.5 + 0.35 * k
			AudioManager.play(StringName("shard_load_%d" % (k + 1))))
		_tween.tween_property(lid, "rotation_degrees:x", -4.0 - 3.0 * k, 0.07)
		_tween.tween_property(lid, "rotation_degrees:x", 0.0, 0.10)
		_tween.tween_interval(0.22 + 0.06 * k)
	_tween.tween_callback(_burst.bind(i))
	_tween.tween_property(lid, "rotation_degrees:x", -84.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(lid, "rotation_degrees:x", -72.0, 0.20).set_trans(Tween.TRANS_SINE)
	_tween.tween_interval(0.55)
	_tween.tween_callback(_finish_open)


func _burst(i: int) -> void:
	var c := _chests[i]
	var color := RANK_COLORS[c.rank]
	c.seam.albedo_color = Color.BLACK
	c.ray_mi.visible = true
	_shake = 1.0
	var t := create_tween().set_parallel()
	var peak := GLOW + FxSettings.flash_amount(1.1)
	t.tween_method(func(v: float) -> void: c.rays.set_shader_parameter("power", v), peak, GLOW, 0.9)
	t.tween_property(c.light, "light_energy", 1.7, 0.9).from(1.7 + FxSettings.flash_amount(3.0))
	_fountain(c.body, 26 + 14 * int(c.rank), color)
	AudioManager.play(&"full_burst", -4.0)
	AudioManager.play(&"gold_gain")
	if c.rank >= 3:
		AudioManager.play(&"announce_strong")


## 金貨と光の粒が噴き上がる。
func _fountain(body: Node3D, amount: int, color: Color) -> void:
	for coins in [true, false]:
		var ps := CPUParticles3D.new()
		ps.one_shot = true
		ps.explosiveness = 0.82
		ps.amount = amount
		ps.lifetime = 1.5
		ps.position = Vector3(0, 0.95, 0)
		ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		ps.emission_box_extents = Vector3(0.6, 0.05, 0.3)
		ps.direction = Vector3(0, 1, 0.25)
		ps.spread = 26.0
		ps.gravity = Vector3(0, -6.5 if coins else -1.2, 0)
		ps.initial_velocity_min = 2.6 if coins else 0.8
		ps.initial_velocity_max = 5.0 if coins else 2.6
		ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if coins:
			ps.mesh = _coin_mesh()
			ps.particle_flag_rotate_y = true
			ps.angular_velocity_min = -540.0
			ps.angular_velocity_max = 540.0
			ps.scale_amount_min = 0.9
			ps.scale_amount_max = 1.3
		else:
			var q := QuadMesh.new()
			q.size = Vector2(0.11, 0.11)
			q.material = PropLib.dot_material(color)
			ps.mesh = q
			var fade := Gradient.new()
			fade.set_color(0, Color.WHITE)
			fade.set_color(1, Color(1, 1, 1, 0))
			ps.color_ramp = fade
		body.add_child(ps)
		ps.emitting = true
		ps.finished.connect(ps.queue_free)


func _finish_open() -> void:
	var i := _opening
	_opening = -1
	busy = false
	_set_open(i, true)
	opened.emit(i)


## 演出の途中で押されたら、終わりまで飛ばす。飛ばしたら true。
func skip() -> bool:
	if in_intro:
		skip_intro()
		intro_finished.emit()
		return true
	if _opening >= 0:
		_kill()
		focus(_opening, true)
		_finish_open()
		return true
	return false


func _kill() -> void:
	if _tween:
		_tween.kill()
		_tween = null


func _aim(pos: Vector3, look: Vector3) -> void:
	_look = look
	_cam.look_at_from_position(pos, look, Vector3.UP)


func _process(delta: float) -> void:
	if _cam == null or not is_visible_in_tree():
		return
	_time += delta
	for i in _lights.size():
		_lights[i].light_energy = BRAZIER * (0.90 + 0.07 * sin(_time * 7.1 + i * 2.3) + 0.05 * sin(_time * 12.7 + i))
	for g in _spin:
		g.rotation.z += delta * 0.10 * float(g.get_meta(&"dir", 1.0))
	_shake = maxf(_shake - delta * 3.2, 0.0)
	if _opening >= 0:
		var c := _chests[_opening]
		var amp := FxSettings.shake_amount(0.045) * _shake
		c.body.position = c.home + Vector3(sin(_time * 71.0), absf(sin(_time * 53.0)), 0) * amp
		c.body.rotation.z = sin(_time * 63.0) * amp * 0.8
