extends RefCounted
## 一个监听地址只对应一个房间。名字、座次、随机源和决策序号均由服务端维护。
const Session := preload("res://core/session.gd")
const Ai := preload("res://core/ai.gd")
const FACTIONS := preload("res://core/game_state.gd").FACTION_IDS
const REJOIN_MS := 60000
const AI_MS := 550
var players := {}
var tokens := {}
var away := {}
var slots := {}
var rev := 0
var game
var events := []
var ai_at := 0
var _seat_rev := {}
var _members_rev := 0

func join(nick: String, token: String) -> Dictionary:
	nick = nick.strip_edges()
	for id in players:
		if token != "" and token == tokens[id] and players[id] == nick and away.has(id):
			away.erase(id)
			rev += 1
			return {"id":id,"resumed":true}
	if players.size() >= 5:
		return {"error":"房间已满"}
	if game != null:
		return {"error":"对局已经开始，只有原玩家可以重连"}
	if nick.is_empty() or nick.length() > 12 or nick.to_lower() == "ai" or nick == "空位":
		return {"error":"请填写 1 至 12 个字符的昵称，不能使用 AI 或空位"}
	for i in nick.length():
		if nick.unicode_at(i) < 32 or nick[i] in ["[","]"]:
			return {"error":"昵称含有不可用字符"}
	for used in players.values():
		if nick.nocasecmp_to(used) == 0:
			return {"error":"昵称已被使用"}
	for i in range(5):
		var pid := str(i)
		if not players.has(pid):
			players[pid] = nick
			tokens[pid] = Crypto.new().generate_random_bytes(24).hex_encode()
			rev += 1
			_members_rev = rev
			return {"id":pid,"resumed":false}
	return {"error":"房间已满"}

func disconnect_player(pid: String, voluntary: bool, now: int) -> void:
	if not players.has(pid):
		return
	rev += 1
	if game != null and not game.over and not voluntary:
		away[pid] = now + REJOIN_MS
		return
	players.erase(pid)
	tokens.erase(pid)
	away.erase(pid)
	_members_rev = rev
	for faction in slots.keys():
		if slots[faction] != pid:
			continue
		if game == null:
			slots.erase(faction)
		else:
			slots[faction] = "ai"
	if players.is_empty():
		game = null
		events.clear()
		slots.clear()
		_seat_rev.clear()
	elif game != null:
		game.ai_factions = Session.Variants.setup_custom(game.state, slots)
		game.player_count = game.state.player_assignments.size()

func apply(pid: String, request: Dictionary, now: int) -> String:
	if not players.has(pid) or away.has(pid):
		return "连接已失效"
	var base = request.get("rev")
	if not (base is int or base is float) or base != int(base) or base > rev:
		return "无效的版本号"
	var op = request.get("op")
	if not op is String:
		return "无效操作"
	if op == "seat" and game == null:
		var faction = request.get("faction")
		var owner = request.get("owner")
		if not faction is String or faction not in FACTIONS or not owner is String:
			return "无效的席位"
		# 不同席位允许同时修改。同一席位或成员名单变化时，旧操作必须重新确认。
		if base < _members_rev or base < _seat_rev.get(faction,0):
			return "席位已更新，请重新选择"
		if owner == "":
			slots.erase(faction)
		elif owner == "ai" or players.has(owner):
			slots[faction] = owner
		else:
			return "该玩家已离开"
		rev += 1
		_seat_rev[faction] = rev
		return ""
	if base != rev:
		return "房间已更新，已同步最新状态"
	if op == "start" and game == null:
		if slots.size() != FACTIONS.size():
			return "请先分配全部五个席位"
		game = Session.new()
		game.chronicle.enabled = true
		game.setup(randi() & 0x7fffffff,5,slots)
		_commit(now)
		return ""
	if op != "choose" or game == null or game.over:
		return "当前不能执行此操作"
	if slots.get(game.current_faction()) != pid:
		return "请等待你控制的派别行动"
	var index = request.get("index")
	if not (index is int or index is float) or index != int(index) or index < 0 or index >= game.pending.options.size():
		return "无效的行动选项"
	game.choose(int(index))
	_commit(now)
	return ""

func tick(now: int) -> void:
	for pid in away.keys():
		if now >= away[pid]:
			disconnect_player(pid,true,now)
	if game == null or game.over or players.size() == away.size() or now < ai_at:
		return
	if slots.get(game.current_faction()) == "ai":
		game.choose(Ai.choose(game))
		_commit(now)

func _commit(now: int) -> void:
	rev += 1
	ai_at = now + AI_MS
	events.append_array(game.chronicle.queue)
	game.chronicle.queue.clear()

func view(pid: String, cursor: int) -> Dictionary:
	var msg := {"op":"state","rev":rev,"id":pid,"players":players.duplicate(),
		"slots":slots.duplicate(),"away":away.keys()}
	if game == null:
		return msg
	# 从完整状态生成接收者视图。牌库、密谋牌、种子、他人手牌和候选动作不出服务端。
	var state: Dictionary = game.state.snapshot()
	state.erase("rng_seed")
	state.decks = {"active_decrees":state.decks.active_decrees}
	for faction in FACTIONS:
		if slots[faction] != pid:
			state.hands[faction].fill("")
	var f: String = game.current_faction()
	var decision := {}
	if not game.over:
		if slots.get(f) == pid:
			decision = game.pending.duplicate(true)
		else:
			decision = {"kind":"waiting","faction":f,"options":[]}
	var logs := []
	for row in game.log_lines.slice(maxi(1,game.log_lines.size()-100)):
		if "密谋弃置【" in row.text and slots.get(row.faction) != pid:
			row = row.duplicate()
			row.text = row.text.get_slice("【",0) + "一张牌" + row.text.get_slice("】",1)
		logs.append(row)
	msg.game = {"state":state,"pending":decision,"logs":logs,"over":game.over,
		"victory":game.victory_info,"events":events.slice(clampi(cursor,0,events.size())),"cursor":events.size()}
	return msg
