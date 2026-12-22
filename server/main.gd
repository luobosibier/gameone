extends SceneTree
## godot --headless --path . --script res://server/main.gd -- --bind 127.0.0.1 --port 1789
const Room := preload("res://server/room.gd")
const VERSION := 1
var listener := TCPServer.new()
var room := Room.new()
var peers := {}
var sent_rev := -1

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var address := "127.0.0.1"
	var port := 1789
	while not args.is_empty():
		var key := args[0]
		if args.size() < 2 or key not in ["--bind","--port"]:
			printerr("使用 --bind IP --port 端口号")
			quit(1)
			return
		if key == "--bind":
			address = args[1]
		else:
			port = int(args[1]) if args[1].is_valid_int() else 0
		args = args.slice(2)
	if not address.is_valid_ip_address() or port < 1 or port > 65535:
		printerr("监听地址或端口错误")
		quit(1)
		return
	var err := listener.listen(port,address)
	if err != OK:
		printerr("监听失败 ",error_string(err))
		quit(1)
		return
	Engine.max_fps = 60
	print("热月前夜 · 房间已启动  ",address,":",port)

func _process(_delta: float) -> bool:
	var now := Time.get_ticks_msec()
	if listener.is_connection_available():
		var stream := listener.take_connection()
		if peers.size() < 16:
			var ws := WebSocketPeer.new()
			ws.inbound_buffer_size = 8192
			ws.outbound_buffer_size = 1048576
			ws.heartbeat_interval = 5.0
			if ws.accept_stream(stream) == OK:
				peers[ws] = {"id":"","cursor":0,"deadline":now+8000,"rev":-1}
		else:
			stream.disconnect_from_host()
	for ws in peers.keys():
		if not peers.has(ws):
			continue
		ws.poll()
		var peer: Dictionary = peers[ws]
		if ws.get_ready_state() == WebSocketPeer.STATE_CLOSED or now > peer.deadline:
			_drop(ws,false,now)
			continue
		if ws.get_ready_state() != WebSocketPeer.STATE_OPEN or peer.get("rejected",false):
			continue
		while ws.get_available_packet_count() > 0:
			var raw: PackedByteArray = ws.get_packet()
			var packet = JSON.parse_string(raw.get_string_from_utf8()) if ws.was_string_packet() and raw.size() <= 2048 else null
			if not packet is Dictionary:
				_reject(ws,"消息格式错误")
				break
			if not _handle(ws,peer,packet,now):
				break
	room.tick(now)
	if sent_rev != room.rev:
		sent_rev = room.rev
		for ws in peers:
			if peers[ws].id != "" and peers[ws].rev != room.rev and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
				_sync(ws,peers[ws])
	return false

func _handle(ws: WebSocketPeer, peer: Dictionary, req: Dictionary, now: int) -> bool:
	var op = req.get("op")
	if peer.id == "":
		if op != "join" or req.get("version") != VERSION or not req.get("name") is String or not req.get("token","") is String:
			_reject(ws,"客户端版本或入房信息不匹配")
			return false
		if req.get("resume_only",false):
			var pid = room.tokens.find_key(req.get("token",""))
			if pid == null or room.players[pid] != req.name or room.game == null:
				_reject(ws,"对局已结束或重连时间已过，请重新进入房间")
				return false
			# 短暂断网后旧连接可能尚未超时，同一凭据只保留新连接。
			for old in peers.keys():
				if old != ws and peers[old].id == pid:
					_drop(old,false,now)
		var result := room.join(req.name,req.get("token",""))
		if result.has("error"):
			_reject(ws,result.error)
			return false
		peer.id = result.id
		if result.resumed and (req.get("cursor") is float or req.get("cursor") is int):
			peer.cursor = clampi(int(req.cursor),0,room.events.size())
		peer.deadline = now + 20000
		_sync(ws,peer,"",true)
		return true
	peer.deadline = now + 20000
	if op == "ping":
		ws.send_text('{"op":"pong"}')
	elif op == "leave":
		_drop(ws,true,now)
		return false
	else:
		var error := room.apply(peer.id,req,now)
		_sync(ws,peer,error,true)
	return true

func _sync(ws: WebSocketPeer, peer: Dictionary, problem := "", ack := false) -> void:
	var msg := room.view(peer.id,peer.cursor)
	msg.ack = ack
	msg.error = problem
	msg.token = room.tokens[peer.id]
	if ws.send_text(JSON.stringify(msg)) != OK:
		ws.close(1011,"sync failed")
		return
	peer.cursor = room.events.size()
	peer.rev = room.rev

func _reject(ws: WebSocketPeer, message: String) -> void:
	# Godot 在同一次 poll 收到消息和关闭帧时可能清空消息队列。留时间让客户端先读到原因。
	ws.send_text(JSON.stringify({"op":"reject","error":message}))
	peers[ws].rejected = true
	peers[ws].deadline = Time.get_ticks_msec()+3000

func _drop(ws: WebSocketPeer, voluntary: bool, now: int) -> void:
	var peer: Dictionary = peers[ws]
	if peer.id != "":
		room.disconnect_player(peer.id,voluntary,now)
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.close()
	peers.erase(ws)
