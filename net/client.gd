extends Node
## 房间客户端不执行规则。连接中、重连中或等待上次请求回执时，不接受下一次提交。
signal synced(data: Dictionary)
signal failed(message: String)
signal reconnecting
const VERSION := 1
const PROFILE := "user://room.cfg"
var address := ""
var nickname := ""
var pid := ""
var rev := -1
var busy := false
var players := {}
var slots := {}
var away := []
var _profile := ConfigFile.new()
var _ws: WebSocketPeer
var _token := ""
var _cursor := 0
var _sent_join := false
var _deadline := 0
var _retry_until := 0
var _retry_at := 0
var _ping_at := 0
var _playing := false
var _closing := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FileAccess.file_exists(PROFILE):
		_profile.load(PROFILE)
	address = _profile.get_value("last","address","127.0.0.1:1789")
	nickname = _profile.get_value("last","name","")

func join_room(endpoint: String, nick: String) -> void:
	leave()
	address = endpoint.strip_edges()
	nickname = nick.strip_edges()
	var pos := address.rfind(":")
	var host := address.left(pos).trim_prefix("[").trim_suffix("]")
	var port := address.substr(pos+1)
	if pos <= 0 or not host.is_valid_ip_address() or not port.is_valid_int() or int(port)<1 or int(port)>65535:
		failed.emit("请输入有效的 IP:端口号")
		return
	if nickname.is_empty() or nickname.length() > 12:
		failed.emit("请填写 1 至 12 个字符的昵称")
		return
	address = ("[" + host + "]" if ":" in host else host) + ":" + str(int(port))
	_token = ""
	_cursor = 0
	if address == _profile.get_value("last","address","") and nickname == _profile.get_value("last","name",""):
		_token = _profile.get_value("last","token","")
		_cursor = int(_profile.get_value("last","cursor",0))
	_connect_socket()

func _connect_socket() -> void:
	busy = true
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1048576
	_ws.heartbeat_interval = 5.0
	_sent_join = false
	_deadline = Time.get_ticks_msec() + 7000
	if _ws.connect_to_url("ws://" + address) != OK:
		_lost()

func leave() -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text('{"op":"leave"}')
		# 让服务端收到 leave 后再关闭，避免同一帧的关闭帧吞掉离房消息。
		_closing[_ws] = Time.get_ticks_msec() + 2000
	_ws = null
	_playing = false
	_retry_until = 0
	pid = ""
	rev = -1
	players = {}
	slots = {}
	away = []
	busy = false

func submit(request: Dictionary) -> bool:
	if busy or _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN or pid == "":
		return false
	request.rev = rev
	busy = true
	if _ws.send_text(JSON.stringify(request)) != OK:
		_lost()
		return false
	return true

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	for old in _closing.keys():
		old.poll()
		if old.get_ready_state() == WebSocketPeer.STATE_CLOSED or now > _closing[old]:
			_closing.erase(old)
	if _ws == null:
		if _retry_until > 0 and now >= _retry_at:
			_connect_socket()
		return
	_ws.poll()
	while _ws != null and _ws.get_available_packet_count() > 0:
		var data = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
		if not data is Dictionary:
			_abort("服务器响应无效")
			return
		_deadline = now + 16000
		match data.get("op"):
			"reject":
				_abort(str(data.get("error","无法进入房间")))
				return
			"state":
				_receive(data)
	if _ws == null:
		return
	if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED or now > _deadline:
		_lost()
	elif _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		if not _sent_join:
			_sent_join = true
			_ping_at = now + 4000
			_ws.send_text(JSON.stringify({"op":"join","version":VERSION,"name":nickname,"token":_token,"cursor":_cursor,"resume_only":_playing}))
		elif now >= _ping_at:
			_ping_at = now + 4000
			_ws.send_text('{"op":"ping"}')

func _receive(data: Dictionary) -> void:
	if not data.get("players") is Dictionary or not data.get("slots") is Dictionary or not data.get("token") is String or not data.get("id") is String or not data.get("rev") is float:
		_abort("不兼容的房间数据")
		return
	if int(data.rev) < rev:
		return
	pid = data.id
	var cursor := int(data.game.cursor) if data.has("game") else 0
	if _token != data.token or _cursor != cursor:
		_token = data.token
		_cursor = cursor
		_profile.set_value("last","address",address)
		_profile.set_value("last","name",nickname)
		_profile.set_value("last","token",_token)
		_profile.set_value("last","cursor",_cursor)
		_profile.save(PROFILE)
	rev = int(data.rev)
	players = data.players
	slots = data.slots
	away = data.away
	_playing = data.has("game")
	if data.ack:
		busy = false
	_retry_until = 0
	synced.emit(data)

func _lost() -> void:
	_ws = null
	var now := Time.get_ticks_msec()
	if _playing:
		if _retry_until == 0:
			_retry_until = now + 55000
			busy = true
			reconnecting.emit()
		if now < _retry_until:
			_retry_at = now + 1500
			return
	_abort("连接中断，请检查地址和服务端状态后重新进入")

func _abort(reason: String) -> void:
	leave()
	failed.emit(reason)
