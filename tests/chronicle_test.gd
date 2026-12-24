extends SceneTree
## godot --headless --path . --script res://tests/chronicle_test.gd
const Session := preload("res://core/session.gd")
const Ai := preload("res://core/ai.gd")
const Stories := preload("res://scenes/chronicle_text.gd").STORIES
const Art := preload("res://scenes/chronicle_art.gd")
var failures := 0

class FixedRoll:
	func roll_d6() -> int:
		return 5

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	for id in Session.CardData.all_cards().keys() + Session.ScholarData.scholar_ids():
		check(id in Stories, "没有史料 " + id)
	for id in Stories:
		var page: Array = Stories[id]
		check(page[0] in Art.PICTURES or page[0] in ["meridian","france"], "缺插图 " + id)
		check(page[2].length() > 20 and page[3] != "", "缺少说明 " + id)
	_test_targets()
	_test_automatic()
	for plot in [false, true]:
		for completed in [false, true]:
			_test_research(plot, completed)
	_test_replay()
	print("chronicle failures = ", failures)
	quit(1 if failures else 0)

func _new_session():
	var s := Session.new()
	s.chronicle.enabled = true
	s.setup(1021)
	while s.state.phase == "A":
		s.choose(0)
	check(s.chronicle.queue.size() == 2, "开局两张时事须分别通知")
	s.chronicle.queue.clear()
	return s

func _test_targets() -> void:
	var s = _new_session()
	s._cur = "jacobin"
	s._cur_card = "home_jacobin_front"
	s._step_c_use()
	s.choose(0)
	check(s.pending.kind == "choose_target" and s.chronicle.queue.is_empty(), "选点前误报")
	s.choose(0)
	check(s.pending.kind == "choose_target" and s.chronicle.queue.is_empty(), "只选了一处就触发")
	s.choose(0)
	check(s.chronicle.queue.size() == 1, "多目标事件未合并")
	var n: Dictionary = s.chronicle.queue.front()
	check("北部" in n.effect and "王宫区" in n.effect and n.actor == "jacobin", "未记录最终选区")

func _test_automatic() -> void:
	for use in [0,1,2]:
		var s = _new_session()
		s._cur = "constitutionalist"
		s.ai_factions = [s._cur, "hebertist"]
		s._cur_card = "early_bastille"
		s.state.hands[s._cur] = [s._cur_card]
		s._step_c_use()
		s.choose(use)
		if use == 2:
			check(s.chronicle.queue.is_empty(), "密谋泄露")
		else:
			check(s.chronicle.queue.size() == 1, "漏掉他派事件")
			var n: Dictionary = s.chronicle.queue.front()
			check(n.actor == "constitutionalist" and n.owner == "hebertist", "打牌方与事件归属混淆")

func _test_research(plot: bool, completed: bool) -> void:
	var s = _new_session()
	var st = s.state
	s._cur = "jacobin"
	st.scholar_owner.delambre = s._cur
	st.scholars_list[s._cur] = ["delambre"]
	st.scholar_research.delambre = 3 if completed else 0
	st.scholar_completed.delambre = false
	st.scholar_removed.delambre = false
	s.rng = FixedRoll.new()
	if plot:
		s._cur_card = st.hands[s._cur][0]
		s._step_c_use()
		s.choose(3)
	else:
		s._cur_ap = 2
		s._set_pending("action", s._cur, "", [{"value":{"action":{"type":"research","scholar":"delambre"}}}])
		s.choose(0)
	check(st.scholar_research.delambre == (4 if completed else 1), "研究未实际执行")
	check(s.chronicle.queue.size() == (1 if completed else 0), "研究弹窗时机不符")
	if completed:
		var n: Dictionary = s.chronicle.queue.front()
		check(n.id == "delambre" and "VP +3" in n.effect and "永久 +1" in n.effect, "缺少研究奖励")

func _test_replay() -> void:
	var s = _new_session()
	var reference := Session.new()
	reference.setup(1021)
	while reference.state.phase == "A":
		reference.choose(0)
	s.ai_factions = s.state.FACTION_IDS.duplicate()
	reference.ai_factions = s.ai_factions
	var steps := 0
	while not s.is_over() and steps < 4000:
		var idx := Ai.choose(s)
		var idx2 := Ai.choose(reference)
		s.choose(idx)
		reference.choose(idx2)
		steps += 1
	for item in s.chronicle.queue:
		check(item.id in Stories and item.effect != "", "不完整通知 " + item.id)
	print("AI replay ", steps, " decisions / ", s.chronicle.queue.size(), " notices")
	check(s.is_over() and s.state.snapshot() == reference.state.snapshot(), "通知改变了对局")
