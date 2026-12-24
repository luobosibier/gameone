extends SceneTree

const Session := preload("res://core/session.gd")
const Room := preload("res://server/room.gd")
const A := "constitutionalist"
const B := "royalist"
const CARD := "mid_coblenz_exiles"
const SLOTS := {"constitutionalist":"0", "royalist":"1", "jacobin":"1", "girondin":"ai", "hebertist":"1"}
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	_run.call_deferred()

func _prepare(s, cid := CARD) -> void:
	while s.state.phase == "A":
		s.choose(0)
	s._order = [A, B, "jacobin", "girondin", "hebertist"]
	s._order_idx = 0
	s._cur = A
	s._cur_card = cid
	s.state.hands[A] = [cid]
	s.state.interference = 1
	Session.Factions.remove_modifier_source(s.state, "news_market_day_" + A)
	s.chronicle.enabled = true
	s.chronicle.reset()
	s._step_c_use()

func _session(cid := CARD):
	var s := Session.new()
	s.setup(1021, 5, SLOTS)
	_prepare(s, cid)
	return s

func _online() -> void:
	var room := Room.new()
	room.join("A", "")
	room.join("B", "")
	room.slots = SLOTS.duplicate()
	room.game = _session()
	var s = room.game
	Session.Factions.add_modifier(s.state, "news_market_day_" + A, "first_ap_bonus", 1, A, "", "turn")
	var east: int = s.state.influence_in("east", B)
	var before: Dictionary = s.state.snapshot()
	check(room.apply("0", {"op":"choose", "rev":room.rev, "index":0}, 0) == "", "无法使用他派牌")
	check(s.pending.kind == "event_order" and s.current_faction() == A and before == s.state.snapshot(), "选择顺序前改变了状态")
	check(room.view("1",0).game.pending.options.is_empty(), "B 收到了 A 的顺序选项")
	var first := {"op":"choose", "rev":room.rev, "index":0}
	check(room.apply("1", first, 0) != "" and room.apply("0", first, 0) == "", "顺序应由 A 独自决定")
	check(s.pending.kind == "choose_target" and s.current_faction() == B and s.pending.options.size() == 3, "王党没有收到三项选择")
	check(room.events.is_empty() and room.view("0",0).game.pending.options.is_empty(), "选目标前发布结果或向 A 泄露选项")
	var second := {"op":"choose", "rev":room.rev, "index":1}
	check(room.apply("0", second, 0) != "" and room.apply("1", second, 0) == "", "只有 B 可选东部")
	check(room.apply("1", second, 0) != "" and s.state.influence_in("east", B) == east+2, "重复请求或目标错误")
	check(s.current_faction() == A and s.pending.kind == "action" and s._cur_ap == 3, "事件后未交还 A 的行动点及加成")
	check(room.events.size() == 1 and room.events[0].owner == B and room.events[0].actor == A, "联机事件归属错误")

func _later() -> void:
	var cid := "early_jacobin_club"
	var s = _session(cid)
	s.choose(0)
	s.choose(1)
	check(s.pending.kind == "action" and s._cur_ap == 2 and s.current_faction() == A, "行动先行未进入行动")
	check(not cid in s.state.hands[A] and not cid in s.state.removed_cards and not cid in s.state.main_discard, "延迟事件牌未暂离牌堆")
	for i in range(2):
		var idx: int = s.pending.options.find_custom(func(o): return o.get("action_type") == "place" and o.cost == 1)
		check(idx >= 0 and s.current_faction() == A, "行动未用完就触发")
		s.choose(idx)
	check(s.pending.kind == "choose_target" and s.current_faction() == "jacobin" and s.chronicle.queue.is_empty(), "耗尽 AP 后未交给雅各宾")
	s.choose(0)
	check(s.state.removed_cards.count(cid) == 1 and not cid in s.state.main_discard, "唯一事件移出错误")
	check(s.pending.kind == "pick_card" and s.current_faction() == B and s._plays[A] == 1, "行动或轮次重复")
	check(s.chronicle.queue.size() == 1 and "手牌" not in s.chronicle.queue[0].effect and "立宪派" not in s.chronicle.queue[0].effect, "战报误计先前行动")

func _controllers() -> void:
	for use in [0, 1]:
		var s = _session("early_mountain_emerges")
		s.ai_factions = [A]
		s.choose(use)
		check(s.current_faction() == "jacobin" and s.pending.options.size() == 4, "AI 出牌替真人选区")
		s.choose(0)
		check(s.current_faction() == "jacobin" and s.pending.options.size() == 3 and s.chronicle.queue.is_empty(), "多目标中途换人")
		s.choose(0)
		check(s.chronicle.queue.size() == 1 and s.pending.kind == ("action" if use == 0 else "pick_card"), "多选后续流程错误")
	var bot = _session()
	bot.ai_factions = [B]
	bot.choose(0)
	bot.choose(0)
	check(bot.pending.kind == "action" and bot.chronicle.queue.size() == 1, "AI 归属派未自动结算")
	for cid in ["early_human_rights", "early_august_fourth", CARD]:
		var s = _session(cid)
		s.choose(2 if cid == CARD else 0)
		check(s.pending.kind == "action" and s.chronicle.queue.is_empty(), "自派、中立或密谋误触发事件")
	var special = _session("early_bastille")
	special.choose(1)
	check(special.current_faction() == "hebertist", "埃贝尔应负责选区")
	var area: String = special.pending.options[0].area
	var old: int = special.state.influence_in(area, A)
	check(("立宪派 %d" % old) in special.pending.options[0].label, "代选地区时影响力应标明受益派别")
	special.choose(0)
	check(special.state.influence_in(area, A) == old+1, "巴士底狱额外影响应归出牌派")

func _run() -> void:
	_online()
	_later()
	_controllers()
	var ui = load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	ui.show_chronicle = false
	ui.play_mode = "hotseat_hidden"
	ui._start_game(SLOTS)
	var s = ui.session
	_prepare(s)
	ui._on_handoff_ready("0")
	ui._on_option_pressed(0)
	await process_frame
	var pop = ui._chronicle
	check(pop.choosing_order() and pop._actions.get_child_count() == 2, "缺少顺序弹窗")
	check(pop._accept.text == "让他们得偿所愿" and pop._actions.get_child(1).text == "他们需要等待", "选项应只显示台词")
	check(ui._detail_label.text.is_empty() and ui._content_box.get_child_count() == 0, "行动栏重复显示顺序选项或卡牌效果")
	var story: Array = preload("res://scenes/chronicle_text.gd").STORIES[CARD]
	check(pop._body.text == story[2] and pop._art.plate == story[0], "顺序弹窗应保留历史正文和配图")
	var later: Button = pop._actions.get_child(1)
	later.mouse_entered.emit()
	await process_frame
	await process_frame
	var hint: String = pop._effect.get_parsed_text()
	check("主动结束" in hint and s.pending.detail in hint and not later.get_global_rect().intersects(pop._tip.get_global_rect()), "提示文本或定位错误")
	later.pressed.emit()
	check(s.pending.kind == "action" and s.state.interference == 1 and s.chronicle.queue.is_empty(), "过早结算")
	ui._on_option_pressed(s.pending.options.size()-1)
	check(ui.handoff_active and ui.handoff_player == "1" and s.state.interference == 2, "提前结束未交接给 B")
	ui._on_handoff_ready("1")
	ui._on_option_pressed(1)
	check(pop.visible and not pop.choosing_order() and pop._actions.get_child_count() == 1, "结算后仍显示顺序选项")
	pop._accept.pressed.emit()
	check(s.state.main_discard.count(CARD) == 1 and s.current_faction() == B and s.pending.kind == "pick_card", "延迟事件重复或轮序错误")
	ui.queue_free()
	await process_frame
	print("event order failures = ", failures)
	quit(1 if failures else 0)
