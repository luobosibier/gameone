extends SceneTree
## 阶段 13 验收（UI 层）：遮挡交接 + 人数变体座位 + 单人模式按座位分 AI。

const Ai := preload("res://core/ai.gd")
const Variants := preload("res://core/variants.gd")

func _initialize() -> void:
	var failures: Array[String] = []

	# 1) 遮挡模式：2/3/4/5 人各打一局
	for pc in [5, 4, 3, 2]:
		var msg := _run_hidden(pc)
		if msg != "":
			failures.append(msg)

	# 2) 信任模式不应出现交接
	var msg2 := _run_trust()
	if msg2 != "":
		failures.append(msg2)

	# 3) 单人 3 人局（玩家 2 = 吉伦特+立宪）：AI 应接手其余三派
	var msg3 := _run_single_variant(3, "1")
	if msg3 != "":
		failures.append(msg3)

	if failures.is_empty():
		print("STAGE13-UI PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE13-UI FAIL: " + f)
		quit(1)

func _new_ui():
	var ui = load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	return ui

func _run_hidden(pc: int) -> String:
	var ui = _new_ui()
	ui._start_config("hotseat_hidden", pc, "0")
	if ui.session == null:
		return "%d 人遮挡局 session 未创建" % pc
	if ui.session.state.player_assignments.size() != pc:
		return "%d 人遮挡局座位数不对" % pc

	var steps := 0
	var handoffs := 0
	var revealed := {}
	while not ui.session.is_over() and steps < 9000:
		if ui.handoff_active:
			# 交接界面打开时，当前派系的手牌必须是遮挡状态
			if ui._hand_box.get_child_count() == 0:
				return "%d 人遮挡局交接时手牌区为空" % pc
			var label = ui._hand_box.get_child(0).get("text")
			if label == null or not str(label).contains("不可见"):
				return "%d 人遮挡局交接期间手牌未遮挡（%s）" % [pc, str(label)]
			handoffs += 1
			revealed[str(ui.handoff_player)] = true
			ui._on_handoff_ready(ui.handoff_player)
			steps += 1
			continue
		var p: Dictionary = ui.session.pending
		if p.is_empty():
			ui.session.advance()
			ui._refresh()
			steps += 1
			continue
		if str(p.get("kind", "")) == "pick_card":
			if steps % 4 == 0:
				ui._on_pass_pressed()
			else:
				ui._on_card_pressed(0)
		else:
			ui._on_option_pressed(0)
		steps += 1

	if not ui.session.is_over():
		return "%d 人遮挡局未跑完（steps=%d round=%d）" % [pc, steps, int(ui.session.state.round)]
	if handoffs == 0:
		return "%d 人遮挡局从未要求交接" % pc
	if revealed.size() < pc:
		return "%d 人遮挡局只交接了 %d/%d 个座位" % [pc, revealed.size(), pc]
	return ""

func _run_trust() -> String:
	var ui = _new_ui()
	ui._start_config("hotseat_trust", 5, "0")
	var steps := 0
	while not ui.session.is_over() and steps < 9000:
		if ui.handoff_active:
			return "信任模式不应弹出交接界面"
		var p: Dictionary = ui.session.pending
		if p.is_empty():
			ui.session.advance()
			ui._refresh()
			steps += 1
			continue
		if str(p.get("kind", "")) == "pick_card":
			ui._on_card_pressed(0)
		else:
			ui._on_option_pressed(0)
		steps += 1
	if not ui.session.is_over():
		return "信任模式未跑完（steps=%d）" % steps
	return ""

func _run_single_variant(pc: int, seat: String) -> String:
	var ui = _new_ui()
	ui._start_config("single", pc, seat)
	if ui.session == null:
		return "单人 %d 人局 session 未创建" % pc
	var st = ui.session.state
	# 座位表：玩家 2 应拿到 吉伦特+立宪，其余都该在 AI 列表里
	var mine: Array = Variants.factions_for_player(st, seat)
	if mine.is_empty():
		return "单人局所选座位没有派系"
	var expect_ai := []
	for f in st.FACTION_IDS:
		if not (f in mine):
			expect_ai.append(f)
	for f in expect_ai:
		if not (f in ui.ai_factions):
			return "单人 %d 人局 %s 应由 AI 接管" % [pc, f]
	for f in mine:
		if f in ui.ai_factions:
			return "单人 %d 人局己方 %s 不应是 AI" % [pc, f]

	var steps := 0
	while not ui.session.is_over() and steps < 9000:
		var p: Dictionary = ui.session.pending
		if p.is_empty():
			ui.session.advance()
			ui._refresh()
			steps += 1
			continue
		var fac := str(p.get("faction", ""))
		if ui._is_ai_faction(fac):
			ui._ai_step()
		elif str(p.get("kind", "")) == "pick_card":
			ui._on_card_pressed(0)
		else:
			ui._on_option_pressed(0)
		steps += 1
	if not ui.session.is_over():
		return "单人 %d 人局未跑完（steps=%d）" % [pc, steps]
	return ""
