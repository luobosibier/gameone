extends SceneTree
## 阶段 12 验收：交互式回合状态机 + AI 自动对局。
## 检查：完整 6 回合可跑完、同种子可复现、不同人数变体可跑完。

const Session := preload("res://core/session.gd")
const Ai := preload("res://core/ai.gd")

func _test_war_discard(failures: Array[String]) -> void:
	for kind in ["support", "sabotage"]:
		var ses := Session.new()
		ses.setup(919390, 3)
		ses._support_queue = ["royalist", "jacobin"]
		ses._step_e_support()
		var options: Array = ses.pending.options
		var index := options.find_custom(func(o): return o.type == kind)
		if index < 0:
			failures.append("没有生成战争选项 " + kind)
			continue
		var cid: String = options[index].card
		var before: int = ses.state.main_discard.size()
		ses.choose(index)
		if cid.is_empty() or cid in ses.state.hands.royalist or ses.state.main_discard.size() != before + 1 or ses.state.main_discard.back() != cid:
			failures.append(kind + " 未将所选手牌移入弃牌堆")

func _initialize() -> void:
	var failures: Array[String] = []
	_test_war_discard(failures)

	var games := 8
	var winners := {}
	var finished := 0
	for i in range(games):
		var ses = Session.new()
		ses.setup(1000 + i * 7, 5)
		var res: Dictionary = Ai.play_full_game(ses)
		if not res.get("ok", false):
			failures.append("对局 %d 未在步数上限内结束（steps=%d round=%d）" % [i, int(res.get("steps", 0)), int(ses.state.round)])
			continue
		if not ses.is_over():
			failures.append("对局 %d 未标记结束" % i)
			continue
		finished += 1
		var w := str(ses.winner)
		winners[w] = int(winners.get(w, 0)) + 1
		if int(ses.state.round) < 7 and str(ses.victory_info.get("reason", "")) == "":
			failures.append("对局 %d 既没跑满 6 回合也没有胜负原因" % i)

	print("[session] 完成对局 %d/%d，胜者分布 %s" % [finished, games, str(winners)])

	# 复现性：同种子两次结果必须一致
	var a = Session.new()
	a.setup(424242, 5)
	Ai.play_full_game(a)
	var b = Session.new()
	b.setup(424242, 5)
	Ai.play_full_game(b)
	if str(a.winner) != str(b.winner):
		failures.append("同种子结果不可复现：%s vs %s" % [str(a.winner), str(b.winner)])
	if int(a.state.get_vp("jacobin")) != int(b.state.get_vp("jacobin")):
		failures.append("同种子 VP 不可复现")

	# 人数变体
	for pc in [2, 3, 4]:
		var s = Session.new()
		s.setup(777 + pc, pc)
		var r: Dictionary = Ai.play_full_game(s)
		if not r.get("ok", false):
			failures.append("%d 人局未跑完（round=%d）" % [pc, int(s.state.round)])

	# 决策点必须真的产生（否则等于没交互）
	var probe = Session.new()
	probe.setup(31337, 5)
	var kinds := {}
	var steps := 0
	while not probe.is_over() and steps < 5000:
		if probe.pending.is_empty():
			probe.advance()
		if probe.pending.is_empty():
			break
		var k := str(probe.pending.get("kind", ""))
		kinds[k] = int(kinds.get(k, 0)) + 1
		probe.choose(Ai.choose(probe))
		steps += 1
	for must in ["pick_card", "pick_use", "action", "debate", "decree_vote"]:
		if int(kinds.get(must, 0)) <= 0:
			failures.append("缺少决策类型: " + must)
	print("[session] 决策分布 %s" % str(kinds))

	if failures.is_empty():
		print("STAGE12-SESSION PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE12-SESSION FAIL: " + f)
		quit(1)
