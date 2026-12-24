extends SceneTree
## 回归测试：出牌/辩手反悔、王权废除后否决权失效、热月当权靶子修复、R2 公平轮发防牌荒、人机一致结算、常驻民心条与文明 6 风格革命百科。

const Session := preload("res://core/session.gd")
const DeckManager := preload("res://core/cards/deck_manager.gd")
const CardData := preload("res://core/cards/card_data.gd")
const ChronicleTexts := preload("res://scenes/chronicle_text.gd")
const CardEffects := preload("res://core/cards/card_effects.gd")
const Factions := preload("res://core/factions.gd")
const Parliament := preload("res://core/parliament/parliament.gd")
const Persons := preload("res://core/persons.gd")
const SeededRng := preload("res://core/seeded_rng.gd")
const GameStateScript := preload("res://core/game_state.gd")

var failures: Array[String] = []

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures.append(msg)
		push_error(msg)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_undo_pick_card_and_debater()
	_test_royal_veto_disabled_after_monarchy_abolished()
	_test_thermidor_targets_incumbent_ruling()
	_test_round2_round_robin_and_no_starvation()
	_test_human_interactive_parity()
	await _test_ui_popularity_and_encyclopedia()

	if failures.is_empty():
		print("ENCYCLOPEDIA-AND-FIXES PASS")
		quit(0)
	else:
		for f in failures:
			print("FAIL: " + f)
		quit(1)

func _test_undo_pick_card_and_debater() -> void:
	var ses := Session.new()
	ses.setup(20261222, 5)
	while ses.state.phase == "A":
		ses.choose(0)
	check(ses.pending.kind == "pick_card", "开局应处于 pick_card")
	var snap_before: Dictionary = ses.state.snapshot()
	var card_count_before: int = ses.pending.options.size()
	ses.choose(0)
	check(ses.pending.kind == "pick_use", "选牌后应进入 pick_use")
	var back_idx := -1
	for i in range(ses.pending.options.size()):
		if str(ses.pending.options[i].get("type", "")) == "back":
			back_idx = i
			break
	check(back_idx == ses.pending.options.size() - 1 and back_idx > 0, "pick_use 末尾应提供返回重选按钮")
	if back_idx >= 0:
		ses.choose(back_idx)
		check(ses.pending.kind == "pick_card" and ses.pending.options.size() == card_count_before, "返回后未回到 pick_card")
		check(ses.state.snapshot() == snap_before, "选牌反悔不应改变游戏状态")

	# 辩论选人反悔
	ses._seats = Parliament.allocate_seats(ses.state)
	ses._debate_queue = ["jacobin"]
	ses._debate_idx = 0
	ses._cur = "jacobin"
	ses.state.set_influence("paris_commune", "jacobin", 1)
	ses.state.set_influence("paris_commune", "hebertist", 1)
	ses._step = "D_DEBATE"
	ses.pending = {}
	ses.advance()
	check(ses.pending.kind == "debate", "应处于辩论挑战阶段")
	ses.choose(0)
	check(ses.pending.kind == "pick_debater", "应进入选择辩手阶段")
	var d_back: int = ses.pending.options.size() - 1
	check(str(ses.pending.options[d_back].get("type", "")) == "back", "pick_debater 末尾应提供返回重选目标")
	ses.choose(d_back)
	check(ses.pending.kind == "debate", "选辩手反悔未回到辩论目标选择")

func _test_royal_veto_disabled_after_monarchy_abolished() -> void:
	var s = GameStateScript.create_default()
	# 1) 共和国宣告应立即令王党本命进化
	CardEffects.mid_republic_declared(s, {}, {})
	check(bool(s.home_evolved.get("royalist", false)), "共和国宣告后王党本命卡应立即进化")
	s.removed_cards.append("mid_republic_declared")
	var west_before: int = s.influence_in("west", "royalist")
	var inf_before: int = s.interference
	CardEffects.early_royal_veto(s, {}, {})
	check(Factions.query_modifiers(s, "decree_veto", "royalist") == 0, "王权废除后 early_royal_veto 不应再赋予王室否决权")
	check(s.influence_in("west", "royalist") == west_before + 1 and s.interference == inf_before + 1, "王权废除后 early_royal_veto 替代效果未生效")

	# 2) 八月十日也应令王党本命进化
	var s2 = GameStateScript.create_default()
	CardEffects.mid_august_tenth(s2, {}, {})
	check(bool(s2.home_evolved.get("royalist", false)), "八月十日起义后王党本命卡应立即进化")

func _test_thermidor_targets_incumbent_ruling() -> void:
	var ses := Session.new()
	ses.setup(20261223, 5)
	while ses.state.phase == "A":
		ses.choose(0)
	ses.state.round = 6
	ses.state.terror = 4
	ses.state.ruling = "girondin"
	# 让雅各宾在地图票数上最高，验证不会误杀未当权的雅各宾
	for r in ses.state.REGIONS.keys():
		ses.state.set_influence(r, "jacobin", 5)
	ses._step = "D_SEATS"
	ses.pending = {}
	ses.advance()
	check(ses.pending.kind == "thermidor_vote", "第 6 回合恐怖 >=3 应进入热月政变表决")
	check(ses.state.ruling == "girondin", "热月表决应针对原当权派(吉伦特)，不应把未执政的雅各宾先切为当权再处决")
	check("吉伦特" in str(ses.pending.prompt), "热月提示应指向吉伦特而非雅各宾")

func _test_round2_round_robin_and_no_starvation() -> void:
	var s = GameStateScript.create_default()
	var rng := SeededRng.new()
	rng.setup(20261224)
	DeckManager.initialize_decks(s, rng)
	# 模拟第 1 回合移出全部 11 张早期唯一牌，仅剩 10 张常规牌在弃牌堆
	var keep_discard: Array = []
	for cid in s.main_draw:
		if CardData.is_once(str(cid)):
			s.removed_cards.append(str(cid))
		else:
			keep_discard.append(str(cid))
	s.main_draw = []
	s.main_discard = keep_discard
	s.round = 2
	s.ruling = "constitutionalist"
	DeckManager.draw_up_all(s, rng)
	for f in s.FACTION_IDS:
		var expected := DeckManager.target_hand_size(s, f)
		var actual: int = (s.hands.get(f, []) as Array).size()
		check(actual == expected, "第 2 回合 %s 补牌不足：期望 %d 实际 %d" % [f, expected, actual])

func _test_human_interactive_parity() -> void:
	# 1) 埃贝尔初期本命真人路径夺控应给 +1 VP 与 +1 民心
	var ses := Session.new()
	ses.setup(20261225, 5)
	while ses.state.phase == "A":
		ses.choose(0)
	ses.ai_factions = []
	ses.state.set_influence("paris_saint_germain", "hebertist", 0)
	ses.state.set_influence("paris_saint_germain", "royalist", 0)
	ses.state.set_influence("paris_saint_germain", "constitutionalist", 0)
	ses.state.set_influence("paris_saint_germain", "girondin", 0)
	ses.state.set_influence("paris_saint_germain", "jacobin", 0)
	var vp0: int = ses.state.get_vp("hebertist")
	var pop0: int = ses.state.get_popularity("hebertist")
	ses._cur = "hebertist"
	ses._cur_card = "home_hebertist_front"
	ses.pending = {}
	ses._play_card(Session.CardUse.EVENT)
	ses.advance()
	var sg_idx := -1
	for i in range(ses.pending.options.size()):
		if str(ses.pending.options[i].get("area", "")) == "paris_saint_germain":
			sg_idx = i
			break
	check(sg_idx >= 0, "埃贝尔本命未列出圣日耳曼区")
	if sg_idx >= 0:
		ses.choose(sg_idx)
		check(ses.state.get_vp("hebertist") == vp0 + 1 and ses.state.get_popularity("hebertist") == pop0 + 1, "埃贝尔初期本命真人路径未发放 +1 VP 或 +1 民心")

	# 2) 拉法耶特真人两选不同巴黎区
	ses._cur = "constitutionalist"
	var res := Persons.use(ses.state, "constitutionalist", "la_fayette", ses.rng, true)
	ses._apply_decisions(res.get("decisions", []), "constitutionalist", "C_ACTION")
	ses.pending = {}
	ses.advance()
	check(ses.pending.options.size() == 4, "拉法耶特第 1 选应有 4 个巴黎区")
	var first_area := str(ses.pending.options[0].get("area", ""))
	ses.choose(0)
	check(ses.pending.options.size() == 3, "拉法耶特第 2 选应排除已选巴黎区")
	for o in ses.pending.options:
		check(str(o.get("area", "")) != first_area, "拉法耶特第 2 选不应允许重复选择同一区")

func _test_ui_popularity_and_encyclopedia() -> void:
	var ui = load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	ui.show_chronicle = false
	ui._start_single("jacobin")
	await process_frame
	check(ui._pop_value_labels.size() == 5, "顶栏未创建五派常驻民心显示")
	for f in ui.FACTION_ORDER:
		check("♥" in ui._pop_value_labels[f].text, "顶栏民心文本异常: " + f)

	# 百科完整性与跳转
	check(ui._encyclopedia.entry_count() >= 135, "革命百科条目数量偏少: %d" % ui._encyclopedia.entry_count())
	var entries: Dictionary = ui._encyclopedia._entries
	var cards := CardData.all_cards()
	for cid in cards:
		var entry: Dictionary = entries.get(cid, {})
		check(str(entry.get("rules", "")).ends_with("【实际效果】\n" + str(cards[cid].text)), "百科效果与卡面不符: " + str(cid))
		check(ChronicleTexts.STORIES.has(cid) and entry.get("story") == ChronicleTexts.STORIES[cid][2], "百科历史与纪事不符: " + str(cid))
	for eid in entries:
		for rel in entries[eid].related:
			check(entries.has(rel), "无效的百科链接: %s → %s" % [eid, rel])
	for topic in ["concept_event_order", "concept_news", "concept_decrees"]:
		ui._open_encyclopedia(topic)
		check(ui._encyclopedia._current_id == topic and ui._encyclopedia._story_heading.text == "结算示例", "机制词条或示例缺失: " + topic)
	for f in ui.FACTION_ORDER:
		check(ui._encyclopedia.has_entry(f), "百科缺失派系条目: " + f)
		for pid in ui.session.state.FACTION_PERSONS[f]:
			check(ui._encyclopedia.has_entry(str(pid)), "百科缺失人物条目: " + str(pid))
	ui._open_encyclopedia("robespierre")
	await process_frame
	check(ui._encyclopedia.visible and ui._encyclopedia._current_id == "robespierre", "未能直达罗伯斯庇尔百科")
	check(ui._encyclopedia._story_heading.text == "历史背景", "切回人物条目时未恢复历史背景标题")
	ui._encyclopedia._on_meta_clicked("concept_popularity")
	await process_frame
	check(ui._encyclopedia._current_id == "concept_popularity" and not ui._encyclopedia._back_btn.disabled, "百科内链跳转或历史栈失败")
	ui._encyclopedia._go_back()
	check(ui._encyclopedia._current_id == "robespierre", "百科返回上一条失败")

	# 热月弹窗动态肖像检查（非雅各宾当权时不应放罗伯斯庇尔）
	ui._chronicle.present({"id": "thermidor", "actor": "girondin", "round": 6, "kind": "政变表决", "title": "", "effect": "当权派被推翻"}, 0, 0)
	await process_frame
	check(ui._chronicle._art.plate == "brissot", "非雅各宾当权热月弹窗仍错误显示罗伯斯庇尔肖像: " + ui._chronicle._art.plate)
	check("吉伦特派" in ui._chronicle._body.text, "非雅各宾当权热月弹窗文案未动态适配")

	ui.queue_free()
	await process_frame
