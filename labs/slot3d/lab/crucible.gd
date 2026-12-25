extends "res://lab/lab_base.gd"
## 試作 3「運命の坩堝（るつぼ）」
## 手持ちの物（ビルド）が全部、1 つの大きな輪になって目の前を回っている。
## 手前の「注ぎ口」を通る瞬間に 3 つ掴むと、坩堝の中で融合して 1 つの武器になり、敵を撃つ。
## ・役は「線にそろえる」ではなく「何と何を混ぜたか」
## ・ハズレの回転が無い（混ぜ方で強さが変わる）
## ・掴んだ物は輪から無くなる。1 ターン（3 回の融合）の間は補充されないので、
##   先に良い物を使い切ると後が苦しい（山札のような読み合い）
## ・大当たりの「７」は、抽選に当たったターンだけ輪に降ってくる

const R := 5.0
const SLOTS := 18
const BASE := [8, 5, 7, 8, 4, 14]
const SEVEN_ODDS := 6        # ターンの始めに 7 が降る確率 1/6
const TRIPLE_NAME := ["極・大剣", "極・城壁", "極・雷霆", "極・大宝珠", "極・生命の泉", "７"]
const RIDER_NAME := ["鋭い", "堅い", "雷をまとう", "輝く", "癒やしの", "運命の"]
const HOME_CAM := Vector3(0, 9.0, 13.5)
const HOME_LOOK := Vector3(0, 0.4, 0.6)

var pool: Array = []                 # ビルド（種類の並び）
var objs: Array = []                 # {node, kind, slot, alive, blessed}
var phase := 0.0
var held: Array = []                 # 坩堝に入れた物
var grades: Array = []
var fuses := 0                       # このターンに融合した回数
var reach_kinds: Array = []
var force_last := false
var rush_hits := 0
var _bowl_mat: StandardMaterial3D
var _bot_err := 0.0
var _bot_wait := 0.0


func proto_title() -> String:
	return "試作 3  運命の坩堝（回る手持ちから 3 つ掴んで、融合させて撃つ）"


func hint_text() -> String:
	return "SPACE か J・K・L: 手前の注ぎ口を通る物を掴む　　3 つで融合　　７ は何にでもなる"


func setup() -> void:
	cam_pos = HOME_CAM
	cam_look = HOME_LOOK
	cam_fov = 50.0
	hero.position = Vector3(-4.6, 0, 6.4)
	hero.rotation.y = 0.4
	var S := Sym
	pool = [S.SWORD, S.SWORD, S.SWORD, S.SWORD, S.SWORD, S.SWORD, S.BOLT, S.BOLT, S.BOLT, S.BOLT,
		S.SHIELD, S.SHIELD, S.SHIELD, S.GEM, S.GEM, S.GEM, S.HEART, S.HEART]
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = R - 0.05
	tm.outer_radius = R + 0.05
	tm.rings = 96
	ring.mesh = tm
	ring.material_override = Sym.mat(TEAL, 0.7)
	ring.position.y = 0.05
	add_child(ring)
	var gate := MeshInstance3D.new()
	var gm := TorusMesh.new()
	gm.inner_radius = 0.72
	gm.outer_radius = 0.86
	gate.mesh = gm
	gate.material_override = Sym.mat(GOLD, 2.0)
	gate.position = Vector3(0, 0.1, R)
	add_child(gate)
	for x in [-0.95, 0.95]:
		var post := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.12, 2.3, 0.12)
		post.mesh = pb
		post.material_override = Sym.mat(GOLD, 1.2)
		post.position = Vector3(x, 1.15, R)
		add_child(post)
	var bowl := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.7
	cm.bottom_radius = 1.0
	cm.height = 1.0
	bowl.mesh = cm
	bowl.material_override = Sym.mat(Color(0.35, 0.25, 0.12), 0.05, 0.8, 0.35)
	bowl.position.y = 0.5
	add_child(bowl)
	var melt := MeshInstance3D.new()
	var mm := CylinderMesh.new()
	mm.top_radius = 1.55
	mm.bottom_radius = 1.55
	mm.height = 0.05
	melt.mesh = mm
	_bowl_mat = Sym.mat(TEAL, 1.5)
	melt.material_override = _bowl_mat
	melt.position.y = 1.0
	add_child(melt)
	respawn()
	refill()


func respawn() -> void:
	clear_enemies()
	add_enemy(Vector3(0, 0, -9.5), 300 + kills * 80, 1.5, 10 + kills * 2)


func debug_text() -> String:
	var left := objs.filter(func(o: Dictionary) -> bool: return o.alive).size()
	return debug_help() + "\n\n輪の残り %d 個   このターンの融合 %d / 3" % [left, fuses]


func speed() -> float:
	return [6.0, 8.5, 8.5][rush_rank + 1]


# ---- 輪 ----
func refill(sevens := -1) -> void:
	for o in objs:
		if is_instance_valid(o.node):
			o.node.queue_free()
	objs.clear()
	var kinds: Array = pool.duplicate()
	if rush_rank >= 0:
		kinds.clear()
		for i in SLOTS:
			kinds.append([Sym.SWORD, Sym.BOLT, Sym.SWORD, Sym.SEVEN, Sym.SWORD, Sym.BOLT][i % 6])
	# 並びは毎ターン混ぜ直す（Fisher–Yates）
	for i in range(kinds.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: int = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = t
	var fall := sevens
	if fall < 0:
		fall = 3 if (rush_rank < 0 and rng.randi() % SEVEN_ODDS == 0) else 0
	if fall > 0 and rush_rank < 0:
		for i in fall:
			kinds[(2 + i * 6) % kinds.size()] = Sym.SEVEN
		sfx("sakibare")
		toast("輪に「７」が降ってきた…！", RED, 1.4)
		flash(Color(1, 0.1, 0.05), 0.5)
		shake(0.4)
	var bless := rng.randi() % kinds.size()
	for i in kinds.size():
		var n := Sym.make(kinds[i], 1.15)
		add_child(n)
		var o := {"node": n, "kind": kinds[i], "slot": float(i) * SLOTS / kinds.size(), "alive": true,
			"blessed": rush_rank < 0 and i == bless and kinds[i] != Sym.SEVEN}
		objs.append(o)
		n.scale = Vector3.ONE * 0.01
		create_tween().tween_property(n, "scale", Vector3.ONE * 1.15, 0.3).set_delay(0.02 * i)
	fuses = 0
	force_last = false
	_place()
	_guide()


func _dist(o: Dictionary) -> float:
	return wrapf(o.slot - phase, -SLOTS * 0.5, SLOTS * 0.5)


func _place() -> void:
	for o in objs:
		if not o.alive:
			continue
		var a: float = PI * 0.5 - _dist(o) * TAU / SLOTS
		(o.node as Node3D).position = Vector3(cos(a) * R, 1.2 + 0.07 * sin(_t * 3.0 + o.slot), sin(a) * R)


func _guide() -> void:
	var want: Array = []
	for h in held:
		if h.kind != Sym.SEVEN and not h.kind in want:
			want.append(h.kind)
	reach_kinds = []
	if held.size() == 2:
		var a: int = held[0].kind
		var b: int = held[1].kind
		if a == b or a == Sym.SEVEN or b == Sym.SEVEN:
			var k := b if a == Sym.SEVEN else a
			for o in objs:
				if o.alive and (o.kind == k or o.kind == Sym.SEVEN) and not o.kind in reach_kinds:
					reach_kinds.append(o.kind)
	for o in objs:
		if not o.alive:
			continue
		if not reach_kinds.is_empty():
			Sym.dim(o.node, not o.kind in reach_kinds)
			Sym.highlight(o.node, 2.0 if o.kind in reach_kinds else 0.0, o.kind in reach_kinds)
		else:
			Sym.dim(o.node, false)
			if o.blessed:
				Sym.highlight(o.node, 1.6, true)
			else:
				Sym.highlight(o.node, 0.9 if (o.kind in want or o.kind == Sym.SEVEN) else 0.0)
	if not reach_kinds.is_empty() and rush_rank < 0:
		var hot: bool = held[0].kind == Sym.SEVEN and held[1].kind == Sym.SEVEN
		set_mood("hot" if hot else "reach", 0.25)
		loop_sfx("rainbow_reach_loop")
		sfx("rainbow_reach")
		toast("リーチ！", RED if hot else GOLD, 0.8)
	else:
		set_mood(base_mood(), 0.3)
		loop_sfx("")


func tick(delta: float) -> void:
	_bowl_mat.emission_energy_multiplier = 1.2 + 0.5 * sin(_t * 4.0) + held.size() * 0.8
	if busy:
		_place()
		return
	phase = wrapf(phase + speed() * delta, 0.0, float(SLOTS))
	_place()
	# リーチの物が注ぎ口へ近づくと、時間がゆっくりになってカメラが下りる
	var near := false
	if not reach_kinds.is_empty() and rush_rank < 0:
		for o in objs:
			if o.alive and o.kind in reach_kinds:
				var d := _dist(o)
				if d > -0.4 and d < 2.6:
					near = true
				if force_last and d < -0.05 and d > -0.5:
					_take(o, 0.1)
					return
	tempo = 0.5 if near else 1.0
	if near:
		cam_pos = Vector3(0, 3.0, 11.6)
		cam_look = Vector3(0, 1.3, 3.0)
	else:
		cam_pos = HOME_CAM
		cam_look = HOME_LOOK


func press(_what: String) -> void:
	if busy or held.size() >= 3:
		return
	var best: Dictionary = {}
	var best_d := 99.0
	for o in objs:
		if not o.alive:
			continue
		var d := absf(_dist(o))
		if o.kind in reach_kinds:
			d -= 0.25
		if d < best_d:
			best_d = d
			best = o
	if best.is_empty() or absf(_dist(best)) > 0.62 + (0.25 if best.kind in reach_kinds else 0.0):
		sfx("mark_select", 1.4, -12.0)
		return
	_take(best, absf(_dist(best)))


func _take(o: Dictionary, dist: float) -> void:
	o.alive = false
	var g := 2 if dist <= 0.16 else (1 if dist <= 0.36 else 0)
	var n: Node3D = o.node
	Sym.dim(n, false)
	Sym.highlight(n, 1.0, o.blessed)
	sfx("stop_crystal", [0.9, 1.0, 1.12][g])
	if g == 2:
		perfects += 1
		sfx("resonance_tick", 1.3, -6.0)
	toast(["GOOD", "GREAT", "PERFECT"][g], [Color.WHITE, TEAL, GOLD][g], 0.4)
	burst(Vector3(0, 1.2, R), Sym.COLORS[o.kind], 10 + 8 * g, 3.0)
	shake(0.08 + 0.05 * g)
	if rush_rank >= 0:
		_rush_shot(o, g)
		return
	if held.is_empty():
		spin_begin()
	held.append(o)
	grades.append(g)
	var seat := Vector3([-0.75, 0.0, 0.75][held.size() - 1], 2.1, 0.3)
	fly(n, seat, 0.16, 1.0)
	_guide()
	if held.size() == 3:
		_fuse()


## 3 つを混ぜて 1 つの武器にする。
func _fuse() -> void:
	busy = true
	tempo = 1.0
	loop_sfx("")
	cam_pos = HOME_CAM
	cam_look = HOME_LOOK
	var kinds: Array = []
	var sevens := 0
	var blessed := false
	for h in held:
		blessed = blessed or h.blessed
		if h.kind == Sym.SEVEN:
			sevens += 1
		else:
			kinds.append(h.kind)
	var gmul: int = 100 + 12 * (grades[0] + grades[1] + grades[2])
	if blessed:
		gmul = gmul * 150 / 100
	await get_tree().create_timer(0.2).timeout
	# 3 つが渦を巻いて中央でぶつかる
	for h in held:
		fly(h.node, Vector3(0, 2.3, 0), 0.2, 0.0)
	sfx("full_charge_short", 1.6, -8.0)
	await get_tree().create_timer(0.22).timeout
	for h in held:
		h.node.queue_free()
	flash(Color(1, 1, 1), 0.15)
	burst(Vector3(0, 2.3, 0), GOLD, 30, 5.0)
	var parts: Array = []     # [種類, 倍率%]
	var title := ""
	var main := Sym.SEVEN
	var jackpot := sevens == 3
	if jackpot:
		title = "７  ７  ７"
	else:
		kinds.sort()
		var all_same: bool = kinds.count(kinds[0]) == kinds.size()
		if all_same:
			main = kinds[0]
			parts = [[main, 400]]
			title = TRIPLE_NAME[main]
		elif kinds.size() == 3 and (kinds[0] == kinds[1] or kinds[1] == kinds[2]):
			main = kinds[1]
			var rider: int = kinds[2] if kinds[0] == kinds[1] else kinds[0]
			parts = [[main, 200], [rider, 100]]
			title = "%s%s" % [RIDER_NAME[rider], Sym.NAMES[main]]
		elif kinds.size() == 2:
			# 7 が 1 つ: 強いほうの二連に化ける
			main = kinds[0]
			parts = [[kinds[0], 200], [kinds[1], 100]]
			title = "%s%s" % [RIDER_NAME[kinds[1]], Sym.NAMES[kinds[0]]]
		else:
			main = kinds[0]
			parts = [[kinds[0], 100], [kinds[1], 100], [kinds[2], 100]]
			title = "混成の一撃"
	var weapon := Sym.make(main, 2.6)
	add_child(weapon)
	weapon.global_position = Vector3(0, 2.4, 0)
	Sym.highlight(weapon, 2.0, true)
	weapon.scale = Vector3.ONE * 0.2
	create_tween().tween_property(weapon, "scale", Vector3.ONE * 2.6, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if jackpot:
		set_mood("hot", 0.1)
		banner(title, RED, 1.0, 1.6)
		sfx("full_charge_short")
		cam_pos = Vector3(0, 3.0, 9.0)
		await get_tree().create_timer(0.95).timeout
	else:
		var big: bool = parts[0][1] >= 400
		banner(title + ("  ＋祝福" if blessed else ""), Sym.COLORS[main], 0.7, 1.0 if big else 0.75)
		if big:
			sfx("formation_triple")
			flash(Sym.COLORS[main], 0.25)
		await get_tree().create_timer(0.3 if big else 0.2).timeout
	var e := first_alive()
	var attack := jackpot
	for p in parts:
		if p[0] in [Sym.SWORD, Sym.BOLT, Sym.SEVEN]:
			attack = true
	var to := (e.node.global_position + Vector3(0, 1.8, 0)) if (attack and e != null) else hero.global_position + Vector3(0, 1.2, 0)
	var tw := fly(weapon, to, 0.2, 0.5)
	await tw.finished
	weapon.queue_free()
	burst(to, Sym.COLORS[main], 26, 6.0)
	if jackpot:
		hit(e, 60, RED, true)
		sfx("battle_smash")
	for p in parts:
		var k: int = p[0]
		var v: int = BASE[k] * p[1] / 100 * gmul / 100
		match k:
			Sym.SWORD, Sym.SEVEN:
				hit(first_alive(), v, Sym.COLORS[k], p[1] >= 400)
				sfx("battle_slash_heavy" if p[1] >= 400 else "battle_slash", 1.0, -6.0)
			Sym.BOLT:
				hit(first_alive(), v, Sym.COLORS[k], p[1] >= 400)
				sfx("battle_thunder", 1.0, -8.0)
			Sym.SHIELD:
				hero_gain_block(v)
				sfx("battle_block", 1.2, -8.0)
			Sym.HEART:
				hero_heal(v)
				sfx("battle_buff", 1.2, -8.0)
			Sym.GEM:
				hero_power(v)
				sfx("battle_buff", 0.9, -8.0)
		await get_tree().create_timer(0.06).timeout
	held.clear()
	grades.clear()
	spin_end()
	fuses += 1
	await get_tree().create_timer(0.15).timeout
	if jackpot:
		enter_rush(0)
		await get_tree().create_timer(1.2).timeout
		busy = false
		return
	set_mood(base_mood(), 0.3)
	if fuses >= 3 or alive_enemies().is_empty():
		await enemy_turn()
		refill()
	else:
		_guide()
	busy = false


# ---- RUSH: 掴んだそばから撃つ。輪は減らない ----
func on_rush_changed() -> void:
	held.clear()
	grades.clear()
	rush_hits = 0
	_bowl_mat.emission = [TEAL, GOLD, Color(0.7, 0.85, 1.0)][rush_rank + 1]
	refill()


func _rush_shot(o: Dictionary, g: int) -> void:
	var n: Node3D = o.node
	var k: int = o.kind
	var e := first_alive()
	if e == null:
		respawn()
		e = first_alive()
	var mult := 100 + 25 * g
	if rush_rank == 1:
		# 上位 RUSH: 1 つ掴むだけで「極」になる
		mult *= 4
		n.scale = Vector3.ONE * 2.4
		Sym.highlight(n, 2.0, true)
	var to := e.node.global_position + Vector3(0, 1.8, 0)
	var tw := fly(n, to, 0.16, 0.4)
	tw.tween_callback(func() -> void:
		burst(to, Sym.COLORS[k], 16, 5.0)
		sfx("battle_thunder" if k == Sym.BOLT else "battle_slash_heavy", 1.0 + 0.05 * rush_hits, -7.0)
		hit(first_alive(), BASE[k] * mult / 100, Sym.COLORS[k], true)
		n.queue_free())
	# 同じ場所に新しい物がすぐ湧く
	var kind: int = [Sym.SWORD, Sym.BOLT, Sym.SWORD, Sym.SEVEN][rng.randi() % 4]
	var nn := Sym.make(kind, 1.15)
	add_child(nn)
	nn.scale = Vector3.ONE * 0.01
	create_tween().tween_property(nn, "scale", Vector3.ONE * 1.15, 0.25).set_delay(0.3)
	objs.erase(o)
	objs.append({"node": nn, "kind": kind, "slot": o.slot, "alive": true, "blessed": false})
	_place()
	_guide()
	rush_hits += 1
	if rush_hits % 3 == 0:
		spins += 1
		if alive_enemies().is_empty():
			respawn()
		if not rush_roll():
			end_rush()


# ---- デバッグ ----
func can_debug() -> bool:
	return not busy and rush_rank < 0 and held.is_empty()


func _grab(kind: int, count: int) -> void:
	for o in objs:
		if count > 0 and o.alive and o.kind == kind:
			_take(o, 0.3)
			count -= 1


func dbg_reach() -> void:
	if busy or rush_rank >= 0 or not held.is_empty():
		return
	_grab(Sym.SWORD, 2)


func dbg_jackpot() -> void:
	if busy or rush_rank >= 0 or not held.is_empty():
		return
	refill(3)
	force_last = true
	_grab(Sym.SEVEN, 2)


# ---- 自動プレイ ----
func bot(delta: float) -> void:
	if busy or held.size() >= 3:
		return
	_bot_wait -= delta
	if _bot_wait > 0.0:
		return
	var goal := -1
	for h in held:
		if h.kind != Sym.SEVEN:
			goal = h.kind
	if goal < 0:
		var cnt := [0, 0, 0, 0, 0, 0]
		for o in objs:
			if o.alive:
				cnt[o.kind] += 1
		goal = Sym.SEVEN if cnt[Sym.SEVEN] >= 3 else (Sym.SWORD if cnt[Sym.SWORD] >= 3 else cnt.find(cnt.max()))
	var has_goal := objs.any(func(o: Dictionary) -> bool: return o.alive and (o.kind == goal or o.kind == Sym.SEVEN))
	for o in objs:
		if not o.alive:
			continue
		if not reach_kinds.is_empty() and rush_rank < 0 and not o.kind in reach_kinds:
			continue
		var d := _dist(o)
		if d < _bot_err and d > _bot_err - 0.45 and (o.kind == goal or o.kind == Sym.SEVEN or not has_goal or rush_rank >= 0):
			press("start")
			_bot_err = rng.randf_range(-0.1, 0.3)
			_bot_wait = 0.25
			return
