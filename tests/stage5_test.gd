extends SceneTree
## 阶段 5 自检：基础四行动 + 夺控（暴动/宣传）+ 行动菜单 + 行动阶段轮转。

const GameStateScript := preload("res://core/game_state.gd")
const SeededRng := preload("res://core/seeded_rng.gd")
const AreaControl := preload("res://core/area_control.gd")
const ActionExecutor := preload("res://core/actions/action_executor.gd")
const ActionMenu := preload("res://core/actions/action_menu.gd")
const ActionPhase := preload("res://core/actions/action_phase.gd")

func _initialize() -> void:
	var failures: Array[String] = []
	_test_basic_and_discounts(failures)
	_test_remove(failures)
	_test_coup(failures)
	_test_propaganda(failures)
	_test_menu_and_phase(failures)

	if failures.is_empty():
		print("STAGE5 PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE5 FAIL: " + f)
		quit(1)

# ---------- 基础四行动 + 派系被动减免 ----------
func _test_basic_and_discounts(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	var usage := ActionExecutor.new_action_usage()

	# 1) 建立据点费用与效果
	var cost := AreaControl.placement_cost(s, "jacobin", "center", "establish")
	if cost != 2:
		failures.append("雅各宾中部建点费用应为 2，实际 %d" % cost)
	var res := ActionExecutor.place_influence(s, "jacobin", "center", "establish", usage)
	if not res.ok:
		failures.append("建立据点失败: " + res.log)
	if s.influence_in("center", "jacobin") != 1:
		failures.append("建立据点后雅各宾中部影响数错误")
	if AreaControl.can_place(s, usage, "jacobin", "center", "establish"):
		failures.append("已有己方影响后仍允许建立据点")
	if not AreaControl.can_place(s, usage, "jacobin", "center", "reinforce"):
		failures.append("已有己方影响后应允许增援")

	# 2) 增援费用
	cost = AreaControl.placement_cost(s, "jacobin", "center", "reinforce")
	if cost != 1:
		failures.append("增援费用应为 1，实际 %d" % cost)

	# 3) 王党被动【旧制度】：西部/中部建点 -1
	cost = AreaControl.placement_cost(s, "royalist", "center", "establish")
	if cost != 1:
		failures.append("王党中部建点费用应为 1，实际 %d" % cost)

	# 4) 吉伦特被动【外省之声】：非巴黎地区建点 -1
	cost = AreaControl.placement_cost(s, "girondin", "north", "establish")
	if cost != 1:
		failures.append("吉伦特北部建点费用应为 1，实际 %d" % cost)

	# 5) 埃贝尔被动【街头怒火】：巴黎区放置 -1
	cost = AreaControl.placement_cost(s, "hebertist", "paris_saint_germain", "paris")
	if cost != 1:
		failures.append("埃贝尔圣日耳曼区放置费用应为 1，实际 %d" % cost)
	res = ActionExecutor.place_influence(s, "hebertist", "paris_saint_germain", "paris", usage)
	if not res.ok:
		failures.append("埃贝尔巴黎放置失败: " + res.log)
	if s.influence_in("paris_saint_germain", "hebertist") != 1:
		failures.append("埃贝尔巴黎放置后影响数错误")

	# 6) 地区放置上限 3
	var s2 = GameStateScript.create_default()
	var u2 := ActionExecutor.new_action_usage()
	ActionExecutor.place_influence(s2, "jacobin", "center", "establish", u2)
	ActionExecutor.place_influence(s2, "jacobin", "center", "reinforce", u2)
	ActionExecutor.place_influence(s2, "jacobin", "center", "reinforce", u2)
	if AreaControl.can_place(s2, u2, "jacobin", "center", "reinforce"):
		failures.append("地区放置上限 3 未生效")

	# 7) 巴黎区放置上限 2
	var s3 = GameStateScript.create_default()
	var u3 := ActionExecutor.new_action_usage()
	ActionExecutor.place_influence(s3, "hebertist", "paris_saint_germain", "paris", u3)
	ActionExecutor.place_influence(s3, "hebertist", "paris_saint_germain", "paris", u3)
	if AreaControl.can_place(s3, u3, "hebertist", "paris_saint_germain", "paris"):
		failures.append("巴黎区放置上限 2 未生效")

# ---------- 移除对手影响 ----------
func _test_remove(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	var usage := ActionExecutor.new_action_usage()

	# 增援后移除立宪派（north：立宪 1、雅各宾 1 → 雅各宾 2）
	var res := ActionExecutor.place_influence(s, "jacobin", "north", "reinforce", usage)
	if not res.ok:
		failures.append("移除测试：增援失败: " + res.log)
	res = ActionExecutor.remove_opponent_influence(s, "jacobin", "north", usage)
	if not res.ok:
		failures.append("移除失败: " + res.log)
	if s.influence_in("north", "constitutionalist") != 0:
		failures.append("移除后立宪影响应清零")
	if AreaControl.can_remove(s, usage, "jacobin", "north"):
		failures.append("无对手后仍允许移除")

	# 多个对手时移除影响最多者
	var s2 = GameStateScript.create_default()
	var u2 := ActionExecutor.new_action_usage()
	s2.set_influence("east", "jacobin", 3)
	s2.set_influence("east", "constitutionalist", 2)
	s2.set_influence("east", "royalist", 1)
	res = ActionExecutor.remove_opponent_influence(s2, "jacobin", "east", u2)
	if not res.ok:
		failures.append("多对手移除失败: " + res.log)
	if s2.influence_in("east", "constitutionalist") != 1:
		failures.append("应移除影响最多的立宪派，实际未移除")
	if s2.influence_in("east", "royalist") != 1:
		failures.append("移除时误动了其他对手")

# ---------- 暴动 ----------
func _test_coup(failures: Array[String]) -> void:
	var rng := SeededRng.new()
	rng.setup(20260905)

	# 成功场景：吉伦特在西南（稳定 2）有派系修正 +1，必成
	var s = GameStateScript.create_default()
	var usage := ActionExecutor.new_action_usage()
	s.set_influence("southwest", "girondin", 0)
	s.set_influence("southwest", "royalist", 5)
	s.set_influence("southwest", "girondin", 4)
	var res := ActionExecutor.coup(s, "girondin", "southwest", usage, rng)
	if not res.ok:
		failures.append("暴动执行失败: " + res.log)
	elif not res.success:
		failures.append("吉伦特西南暴动应成功")
	if s.influence_in("southwest", "royalist") >= 5:
		failures.append("暴动成功后王党影响未减少")
	if AreaControl.control_of(s, "southwest") != "girondin":
		failures.append("暴动成功后控制者应为吉伦特")
	if ActionExecutor.can_coup(s, "girondin", "southwest", usage):
		failures.append("每派每回合暴动 1 次限制未生效")

	# 失败场景：雅各宾在东部（稳定 3）无己方影响，最大检定 6 无法 > 6
	var s2 = GameStateScript.create_default()
	var u2 := ActionExecutor.new_action_usage()
	s2.set_influence("east", "royalist", 2)
	s2.set_influence("east", "jacobin", 0)
	res = ActionExecutor.coup(s2, "jacobin", "east", u2, rng)
	if not res.ok:
		failures.append("失败暴动执行失败: " + res.log)
	elif res.success:
		failures.append("无己方影响暴动应失败")
	if s2.influence_in("east", "royalist") != 2:
		failures.append("暴动失败后不应改变守方影响")

	# 巴黎暴动余波：干涉轨 +1
	var s3 = GameStateScript.create_default()
	var u3 := ActionExecutor.new_action_usage()
	s3.set_influence("paris_commune", "constitutionalist", 4)
	s3.set_influence("paris_commune", "hebertist", 3)
	s3.interference = 1
	res = ActionExecutor.coup(s3, "hebertist", "paris_commune", u3, rng)
	if not res.ok or not res.success:
		failures.append("巴黎暴动应成功: " + res.log)
	if s3.interference != 2:
		failures.append("巴黎暴动后干涉轨应 +1，实际 %d" % s3.interference)

	# 王党暴动成功额外 +1 干涉
	var s4 = GameStateScript.create_default()
	var u4 := ActionExecutor.new_action_usage()
	s4.set_influence("paris_tuileries", "jacobin", 5)
	s4.set_influence("paris_tuileries", "royalist", 4)
	s4.interference = 1
	res = ActionExecutor.coup(s4, "royalist", "paris_tuileries", u4, rng)
	if not res.ok or not res.success:
		failures.append("王党巴黎暴动应成功: " + res.log)
	if s4.interference != 3:
		failures.append("王党巴黎暴动成功后干涉轨应 +2，实际 %d" % s4.interference)

	# 恐怖时期：检定 -1
	var s5 = GameStateScript.create_default()
	var u5 := ActionExecutor.new_action_usage()
	s5.round = 5
	s5.set_influence("paris_commune", "constitutionalist", 4)
	s5.set_influence("paris_commune", "hebertist", 3)
	res = ActionExecutor.coup(s5, "hebertist", "paris_commune", u5, rng)
	if not res.ok:
		failures.append("恐怖时期暴动执行失败: " + res.log)
	else:
		var expected_check: int = res.roll + 3 + 1 - 1
		if res.check != expected_check:
			failures.append("恐怖时期暴动检定未 -1（roll=%d, check=%d, 期望=%d）" % [res.roll, res.check, expected_check])

# ---------- 宣传 ----------
func _test_propaganda(failures: Array[String]) -> void:
	var rng := SeededRng.new()
	rng.setup(20260905)

	# 成功场景：埃贝尔在巴黎区有 +1 修正，外加 +5 卡牌修正确保成功
	var s = GameStateScript.create_default()
	var usage := ActionExecutor.new_action_usage()
	s.set_influence("paris_commune", "constitutionalist", 2)
	s.set_influence("paris_commune", "hebertist", 1)
	var res := ActionExecutor.propaganda(s, "hebertist", "paris_commune", usage, rng, 5)
	if not res.ok or not res.success:
		failures.append("宣传应成功: " + res.log)
	if s.influence_in("paris_commune", "constitutionalist") != 1:
		failures.append("宣传成功后守方未减 1")
	if s.influence_in("paris_commune", "hebertist") != 2:
		failures.append("宣传成功后己方未加 1")

	# 失败场景：目标线过高，最大检定也达不到
	var s2 = GameStateScript.create_default()
	var u2 := ActionExecutor.new_action_usage()
	s2.set_influence("east", "royalist", 5)
	s2.set_influence("east", "jacobin", 1)
	res = ActionExecutor.propaganda(s2, "jacobin", "east", u2, rng)
	if not res.ok or res.success:
		failures.append("宣传应失败")
	if s2.influence_in("east", "royalist") != 5 or s2.influence_in("east", "jacobin") != 1:
		failures.append("宣传失败后不应改变影响")

	# 每地每回合 2 次限制
	var s3 = GameStateScript.create_default()
	var u3 := ActionExecutor.new_action_usage()
	s3.set_influence("east", "royalist", 5)
	s3.set_influence("east", "jacobin", 1)
	ActionExecutor.propaganda(s3, "jacobin", "east", u3, rng)
	ActionExecutor.propaganda(s3, "jacobin", "east", u3, rng)
	if ActionExecutor.can_propaganda(s3, "jacobin", "east", u3):
		failures.append("宣传 2 次后应不可再宣传")

# ---------- 行动菜单与阶段 ----------
func _test_menu_and_phase(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	var usage := ActionExecutor.new_action_usage()
	var opts := ActionMenu.options(s, "jacobin", usage)
	if opts.is_empty():
		failures.append("雅各宾行动菜单不应为空")
	var has_place := false
	var has_remove := false
	for opt in opts:
		if opt.type == "place":
			has_place = true
		elif opt.type == "remove":
			has_remove = true
	if not has_place:
		failures.append("行动菜单应含 place 选项")
	if not has_remove:
		failures.append("行动菜单应含 remove 选项")

	# AP 过滤：1 点只能选费用 <=1 的选项
	var cheap := ActionMenu.options_for_ap(s, "jacobin", usage, 1)
	for opt in cheap:
		if int(opt.get("cost", 0)) > 1:
			failures.append("AP 过滤后仍含高费选项：%s cost=%d" % [opt.type, opt.cost])

	# 行动阶段跑一轮不崩，且每人至少行动一次
	var s2 = GameStateScript.create_default()
	for f in s2.FACTION_IDS:
		s2.hands[f] = ["early_august_fourth"]
	var rng := SeededRng.new()
	rng.setup(20260905)
	var phase_res := ActionPhase.run_phase(s2, rng, false)
	if not phase_res.ok:
		failures.append("行动阶段运行失败: " + str(phase_res.get("logs", [])))
	else:
		for f in s2.FACTION_IDS:
			if not s2.hands.get(f, []).is_empty():
				failures.append("行动阶段结束后 %s 仍有手牌" % f)
