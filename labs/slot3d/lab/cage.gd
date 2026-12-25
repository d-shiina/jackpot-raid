extends "res://lab/lab_base.gd"
## 試作 2「運命の檻」
## 抽選装置が敵そのものを囲んでいる。3 つの輪が敵のまわりを回り、
## 主人公から敵へ伸びる「射線」の上に止まった物が、そのまま敵へ撃ち込まれる。
## ・輪は裏側まで全部見える（次に何が来るかが分かる）
## ・敵の後ろ側にも「背面の線」があり、前と後ろの両方でそろうと挟み撃ち
## ・敵の鎧のすき間（急所）が射線を向いた瞬間に止め切ると 2 倍
## ・抽選と滑りは今のパチスロ方式を残している（7 は権利があるときだけそろう）

const N := 12
const RADII := [7.2, 5.5, 3.8]
const DIRS := [1.0, -1.0, 1.0]
const SPEED := 8.0           # コマ/秒
const SLIP := 3
const BASE := [8, 5, 5, 8, 4, 14]
const JACKPOT_ODDS := 16
const HOME_CAM := Vector3(0, 12.5, 14.5)
const HOME_LOOK := Vector3(0, 0.0, 1.6)

enum { IDLE, SPIN, RESOLVE }

var state := IDLE
var strips: Array = []
var nodes: Array = [[], [], []]
var pos: Array = [0.0, 0.0, 0.0]
var target: Array = [-1.0, -1.0, -1.0]   # 止まる位置（-1 は回転中）
var stopped: Array = [true, true, true]
var grade: Array = [0, 0, 0]
var radius_mul := 1.0
var flag7 := false
var pull_all := false
var turn_spins := 0
var reach_kind := -1
var shell: Node3D
var shell_angle := 0.0
var _ring_mats: Array = []
var _bot_wait := 0.0
var _idle_t := 0.0
var _pending: Array = []     # デバッグ: 回り始めてすぐ止める輪と絵柄


func proto_title() -> String:
	return "試作 2  運命の檻（敵を囲む輪を止め、射線に並んだ物で撃つ）"


func hint_text() -> String:
	return "SPACE: 回す　　J・K・L: 外・中・内の輪を止める　　金の射線に同じ物を 3 つ並べる"


func setup() -> void:
	cam_pos = HOME_CAM
	cam_look = HOME_LOOK
	cam_fov = 50.0
	hero.position = Vector3(2.6, 0, 9.6)
	hero.rotation.y = PI
	var S := Sym
	strips = [
		[S.SWORD, S.SHIELD, S.BOLT, S.SWORD, S.GEM, S.SEVEN, S.SWORD, S.HEART, S.BOLT, S.SHIELD, S.SWORD, S.BOLT],
		[S.BOLT, S.SWORD, S.SHIELD, S.SEVEN, S.SWORD, S.BOLT, S.HEART, S.SWORD, S.GEM, S.BOLT, S.SHIELD, S.SWORD],
		[S.SWORD, S.BOLT, S.HEART, S.SWORD, S.SHIELD, S.BOLT, S.SEVEN, S.SWORD, S.BOLT, S.GEM, S.SWORD, S.SHIELD],
	]
	for r in 3:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = RADII[r] - 0.05
		tm.outer_radius = RADII[r] + 0.05
		tm.rings = 96
		ring.mesh = tm
		var m := Sym.mat(TEAL, 0.7)
		ring.material_override = m
		ring.position.y = 0.05
		ring.name = "Ring%d" % r
		add_child(ring)
		_ring_mats.append(m)
		for back in [1.0, -1.0]:
			var seat := MeshInstance3D.new()
			var sm := TorusMesh.new()
			sm.inner_radius = 0.62
			sm.outer_radius = 0.74
			seat.mesh = sm
			seat.material_override = Sym.mat(GOLD if back > 0 else Color(0.5, 0.6, 0.9), 1.8 if back > 0 else 0.6)
			seat.position = Vector3(0, 0.09, RADII[r] * back)
			seat.name = "Seat%d_%d" % [r, int(back)]
			add_child(seat)
		var key := Label3D.new()
		key.text = ["J", "K", "L"][r]
		key.font_size = 72
		key.outline_size = 14
		key.pixel_size = 0.008
		key.modulate = GOLD
		key.position = Vector3(1.1, 0.12, RADII[r])
		key.rotation_degrees.x = -75
		key.name = "Key%d" % r
		add_child(key)
	var line := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.1, 0.04, 16.5)
	line.mesh = lb
	line.material_override = Sym.mat(GOLD, 1.5)
	line.position = Vector3(0, 0.06, 0.0)
	add_child(line)
	_build_objects()
	# 敵の鎧。1 か所だけすき間があり、ゆっくり回る
	shell = Node3D.new()
	add_child(shell)
	for i in 5:
		var a := TAU * (i + 1) / 6.0
		var plate := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(1.75, 0.9, 0.16)
		plate.mesh = pb
		plate.material_override = Sym.mat(Color(0.3, 0.2, 0.4), 0.15, 0.7, 0.4)
		plate.position = Vector3(sin(a) * 1.75, 0.9, cos(a) * 1.75)
		plate.rotation.y = a
		shell.add_child(plate)
	var core := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.28
	cm.height = 0.56
	core.mesh = cm
	core.material_override = Sym.mat(RED, 3.0)
	core.position = Vector3(0, 0.9, 1.15)
	shell.add_child(core)
	respawn()


func respawn() -> void:
	clear_enemies()
	add_enemy(Vector3.ZERO, 320 + kills * 80, 1.5, 9 + kills * 2)


func _build_objects() -> void:
	for r in 3:
		for n in nodes[r]:
			n.queue_free()
		nodes[r] = []
		for i in N:
			var n := Sym.make(strips[r][i], 0.95)
			add_child(n)
			nodes[r].append(n)
	_place()


func _place() -> void:
	for r in 3:
		var rad: float = RADII[r] * radius_mul
		for i in N:
			var a: float = PI * 0.5 + DIRS[r] * (float(i) - pos[r]) * TAU / N
			(nodes[r][i] as Node3D).position = Vector3(cos(a) * rad, 1.15, sin(a) * rad)
		var ring: MeshInstance3D = get_node("Ring%d" % r)
		ring.scale = Vector3(radius_mul, 1, radius_mul)
		get_node("Seat%d_1" % r).position.z = rad
		get_node("Seat%d_-1" % r).position.z = -rad
		get_node("Key%d" % r).position.z = rad


func front(r: int) -> int:
	return posmod(int(round(pos[r])), N)


func back(r: int) -> int:
	return posmod(front(r) + N / 2, N)


func debug_text() -> String:
	return debug_help() + "\n\n内部の権利: %s" % ("７（そろえられる）" if flag7 else "なし（７はそろわない）")


func on_rush_changed() -> void:
	var S := Sym
	if rush_rank >= 0:
		# RUSH: 3 つの輪が歯車のようにかみ合い、同じ並びで一緒に回る。1 回押せば 3 つとも止まる
		var rs := [S.SWORD, S.BOLT, S.SWORD, S.SEVEN, S.BOLT, S.SWORD, S.SWORD, S.BOLT, S.SEVEN, S.SWORD, S.BOLT, S.SWORD]
		strips = [rs, rs, rs]
	else:
		setup_strips_normal()
	pos = [0.0, 0.0, 0.0]
	_build_objects()
	var tw := create_tween()
	tw.tween_property(self, "radius_mul", 0.82 if rush_rank >= 0 else 1.0, 0.5).set_trans(Tween.TRANS_BACK)
	for m in _ring_mats:
		m.emission = [TEAL, GOLD, Color(0.7, 0.85, 1.0)][rush_rank + 1]
		m.albedo_color = m.emission
		m.emission_energy_multiplier = 0.7 if rush_rank < 0 else 2.0
	shell.visible = rush_rank < 0
	state = IDLE
	stopped = [true, true, true]


func setup_strips_normal() -> void:
	var S := Sym
	strips = [
		[S.SWORD, S.SHIELD, S.BOLT, S.SWORD, S.GEM, S.SEVEN, S.SWORD, S.HEART, S.BOLT, S.SHIELD, S.SWORD, S.BOLT],
		[S.BOLT, S.SWORD, S.SHIELD, S.SEVEN, S.SWORD, S.BOLT, S.HEART, S.SWORD, S.GEM, S.BOLT, S.SHIELD, S.SWORD],
		[S.SWORD, S.BOLT, S.HEART, S.SWORD, S.SHIELD, S.BOLT, S.SEVEN, S.SWORD, S.BOLT, S.GEM, S.SWORD, S.SHIELD],
	]


func dir(r: int) -> float:
	return 1.0 if rush_rank >= 0 else DIRS[r]


# ---- 回す・止める ----
func start_spin() -> void:
	if state != IDLE or busy:
		return
	state = SPIN
	spin_begin()
	sfx("core_press")
	if rush_rank < 0 and not flag7 and rng.randi() % JACKPOT_ODDS == 0:
		flag7 = true
		# 権利が付いた回転の一部で、回し始めに知らせる（先バレ）
		if rng.randf() < 0.5:
			sfx("sakibare")
			flash(Color(1, 0.2, 0.1), 0.4)
	for r in 3:
		stopped[r] = false
		target[r] = -1.0
		grade[r] = 0
	reach_kind = -1
	pull_all = false
	if rush_rank >= 0:
		var p := float(rng.randi() % N)
		pos = [p, p, p]
	_guide()


func _stop(r: int, force_kind := -1) -> void:
	if stopped[r] or target[r] >= 0.0 or state != SPIN:
		return
	var p: float = pos[r]
	var base := int(round(p))
	var d := absf(p - base)
	grade[r] = 2 if d <= 0.16 else (1 if d <= 0.34 else 0)
	var s := _slip(r, base, force_kind)
	target[r] = float(base + s)
	sfx("stop_crystal", [0.9, 1.0, 1.12][grade[r]], -4.0)
	if grade[r] == 2:
		perfects += 1


## 滑り（何コマ先で止めるか）。今のゲームと同じ考え方:
## 権利の無い 7 はそろえない／権利があれば 7 を引き込む／先に止めた物と同じ物を引き込む。
func _slip(r: int, base: int, force_kind: int) -> int:
	var kinds: Array = strips[r]
	if force_kind >= 0:
		for s in N:
			if kinds[posmod(base + s, N)] == force_kind:
				return s
	var others: Array = []
	for o in 3:
		if o != r and stopped[o]:
			others.append(strips[o][front(o)])
		elif o != r and target[o] >= 0.0:
			others.append(strips[o][posmod(int(target[o]), N)])
	var want := -1
	if others.size() == 2 and others[0] == others[1]:
		want = others[0]
	elif others.size() == 1:
		want = others[0]
	var reach_on_7: bool = others.size() == 2 and others[0] == Sym.SEVEN and others[1] == Sym.SEVEN
	var limit := N if pull_all else SLIP
	if flag7 and (want == Sym.SEVEN or others.is_empty() or pull_all):
		for s in limit + 1:
			if kinds[posmod(base + s, N)] == Sym.SEVEN:
				return s
	if want >= 0 and want != Sym.SEVEN:
		for s in 3:
			if kinds[posmod(base + s, N)] == want:
				return s
	for s in SLIP + 1:
		var k: int = kinds[posmod(base + s, N)]
		if k == Sym.SEVEN and reach_on_7 and not flag7:
			continue   # 権利が無いので、7 はすり抜ける
		return s
	return 0


func _guide() -> void:
	var seen: Array = []
	for r in 3:
		if stopped[r] and state == SPIN:
			seen.append(strips[r][front(r)])
	reach_kind = -1
	if seen.size() == 2 and seen[0] == seen[1]:
		reach_kind = seen[0]
	for r in 3:
		for i in N:
			var n: Node3D = nodes[r][i]
			var k: int = strips[r][i]
			if stopped[r]:
				Sym.dim(n, state == SPIN and i != front(r) and i != back(r))
				Sym.highlight(n, 1.0 if i == front(r) else 0.0)
			elif reach_kind >= 0:
				Sym.dim(n, k != reach_kind)
				Sym.highlight(n, 2.0 if k == reach_kind else 0.0, k == reach_kind)
			else:
				Sym.dim(n, false)
				Sym.highlight(n, 0.9 if k in seen else 0.0)
	if reach_kind >= 0:
		var hot := reach_kind == Sym.SEVEN
		set_mood("hot" if hot else "reach", 0.25)
		loop_sfx("rainbow_reach_loop")
		sfx("rainbow_reach")
		toast("リーチ！", RED if hot else GOLD, 0.8)
		# カメラが射線の高さまで下りて、敵を正面に見る
		cam_pos = Vector3(3.0, 4.2, 14.0)
		cam_look = Vector3(0, 1.0, 2.5)
		tempo = 0.55 if hot else 0.8
	else:
		set_mood(base_mood(), 0.3)
		loop_sfx("")
		cam_pos = HOME_CAM
		cam_look = HOME_LOOK
		tempo = 1.0


func tick(delta: float) -> void:
	shell_angle = wrapf(shell_angle + delta * 0.85, 0.0, TAU)
	shell.rotation.y = shell_angle
	if state == IDLE:
		_idle_t += delta
		if rush_rank >= 0 and not busy and _idle_t > 0.2:
			start_spin()
	else:
		_idle_t = 0.0
	if state == SPIN:
		if not _pending.is_empty():
			_pending[0][0] -= delta
			if _pending[0][0] <= 0.0:
				var pd: Array = _pending.pop_front()
				_stop(pd[1], pd[2])
		var all := true
		for r in 3:
			if stopped[r]:
				continue
			all = false
			if target[r] >= 0.0:
				if pos[r] >= target[r] - 0.001:
					pos[r] = target[r]
					stopped[r] = true
					shake(0.1)
					burst((nodes[r][front(r)] as Node3D).global_position, Sym.COLORS[strips[r][front(r)]], 10, 2.5)
					toast(["GOOD", "GREAT", "PERFECT"][grade[r]], [Color.WHITE, TEAL, GOLD][grade[r]], 0.4)
					_guide()
				else:
					pos[r] = minf(target[r], pos[r] + SPEED * 1.6 * delta)
			else:
				pos[r] += SPEED * delta
		if all:
			_resolve()
	_place()


func press(what: String) -> void:
	if busy:
		return
	if state == IDLE:
		if what == "start":
			start_spin()
		return
	if state != SPIN:
		return
	if rush_rank >= 0:
		for r in 3:
			_stop(r)
			target[r] = target[0]
		return
	match what:
		"a": _stop(0)
		"b": _stop(1)
		"c": _stop(2)
		_:
			for r in 3:
				if not stopped[r] and target[r] < 0.0:
					_stop(r)
					break


func gap_open() -> bool:
	# すき間は鎧の向き 0 のとき手前（射線）を向く
	return rush_rank < 0 and absf(wrapf(shell_angle, -PI, PI)) < 0.55


func _resolve() -> void:
	state = RESOLVE
	busy = true
	tempo = 1.0
	loop_sfx("")
	var f: Array = []
	var b: Array = []
	for r in 3:
		f.append(strips[r][front(r)])
		b.append(strips[r][back(r)])
	var f3: bool = f[0] == f[1] and f[1] == f[2]
	var b3: bool = b[0] == b[1] and b[1] == b[2]
	var back_counts: bool = b3 and rush_rank != 0
	var jackpot: bool = f3 and f[0] == Sym.SEVEN and rush_rank < 0
	var weak := gap_open()
	var gmul: int = (100 + 12 * (grade[0] + grade[1] + grade[2]))
	_guide_clear()
	if jackpot:
		flag7 = false
		set_mood("hot", 0.1)
		sfx("full_charge_short")
		banner("７  ７  ７", RED, 1.0, 1.6)
		cam_pos = Vector3(0, 2.4, 11.5)
		# 檻が敵を締め上げる
		create_tween().tween_property(self, "radius_mul", 0.6, 0.8).set_trans(Tween.TRANS_EXPO)
		await get_tree().create_timer(0.95).timeout
		hit(first_alive(), 60, RED, true)
		enter_rush(0)
		await get_tree().create_timer(1.2).timeout
	else:
		var e := first_alive()
		if f3:
			var mult := 300 * gmul / 100
			if back_counts:
				mult *= 2
				banner("挟み撃ち！  %s" % Sym.NAMES[f[0]], GOLD, 0.8)
				flash(GOLD, 0.3)
			else:
				banner("%s  三連！" % Sym.NAMES[f[0]], Sym.COLORS[f[0]], 0.6)
				flash(Sym.COLORS[f[0]], 0.2)
			if weak:
				mult *= 2
				toast("急所を貫通  ×2", RED, 0.9)
			sfx("formation_triple")
			await _fire(f[0], mult, 1.0)
			if back_counts:
				await _fire(b[0], mult, -1.0)
		elif back_counts:
			banner("背面  %s 三連" % Sym.NAMES[b[0]], Sym.COLORS[b[0]], 0.6)
			await _fire(b[0], 300 * gmul / 100, -1.0)
		elif f[0] == f[1] or f[1] == f[2] or f[0] == f[2]:
			var k: int = f[1] if (f[0] == f[1] or f[1] == f[2]) else f[0]
			toast("%s  二連" % Sym.NAMES[k], Sym.COLORS[k], 0.5)
			await _fire(k, 100 * gmul / 100 * (2 if weak else 1), 1.0)
		else:
			sfx("battle_slash", 1.2, -10.0)
			hit(e, 3, Color(0.8, 0.8, 0.8))
			await get_tree().create_timer(0.2).timeout
	set_mood(base_mood(), 0.3)
	cam_pos = HOME_CAM
	cam_look = HOME_LOOK
	spin_end()
	state = IDLE
	busy = false
	if rush_rank >= 0:
		if alive_enemies().is_empty():
			respawn()
		if not rush_roll():
			end_rush()
	else:
		turn_spins += 1
		if turn_spins >= 3 or alive_enemies().is_empty():
			turn_spins = 0
			await enemy_turn()
	_guide_clear()


func _guide_clear() -> void:
	for r in 3:
		for i in N:
			Sym.dim(nodes[r][i], false)
			Sym.highlight(nodes[r][i], 0.0)


## 線の上の 3 つが、外の輪から順に敵へ突き刺さる。
func _fire(kind: int, mult: int, side: float) -> void:
	var e := first_alive()
	var v: int = BASE[kind] * mult / 100
	if kind in [Sym.SWORD, Sym.BOLT, Sym.SEVEN]:
		for r in 3:
			var shot := Sym.make(kind, 1.2)
			add_child(shot)
			shot.global_position = Vector3(0, 1.15, RADII[r] * radius_mul * side)
			Sym.highlight(shot, 1.5)
			var to := Vector3(0, 1.5, 0.4 * side)
			var tw := fly(shot, to, 0.12 + 0.03 * r, 0.0)
			tw.tween_callback(func() -> void:
				burst(to, Sym.COLORS[kind], 14, 5.0)
				sfx("battle_thunder" if kind == Sym.BOLT else ("battle_slash_heavy" if mult >= 300 else "battle_slash"), 1.0 + 0.08 * r, -7.0)
				hit(e if e != null and e.alive else first_alive(), maxi(1, v / 3), Sym.COLORS[kind], mult >= 300)
				shot.queue_free())
			await get_tree().create_timer(0.09).timeout
		await get_tree().create_timer(0.25).timeout
	else:
		match kind:
			Sym.SHIELD:
				hero_gain_block(v)
				sfx("battle_block", 1.2, -8.0)
			Sym.HEART:
				hero_heal(v)
				sfx("battle_buff", 1.2, -8.0)
			Sym.GEM:
				hero_power(v)
				sfx("battle_buff", 0.9, -8.0)
		await get_tree().create_timer(0.3).timeout


# ---- デバッグ ----
func dbg_reach() -> void:
	if busy or rush_rank >= 0:
		return
	state = IDLE
	start_spin()
	_pending = [[0.5, 0, Sym.SWORD], [0.4, 1, Sym.SWORD]]


func dbg_jackpot() -> void:
	if busy or rush_rank >= 0:
		return
	state = IDLE
	flag7 = true
	start_spin()
	pull_all = true
	_pending = [[0.5, 0, Sym.SEVEN], [0.4, 1, Sym.SEVEN]]


# ---- 自動プレイ ----
func bot(delta: float) -> void:
	if busy:
		return
	if state == IDLE:
		if _idle_t > 0.3:
			start_spin()
			_bot_wait = 0.5
		return
	if state != SPIN or not _pending.is_empty():
		return
	_bot_wait -= delta
	if _bot_wait > 0.0:
		return
	for r in 3:
		if stopped[r] or target[r] >= 0.0:
			continue
		var want := Sym.SWORD
		for o in 3:
			if stopped[o]:
				want = strips[o][front(o)]
		if flag7 and want == Sym.SWORD and r == 0:
			want = Sym.SEVEN
		var p: float = pos[r]
		var nxt := posmod(int(round(p + 0.4)), N)
		if strips[r][nxt] == want and absf(p - round(p + 0.4)) < 0.3 + rng.randf() * 0.25:
			press(["a", "b", "c"][r])
			_bot_wait = 0.35 if reach_kind < 0 else 0.9
		return
