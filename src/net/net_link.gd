class_name NetLink
extends Node
## 端末どうしをつなぐ線。中身の意味は知らず、値を届けるだけ（部屋のことは NetSession）。
## 形は 2 つ: 部屋の主の端末へ直接つなぐ（host_direct / join_direct）、中継サーバーを通す（host_relay / join_relay）。
## どちらも WebSocket で、部屋の主を中心にした星形。受け取るのはただの値（bytes_to_var。オブジェクトは復元しない）。

## 部屋の主: 部屋ができた。code は仲間に伝える合言葉（直接なら「アドレス:ポート」）。
signal opened(code: String)
## 参加する側: つながった。
signal connected
signal peer_joined(id: int)
signal peer_left(id: int)
signal received(id: int, message: Dictionary)
## つながらなかった、または切れた。もう使えない。
signal closed(reason: String)

const PORT := 47810
const BUFFER := 1 << 20
const CONNECT_TIMEOUT := 12.0
const HANDSHAKE_TIMEOUT := 8.0
const MAX_PEERS := 8
const EVERYONE := 255

var is_host := false
var _relay := false
var _server: TCPServer
var _socket: WebSocketPeer
## 直接: 番号 → { ws, open, age }
var _peers: Dictionary = {}
var _next_id := 1
var _open := false
var _age := 0.0
var _dead := false
var _upnp: Thread


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


static func _socket_new() -> WebSocketPeer:
	var ws := WebSocketPeer.new()
	ws.inbound_buffer_size = BUFFER
	ws.outbound_buffer_size = BUFFER
	ws.max_queued_packets = 4096
	return ws


# ---------------------------------------------------------------- つなぐ

func host_direct(port: int = PORT, open_router: bool = true) -> void:
	is_host = true
	_server = TCPServer.new()
	if _server.listen(port) != OK:
		_fail.call_deferred("ポート %d を開けませんでした。別の部屋が開いていないか確認してください" % port)
		return
	_open = true
	opened.emit.call_deferred("%s:%d" % [_local_address(), port])
	if open_router:
		_upnp = Thread.new()
		_upnp.start(_open_router.bind(port))


func join_direct(address: String) -> void:
	var a := address.strip_edges()
	if not a.contains(":"):
		a += ":%d" % PORT
	_connect_to("ws://" + a)


func host_relay(base: String) -> void:
	is_host = true
	_relay = true
	_connect_to(base.trim_suffix("/") + "/host")


func join_relay(base: String, code: String) -> void:
	_relay = true
	_connect_to(base.trim_suffix("/") + "/join/" + code.strip_edges().to_upper().uri_encode())


func _connect_to(url: String) -> void:
	_socket = _socket_new()
	if _socket.connect_to_url(url) != OK:
		_fail.call_deferred("接続先が正しくありません")


func shut() -> void:
	_dead = true
	if _server != null:
		_server.stop()
	for id: int in _peers:
		_peers[id].ws.close()
		_peers[id].ws.poll()
	_peers.clear()
	if _socket != null:
		_socket.close()
		_socket.poll()
	set_process(false)


func _exit_tree() -> void:
	if not _dead:
		shut()
	if _upnp != null and _upnp.is_started():
		_upnp.wait_to_finish()


# ---------------------------------------------------------------- 送る

## 参加する側から部屋の主へ。
func send_host(message: Dictionary) -> void:
	if _open and _socket != null:
		_socket.send(var_to_bytes(message))


## 部屋の主から 1 人へ（EVERYONE なら全員へ）。
func send(id: int, message: Dictionary) -> void:
	if not _open:
		return
	var b := var_to_bytes(message)
	if _relay:
		var framed := PackedByteArray([id])
		framed.append_array(b)
		_socket.send(framed)
		return
	for k: int in _peers:
		if (id == EVERYONE or id == k) and _peers[k].open:
			(_peers[k].ws as WebSocketPeer).send(b)


func drop(id: int) -> void:
	if _relay:
		if _open:
			_socket.send_text(JSON.stringify({"t": "drop", "id": id}))
	elif _peers.has(id):
		_peers[id].ws.close()


# ---------------------------------------------------------------- 受け取る

func _process(delta: float) -> void:
	if _server != null:
		_poll_server(delta)
	elif _socket != null:
		_poll_socket(delta)


func _poll_server(delta: float) -> void:
	while _server.is_connection_available():
		var tcp := _server.take_connection()
		if _peers.size() >= MAX_PEERS:
			tcp.disconnect_from_host()
			continue
		tcp.set_no_delay(true)
		var ws := _socket_new()
		if ws.accept_stream(tcp) == OK:
			_peers[_next_id] = {"ws": ws, "open": false, "age": 0.0}
			_next_id += 1
	for id: int in _peers.keys():
		if not _peers.has(id):
			continue
		var p: Dictionary = _peers[id]
		var ws: WebSocketPeer = p.ws
		ws.poll()
		var state := ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN and not p.open:
			p.open = true
			peer_joined.emit(id)
		while ws.get_available_packet_count() > 0 and not _dead:
			_deliver(id, ws.get_packet())
		if _dead:
			return
		p.age += delta
		if state == WebSocketPeer.STATE_CLOSED or (not p.open and p.age > HANDSHAKE_TIMEOUT):
			_peers.erase(id)
			if p.open:
				peer_left.emit(id)


func _poll_socket(delta: float) -> void:
	_socket.poll()
	var state := _socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN and not _open and not _relay:
		_open = true
		_socket.set_no_delay(true)
		connected.emit()
	while _socket.get_available_packet_count() > 0 and not _dead:
		var b := _socket.get_packet()
		if _socket.was_string_packet():
			_on_control(b.get_string_from_utf8())
		elif is_host:
			if b.size() > 1:
				_deliver(b[0], b.slice(1))
		else:
			_deliver(0, b)
	if _dead:
		return
	if state == WebSocketPeer.STATE_CLOSED:
		_fail("部屋との通信が切れました" if _open else "つながりませんでした。合言葉・アドレスと、部屋が開いているかを確認してください")
	elif not _open:
		_age += delta
		if _age > CONNECT_TIMEOUT:
			_fail("つながりませんでした（時間切れ）")


## 中継サーバーからの知らせ。
func _on_control(text: String) -> void:
	var d: Variant = JSON.parse_string(text)
	if not d is Dictionary:
		return
	match str(d.get("t", "")):
		"room":
			_open = true
			opened.emit(str(d.get("code", "")))
		"ok":
			_open = true
			connected.emit()
		"join":
			peer_joined.emit(int(d.get("id", 0)))
		"leave":
			peer_left.emit(int(d.get("id", 0)))
		"error":
			_fail({"no_room": "その合言葉の部屋は見つかりません", "full": "部屋がいっぱいです", "closed": "部屋が閉じられました"}.get(str(d.get("error", "")), "中継サーバーに断られました"))


func _deliver(id: int, b: PackedByteArray) -> void:
	var v: Variant = bytes_to_var(b)
	if v is Dictionary:
		received.emit(id, v)


func _fail(reason: String) -> void:
	if _dead:
		return
	shut()
	closed.emit(reason)


# ---------------------------------------------------------------- 直接つなぐときのアドレス

static func _local_address() -> String:
	var spare := "127.0.0.1"
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10."):
			return a
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			spare = a
	return spare


## ルーターに頼んでポートを開ける（UPnP）。できたら、外から使えるアドレスを合言葉として出し直す。別スレッドで動く。
func _open_router(port: int) -> void:
	var u := UPNP.new()
	if u.discover(2000, 2, "InternetGatewayDevice") != UPNP.UPNP_RESULT_SUCCESS or u.get_gateway() == null or not u.get_gateway().is_valid_gateway():
		return
	if u.add_port_mapping(port, port, "Slot the Spire", "TCP", 14400) != UPNP.UPNP_RESULT_SUCCESS:
		return
	var out := u.query_external_address()
	if out != "" and not _dead:
		opened.emit.call_deferred("%s:%d" % [out, port])
