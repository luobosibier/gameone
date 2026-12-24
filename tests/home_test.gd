extends SceneTree
## godot --headless --path . --script res://tests/home_test.gd
var ui
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func select(faction: String, id: int) -> void:
	var box: OptionButton = ui._selectors[faction]
	var index := box.get_item_index(id)
	check(index != -1,"选项缺失 " + faction)
	box.select(index)
	box.item_selected.emit(index)

func click(pos: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion,true)
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = pos
		e.global_position = pos
		e.button_mask = 1 if down else 0
		e.pressed = down
		root.push_input(e,true)
	await process_frame

func test_drag() -> void:
	var page: Control = ui._chronicle._page
	var start := page.position
	var at := start + Vector2(130,50)
	var delta := Vector2(-200,100)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.position = at
	e.global_position = at
	root.push_input(e,true)
	var motion := InputEventMouseMotion.new()
	motion.position = at + delta
	motion.global_position = motion.position
	motion.relative = delta
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion,true)
	e.pressed = false
	e.button_mask = 0
	e.position = at + delta
	e.global_position = e.position
	root.push_input(e,true)
	await process_frame
	check(page.position == start + delta and ui._chronicle.visible,"拖动弹窗误确认或移位错误")
	await click(ui._menu_buttons[1].get_global_rect().get_center())
	check(ui._drawer.visible and ui._tabs.current_tab == 1 and ui._chronicle.visible,"弹窗外无法查看局势")
	check(ui._ai_timer.is_stopped() and ui._menu_buttons[0].disabled,"等待事件确认时不应行动")

func home() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key,true)
	key.pressed = false
	root.push_input(key,true)
	await process_frame
	check(paused and ui._settings._home.visible,"局内 Esc 未打开返回首页")
	ui._settings._home.pressed.emit()
	check(paused and ui.session != null,"一次点击误退")
	ui._settings._home.pressed.emit()
	await process_frame
	check(ui.session == null and not paused and ui._home.visible,"未回到首页")
	check(not ui._chronicle.visible and not ui.handoff_active and ui._ai_timer.is_stopped(),"旧局未清理")

func _run() -> void:
	ui = load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	await process_frame
	check(ui._home.visible and ui.session == null,"未展示首页")
	check(not ui._home._menu.get_child(5).disabled,"联机入口被禁用")
	await click(ui._home._menu.get_child(4).get_global_rect().get_center())
	await process_frame
	check(ui._selectors.size() == 5 and ui._slots.is_empty() and ui._start_button.disabled,"热座初始状态有误")
	select("royalist",ui.ADD_PLAYER)
	select("constitutionalist",0)
	select("girondin",ui.ADD_PLAYER)
	select("jacobin",ui.ADD_AI)
	select("hebertist",ui.ADD_AI)
	select("royalist",ui.EMPTY)
	check(ui._start_button.disabled and ui._slots.constitutionalist == "0","清空一席影响其他席位")
	select("royalist",0)
	check(not ui._start_button.disabled,"满员后无法开始")
	await click(ui._start_button.get_global_rect().get_center())
	check(ui.session.state.player_assignments["0"].size() == 2,"未合并同一玩家控制的派别")
	check(ui.ai_factions.size() == 2 and "hebertist" in ui.ai_factions,"AI 分配错误")
	var players := {}
	var bots := {}
	var last := ""
	var steps := 0
	while not ui.session.is_over() and steps < 2000:
		var f: String = ui.session.current_faction()
		if ui.handoff_active:
			check(not ui._is_ai_faction(f) and last != ui.handoff_player,"错误交接")
			last = ui.handoff_player
			players[last] = true
			ui._on_handoff_ready(last)
		elif ui._is_ai_faction(f):
			bots[f] = true
			check("不可见" in ui._hand_box.get_child(0).text,"AI 手牌泄露")
			ui._ai_step()
		elif ui.session.pending.kind == "pick_card":
			ui._on_card_pressed(0)
		elif ui.session.pending.kind == "event_order":
			check(ui._chronicle.choosing_order(), "真人缺少事件顺序弹窗")
			ui._chronicle._actions.get_child(steps % 2).pressed.emit()
		else:
			ui._on_option_pressed(0)
		steps += 1
		if steps % 30 == 0:
			await process_frame
	check(ui.session.is_over() and players.size()==2 and bots.size()==2,"混合热座未完成")
	print("mixed game ",steps," steps, players ",players.keys()," AI ",bots.keys())
	await home()
	ui._home.hotseat.emit()
	for f in ui.FACTION_ORDER:
		select(f,ui.ADD_PLAYER if f in ["royalist","jacobin"] else 0)
	ui._start_button.pressed.emit()
	check(ui.session.player_count == 2 and ui.session.state.hebertist_proxy == "","自由双人局误用巴黎代管")
	check("hebertist" in ui.session.state.player_assignments["0"],"埃贝尔归属错误")
	await home()
	ui._home.hotseat.emit()
	var privacy = ui._overlay.get_child(0).get_child(0).get_child(2)
	privacy.button_pressed = false
	for f in ui.FACTION_ORDER:
		select(f,ui.ADD_AI)
	ui._start_button.pressed.emit()
	check(ui.play_mode == "hotseat_trust" and ui.ai_factions.size()==5,"全 AI 或遮挡切换错误")
	check(not ui._ai_timer.is_stopped() and not ui.handoff_active,"AI 未启动")
	await home()
	ui.show_chronicle = true
	await click(ui._home._menu.get_child(3).get_global_rect().get_center())
	await process_frame
	var cards = ui._overlay.get_child(0).get_child(2)
	await click(cards.get_child(3).get_global_rect().get_center())
	check(ui.human_factions == ["jacobin"] and ui.ai_factions.size()==4,"单人分配错误")
	while not ui._chronicle.visible and ui.session.state.phase == "A":
		if ui._is_ai_faction(ui.session.current_faction()):
			ui._ai_step()
		else:
			ui._on_option_pressed(0)
	check(ui._chronicle.visible,"没有展示开局事件")
	await test_drag()
	await home()
	ui.queue_free()
	await process_frame
	print("home failures = ",failures)
	quit(1 if failures else 0)
