extends SceneTree
## 阶段 2 自检：控制判定 / 放置与移除费用·上限 / 巴黎多数。

const GameStateScript := preload("res://core/game_state.gd")
const AreaControl := preload("res://core/area_control.gd")

func _initialize() -> void:
	var failures: Array[String] = []
	var s = GameStateScript.create_default()

	# 1) 默认局面的控制判定
	var expect_control := {
		"west": "royalist", "east": "jacobin", "southwest": "girondin", "southeast": "girondin",
		"north": "", "center": "",
		"paris_tuileries": "constitutionalist", "paris_saint_antoine": "hebertist",
		"paris_commune": "", "paris_saint_germain": "",
	}
	for area in expect_control.keys():
		var got := AreaControl.control_of(s, area)
		if got != expect_control[area]:
			failures.append("控制判定错误 %s: got=%s want=%s" % [area, got, expect_control[area]])

	# 2) 巴黎多数：开局无人（无 ≥2 区）
	if AreaControl.paris_majority_holder(s) != "":
		failures.append("开局不应有巴黎多数")
	if AreaControl.districts_controlled(s, "hebertist") != 1:
		failures.append("埃贝尔开局巴黎区数应为 1")

	# 3) 巴黎多数：埃贝尔拿下市政区 -> 2 区 -> 多数
	var s2 = GameStateScript.create_default()
	s2.set_influence("paris_commune", "hebertist", 2)
	if AreaControl.control_of(s2, "paris_commune") != "hebertist":
		failures.append("市政区控制判定错误")
	if AreaControl.paris_majority_holder(s2) != "hebertist":
		failures.append("巴黎多数应归埃贝尔")

	# 4) 巴黎多数并列：两派各 2 区 -> 无人
	var s3 = GameStateScript.create_default()
	s3.set_influence("paris_commune", "constitutionalist", 2)
	s3.set_influence("paris_commune", "jacobin", 0)
	s3.set_influence("paris_commune", "hebertist", 1)
	# 立宪：王宫区+市政区=2；埃贝尔：圣安托万=1
	if AreaControl.districts_controlled(s3, "constitutionalist") != 2:
		failures.append("立宪区数应为 2")
	s3.set_influence("paris_commune", "hebertist", 3)  # 埃贝尔也拿下市政区? 市政区同时给两家不可能
	# 改为：埃贝尔另拿下圣日耳曼
	s3 = GameStateScript.create_default()
	s3.set_influence("paris_saint_germain", "hebertist", 2)
	if AreaControl.districts_controlled(s3, "hebertist") != 2:
		failures.append("埃贝尔区数应为 2")
	if AreaControl.paris_majority_holder(s3) != "hebertist":
		failures.append("巴黎多数应归埃贝尔(圣安托万+圣日耳曼)")
	s3.set_influence("paris_saint_antoine", "constitutionalist", 2)
	# 现在立宪：王宫区=2? 王宫区立宪2 仍控制；圣安托万被立宪2>埃2? 埃2 vs 立2 tie -> 无人
	# 重新构造并列：立宪 王宫区+圣安托万，埃贝尔 圣日耳曼+市政
	var s4 = GameStateScript.create_default()
	s4.set_influence("paris_saint_antoine", "constitutionalist", 3)
	s4.set_influence("paris_saint_antoine", "hebertist", 0)
	s4.set_influence("paris_commune", "hebertist", 3)
	s4.set_influence("paris_saint_germain", "hebertist", 2)
	if AreaControl.paris_majority_holder(s4) != "":
		failures.append("两派各2区时应无巴黎多数")

	# 5) 费用（派系被动）
	if AreaControl.placement_cost(s, "royalist", "west", "establish") != 1:
		failures.append("王党西部建点应为 1")
	if AreaControl.placement_cost(s, "royalist", "west", "reinforce") != 1:
		failures.append("王党西部增援应为 1")
	if AreaControl.placement_cost(s, "girondin", "southwest", "establish") != 1:
		failures.append("吉伦特外省建点应为 1")
	if AreaControl.placement_cost(s, "constitutionalist", "west", "establish") != 2:
		failures.append("立宪西部建点应为 2")
	if AreaControl.placement_cost(s, "hebertist", "paris_commune", "paris") != 1:
		failures.append("埃贝尔巴黎放置应为 1")
	if AreaControl.placement_cost(s, "constitutionalist", "paris_commune", "paris") != 2:
		failures.append("立宪巴黎放置应为 2")
	if AreaControl.placement_cost(s, "constitutionalist", "north", "reinforce") != 1:
		failures.append("增援应为 1")

	# 6) 上限与合法性
	var usage := AreaControl.new_usage()
	if not AreaControl.can_place(s, usage, "jacobin", "center", "establish"):
		failures.append("中部无雅各宾影响，应可建点")
	AreaControl.record_place(usage, "center", "jacobin")
	s.set_influence("center", "jacobin", 1)
	if not AreaControl.can_place(s, usage, "jacobin", "center", "reinforce"):
		failures.append("有影响后增援应合法")
	if AreaControl.can_place(s, usage, "jacobin", "center", "establish"):
		failures.append("已有影响后建点应非法")
	AreaControl.record_place(usage, "center", "jacobin")
	s.set_influence("center", "jacobin", 2)
	AreaControl.record_place(usage, "center", "jacobin")
	s.set_influence("center", "jacobin", 3)
	if AreaControl.can_place(s, usage, "jacobin", "center", "reinforce"):
		failures.append("地区放置上限 3 应拦截第 4 次")

	var usage2 := AreaControl.new_usage()
	if not AreaControl.can_place(s, usage2, "hebertist", "paris_commune", "paris"):
		failures.append("巴黎区应可放置")
	AreaControl.record_place(usage2, "paris_commune", "hebertist")
	AreaControl.record_place(usage2, "paris_commune", "hebertist")
	if AreaControl.can_place(s, usage2, "hebertist", "paris_commune", "paris"):
		failures.append("巴黎区上限 2 应拦截第 3 次")

	# 7) 移除合法性：雅各宾在北部无对手影响时不可移除
	var usage3 := AreaControl.new_usage()
	if AreaControl.can_remove(s, usage3, "jacobin", "east"):
		failures.append("东部无对手影响，不可移除")
	# 王党在西部（有立宪？没有）无对手；吉伦特在西南无对手；构造：雅各宾北部 vs 立宪北部(初始立宪1)
	if not AreaControl.can_remove(s, usage3, "jacobin", "north"):
		failures.append("雅各宾北部应可移除立宪影响")
	AreaControl.record_remove(usage3, "north", "jacobin")
	AreaControl.record_remove(usage3, "north", "jacobin")
	if AreaControl.can_remove(s, usage3, "jacobin", "north"):
		failures.append("每地每回合移除上限 2 应拦截")

	if failures.is_empty():
		print("STAGE2 PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE2 FAIL: " + f)
		quit(1)
