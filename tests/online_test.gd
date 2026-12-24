extends SceneTree
## godot --headless --path . --script res://tests/online_test.gd
const Room := preload("res://server/room.gd")
const State := preload("res://core/game_state.gd")
const Ai := preload("res://core/ai.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	seed(213)
	var room := Room.new()
	for nick in ["A","B","C","D","E"]:
		check(room.join(nick,"").has("id"),"入房失败")
	check(room.join("F","").error == "房间已满","第六人入房")
	room.disconnect_player("4",true,0)
	check(room.join("a","").has("error"),"重名")
	var rev := room.rev
	check(room.apply("2",{"op":"start","rev":rev},0) != "","空位开局")
	for i in range(5):
		var owner := ["0","1","2","0","ai"][i] as String
		check(room.apply("1",{"op":"seat","faction":Room.FACTIONS[i],"owner":owner,"rev":rev},0) == "","并发修改不同派别失败")
	check(room.apply("2",{"op":"seat","faction":"royalist","owner":"1","rev":rev},0) != "","旧操作覆盖了新席位")
	check(room.apply("3",{"op":"start","rev":room.rev},0) == "","旁观者没有开局权限")
	while room.game.state.phase == "A":
		var actor: String = room.slots[room.game.current_faction()]
		if actor == "ai":
			room.tick(room.ai_at)
		else:
			check(room.apply(actor,{"op":"choose","index":0,"rev":room.rev},0) == "", "时事选择未同步")
	check(room.events.size()==2,"缺开局时事")
	var cur := room.game.current_faction() as String
	var pid: String = room.slots[cur]
	var token: String = room.tokens[pid]
	var nick: String = room.players[pid]
	room.disconnect_player(pid,false,100)
	room.tick(900)
	check(room.join(nick,"wrong").has("error"),"冒名顶替")
	check(room.join(nick,token).id == pid,"重连失败")
	room.disconnect_player("2",false,1000)
	room.tick(61001)
	check(room.slots.girondin=="ai" and "girondin" in room.game.ai_factions,"断线超时未托管")
	var steps := 0
	var cursor := 0
	var now := 62000
	while not room.game.over and steps < 2000:
		var fac: String = room.game.current_faction()
		var active: String = room.slots[fac]
		var before := room.rev
		var outsider: Dictionary = JSON.parse_string(JSON.stringify(room.view("3",cursor)))
		check(outsider.game.pending.options.is_empty(),"旁观者收到私人决策")
		check(outsider.game.state.decks.keys() == ["active_decrees"] and not outsider.game.state.has("rng_seed"),"泄露牌堆或种子")
		for f in Room.FACTIONS:
			for card in outsider.game.state.hands[f]:
				check(card == "","泄露手牌")
		var st = State.from_dict(outsider.game.state)
		check(st.vp == room.game.state.vp and st.influence == room.game.state.influence,"分数或地区失步")
		check(outsider.game.events.size()+cursor == room.events.size(),"重复或遗漏事件")
		cursor = room.events.size()
		check(room.apply("3",{"op":"choose","index":0,"rev":before},now) != "","旁观者替人行动")
		if active == "ai":
			room.tick(now)
		else:
			var msg := room.view(active,cursor)
			check(msg.game.pending == room.game.pending,"合法选项缺失")
			check(msg.game.state.hands[fac]==room.game.state.hands[fac],"自己的手牌缺失")
			var action := {"op":"choose","index":Ai.choose(room.game),"rev":before}
			check(room.apply(active,action,now) == "","正常操作失败")
			check(room.apply(active,action,now) != "","重复指令执行两次")
		check(room.rev == before+1,"序号失步")
		steps += 1
		now += 600
	check(room.game.over and room.view("3",cursor).game.victory == room.game.victory_info,"终局不同步")
	for id in room.players.keys():
		room.disconnect_player(id,true,now)
	check(room.game == null and room.slots.is_empty() and room.events.is_empty(),"空房未复位")
	print("online steps=",steps," events=",cursor," failures=",failures)
	quit(1 if failures else 0)
