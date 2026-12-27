class_name NetSession
extends Node
## オンライン協力の部屋（docs/MULTIPLAYER.md 0.5 章）。席・準備・行き先の投票・戦闘の始まりとターンの確定を受け持つ。
## 部屋の主（席 0）が全員の知らせを受けて配る。部屋の主自身の知らせも同じ道を通るので、主と参加者で別の作りにならない。
## 画面もゲームの計算も持たない。ランと戦闘へのつなぎは OnlineRun。

signal roster_changed
signal room_opened(code: String)
## ランが始まる。seed と深度は全員同じ。
signal started(seed: int, depth: int)
signal votes_changed
signal decided(node: int)
## 仲間がマップに書き込んだ（MapSketch.apply の命令）。自分の書き込みは返ってこない。
signal sketch_received(seat: int, op: Dictionary)
## じゃんけんの様子が変わった（duel を見る）。
signal duel_changed
## 全員の戦い方がそろった。members は { 席: { name, character, profile } }
signal battle_ready(battle_no: int, members: Dictionary)
signal play_received(seat: int, message: Dictionary)
signal commit_received(commit: Dictionary)
signal emoted(seat: int, id: int)
signal left(seat: int, display_name: String)
## 部屋が終わった（切れた・閉じられた・断られた）。
signal ended(reason: String)

## 中身のやりとりの版。変えたら必ず増やす（違う版どうしは入れない）。
const PROTOCOL := 16   # 2: キャラクターの性能と必殺技、3: 縦役と複合役、4: 図柄の進化・締めの一撃・支援の宛先・キャラクターの武器と心得、5: マップの書き込みと行き先のじゃんけん、6: 狙い撃ち、7: マップの配分と出来事の追加、8: 深度・賭け札・懸ける札と作戦札・ボスの候補、9: 試練と工房のマス、10: 魔法使いの星の障壁、11: 滑り制御・初期リール・敵の強さ、12: 隠しキャラ、13: ワイルドの置き場所と数え方・初期リール・敵の強さ、14: 海鮮丼（別ブランチ）、15: 永続装備・段階的な覚醒・シリーズの戦い方・報酬、16: キャラクターの回し方と真覚醒
const MAX_SEATS := 4
const PING_EVERY := 5.0
const SILENCE_LIMIT := 30.0
## じゃんけん: 手を選ぶ秒、手を見せる秒、これだけやっても決まらなければくじ引き。
const HAND_TIME := 10.0
const SHOW_TIME := 2.8
const MAX_ROUNDS := 5

enum State { OFF, CONNECTING, LOBBY, RUN }

var state := State.OFF
var link: NetLink
var my_seat := 0
var room_code := ""
## 席 → { name, character, ready, where, here（つながっているか） }
var roster: Dictionary = {}
## 次のランの深度（部屋の主が決める）。
var depth := 0
## 行き先の投票 { 席: マスの番号 }
var votes: Dictionary = {}
## 同じ票数の行き先を決めるじゃんけん。していないときは空。
## { phase: "pick" / "show", seats: 勝負する席, round, done: 手を選んだ席,
##   見せるとき: hands { 席: 手 }, auto: 時間切れの席, win: 残った席, node: 決まった行き先（-1 = もう一度）, lot: くじで決めた席（-1 = なし） }
## 手は 0 グー・1 チョキ・2 パー。
var duel: Dictionary = {}
## 部屋の主だけ: ずれたときに配る状態。func() -> Dictionary
var snapshot_source: Callable

var _name := ""
var _character := "explorer"
var _loop: Array[Dictionary] = []   # 自分の端末の中の知らせ { up: 主へ, m }
var _step := 0
var _battle_no := 0
# 部屋の主だけが使うもの
var _seat_of: Dictionary = {}       # 線の番号 → 席
var _heard: Dictionary = {}         # 線の番号 → 最後に聞いてからの秒
var _profiles: Dictionary = {}
var _collector := TurnCollector.new()
var _bout: Dictionary = {}          # 進行中のじゃんけん（duel の元）
var _hands: Dictionary = {}         # 選ばれた手（全員そろうまで配らない）
var _bout_left := 0.0
var _ping := 0.0
var _silence := 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## 中継サーバーの場所（project.godot の network/relay_url。SLOT_RELAY で上書きできる）。空なら中継は使えない。
static func relay_url() -> String:
	var e := OS.get_environment("SLOT_RELAY")
	return e if e != "" else str(ProjectSettings.get_setting("network/relay_url", ""))


func is_host() -> bool:
	return link != null and link.is_host


func active() -> bool:
	return state != State.OFF


# ---------------------------------------------------------------- 部屋に入る・出る

func host(p_name: String, character: String, relay: bool, port: int = NetLink.PORT, open_router: bool = true) -> void:
	_begin(p_name, character)
	link.opened.connect(_on_opened)
	link.peer_left.connect(_on_peer_left)
	link.peer_joined.connect(func(id: int) -> void: _heard[id] = 0.0)
	my_seat = 0
	if relay:
		link.host_relay(relay_url())
	else:
		link.host_direct(port, open_router)


## code: 合言葉（中継）か、アドレス（「.」か「:」を含むもの。直接）。
func join(p_name: String, character: String, code: String) -> void:
	_begin(p_name, character)
	my_seat = -1
	link.connected.connect(func() -> void:
		link.send_host({"m": "hello", "proto": PROTOCOL, "version": version(), "name": _name, "character": _character}))
	if code.contains(".") or code.contains(":"):
		link.join_direct(code)
	elif relay_url() == "":
		link._fail.call_deferred("合言葉で入る仕組み（中継サーバー）は、まだ用意されていません。アドレスを入れてください")
	else:
		link.join_relay(relay_url(), code)


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


func _begin(p_name: String, character: String) -> void:
	leave()
	_name = clean_name(p_name)
	_character = character
	depth = 0
	state = State.CONNECTING
	link = NetLink.new()
	add_child(link)
	link.received.connect(_on_received)
	link.closed.connect(_end)


static func clean_name(s: String) -> String:
	var out := ""
	for c in s.strip_edges():
		if c.unicode_at(0) >= 32 and c != "\u007f":
			out += c
	return out.left(12) if out != "" else "旅人"


## 自分から部屋を出る（知らせは出さない）。
func leave() -> void:
	if link != null:
		link.shut()
		link.queue_free()
		link = null
	state = State.OFF
	roster = {}
	votes = {}
	duel = {}
	_bout = {}
	_hands = {}
	room_code = ""
	_loop.clear()
	_seat_of.clear()
	_heard.clear()
	_profiles.clear()
	_step = 0
	_battle_no = 0
	_silence = 0.0


func _end(reason: String) -> void:
	leave()
	ended.emit(reason)


func _on_opened(code: String) -> void:
	room_code = code
	if state == State.CONNECTING:
		state = State.LOBBY
		roster = {0: _entry(_name, _character)}
		roster[0].ready = true
	room_opened.emit(code)
	roster_changed.emit()


static func _entry(p_name: String, character: String) -> Dictionary:
	return {"name": p_name, "character": character if character in ["explorer", "mage", "sakai"] else "explorer", "ready": false, "where": "", "here": true}


# ---------------------------------------------------------------- 自分の操作

func set_ready(on: bool) -> void:
	_up({"m": "ready", "on": on})


func set_character(id: String) -> void:
	_character = id
	_up({"m": "character", "id": id})


## 部屋の主: 全員の準備ができていれば始められる。
func can_start() -> bool:
	return is_host() and state == State.LOBBY and roster.size() >= 2 and roster.values().all(func(r: Dictionary) -> bool: return r.ready)


## 部屋の深度を決める（主だけ）。全員の画面に出る。
func set_depth(d: int) -> void:
	if is_host() and state == State.LOBBY and d != depth:
		depth = d
		_share_roster()


func start_run() -> bool:
	if not can_start():
		return false
	_down({"m": "start", "seed": randi_range(1, 2147483646), "depth": depth})
	return true


## いまいる場所（待っている人に見せるだけ）。
func set_where(text: String) -> void:
	if state == State.RUN and roster.has(my_seat) and roster[my_seat].where != text:
		_up({"m": "where", "w": text})


func vote(node: int) -> void:
	_up({"m": "vote", "node": node, "step": _step})


## じゃんけんの手を出す（0 グー・1 チョキ・2 パー）。出したら変えられない。
func throw_hand(hand: int) -> void:
	if duel.get("phase", "") == "pick":
		_up({"m": "hand", "h": hand, "round": duel.round, "step": _step})


func send_sketch(op: Dictionary) -> void:
	_up({"m": "sketch", "d": op})


func send_profile(profile: Dictionary) -> void:
	_up({"m": "profile", "step": _step, "profile": profile})


func send_play(message: Dictionary) -> void:
	_up({"m": "play", "d": message})


func emote(id: int) -> void:
	_up({"m": "emote", "id": id})


# ---------------------------------------------------------------- 線

## 部屋の主へ送る。
func _up(m: Dictionary) -> void:
	if link == null:
		return
	if link.is_host:
		_loop.append({"up": true, "m": m})
	else:
		link.send_host(m)


## 部屋の主から全員へ配る（自分にも）。
func _down(m: Dictionary, except_seat: int = -1) -> void:
	for id: int in _seat_of:
		if _seat_of[id] != except_seat:
			link.send(id, m)
	if except_seat != 0:
		_loop.append({"up": false, "m": m})


func _process(delta: float) -> void:
	while not _loop.is_empty():
		var x: Dictionary = _loop.pop_front()
		if x.up:
			_at_host(0, x.m)
		else:
			_at_member(x.m)
	if link == null or state == State.OFF or state == State.CONNECTING:
		return
	_ping += delta
	# 画面の読み込みで 1 コマが長くなっても、相手が切れたとは数えない
	var dt := minf(delta, 0.5)
	if link.is_host:
		_run_bout(dt)
		for id: int in _heard.keys():
			_heard[id] += dt
			if _heard[id] > SILENCE_LIMIT:
				link.drop(id)
				_on_peer_left(id)
		if _ping > PING_EVERY:
			_ping = 0.0
			for id: int in _seat_of:
				link.send(id, {"m": "ping"})
	else:
		_silence += dt
		if _ping > PING_EVERY:
			_ping = 0.0
			link.send_host({"m": "ping"})
		if _silence > SILENCE_LIMIT:
			_end("部屋の主と通信できなくなりました")


func _on_received(id: int, m: Dictionary) -> void:
	if not m.get("m") is String:
		return
	if not link.is_host:
		_silence = 0.0
		_at_member(m)
		return
	_heard[id] = 0.0
	if m.m == "hello":
		_welcome(id, m)
	elif _seat_of.has(id):
		_at_host(_seat_of[id], m)


# ---------------------------------------------------------------- 部屋の主の仕事

func _welcome(id: int, m: Dictionary) -> void:
	if _seat_of.has(id):
		return
	var why := ""
	if int(m.get("proto", 0)) != PROTOCOL or str(m.get("version", "")) != version():
		why = "ゲームの版が違います（部屋の主は %s、あなたは %s）。古いほうは、タイトルの「新しい版に更新」でそろえられます" % [version(), str(m.get("version", "?"))]
	elif state != State.LOBBY:
		why = "この部屋はもう出発しています"
	elif roster.size() >= MAX_SEATS:
		why = "部屋がいっぱいです"
	if why != "":
		link.send(id, {"m": "reject", "why": why})
		return
	var seat := 1
	while roster.has(seat):
		seat += 1
	_seat_of[id] = seat
	var name := clean_name(str(m.get("name", "")))
	var taken := roster.values().map(func(r: Dictionary) -> String: return r.name)
	var unique := name
	var n := 2
	while taken.has(unique):   # 同じ名前の人がいたら番号を付ける
		unique = "%s%d" % [name.left(10), n]
		n += 1
	roster[seat] = _entry(unique, str(m.get("character", "")))
	link.send(id, {"m": "welcome", "seat": seat})
	_share_roster()


func _share_roster() -> void:
	_down({"m": "roster", "list": roster.duplicate(true), "depth": depth})


func _on_peer_left(id: int) -> void:
	_heard.erase(id)
	if not _seat_of.has(id):
		return
	var seat: int = _seat_of[id]
	_seat_of.erase(id)
	if state == State.LOBBY:
		roster.erase(seat)
		_share_roster()
		return
	roster[seat].here = false
	roster[seat].where = ""
	votes.erase(seat)
	_down({"m": "left", "seat": seat})
	_share_roster()
	_collector.leave(seat)
	_tally()
	_gather()
	_commit()


func _here() -> Array[int]:
	var out: Array[int] = []
	for s: int in roster:
		if roster[s].here:
			out.append(s)
	out.sort()
	return out


func _at_host(seat: int, m: Dictionary) -> void:
	match m.m:
		"ready":
			roster[seat].ready = bool(m.get("on", false)) or seat == 0
			_share_roster()
		"character":
			if state == State.LOBBY:
				roster[seat].character = _entry("", str(m.get("id", ""))).character
				_share_roster()
		"where":
			roster[seat].where = str(m.get("w", "")).left(20)
			_share_roster()
		"vote":
			if state == State.RUN and int(m.get("step", -1)) == _step and m.get("node") is int and _bout.is_empty():
				votes[seat] = m.node
				_down({"m": "votes", "votes": votes.duplicate()})
				_tally()
		"hand":
			if _bout.get("phase", "") == "pick" and int(m.get("step", -1)) == _step and int(m.get("round", -1)) == _bout.round \
					and _bout.seats.has(seat) and not _hands.has(seat) and m.get("h") is int and m.h >= 0 and m.h <= 2:
				_hands[seat] = m.h
				_bout.done = _hands.keys()
				_share_bout()
				if _hands.size() == _bout.seats.size():
					_show_hands([])
		"sketch":
			if state == State.RUN and m.get("d") is Dictionary:
				_down({"m": "sketch", "seat": seat, "d": m.d}, seat)
		"profile":
			if int(m.get("step", -1)) == _step and m.get("profile") is Dictionary:
				_profiles[seat] = m.profile
				_gather()
		"play":
			var d: Variant = m.get("d")
			if not d is Dictionary:
				return
			if d.get("k", "") == "submit":
				_collector.submit(seat, d)
				_commit()
			else:
				_down({"m": "play", "seat": seat, "d": d}, seat)
		"emote":
			_down({"m": "emote", "seat": seat, "id": int(m.get("id", 0))})


## いちばん票の多いマス（並んだら複数。番号の若い順）。
static func leaders(all: Dictionary) -> Array[int]:
	var n := {}
	for s: int in all:
		n[all[s]] = int(n.get(all[s], 0)) + 1
	var out: Array[int] = []
	for k: int in n:
		if n[k] == n.values().max():
			out.append(k)
	out.sort()
	return out


## じゃんけんで残る席。あいこなら全員。
static func survivors(hands: Dictionary) -> Array[int]:
	var kinds := {}
	for s: int in hands:
		kinds[hands[s]] = true
	var out: Array[int] = []
	for s: int in hands:
		if kinds.size() != 2 or kinds.has((int(hands[s]) + 1) % 3):   # 1 つ次の手に勝つ（グー → チョキ → パー → グー）
			out.append(s)
	out.sort()
	return out


## 全員の票がそろったら決める。多いほうへ。並んだら、その行き先に入れた人どうしのじゃんけん。
func _tally() -> void:
	var up := _here()
	if state != State.RUN or up.is_empty() or not up.all(func(s: int) -> bool: return votes.has(s)):
		return
	if int(_bout.get("node", -1)) >= 0:
		return   # もう決まって、手を見せているところ
	var top := leaders(votes)
	if top.size() == 1:
		_decide(top[0])
		return
	_start_bout(up.filter(func(s: int) -> bool: return top.has(votes[s])), 1)


func _decide(node: int) -> void:
	votes = {}
	_profiles = {}
	_bout = {}
	_down({"m": "decide", "node": node, "step": _step + 1})


func _start_bout(seats: Array, n: int) -> void:
	_hands = {}
	_bout = {"phase": "pick", "seats": seats, "round": n, "done": []}
	_bout_left = HAND_TIME
	_share_bout()


func _share_bout() -> void:
	_down({"m": "duel", "d": _bout.duplicate(true)})


func _run_bout(dt: float) -> void:
	if _bout.is_empty():
		return
	_bout_left -= dt
	if _bout_left > 0.0:
		return
	if _bout.phase == "pick":
		var late: Array = _bout.seats.filter(func(s: int) -> bool: return not _hands.has(s))
		for s: int in late:
			_hands[s] = randi_range(0, 2)
		_show_hands(late)
	elif _bout.node >= 0:
		_decide(_bout.node)
	else:
		_start_bout(_bout.win, _bout.round + 1)


func _show_hands(late: Array) -> void:
	var win := survivors(_hands)
	var lot := -1
	var goals := {}
	for s in win:
		goals[votes[s]] = true
	if goals.size() > 1 and _bout.round >= MAX_ROUNDS:
		lot = win.pick_random()
		goals = {votes[lot]: true}
	_bout.merge({"phase": "show", "done": _bout.seats, "hands": _hands, "auto": late, "win": win,
		"node": goals.keys()[0] if goals.size() == 1 else -1, "lot": lot}, true)
	_bout_left = SHOW_TIME
	_share_bout()


func _gather() -> void:
	var up := _here()
	if _profiles.is_empty() or not up.all(func(s: int) -> bool: return _profiles.has(s)):
		return
	var members := {}
	for s in up:
		members[s] = {"name": roster[s].name, "character": roster[s].character, "profile": _profiles[s]}
	_profiles = {}
	_battle_no += 1
	_collector.start(_battle_no, up)
	_collector.snapshot = snapshot_source
	_down({"m": "battle", "no": _battle_no, "members": members})


func _commit() -> void:
	if _collector.battle_no == 0:
		return
	var c := _collector.take()
	if not c.is_empty():
		_down({"m": "commit", "c": c})


# ---------------------------------------------------------------- 全員（部屋の主を含む）

func _at_member(m: Dictionary) -> void:
	match m.m:
		"welcome":
			my_seat = int(m.seat)
			state = State.LOBBY
		"reject":
			_end(str(m.get("why", "")))
		"roster":
			roster = m.list
			depth = int(m.get("depth", 0))
			roster_changed.emit()
		"start":
			state = State.RUN
			_step = 0
			votes = {}
			started.emit(int(m.seed), int(m.get("depth", 0)))
		"votes":
			votes = m.votes
			votes_changed.emit()
		"duel":
			duel = m.d
			duel_changed.emit()
		"sketch":
			sketch_received.emit(int(m.seat), m.d)
		"decide":
			_step = int(m.step)
			votes = {}
			if not duel.is_empty():
				duel = {}
				duel_changed.emit()
			votes_changed.emit()
			decided.emit(int(m.node))
		"battle":
			battle_ready.emit(int(m.no), m.members)
		"play":
			play_received.emit(int(m.seat), m.d)
		"commit":
			commit_received.emit(m.c)
		"emote":
			emoted.emit(int(m.seat), int(m.id))
		"left":
			var s := int(m.seat)
			left.emit(s, str(roster.get(s, {}).get("name", "仲間")))
