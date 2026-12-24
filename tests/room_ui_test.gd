extends SceneTree
## 与独立的空测试房间联调。启动测试服务端后传入 -- 127.0.0.1:21789。
var endpoint := "127.0.0.1:21789"
var views := []
var failed := false

func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		endpoint = OS.get_cmdline_user_args()[0]
	call_deferred("_run")

func check(value: bool, label: String) -> void:
	if not value:
		failed = true
		push_error(label)

func wait_until(done: Callable) -> void:
	var limit := Time.get_ticks_msec()+4200
	while not done.call():
		if Time.get_ticks_msec() > limit:
			for u in views:
				print(u._net.pid," ",u._net.rev," ",u._net.busy," ",u._net.away," ",u._slots)
			push_error("房间同步超时")
			quit(1)
			return
		await process_frame

func join(nick: String):
	var ui = load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	ui.show_chronicle = true
	ui._home.online.emit()
	ui._nickname.text = nick
	ui._address.text = endpoint
	ui._join_button.pressed.emit()
	await wait_until(func(): return not ui._net.busy)
	print("join ",nick," ",ui._cfg_mode," ",ui._online_status.text)
	return ui

func _run() -> void:
	var a = await join("A")
	var b = await join("B")
	var c = await join("C")
	views = [a,b,c]
	await wait_until(func(): return a._net.players.size() == 3)
	var d = await join("D")
	var e = await join("E")
	var sixth = await join("F")
	check(sixth._online_status.text == "房间已满" and not sixth._join_button.disabled,"第六人未收到满员提示")
	d._show_start_overlay()
	e._show_start_overlay()
	await wait_until(func(): return views.all(func(v): return v._net.players.size()==3))
	for extra in [d,e,sixth]:
		extra.queue_free()
	for i in range(5):
		var ui = views[i%3]
		var box: OptionButton = ui._selectors[ui.FACTION_ORDER[i]]
		box.item_selected.emit(box.get_item_index([0,1,2,0,ui.ADD_AI][i]))
		await wait_until(func(): return views.all(func(v): return v._slots.size()==i+1 and not v._net.busy))
	check(a._slots == c._slots and a._slots==b._slots,"排座失步")
	c._start_button.pressed.emit()
	await wait_until(func(): return views.all(func(v): return v.session != null))
	while a.session.state.phase == "A":
		var opening_rev: int = a._net.rev
		for ui in views:
			while ui._chronicle.visible:
				ui._chronicle._accept.pressed.emit()
			if ui.session.pending.kind == "choose_target":
				ui._on_option_pressed(0)
		await wait_until(func(): return views.all(func(v): return v._net.rev > opening_rev))
	for ui in views:
		check(ui._chronicle.visible,"开局纪事未同步")
		while ui._chronicle.visible:
			ui._chronicle._accept.pressed.emit()
	check(views.all(func(v): return not v._chronicle.visible),"纪事确认出错")
	for i in range(8):
		print("move ",i)
		var rev: int = a._net.rev
		var fac: String = a.session.current_faction()
		var owner: String = a._slots[fac]
		for ui in views:
			while ui._chronicle.visible and not ui._chronicle.choosing_order():
				ui._chronicle._accept.pressed.emit()
			check(ui._ai_timer.is_stopped(),"客户端不应推进 AI")
			check(ui.session.current_faction()==fac and ui.session.state.vp==a.session.state.vp,"客户端状态不同步")
			if ui._net.pid != owner:
				check(ui.session.pending.options.is_empty(),"等待者收到了操作")
				continue
			if ui.session.pending.kind == "pick_card":
				ui._on_card_pressed(0)
			elif ui.session.pending.kind == "event_order":
				check(ui._chronicle.choosing_order(),"联机缺少事件顺序弹窗")
				ui._chronicle._actions.get_child(1).pressed.emit()
			else:
				ui._on_option_pressed(0)
			check(ui._net.busy,"选择后没有等待回执")
		await wait_until(func(): return views.all(func(v): return v._net.rev > rev))
	var pid: String = b._net.pid
	print("disconnect")
	b._net._ws.close()
	await wait_until(func(): return pid in a._net.away)
	await wait_until(func(): return not b._net.busy and pid not in a._net.away and b._net.rev==a._net.rev)
	check(b._net.pid == pid and b.session.state.vp == a.session.state.vp,"断线恢复失败")
	print("leave")
	c._show_start_overlay()
	await wait_until(func(): return a._slots.girondin=="ai")
	for ui in views:
		ui._show_start_overlay()
	await create_timer(.2).timeout
	for ui in views:
		ui.queue_free()
	await process_frame
	print("room UI failures=",failed)
	quit(1 if failed else 0)
