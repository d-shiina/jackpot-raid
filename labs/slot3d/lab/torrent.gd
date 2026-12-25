extends "res://lab/lab_base.gd"
## 試作 1「運命の奔流」
## リールを奥行きへほどいた形。物は奥（敵の側）から 3 本の道を流れてきて、
## 手前の「刻線」で 1 本につき 1 つ掴む。掴んだ物は、その道の先にいる敵へ飛ぶ。
## ・何が来るかが先に見える（リールの裏側が無い）
## ・1 回の波は流れ去るので、待ち続けることはできない
## ・大当たりの「７」は、抽選に当たった波にだけ流れてくる（当たりが奥から近づくのが見える）

const LANE_X := [-2.7, 0.0, 2.7]
const LINE_Z := 2.0
const SPAWN_Z := -15.0
const GAP := 3.0             # 物と物の間隔
const WAVE := 7              # 1 本の道を 1 回に流れる数
const WINDOW := 1.35         # 掴める距離
const PERFECT := 0.42
const GREAT := 0.9
const BASE := [8, 5, 5, 8, 4, 14]   # 剣 盾 雷 宝石(%) ハート ７
const JACKPOT_ODDS := 22

enum { IDLE, FLOW, RESOLVE }

var state := IDLE
var bags: Array = []                 # 道ごとの手持ち（ビルド）
var objs: Array = []                 # {node, kind, z, lane, alive}
var caught: Array = [null, null, null]
var grade: Array = [0, 0, 0]
var lane_done: Array = [false, false, false]
var flag7 := false                   # 大当たりの権利（掴みそこねたら次の波へ持ち越す）
var force_last := false              # デバッグ: 最後の 1 本は必ず掴める
var turn_spins := 0
var reach_kind := -1
var _lane_mats: Array = []
var _line_mat: StandardMaterial3D
var _bot_err: Array = [0.0, 0.0, 0.0]
var _idle_t := 0.0


func proto_title() -> String:
	return "試作 1  運命の奔流（奥から流れてくる物を、道ごとに掴む）"


func hint_text() -> String:
	return "SPACE: 波を呼ぶ ／ 近い物を掴む　　J・K・L: 左・中・右の道で掴む　　同じ物を 3 本で三連"


func setup() -> void:
	cam_pos = Vector3(0, 5.4, 9.6)
	cam_look = Vector3(0, 0.4, -5.0)
	cam_fov = 52.0
	hero.position = Vector3(-5.2, 0, 3.4)
	hero.rotation.y = -0.5
	for i in 3:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.05, 0.16, 0.16)
		m.emission_enabled = true
		m.emission = TEAL
		m.emission_energy_multiplier = 0.12
		var lane := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.0, 0.06, 24.0)
		lane.mesh = bm
		lane.material_override = m
		lane.position = Vector3(LANE_X[i], 0.0, -7.5)
		add_child(lane)
		_lane_mats.append(m)
		# 刻線の受け皿（ここで掴む）
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.78
		tm.outer_radius = 0.92
		ring.mesh = tm
		ring.material_override = Sym.mat(GOLD, 1.6, 0.6, 0.3)
		ring.position = Vector3(LANE_X[i], 0.08, LINE_Z)
		add_child(ring)
		var key := Label3D.new()
		key.text = ["J", "K", "L"][i]
		key.font_size = 80
		key.outline_size = 16
		key.pixel_size = 0.008
		key.modulate = GOLD
		key.position = Vector3(LANE_X[i], 0.5, LINE_Z + 1.5)
		key.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(key)
	var bar := MeshInstance3D.new()
	var b2 := BoxMesh.new()
	b2.size = Vector3(8.6, 0.05, 0.12)
	bar.mesh = b2
	_line_mat = Sym.mat(GOLD, 2.0)
	bar.material_override = _line_mat
	bar.position = Vector3(0, 0.07, LINE_Z)
	add_child(bar)
	# 奥の門（運命が流れ出してくるところ）
	var gate := MeshInstance3D.new()
	var gm := TorusMesh.new()
	gm.inner_radius = 6.2
	gm.outer_radius = 6.7
	gate.mesh = gm
	gate.material_override = Sym.mat(TEAL, 1.2)
	gate.rotation_degrees.x = 90
	gate.position = Vector3(0, 2.0, -21.0)
	add_child(gate)
	var S := Sym
	bags = [
		[S.SWORD, S.SWORD, S.SWORD, S.SWORD, S.SWORD, S.SHIELD, S.SHIELD, S.SHIELD, S.BOLT, S.BOLT, S.BOLT, S.HEART, S.HEART, S.GEM],
		[S.SWORD, S.SWORD, S.SWORD, S.SWORD, S.SHIELD, S.SHIELD, S.SHIELD, S.BOLT, S.BOLT, S.BOLT, S.BOLT, S.HEART, S.GEM, S.GEM],
		[S.SWORD, S.SWORD, S.SWORD, S.SWORD, S.SWORD, S.SHIELD, S.SHIELD, S.BOLT, S.BOLT, S.BOLT, S.HEART, S.HEART, S.GEM, S.GEM],
	]
	respawn()


func respawn() -> void:
	clear_enemies()
	for i in 3:
		add_enemy(Vector3(LANE_X[i], 0, -18.0), 70 + kills * 6, 1.0, 5 + kills / 3)


func debug_text() -> String:
	return debug_help() + "\n\n大当たりの権利: %s" % ("あり（７が流れてくる）" if flag7 else "なし")


func on_rush_changed() -> void:
	for m in _lane_mats:
		m.emission = [TEAL, GOLD, Color(0.7, 0.85, 1.0)][rush_rank + 1]
		m.emission_energy_multiplier = 0.12 if rush_rank < 0 else 0.6


# ---- 波 ----
func speed() -> float:
	return [15.0, 19.0, 17.0][rush_rank + 1]


func start_wave(pre := -1, pre_count := 0) -> void:
	if state != IDLE or busy:
		return
	_clear()
	state = FLOW
	spin_begin()
	sfx("core_press")
	if rush_rank < 0 and pre < 0 and not flag7 and rng.randi() % JACKPOT_ODDS == 0:
		flag7 = true
	var seven_wave := flag7 and rush_rank < 0 and pre != Sym.SEVEN and pre < 0
	var shared: Array = []
	for lane in 3:
		var kinds: Array = []
		if rush_rank >= 0:
			for i in WAVE:
				kinds.append([Sym.SWORD, Sym.BOLT, Sym.SWORD, Sym.SEVEN, Sym.BOLT, Sym.SWORD][rng.randi() % 6])
			if rush_rank == 1:
				if lane == 0:
					shared = kinds
				kinds = shared
		else:
			var bag: Array = bags[lane].duplicate()
			for i in WAVE:
				kinds.append(bag.pop_at(rng.randi() % bag.size()))
		if seven_wave:
			kinds[2 + rng.randi() % (WAVE - 3)] = Sym.SEVEN
		if pre >= 0 and lane >= pre_count:
			# デバッグ: 残りの道の後ろのほうに、そろう物を置く
			for i in WAVE:
				if kinds[i] == pre:
					kinds[i] = Sym.SHIELD if pre != Sym.SHIELD else Sym.HEART
			kinds[WAVE - 2] = pre
		var stagger := 0.0 if rush_rank == 1 else lane * 1.0
		for i in WAVE:
			var n := Sym.make(kinds[i], 1.25)
			add_child(n)
			var o := {"node": n, "kind": kinds[i], "z": SPAWN_Z - stagger - i * GAP, "lane": lane, "alive": true}
			n.position = Vector3(LANE_X[lane], 1.05, o.z)
			n.visible = false
			objs.append(o)
	if pre >= 0:
		for lane in pre_count:
			var n := Sym.make(pre, 1.25)
			add_child(n)
			n.position = Vector3(LANE_X[lane], 1.05, LINE_Z)
			caught[lane] = {"node": n, "kind": pre, "z": LINE_Z, "lane": lane, "alive": false}
			grade[lane] = 1
			lane_done[lane] = true
			for o in objs:
				if o.lane == lane:
					o.alive = false
					o.node.queue_free()
		objs = objs.filter(func(o: Dictionary) -> bool: return o.lane >= pre_count)
	if seven_wave:
		sfx("sakibare")
		toast("奥から「７」が流れてくる…！", RED, 1.3)
		flash(Color(1, 0.1, 0.05), 0.5)
		shake(0.4)
	_guide()


func _clear() -> void:
	for o in objs:
		if is_instance_valid(o.node):
			o.node.queue_free()
	objs.clear()
	for c in caught:
		if c != null and is_instance_valid(c.node):
			c.node.queue_free()
	caught = [null, null, null]
	grade = [0, 0, 0]
	lane_done = [false, false, false]
	reach_kind = -1
	force_last = false


func _open(lane: int) -> Array:
	return objs.filter(func(o: Dictionary) -> bool: return o.alive and o.lane == lane)


## 「いま何を狙えばよいか」を光で示す。
## 掴んだ物があればそれと同じ種類、まだ無ければ 3 本すべてに流れてくる種類。
func _guide() -> void:
	var want: Array = []
	for c in caught:
		if c != null and not c.kind in want:
			want.append(c.kind)
	if want.is_empty():
		for k in 6:
			var ok := true
			for lane in 3:
				if not _open(lane).any(func(o: Dictionary) -> bool: return o.kind == k):
					ok = false
			if ok:
				want.append(k)
	# リーチ: 2 本が同じで、残りの道にもそれが流れてくる
	reach_kind = -1
	var done_kinds: Array = []
	for c in caught:
		if c != null:
			done_kinds.append(c.kind)
	if rush_rank < 0 and done_kinds.size() == 2 and done_kinds[0] == done_kinds[1]:
		for lane in 3:
			if not lane_done[lane] and _open(lane).any(func(o: Dictionary) -> bool: return o.kind == done_kinds[0]):
				reach_kind = done_kinds[0]
	for o in objs:
		if o.alive:
			if reach_kind >= 0:
				Sym.highlight(o.node, 2.0 if o.kind == reach_kind else 0.0, o.kind == reach_kind)
				Sym.dim(o.node, o.kind != reach_kind)
			else:
				Sym.highlight(o.node, 0.9 if o.kind in want else 0.0)
	if reach_kind >= 0:
		set_mood("hot" if reach_kind == Sym.SEVEN else "reach", 0.25)
		loop_sfx("rainbow_reach_loop")
		toast("リーチ！", RED if reach_kind == Sym.SEVEN else GOLD, 0.8)
		sfx("rainbow_reach")
	else:
		set_mood(base_mood(), 0.3)
		loop_sfx("")


func tick(delta: float) -> void:
	_line_mat.emission_energy_multiplier = 1.6 + 0.6 * sin(_t * 6.0)
	if state == IDLE:
		_idle_t += delta
		if rush_rank >= 0 and not busy and _idle_t > 0.15:
			start_wave()
		return
	_idle_t = 0.0
	if state != FLOW:
		return
	var v := speed()
	var near_reach := false
	for o in objs:
		if not o.alive:
			continue
		o.z += v * delta
		var n: Node3D = o.node
		n.visible = o.z > SPAWN_Z - 0.5
		n.position.z = o.z
		n.position.y = 1.05 + 0.08 * sin(_t * 3.0 + o.z)
		if n.visible and o.z < SPAWN_Z + 2.0:
			var s := clampf((o.z - SPAWN_Z + 0.5) / 2.5, 0.05, 1.0)
			n.scale = Vector3.ONE * 1.25 * s
		if reach_kind >= 0 and o.kind == reach_kind and not lane_done[o.lane] and o.z > LINE_Z - 7.0:
			near_reach = true
		if o.z > LINE_Z + WINDOW:
			if force_last and o.kind == reach_kind:
				_catch(o.lane, o, 0.6)
				return
			o.alive = false
			var tw := create_tween()
			tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.15)
			tw.tween_callback(n.queue_free)
	# リーチの物が近づいたら、時間がゆっくりになってカメラが刻線へ寄る
	tempo = 0.45 if near_reach else 1.0
	if near_reach:
		for lane in 3:
			if not lane_done[lane]:
				cam_pos = Vector3(LANE_X[lane] * 0.75, 2.5, LINE_Z + 5.2)
				cam_look = Vector3(LANE_X[lane] * 0.9, 0.9, LINE_Z - 4.0)
	else:
		cam_pos = Vector3(0, 5.4, 9.6)
		cam_look = Vector3(0, 0.4, -5.0)
	for lane in 3:
		if not lane_done[lane] and _open(lane).is_empty():
			lane_done[lane] = true
			sfx("mark_select", 0.6, -8.0)
			_guide()
	if lane_done[0] and lane_done[1] and lane_done[2]:
		_resolve()


func press(what: String) -> void:
	if busy:
		return
	if state == IDLE:
		if what == "start":
			start_wave()
		return
	if state != FLOW:
		return
	var lanes: Array = []
	match what:
		"a": lanes = [0]
		"b": lanes = [1]
		"c": lanes = [2]
		_: lanes = [0, 1, 2]
	if rush_rank == 1:
		lanes = [0, 1, 2]
	var best: Dictionary = {}
	var best_d := 999.0
	for lane in lanes:
		if lane_done[lane]:
			continue
		for o in _open(lane):
			var d := absf(o.z - LINE_Z)
			# 狙い目（リーチ・光っている物）は少し遠くても手に吸い付く
			if reach_kind >= 0 and o.kind == reach_kind:
				d -= 0.5
			if d < best_d:
				best_d = d
				best = o
	if best.is_empty() or absf(best.z - LINE_Z) > WINDOW + (0.5 if best.kind == reach_kind else 0.0):
		sfx("mark_select", 1.4, -12.0)
		return
	if rush_rank == 1:
		var z: float = best.z
		for lane in 3:
			for o in _open(lane):
				if absf(o.z - z) < 0.01:
					_catch(lane, o, absf(z - LINE_Z), lane == 0)
		return
	_catch(best.lane, best, absf(best.z - LINE_Z))


func _catch(lane: int, o: Dictionary, dist: float, loud := true) -> void:
	if lane_done[lane]:
		return
	o.alive = false
	caught[lane] = o
	lane_done[lane] = true
	grade[lane] = 2 if dist <= PERFECT else (1 if dist <= GREAT else 0)
	var n: Node3D = o.node
	Sym.dim(n, false)
	Sym.highlight(n, 1.0)
	n.scale = Vector3.ONE * 1.7
	var tw := create_tween().set_parallel()
	tw.tween_property(n, "position", Vector3(LANE_X[lane], 1.2, LINE_Z), 0.07)
	tw.tween_property(n, "scale", Vector3.ONE * 1.35, 0.14)
	for other in _open(lane):
		other.alive = false
		var t2 := create_tween()
		t2.tween_property(other.node, "scale", Vector3.ONE * 0.01, 0.18)
		t2.tween_callback(other.node.queue_free)
	if loud:
		sfx("stop_crystal", [0.9, 1.0, 1.12][grade[lane]])
		burst(Vector3(LANE_X[lane], 1.0, LINE_Z), Sym.COLORS[o.kind], 10 + 10 * grade[lane], 3.0)
		shake(0.08 + 0.06 * grade[lane])
		if grade[lane] == 2:
			perfects += 1
			sfx("resonance_tick", 1.3, -6.0)
		toast(["GOOD", "GREAT", "PERFECT"][grade[lane]], [Color.WHITE, TEAL, GOLD][grade[lane]], 0.45)
	_guide()
	if lane_done[0] and lane_done[1] and lane_done[2]:
		_resolve()


func _resolve() -> void:
	if state != FLOW:
		return
	state = RESOLVE
	busy = true
	tempo = 1.0
	loop_sfx("")
	cam_pos = Vector3(0, 5.4, 9.6)
	cam_look = Vector3(0, 0.4, -5.0)
	var count := [0, 0, 0, 0, 0, 0]
	for c in caught:
		if c != null:
			count[c.kind] += 1
	var triple := -1
	var pair := -1
	for k in 6:
		if count[k] == 3:
			triple = k
		elif count[k] == 2:
			pair = k
	var jackpot := triple == Sym.SEVEN and rush_rank < 0
	if triple >= 0:
		await get_tree().create_timer(0.12).timeout
		if jackpot:
			flag7 = false
			set_mood("hot", 0.1)
			sfx("full_charge_short")
			banner("７  ７  ７", RED, 1.0, 1.6)
			cam_pos = Vector3(0, 2.2, 8.0)
			await get_tree().create_timer(0.9).timeout
		else:
			banner("%s  三連！" % Sym.NAMES[triple], Sym.COLORS[triple], 0.7)
			sfx("formation_triple")
			flash(Sym.COLORS[triple], 0.25)
	elif pair >= 0:
		toast("%s  二連" % Sym.NAMES[pair], Sym.COLORS[pair], 0.6)
	for lane in 3:
		var c: Variant = caught[lane]
		if c == null:
			continue
		var mult := 100
		if count[c.kind] == 3:
			mult = 300
		elif count[c.kind] == 2:
			mult = 150
		mult = mult * [100, 125, 150][grade[lane]] / 100
		_launch(lane, c, mult)
		await get_tree().create_timer(0.07).timeout
	await get_tree().create_timer(0.38).timeout
	caught = [null, null, null]
	if jackpot:
		for e in alive_enemies():
			hit(e, 40, RED, true)
		enter_rush(0)
		await get_tree().create_timer(1.2).timeout
	set_mood(base_mood(), 0.3)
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


## 掴んだ物を、その道の敵へ飛ばして効果を出す。
func _launch(lane: int, c: Dictionary, mult: int) -> void:
	var n: Node3D = c.node
	var k: int = c.kind
	var v: int = BASE[k] * mult / 100
	var target: Enemy = enemies[lane] if lane < enemies.size() and enemies[lane].alive else first_alive()
	if k in [Sym.SWORD, Sym.SEVEN, Sym.BOLT] and target != null:
		var to := target.node.global_position + Vector3(0, 1.4, 0)
		var tw := fly(n, to, 0.22, 0.6)
		tw.tween_callback(func() -> void:
			burst(to, Sym.COLORS[k], 18, 5.0)
			if k == Sym.BOLT:
				sfx("battle_thunder", 1.0, -8.0)
				for e in alive_enemies():
					hit(e, v, Sym.COLORS[k])
			else:
				sfx("battle_slash_heavy" if mult >= 300 else "battle_slash", 1.0, -6.0)
				hit(target, v, Sym.COLORS[k], mult >= 300)
			n.queue_free())
	else:
		var tw := fly(n, hero.global_position + Vector3(0, 1.2, 0), 0.2, 0.8)
		tw.tween_callback(func() -> void:
			match k:
				Sym.SHIELD:
					hero_gain_block(v)
					sfx("battle_block", 1.2, -8.0)
				Sym.HEART:
					hero_heal(v)
					sfx("battle_buff", 1.2, -8.0)
				Sym.GEM:
					hero_power(v)
					sfx("battle_buff", 0.9, -8.0)
				_:
					pass
			n.queue_free())


# ---- デバッグ ----
func dbg_reach() -> void:
	if busy or rush_rank >= 0:
		return
	state = IDLE
	start_wave(Sym.SWORD, 2)


func dbg_jackpot() -> void:
	if busy or rush_rank >= 0:
		return
	state = IDLE
	start_wave(Sym.SEVEN, 2)
	force_last = true


# ---- 自動プレイ（録画とテンポの確認用） ----
func bot(_delta: float) -> void:
	if busy:
		return
	if state == IDLE:
		if _idle_t > 0.35:
			start_wave()
			for i in 3:
				_bot_err[i] = rng.randf_range(-0.55, 0.55)
		return
	if state != FLOW:
		return
	var goal := -1
	for c in caught:
		if c != null:
			goal = c.kind
	for lane in 3:
		if lane_done[lane]:
			continue
		var open := _open(lane)
		var pick: Dictionary = {}
		for o in open:
			if goal >= 0 and o.kind == goal:
				pick = o
				break
		if pick.is_empty():
			for o in open:
				if o.kind == Sym.SEVEN or (goal < 0 and o.kind in [Sym.SWORD, Sym.BOLT]):
					pick = o
					break
		if pick.is_empty() and not open.is_empty():
			pick = open[open.size() - 1]
		if not pick.is_empty() and pick.z >= LINE_Z + _bot_err[lane] and absf(pick.z - LINE_Z) <= WINDOW:
			press(["a", "b", "c"][lane])
			return
