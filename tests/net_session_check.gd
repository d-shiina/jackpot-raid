extends Node
## 部屋の自動確認（実際の WebSocket でつなぐ。描画なし）。
## 使い方: godot --headless --path . res://tests/net_session_check.tscn            … 直接つなぐ形
##         SLOT_RELAY=ws://127.0.0.1:8787 godot --headless --path . res://tests/net_session_check.tscn -- relay   … 中継サーバー越し

const TEST_PORT := 47999

var _fail := 0
var _count := 0
var _relay := false


func _ready() -> void:
	_relay = OS.get_cmdline_user_args().has("relay")
	await _check_room()
	await _check_refusals()
	await _check_run()
	await _check_host_gone()
	print("net_session_check（%s）: %d checks, %d failed" % ["中継" if _relay else "直接", _count, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func ok(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func until(cond: Callable, seconds: float = 8.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return false


func _session() -> NetSession:
	var s := NetSession.new()
	add_child(s)
	return s


func _open(n: int) -> Array[NetSession]:
	var out: Array[NetSession] = [_session()]
	out[0].host("ホスト", "explorer", _relay, TEST_PORT, false)
	await until(func() -> bool: return out[0].room_code != "")
	for i in range(1, n):
		out.append(_session())
		out[i].join("仲間", "mage", _code(out[0]))
		await until(func() -> bool: return out[i].state == NetSession.State.LOBBY and out[i].roster.has(out[i].my_seat))
	await until(func() -> bool: return out.all(func(s: NetSession) -> bool: return s.roster.size() == n))
	return out


func _code(h: NetSession) -> String:
	return h.room_code if _relay else "127.0.0.1:%d" % TEST_PORT


func _close(list: Array[NetSession]) -> void:
	for s in list:
		s.leave()
		s.queue_free()
	for i in 5:
		await get_tree().process_frame


func _check_room() -> void:
	var r := await _open(4)
	ok(r.all(func(s: NetSession) -> bool: return s.roster.size() == 4), "4 人が同じ部屋にそろう")
	ok(r.map(func(s: NetSession) -> int: return s.my_seat) == [0, 1, 2, 3], "席が順に決まる")
	ok(r[0].roster[2].name == "仲間2", "同じ名前には番号が付く")
	ok(not r[0].can_start(), "準備ができるまで始められない")
	for i in range(1, 4):
		r[i].set_ready(true)
	ok(await until(func() -> bool: return r[0].can_start()), "全員が準備すると始められる")
	r[1].set_character("explorer")
	ok(await until(func() -> bool: return r[3].roster[1].character == "explorer"), "キャラクターの変更が全員に伝わる")
	r[2].leave()
	ok(await until(func() -> bool: return r[0].roster.size() == 3 and r[3].roster.size() == 3), "出発前に抜けたら席が空く")
	var again := _session()
	again.join("あとから", "mage", _code(r[0]))
	ok(await until(func() -> bool: return again.my_seat == 2), "空いた席に入れる")
	r.append(again)
	await _close(r)


func _check_refusals() -> void:
	var r := await _open(4)
	var why := [""]
	var fifth := _session()
	fifth.ended.connect(func(t: String) -> void: why[0] = t)
	fifth.join("5人目", "mage", _code(r[0]))
	ok(await until(func() -> bool: return why[0].contains("いっぱい")), "5 人目は入れない（%s）" % why[0])
	for i in range(1, 4):
		r[i].set_ready(true)
	await until(func() -> bool: return r[0].can_start())
	r[3].leave()
	await until(func() -> bool: return r[0].roster.size() == 3)
	r[0].start_run()
	await until(func() -> bool: return r[0].state == NetSession.State.RUN)
	why[0] = ""
	fifth.join("遅刻", "mage", _code(r[0]))
	ok(await until(func() -> bool: return why[0].contains("出発")), "出発したあとは入れない")
	why[0] = ""
	fifth.join("迷子", "mage", "QQQQQ" if _relay else "127.0.0.1:1")
	ok(await until(func() -> bool: return why[0] != "", 14.0), "無い部屋には理由が出る（%s）" % why[0])
	var link := NetLink.new()   # 違う版
	add_child(link)
	var got := [{}]
	link.received.connect(func(_i: int, m: Dictionary) -> void: got[0] = m)
	link.connected.connect(func() -> void: link.send_host({"m": "hello", "proto": 0, "version": "x", "name": "古い版"}))
	if _relay:
		link.join_relay(NetSession.relay_url(), r[0].room_code)
	else:
		link.join_direct(_code(r[0]))
	ok(await until(func() -> bool: return got[0].get("m") == "reject" and str(got[0].why).contains("版")), "版が違うと入れない")
	link.send_host({"m": "vote", "node": 3, "step": 0})   # 席のない人の知らせは無視
	link.send_host({"x": 1})
	await get_tree().create_timer(0.3).timeout
	ok(r[0].votes.is_empty(), "席のない人の投票は数えない")
	link.queue_free()
	r.append(fifth)
	await _close(r)


func _check_run() -> void:
	var r := await _open(3)
	for i in range(1, 3):
		r[i].set_ready(true)
	await until(func() -> bool: return r[0].can_start())
	var seeds := {}
	var depths := {}
	var nodes := {}
	var battles := {}
	var plays := []
	var commits := {}
	for s in r:
		s.started.connect(func(v: int, d: int) -> void:
			seeds[s] = v
			depths[s] = d)
		s.decided.connect(func(v: int) -> void: nodes[s] = v)
		s.battle_ready.connect(func(no: int, m: Dictionary) -> void: battles[s] = [no, m.keys(), m[1].profile])
		s.play_received.connect(func(seat: int, m: Dictionary) -> void: plays.append([s.my_seat, seat, m.k]))
		s.commit_received.connect(func(c: Dictionary) -> void: commits[s] = c)
	r[1].set_depth(9)
	r[0].set_depth(3)
	ok(await until(func() -> bool: return r[2].depth == 3), "主の決めた深度が全員に見える")
	r[0].start_run()
	ok(await until(func() -> bool: return seeds.size() == 3) and seeds[r[0]] == seeds[r[2]] and depths.values() == [3, 3, 3], "同じ種と深度で始まる")
	r[0].vote(4)
	r[1].vote(7)
	ok(await until(func() -> bool: return r[2].votes.size() == 2), "ほかの人の票が見える")
	ok(nodes.is_empty(), "全員が投票するまで決まらない")
	r[2].vote(7)
	ok(await until(func() -> bool: return nodes.size() == 3) and nodes.values().all(func(v: int) -> bool: return v == 7), "多いほうへ進む")
	ok(NetSession.leaders({0: 5, 1: 3}) == [3, 5] and NetSession.leaders({0: 9, 1: 3, 2: 3, 3: 5}) == [3], "多い行き先と、並んだ行き先")
	ok(NetSession.survivors({0: 0, 1: 1}) == [0] and NetSession.survivors({0: 2, 1: 1}) == [1] and NetSession.survivors({0: 2, 1: 0, 2: 0}) == [0], "グーはチョキに、チョキはパーに、パーはグーに勝つ")
	ok(NetSession.survivors({0: 1, 1: 1}) == [0, 1] and NetSession.survivors({0: 0, 1: 1, 2: 2}) == [0, 1, 2], "同じ手か、3 種類そろうとあいこ")
	await _check_duel(r, nodes)
	await _check_sketch(r)
	for i in 3:
		r[i].send_profile({"hp": 10 + i})
	ok(await until(func() -> bool: return battles.size() == 3) and battles[r[2]] == [1, [0, 1, 2], {"hp": 11}], "全員の戦い方がそろってから戦闘が始まる")
	r[1].send_play({"k": "lever", "b": 1, "t": 1})
	ok(await until(func() -> bool: return plays.size() == 2) and plays.has([0, 1, "lever"]) and plays.has([2, 1, "lever"]), "途中経過が自分以外へ届く")
	for i in 2:
		r[i].send_play({"k": "submit", "b": 1, "t": 1, "actions": [], "target": i, "sum": 5})
	await get_tree().create_timer(0.3).timeout
	ok(commits.is_empty(), "全員がそろうまで確定しない")
	r[2].leave()
	ok(await until(func() -> bool: return commits.size() == 2) and commits[r[1]].gone == [2] and commits[r[1]].seats.size() == 2, "待っていた人が抜けたら、残りで確定する")
	ok(not r[1].roster[2].here, "抜けた人が分かる")
	r[0].vote(1)
	r[1].vote(1)
	nodes.clear()
	ok(await until(func() -> bool: return nodes.size() == 2), "残りの 2 人で先へ進める")
	await _close(r)


## 票が並んだときのじゃんけん。
func _check_duel(r: Array[NetSession], nodes: Dictionary) -> void:
	nodes.clear()
	r[0].vote(1)
	r[1].vote(2)
	r[2].vote(3)
	ok(await until(func() -> bool: return r.all(func(s: NetSession) -> bool: return s.duel.get("phase", "") == "pick")), "並ぶとじゃんけんになる")
	ok(r[1].duel.seats == [0, 1, 2], "並んだ行き先に入れた全員が勝負する")
	r[0].throw_hand(0)
	ok(await until(func() -> bool: return r[2].duel.done == [0]) and not r[2].duel.has("hands"), "出したことだけが伝わり、手は見えない")
	r[0].throw_hand(2)   # 出し直しはできない
	r[0].vote(2)         # 勝負の間は票も変えられない
	r[1].throw_hand(1)
	r[2].throw_hand(2)
	ok(await until(func() -> bool: return r.all(func(s: NetSession) -> bool: return s.duel.get("phase", "") == "show")), "全員が出すと手を見せる")
	ok(r[2].duel.hands == {0: 0, 1: 1, 2: 2} and r[2].duel.node == -1 and r[0].votes[0] == 1, "3 種類そろってあいこ（最初の手と票のまま）")
	ok(await until(func() -> bool: return r.all(func(s: NetSession) -> bool: return s.duel.get("round", 0) == 2)), "あいこならもう一度")
	r[0].throw_hand(0)
	r[1].throw_hand(0)
	r[2].throw_hand(1)
	ok(await until(func() -> bool: return r[1].duel.get("round", 0) == 3) and r[1].duel.seats == [0, 1], "勝ち残った人で続ける")
	r[2].throw_hand(0)   # 負けた人の手は数えない
	r[1].throw_hand(2)
	await until(func() -> bool: return r[0].duel.done == [1])
	r[0]._bout_left = 0.0   # 残りの人が時間切れ
	ok(await until(func() -> bool: return r[1].duel.get("phase", "") == "show") and r[1].duel.auto == [0], "時間切れの人は自動で手が決まる")
	while nodes.size() < 3 and r[0].state == NetSession.State.RUN:
		if r[0].duel.get("phase", "") == "pick":
			r[0].throw_hand(1)
			r[1].throw_hand(2)
		await get_tree().process_frame
	ok(nodes.size() == 3 and [1, 2].has(nodes[r[0]]) and nodes[r[1]] == nodes[r[0]] and r[1].duel.is_empty(), "勝った人の行き先へ、全員が進む")


func _check_sketch(r: Array[NetSession]) -> void:
	var got := []
	for s in r:
		s.sketch_received.connect(func(seat: int, op: Dictionary) -> void: got.append([s.my_seat, seat, op]))
	var op := {"op": "add", "act": 1, "id": 1, "p": PackedVector2Array([Vector2(1, -2), Vector2(2, -3)])}
	r[1].send_sketch(op)
	ok(await until(func() -> bool: return got.size() == 2) and got.has([0, 1, op]) and got.has([2, 1, op]), "マップの線が自分以外へ届く")


func _check_host_gone() -> void:
	var r := await _open(2)
	var why := [""]
	r[1].ended.connect(func(t: String) -> void: why[0] = t)
	r[0].leave()
	ok(await until(func() -> bool: return why[0] != ""), "部屋の主がいなくなると知らせが来る（%s）" % why[0])
	ok(r[1].state == NetSession.State.OFF, "部屋から出た状態になる")
	await _close(r)
