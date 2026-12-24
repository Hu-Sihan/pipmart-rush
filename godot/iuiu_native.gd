extends Node

# The desktop editor speaks the same iuiu v1 messages as the Web SDK. Guest
# credentials and one-use leaderboard tickets stay in memory for this process.
signal message(packet: Dictionary)
signal _authenticated

const BOARDS := ["bakery-wins","market-points","ring-time"]
var _board := ""
var _config: Dictionary
var _endpoint := ""
var _token := ""
var _me := ""
var _auth_pending := false
var _socket: WebSocketPeer
var _code := ""
var _skin := 0
var _host := ""
var _members := {}
var _epoch := 0
var _connected := false
var _retry_at := 0
var _retry_delay := 1000
var _ping_at := 0
var _round := -1
var _ticket := ""
var _issuing := false
var _pending_score := {}


func setup(config: Dictionary) -> void:
	_config = config
	_endpoint = str(config.get("endpoint", "")).trim_suffix("/")


func send(action: String, data: Dictionary) -> void:
	match action:
		"join":
			_leave()
			_skin = data.get("skin",0)
			_join(str(data.get("code","")).strip_edges().to_upper(), _epoch)
		"leave":
			_leave()
		"frame":
			if _host == _me:
				_write({"type":"event", "event":"frame", "payload":data})
		"input":
			_write({"type":"player_state", "patch":data})
		"run":
			if data.get("board") in BOARDS:
				_start_run(int(data.n), data.board, _epoch)
		"submit":
			if data.get("board") == _board and int(data.n) == _round:
				_submit(data, _epoch)
		"top":
			if data.get("board") in BOARDS:
				_top(data.board)


func _request(path: String, body: Variant = null) -> Dictionary:
	if not _endpoint.begins_with("https://") or not _config.has_all(["projectId","publishableKey"]):
		return {}
	var headers := PackedStringArray(["Content-Type: application/json",
		"x-iuiu-project: " + _config.projectId, "x-iuiu-key: " + _config.publishableKey])
	if _token:
		headers.append("Authorization: Bearer " + _token)
	var request := HTTPRequest.new()
	request.timeout = 8
	request.max_redirects = 0
	request.body_size_limit = 1024 * 1024
	add_child(request)
	var method := HTTPClient.METHOD_GET if body == null else HTTPClient.METHOD_POST
	var error := request.request(_endpoint + "/api/v1" + path, headers, method, "" if body == null else JSON.stringify(body))
	if error != OK:
		request.queue_free()
		return {}
	var reply: Array = await request.request_completed
	request.queue_free()
	if reply[0] != HTTPRequest.RESULT_SUCCESS or reply[1] < 200 or reply[1] >= 300:
		if reply[1] == 401 and not _connected:
			_token = ""
		return {}
	var result: Variant = JSON.parse_string(reply[3].get_string_from_utf8())
	return result if result is Dictionary else {}


func _guest() -> bool:
	if _auth_pending:
		await _authenticated
	elif not _token:
		_auth_pending = true
		var guest := await _request("/auth/guest", {})
		if guest.get("player") is Dictionary and guest.get("token") is String:
			_me = guest.player.get("id", "")
			_token = guest.token if _me else ""
		_auth_pending = false
		_authenticated.emit()
	return not _token.is_empty()


func _join(code: String, epoch: int) -> void:
	var ok := await _guest()
	if epoch != _epoch:
		return
	if ok and not code:
		var created := await _request("/rooms", {"name":"PipMart Rush", "maxPlayers":4, "isPublic":false})
		if epoch != _epoch:
			return
		if created.get("room") is Dictionary:
			code = created.room.get("roomCode","")
	if not ok or code.length() < 3 or code.length() > 20:
		_failed()
		return
	_code = code
	_connect_socket()


func _connect_socket() -> void:
	_retry_at = 0
	var url := "wss://" + _endpoint.trim_prefix("https://") + "/api/v1/rooms/" + _code.uri_encode()
	url += "/ws?token=" + _token.uri_encode() + "&projectId=" + _config.projectId.uri_encode()
	url += "&publishableKey=" + _config.publishableKey.uri_encode()
	_socket = WebSocketPeer.new()
	if _socket.connect_to_url(url) != OK:
		_failed()


func _leave() -> void:
	_epoch += 1
	if _socket:
		_socket.close(1000,"client_leave")
	_socket = null
	_code = ""
	_host = ""
	_members.clear()
	_connected = false
	_retry_at = 0
	_retry_delay = 1000
	_round = -1
	_board = ""
	_ticket = ""
	_issuing = false
	_pending_score = {}


func _exit_tree() -> void:
	_leave()


func _failed() -> void:
	_leave()
	message.emit({"type":"status","status":"failed"})


func _write(packet: Dictionary) -> void:
	if _connected and _socket and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(JSON.stringify(packet))


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _retry_at and now >= _retry_at:
		_connect_socket()
	if not _socket:
		return
	_socket.poll()
	while _socket and _socket.get_available_packet_count() > 0:
		var packet: Variant = JSON.parse_string(_socket.get_packet().get_string_from_utf8())
		if packet is Dictionary:
			_accept(packet)
	if not _socket:
		return
	if _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_socket = null
		if not _connected and _retry_delay == 1000:
			_failed()
			return
		_retry_at = now + _retry_delay
		_retry_delay = mini(_retry_delay*2, 15000)
		if _connected:
			_connected = false
			message.emit({"type":"status","status":"reconnecting"})
	elif _connected and now >= _ping_at:
		_ping_at = now + 10000
		_write({"type":"ping","ts":int(Time.get_unix_time_from_system()*1000)})


func _add_member(p: Dictionary) -> void:
	var id: String = p.get("playerId","")
	if not id or p.get("isBot", false) or not p.get("connected", true):
		_members.erase(id)
		return
	_members[id] = {"id":id, "name":str(p.get("displayName","Guest")).left(15),
		"state":p.state if p.get("state") is Dictionary else {}}


func _accept(packet: Dictionary) -> void:
	var id: String = packet.get("playerId","")
	var kind: String = packet.get("type","")
	var host: Variant = packet.get("hostPlayerId")
	match kind:
		"snapshot":
			if not packet.get("players") is Array:
				_failed()
				return
			_members.clear()
			for member in packet.players:
				if member is Dictionary:
					_add_member(member)
			_host = host if host is String else ""
			_connected = true
			_retry_delay = 1000
			_ping_at = Time.get_ticks_msec()+10000
			_write({"type":"player_state", "patch":{"x":0, "z":0, "e":0, "d":0, "f":0, "skin":_skin}})
		"player_joined":
			if packet.get("player") is Dictionary:
				_add_member(packet.player)
		"player_left":
			_members.erase(id)
		"player_updated":
			if _members.has(id):
				_members[id].name = str(packet.get("displayName","Guest")).left(15)
		"player_state":
			if _members.has(id) and packet.get("patch") is Dictionary:
				_members[id].state.merge(packet.patch,true)
		"host_changed":
			_host = host if host is String else ""
		"event":
			if not _connected or not _host or _host == _me:
				return
			if packet.get("event") == "frame" and packet.get("fromPlayerId") == _host and packet.get("payload") is Dictionary:
				message.emit({"type":"frame", "sender":_host, "g":packet.payload})
			return
		_:
			return
	message.emit({"type":"room", "code":_code, "me":_me, "host":_host, "members":_members.values()})
	if kind == "snapshot" and _connected:
		message.emit({"type":"status","status":"connected"})


func _start_run(n: int, board: String, epoch: int) -> void:
	if n == _round and board == _board:
		return
	_round = n
	_board = board
	_ticket = ""
	_issuing = true
	_pending_score = {}
	var result := {}
	if await _guest() and epoch == _epoch and n == _round and board == _board:
		result = await _request("/leaderboards/" + board + "/runs", {})
	if epoch != _epoch or n != _round or board != _board:
		return
	_ticket = result.get("token","")
	_issuing = false
	if not _pending_score.is_empty():
		_submit(_pending_score,epoch)


func _submit(data: Dictionary, epoch: int) -> void:
	if not data.score is int or data.score < 0 or not data.elapsed_ms is int or data.elapsed_ms <= 0:
		return
	var board := _board
	match board:
		"bakery-wins":
			if data.score != 1 or data.elapsed_ms > 90000: return
		"market-points":
			if data.elapsed_ms != 240000: return
		"ring-time":
			if data.score == 0 or data.score + data.elapsed_ms != 86400001: return
		_: return
	if _issuing:
		_pending_score = data
		return
	if not _ticket:
		message.emit({"type":"posted","board":board,"ok":false})
		return
	var n := _round
	var payload := {"score":data.score, "runToken":_ticket,
		"metadata":{"room":_code if _code else "solo","round":n,"elapsedMs":data.elapsed_ms}}
	_ticket = ""
	if board == "bakery-wins":
		var scores := await _request("/leaderboards/" + board + "?scope=all&limit=100")
		if not scores.get("entries") is Array:
			message.emit({"type":"posted","board":board,"ok":false})
			return
		var best: Variant = scores.get("myEntry")
		if best == null:
			for entry in scores.entries:
				if entry is Dictionary and entry.get("isCurrentPlayer")==true:
					best = entry
					break
		if best != null:
			if not best is Dictionary or not (best.get("score") is float or best.get("score") is int) or best.score<0 or int(best.score)!=best.score:
				message.emit({"type":"posted","board":board,"ok":false})
				return
			payload.score += int(best.score)
	var result := await _request("/leaderboards/" + board + "/scores", payload)
	if epoch == _epoch and n == _round and board == _board:
		message.emit({"type":"posted","board":board,"ok":result.get("accepted",false) and not result.get("flagged",false)})


func _top(board: String) -> void:
	var result := {}
	if await _guest():
		result = await _request("/leaderboards/" + board + "?scope=all&limit=100")
	var ok := result.get("entries") is Array
	message.emit({"type":"top", "board":board, "entries":result.entries if ok else [], "failed":not ok})
